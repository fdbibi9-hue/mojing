import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'downloader.dart';
import 'ffi/rust_core.dart';
import 'manifest.dart';
import 'network_info.dart';
import 'update_logger.dart';
import 'update_paths.dart';
import 'update_policy.dart';
import 'update_reporter.dart';
import 'update_state.dart';
import 'update_store.dart';
import 'version.dart';

class UpdateConfig {
  /// e.g. https://your-server.example/res/v2/manifest.json
  final Uri manifestUrl;
  final String appId;

  /// Current app version, e.g. "1.7.10" (from package_info_plus).
  final String appVersion;

  /// Version of the resources bundled inside the APK/IPA (`assets/res/_index.json`).
  final String builtInResourceVersion;
  final String platform;

  /// Backups kept after each successful switch.
  final int maxBackups;

  /// Refuse packages bigger than this (protects user data plans & disk).
  final int maxPackageBytes;

  /// Silent checks are throttled to once per interval.
  final Duration minCheckInterval;

  /// Consecutive unhealthy boots after which hot resources are rolled back.
  final int crashGuardThreshold;

  /// Only for local debugging; production manifests must use https.
  final bool allowHttp;

  const UpdateConfig({
    required this.manifestUrl,
    this.appId = 'mojing',
    required this.appVersion,
    required this.builtInResourceVersion,
    required this.platform,
    this.maxBackups = 2,
    this.maxPackageBytes = 200 * 1024 * 1024,
    this.minCheckInterval = const Duration(hours: 4),
    this.crashGuardThreshold = 3,
    this.allowHttp = false,
  });
}

/// Internal failure carrier.
class UpdateFailure implements Exception {
  final UpdateError error;
  UpdateFailure(UpdateErrorKind kind, String message) : error = UpdateError(kind, message);
  UpdateFailure.of(this.error);
  @override
  String toString() => error.toString();
}

/// Orchestrates the whole flow. Owns the state machine and the update lock.
/// Contains business rules only; all hashing / unzip / patch / switch work is
/// delegated to [RustCore].
class UpdateManager {
  final UpdateConfig config;
  final RustCore rust;
  final UpdateStore store;
  final UpdatePaths paths;
  final UpdateLogger log;
  final NetworkInfo network;
  final ResumableDownloader downloader;
  final UpdateReporter reporter;
  final DateTime Function() clock;

  /// Called after the active resource set changed (update, rollback, reset).
  /// The resource loader uses it to drop its caches.
  void Function(String? activeVersion)? onResourcesActivated;

  final StreamController<UpdateSnapshot> _controller = StreamController.broadcast();
  late final UpdateStateMachine _sm = UpdateStateMachine(onChange: _controller.add);
  bool _busy = false;
  CancelToken? _cancel;
  UpdateDecision? lastDecision;
  Manifest? lastManifest;

  UpdateManager({
    required this.config,
    required this.rust,
    required this.store,
    required this.paths,
    required this.log,
    NetworkInfo? network,
    ResumableDownloader? downloader,
    UpdateReporter? reporter,
    DateTime Function()? clock,
  })  : network = network ?? FixedNetworkInfo(),
        downloader = downloader ?? ResumableDownloader(),
        reporter = reporter ?? NoopReporter(),
        clock = clock ?? DateTime.now;

  Stream<UpdateSnapshot> get stream => _controller.stream;
  UpdateSnapshot get snapshot => _sm.current;
  bool get isBusy => _busy;
  UpdateSettings get settings => store.settings;
  Future<void> saveSettings(UpdateSettings s) => store.saveSettings(s);
  bool get hasPendingTask => store.task != null;

  static const _tag = 'Update';

  // -------------------------------------------------------------------------
  // lifecycle
  // -------------------------------------------------------------------------

  /// Call once at app start BEFORE loading resources:
  /// recover interrupted switch, crash guard, drop stale hot resources, housekeeping.
  Future<String?> init() async {
    await paths.ensure();
    unawaited(log.purgeOld());
    log.i(_tag, 'init app=${config.appVersion} builtIn=${config.builtInResourceVersion} lib=${_safeLibVersion()}');
    try {
      final r = await rust.recover(paths.root);
      if (r.action != 'none') log.w(_tag, 'recovered interrupted switch: ${r.action} -> ${r.currentVersion}');
    } catch (e) {
      log.e(_tag, 'recover failed, resetting to built-in', e);
      await _safeReset('recover failed');
    }

    var active = await _activeVersion();

    // Crash guard: the app did not reach "healthy" in the last N boots.
    final boots = store.pendingBoots + 1;
    await store.setPendingBoots(boots);
    if (active != null && boots > config.crashGuardThreshold) {
      log.w(_tag, 'crash guard: $boots unhealthy boots with $active, rolling back');
      await _rollbackOrReset(null, 'crash guard');
      await store.setPendingBoots(0);
      _report(UpdateReport(event: 'crash_guard', fromVersion: active));
      active = await _activeVersion();
    }

    // App upgrade shipped equal/newer built-in resources: hot copy is stale.
    if (active != null && compareVersions(active, config.builtInResourceVersion) <= 0) {
      log.i(_tag, 'hot $active <= built-in ${config.builtInResourceVersion}, dropping hot resources');
      await _safeReset('stale after app upgrade');
      active = null;
    }

    final task = store.task;
    if (task != null && task.stage == TaskStage.committing) {
      if (active == task.targetVersion) {
        await _finishSuccess(task, previous: null, notify: false);
      } else {
        await store.saveTask(task.copyWith(stage: TaskStage.downloaded));
      }
    }

    await store.setActiveVersion(active);
    try {
      await rust.clean(paths.root,
          keepBackups: config.maxBackups, tmpDir: paths.tmp, tmpMaxAgeSecs: const Duration(days: 7).inSeconds);
    } catch (e) {
      log.w(_tag, 'clean failed: $e');
    }
    _sm.emit(UpdateSnapshot(phase: UpdatePhase.idle, activeVersion: active));
    return active;
  }

  /// Call when the app has been running fine (e.g. 10 s after first frame).
  Future<void> markLaunchHealthy() => store.setPendingBoots(0);

  String _safeLibVersion() {
    try {
      return rust.libraryVersion;
    } catch (_) {
      return '?';
    }
  }

  Future<String?> _activeVersion() async {
    try {
      return (await rust.activeInfo(paths.root)).version;
    } catch (e) {
      log.w(_tag, 'activeInfo failed: $e');
      return null;
    }
  }

  Future<ActiveState> info() => rust.activeInfo(paths.root);

  // -------------------------------------------------------------------------
  // check
  // -------------------------------------------------------------------------

  /// Fetch manifest and decide. Returns null when the check failed
  /// (see [snapshot].error). Withdrawn active resources are rolled back here.
  Future<UpdateDecision?> check({bool manual = false}) async {
    if (_busy) {
      log.i(_tag, 'check skipped: update running');
      return null;
    }
    _toPhase(UpdatePhase.checking, (s) => s.copyWith(clearError: true, received: 0, total: 0, speed: 0));
    try {
      final net = await network.current();
      if (net == NetworkType.none) throw UpdateFailure(UpdateErrorKind.noNetwork, 'offline');
      final body = await downloader.getText(config.manifestUrl);
      final m = Manifest.parse(body, expectApp: config.appId, allowHttp: config.allowHttp);
      lastManifest = m;
      await store.setLastCheckAt(clock().millisecondsSinceEpoch);

      var decision = await _decide(m);
      if (decision.type == DecisionType.rollback) {
        log.w(_tag, 'rollback required: ${decision.reason}');
        await _rollbackOrReset(m, decision.reason);
        decision = await _decide(m);
        if (decision.type == DecisionType.rollback) {
          await _safeReset('still invalid after rollback');
          decision = await _decide(m);
        }
      }
      lastDecision = decision;
      final active = await _activeVersion();
      if (decision.type == DecisionType.update) {
        final p = decision.plan!;
        log.i(_tag, 'update available ${p.targetVersion} (${p.kind.name}, ${p.size} B, force=${p.force})');
        _sm.emit(UpdateSnapshot(
            phase: UpdatePhase.available, targetVersion: p.targetVersion, total: p.size, activeVersion: active));
      } else {
        log.i(_tag, 'up to date: ${decision.reason}');
        _sm.emit(UpdateSnapshot(phase: UpdatePhase.upToDate, activeVersion: active));
      }
      return decision;
    } catch (e, st) {
      final err = _mapError(e);
      log.e(_tag, 'check failed (manual=$manual)', err, err.kind == UpdateErrorKind.unknown ? st : null);
      _sm.emit(_sm.current.copyWith(phase: UpdatePhase.failed, error: err));
      return null;
    }
  }

  Future<UpdateDecision> _decide(Manifest m) async {
    final deviceId = await store.deviceId();
    final buckets = <String, int>{};
    for (final r in m.releases) {
      final salt = r.rollout.salt;
      if (buckets.containsKey(salt)) continue;
      final sha = await rust.sha256Text(UpdatePolicy.rolloutKey(salt, deviceId));
      buckets[salt] = UpdatePolicy.bucketFromSha256(sha);
    }
    return UpdatePolicy.decide(
      manifest: m,
      appVersion: config.appVersion,
      activeVersion: await _activeVersion(),
      builtInVersion: config.builtInResourceVersion,
      deviceId: deviceId,
      bucketOf: (salt) => buckets[salt] ?? 99,
      now: clock().toUtc(),
    );
  }

  // -------------------------------------------------------------------------
  // silent launch flow
  // -------------------------------------------------------------------------

  /// App start background check. Applies silently when allowed:
  /// (silentAuto || force) && (Wi-Fi || allowCellular). Otherwise leaves the
  /// manager in `available` so the UI can prompt. Returns the decision.
  Future<UpdateDecision?> silentLaunchCheck({bool ignoreThrottle = false}) async {
    final since = clock().millisecondsSinceEpoch - store.lastCheckAt;
    if (!ignoreThrottle && !hasPendingTask && since >= 0 && since < config.minCheckInterval.inMilliseconds) {
      log.d(_tag, 'silent check throttled');
      return null;
    }
    final decision = await check();
    final plan = decision?.plan;
    if (plan == null) return decision;
    final s = store.settings;
    final net = await network.current();
    final networkOk = net == NetworkType.wifi || net == NetworkType.other || (net == NetworkType.cellular && s.allowCellular);
    if ((s.silentAuto || plan.force) && networkOk) {
      await apply(plan);
    }
    return decision;
  }

  // -------------------------------------------------------------------------
  // apply
  // -------------------------------------------------------------------------

  void cancel() => _cancel?.cancel();

  /// Download + verify + stage + switch. Returns true on success.
  /// [userConfirmedCellular]: user explicitly accepted a metered download.
  Future<bool> apply(UpdatePlan plan, {bool userConfirmedCellular = false}) async {
    if (_busy) {
      log.w(_tag, 'apply rejected: another update is running');
      return false;
    }
    if (!await _acquireFileLock()) {
      _toPhase(UpdatePhase.failed,
          (s) => s.copyWith(error: const UpdateError(UpdateErrorKind.locked, 'update locked by another process')));
      return false;
    }
    _busy = true;
    _cancel = CancelToken();
    final started = clock();
    final previous = await _activeVersion();
    var current = plan;
    try {
      _toPhase(
          UpdatePhase.downloading,
          (s) => s.copyWith(
              clearError: true, targetVersion: plan.targetVersion, received: 0, total: plan.size, speed: 0));
      await _preflight(current, userConfirmedCellular);

      while (true) {
        try {
          await _runPlan(current);
          break;
        } on UpdateFailure catch (f) {
          final k = f.error.kind;
          final canFallback = current.kind == UpdateKind.patch &&
              const {UpdateErrorKind.patchFailed, UpdateErrorKind.zipCorrupt, UpdateErrorKind.hashMismatch}.contains(k);
          if (!canFallback) rethrow;
          log.w(_tag, 'patch failed (${f.error.message}), falling back to full package');
          await _discardTask();
          current = current.asFull();
          await _preflight(current, userConfirmedCellular);
          _toPhase(UpdatePhase.downloading, (s) => s.copyWith(received: 0, total: current.size));
        }
      }

      final task = store.task!;
      _toPhase(UpdatePhase.switching, (s) => s);
      final SwitchOutcome sw;
      try {
        sw = await rust.commitSwitch(paths.root, config.maxBackups);
      } on RustException catch (e) {
        if (e.code == RustCode.switchFailed) {
          log.e(_tag, 'critical switch failure, resetting to built-in', e);
          await _safeReset('switch failed');
        }
        rethrow;
      }
      log.i(_tag, 'switched ${sw.previousVersion} -> ${sw.currentVersion}, backup=${sw.backup}, pruned=${sw.pruned}');
      await _finishSuccess(task, previous: previous, notify: true);
      _report(UpdateReport(
          event: 'success',
          fromVersion: previous,
          toVersion: current.targetVersion,
          kind: current.kind.name,
          durationMs: clock().difference(started).inMilliseconds));
      _toPhase(
          UpdatePhase.success,
          (s) => s.copyWith(
              activeVersion: sw.currentVersion, restartSuggested: store.settings.promptRestart, clearError: true));
      return true;
    } catch (e, st) {
      final err = _mapError(e);
      log.e(_tag, 'update to ${current.targetVersion} failed', err, err.kind == UpdateErrorKind.unknown ? st : null);
      final keep = const {
        UpdateErrorKind.noNetwork,
        UpdateErrorKind.timeout,
        UpdateErrorKind.cancelled,
        UpdateErrorKind.cellularNotAllowed,
        UpdateErrorKind.locked,
      }.contains(err.kind) ||
          (err.kind == UpdateErrorKind.httpStatus && err.retryable);
      if (!keep) await _discardTask();
      await store.addHistory(HistoryEntry(
          time: clock().millisecondsSinceEpoch,
          from: previous,
          to: current.targetVersion,
          result: 'failed',
          detail: '${err.kind.name}: ${err.message}'));
      if (err.kind != UpdateErrorKind.cancelled) {
        _report(UpdateReport(
            event: 'failed',
            fromVersion: previous,
            toVersion: current.targetVersion,
            kind: current.kind.name,
            errorKind: err.kind.name,
            message: err.message,
            durationMs: clock().difference(started).inMilliseconds));
      }
      final active = await _activeVersion();
      _toPhase(UpdatePhase.failed, (s) => s.copyWith(error: err, activeVersion: active));
      return false;
    } finally {
      _busy = false;
      _cancel = null;
      await _releaseFileLock();
    }
  }

  Future<void> _preflight(UpdatePlan plan, bool userConfirmedCellular) async {
    final net = await network.current();
    if (net == NetworkType.none) throw UpdateFailure(UpdateErrorKind.noNetwork, 'offline');
    if (net == NetworkType.cellular && !store.settings.allowCellular && !userConfirmedCellular) {
      throw UpdateFailure(UpdateErrorKind.cellularNotAllowed, 'metered network, ${plan.size} bytes');
    }
    if (plan.size > config.maxPackageBytes) {
      throw UpdateFailure(UpdateErrorKind.incompatible, 'package ${plan.size} B exceeds limit ${config.maxPackageBytes}');
    }
    await rust.checkDiskSpace(paths.base.path, plan.requiredDiskBytes);
  }

  Future<void> _runPlan(UpdatePlan plan) async {
    final fileName = '${plan.targetVersion}-${plan.kind.name}-${plan.sha256.substring(0, 12)}.zip';
    var task = store.task;
    if (task == null || task.sha256 != plan.sha256 || task.targetVersion != plan.targetVersion) {
      await _discardTask();
      task = UpdateTask(
        targetVersion: plan.targetVersion,
        kind: plan.kind.name,
        fromVersion: plan.fromVersion,
        url: plan.url,
        sha256: plan.sha256,
        size: plan.size,
        unpackedSize: plan.release.full.unpackedSize,
        fileName: fileName,
        stage: TaskStage.downloading,
        createdAt: clock().millisecondsSinceEpoch,
      );
      await store.saveTask(task);
    } else {
      log.i(_tag, 'resuming task ${task.targetVersion} stage=${task.stage.name}');
    }
    final file = File(paths.download(task.fileName));

    for (var attempt = 0;; attempt++) {
      if (task!.stage == TaskStage.downloading || !await file.exists()) {
        _toPhase(UpdatePhase.downloading, (s) => s);
        await downloader.download(
          url: Uri.parse(plan.url),
          target: file,
          expectedSize: plan.size,
          cancel: _cancel,
          onProgress: (p) => _toPhase(
              UpdatePhase.downloading, (s) => s.copyWith(received: p.received, total: p.total, speed: p.bytesPerSecond)),
        );
        task = task.copyWith(stage: TaskStage.downloaded);
        await store.saveTask(task);
      }
      _toPhase(UpdatePhase.verifying, (s) => s);
      try {
        await rust.verifyFile(file.path, plan.sha256, plan.size);
        break;
      } on RustException catch (e) {
        if ((e.code == RustCode.hashMismatch || e.code == RustCode.sizeLimit) && attempt == 0) {
          // CDN may have served a stale / truncated object: re-download once.
          log.w(_tag, 'package verification failed, re-downloading once: ${e.message}');
          await _deleteQuietly(file);
          task = task.copyWith(stage: TaskStage.downloading, attempts: task.attempts + 1);
          await store.saveTask(task);
          continue;
        }
        if (e.code == RustCode.sizeLimit) throw UpdateFailure(UpdateErrorKind.hashMismatch, e.message);
        rethrow;
      }
    }

    // Tight zip-bomb ceiling: declared unpacked size + small slack.
    final maxTotal = max(plan.release.full.unpackedSize + 4 * 1024 * 1024, plan.size * 2);
    if (plan.kind == UpdateKind.patch) {
      _toPhase(UpdatePhase.patching, (s) => s);
      final idx = await rust.stageDiff(paths.root, file.path, maxTotalBytes: maxTotal);
      _ensureStagedVersion(idx, plan);
    } else {
      _toPhase(UpdatePhase.extracting, (s) => s);
      final idx = await rust.stageFull(paths.root, file.path, maxTotalBytes: maxTotal);
      _ensureStagedVersion(idx, plan);
    }
    await store.saveTask(task.copyWith(stage: TaskStage.committing));
  }

  void _ensureStagedVersion(DirInfo idx, UpdatePlan plan) {
    if (idx.version != plan.targetVersion) {
      throw UpdateFailure(UpdateErrorKind.zipCorrupt,
          'package contains ${idx.version}, manifest says ${plan.targetVersion}');
    }
  }

  Future<void> _finishSuccess(UpdateTask task, {required String? previous, required bool notify}) async {
    await store.setActiveVersion(task.targetVersion);
    await store.addHistory(HistoryEntry(
        time: clock().millisecondsSinceEpoch, from: previous, to: task.targetVersion, result: 'success'));
    await _deleteQuietly(File(paths.download(task.fileName)));
    await store.clearTask();
    if (notify) onResourcesActivated?.call(task.targetVersion);
  }

  Future<void> _discardTask() async {
    final t = store.task;
    if (t != null) {
      final f = File(paths.download(t.fileName));
      await _deleteQuietly(f);
      await _deleteQuietly(ResumableDownloader.partFileOf(f));
    }
    await store.clearTask();
  }

  // -------------------------------------------------------------------------
  // rollback / reset
  // -------------------------------------------------------------------------

  /// Manual rollback to the previous backup (falls back to built-in when none is valid).
  Future<String?> rollback({String reason = 'manual'}) async {
    if (_busy) return _activeVersion();
    await _rollbackOrReset(lastManifest, reason);
    final v = await _activeVersion();
    _sm.emit(_sm.current.phase == UpdatePhase.idle || UpdateStateMachine.canTransition(_sm.current.phase, UpdatePhase.idle)
        ? UpdateSnapshot(phase: UpdatePhase.idle, activeVersion: v)
        : _sm.current);
    return v;
  }

  Future<void> resetToBuiltin() async {
    if (_busy) return;
    await _safeReset('manual reset');
    _sm.emit(const UpdateSnapshot(phase: UpdatePhase.idle));
  }

  Future<void> _rollbackOrReset(Manifest? m, String reason) async {
    final before = await _activeVersion();
    String? after;
    try {
      final r = await rust.rollback(paths.root);
      after = r.currentVersion;
      final invalid = after == null ||
          compareVersions(after, config.builtInResourceVersion) <= 0 ||
          (m != null && m.isWithdrawn(after)) ||
          (m?.minResourceVersion != null && compareVersions(after, m!.minResourceVersion!) < 0);
      if (invalid) {
        log.w(_tag, 'rollback target $after not acceptable, resetting to built-in');
        await _safeReset(reason);
        after = null;
      }
    } on RustException catch (e) {
      log.w(_tag, 'rollback unavailable (${e.name}), resetting to built-in');
      await _safeReset(reason);
      after = null;
    }
    await store.setActiveVersion(after);
    await store.addHistory(HistoryEntry(
        time: clock().millisecondsSinceEpoch, from: before, to: after, result: 'rollback', detail: reason));
    _report(UpdateReport(event: 'rollback', fromVersion: before, toVersion: after, message: reason));
    onResourcesActivated?.call(after);
  }

  Future<void> _safeReset(String reason) async {
    final before = await _activeVersion();
    try {
      await rust.resetToBuiltin(paths.root);
    } catch (e) {
      log.e(_tag, 'resetToBuiltin failed', e);
    }
    await store.setActiveVersion(null);
    await store.addHistory(HistoryEntry(time: clock().millisecondsSinceEpoch, result: 'reset', detail: reason));
    onResourcesActivated?.call(null);
    _report(UpdateReport(event: 'reset', fromVersion: before, message: reason));
  }

  Future<File> exportLogs(File target) => log.export(target);

  // -------------------------------------------------------------------------
  // helpers
  // -------------------------------------------------------------------------

  void _toPhase(UpdatePhase phase, UpdateSnapshot Function(UpdateSnapshot s) f) {
    if (!UpdateStateMachine.canTransition(_sm.current.phase, phase)) {
      // Terminal / unrelated state: restart the flow from idle.
      if (UpdateStateMachine.canTransition(_sm.current.phase, UpdatePhase.idle)) {
        _sm.emit(UpdateSnapshot(phase: UpdatePhase.idle, activeVersion: _sm.current.activeVersion));
      }
    }
    _sm.emit(f(_sm.current).copyWith(phase: phase));
  }

  UpdateError _mapError(Object e) {
    if (e is UpdateFailure) return e.error;
    if (e is DownloadException) return UpdateError(e.kind, e.message);
    if (e is ManifestException) return UpdateError(UpdateErrorKind.manifestInvalid, e.message);
    if (e is RustException) {
      final kind = switch (e.code) {
        RustCode.diskSpace => UpdateErrorKind.diskSpace,
        RustCode.hashMismatch => UpdateErrorKind.hashMismatch,
        RustCode.zipCorrupt || RustCode.pathTraversal || RustCode.sizeLimit || RustCode.indexInvalid =>
          UpdateErrorKind.zipCorrupt,
        RustCode.patchFailed => UpdateErrorKind.patchFailed,
        RustCode.rolledBack => UpdateErrorKind.switchRolledBack,
        RustCode.switchFailed => UpdateErrorKind.switchFailed,
        RustCode.io || RustCode.notFound || RustCode.alreadyExists => UpdateErrorKind.io,
        _ => UpdateErrorKind.unknown,
      };
      return UpdateError(kind, '${e.name}: ${e.message}');
    }
    if (e is SocketException) return UpdateError(UpdateErrorKind.noNetwork, e.message);
    if (e is TimeoutException) return const UpdateError(UpdateErrorKind.timeout, 'timeout');
    if (e is FileSystemException) return UpdateError(UpdateErrorKind.io, e.toString());
    return UpdateError(UpdateErrorKind.unknown, e.toString());
  }

  Future<bool> _acquireFileLock() async {
    final f = File(paths.lockFile);
    try {
      await f.parent.create(recursive: true);
      await f.create(exclusive: true);
      await f.writeAsString('$pid ${clock().millisecondsSinceEpoch}');
      return true;
    } on FileSystemException {
      try {
        final age = clock().difference(await f.lastModified());
        if (age > const Duration(minutes: 30)) {
          log.w(_tag, 'stale update lock (${age.inMinutes} min), taking over');
          await f.writeAsString('$pid ${clock().millisecondsSinceEpoch}');
          return true;
        }
      } catch (_) {}
      return false;
    }
  }

  Future<void> _releaseFileLock() => _deleteQuietly(File(paths.lockFile));

  Future<void> _deleteQuietly(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  void _report(UpdateReport r) {
    unawaited(store.deviceId().then((id) {
      reporter.report(r, deviceId: id, appVersion: config.appVersion, platform: config.platform);
    }).catchError((Object _) {}));
  }

  Future<void> dispose() => _controller.close();
}
