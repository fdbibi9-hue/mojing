import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'adapters.dart';
import 'res_loader.dart';
import 'update_controller.dart';

/// One-call wiring of all layers. Never throws: if the native library cannot be
/// loaded the app simply runs on built-in resources ([enabled] == false).
class MojingHotUpdate {
  final UpdateController? controller;
  final UpdateLogger? logger;
  final String builtInVersion;

  MojingHotUpdate._(this.controller, this.logger, this.builtInVersion);

  bool get enabled => controller != null;
  UpdateManager? get manager => controller?.manager;

  static MojingHotUpdate? _instance;
  static MojingHotUpdate? get instance => _instance;

  /// Call in `main()` after `WidgetsFlutterBinding.ensureInitialized()` and
  /// before the first resource is read.
  static Future<MojingHotUpdate> init({
    required Uri manifestUrl,
    required String appVersion,
    String? builtInResourceVersion,
    Uri? reportUrl,
    String assetPrefix = 'assets/res/',
    String? libraryPath,
    int maxBackups = 2,
  }) async {
    ResLoader.instance.configure(activeDir: null, assetPrefix: assetPrefix);
    final builtIn = builtInResourceVersion ?? await ResLoader.instance.readBuiltInVersion() ?? '0';
    UpdateLogger? log;
    try {
      final support = await getApplicationSupportDirectory();
      final paths = UpdatePaths(support);
      await paths.ensure();
      log = UpdateLogger(Directory(paths.logs), minLevel: kReleaseMode ? LogLevel.info : LogLevel.debug);
      final logger = log;
      final rust = FfiRustCore.load(
        libraryPath: libraryPath,
        onError: (op, e) => logger.e('RUST', '$op -> ${e.code} ${e.name}: ${e.message}'),
      );
      final prefs = await SharedPreferences.getInstance();
      final manager = UpdateManager(
        config: UpdateConfig(
          manifestUrl: manifestUrl,
          appVersion: appVersion,
          builtInResourceVersion: builtIn,
          platform: Platform.operatingSystem,
          maxBackups: maxBackups,
        ),
        rust: rust,
        store: UpdateStore(SharedPrefsStore(prefs)),
        paths: paths,
        log: logger,
        network: ConnectivityNetworkInfo(),
        reporter: reportUrl == null ? NoopReporter() : HttpUpdateReporter(reportUrl),
      );

      final active = await manager.init();
      ResLoader.instance.configure(
        activeDir: active == null ? null : paths.active,
        logger: logger,
        onHotError: _hotErrorGuard(manager),
      );
      manager.onResourcesActivated = (v) => ResLoader.instance.switchActive(v == null ? null : paths.active);
      _instance = MojingHotUpdate._(UpdateController(manager, builtInVersion: builtIn), logger, builtIn);
    } catch (e, st) {
      log?.e('Bootstrap', 'hot update disabled, using built-in resources', e, st);
      ResLoader.instance.configure(activeDir: null);
      _instance = MojingHotUpdate._(null, log, builtIn);
    }
    return _instance!;
  }

  /// Repeated unreadable hot files => roll the hot resources back once.
  static void Function(String rel, Object error) _hotErrorGuard(UpdateManager m) {
    var errors = 0;
    var rolledBack = false;
    return (rel, error) {
      errors++;
      if (errors >= 3 && !rolledBack) {
        rolledBack = true;
        m.log.w('ResLoader', '$errors hot resource errors, rolling back');
        unawaited(m.rollback(reason: 'hot resource read errors'));
      }
    };
  }

  /// Call after the first frame: marks the boot healthy after [delay] (crash guard)
  /// and runs the throttled silent update check.
  void onAppStarted({Duration delay = const Duration(seconds: 5), bool silentCheck = true}) {
    final m = manager;
    if (m == null) return;
    Timer(delay, () => unawaited(m.markLaunchHealthy()));
    if (silentCheck) {
      Timer(const Duration(seconds: 3), () => unawaited(controller!.silentCheck()));
    }
  }
}
