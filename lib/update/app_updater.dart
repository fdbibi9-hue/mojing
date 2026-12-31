/// 热更新链路。
///
/// 目标形态与用户要求一致（对标"王者荣耀"式启动）：
///
/// ```
/// 开屏动画（约 3 秒，压住检查耗时）
///    └─ 同时：拉清单 → 比对版本
///         ├─ 有资源包 → 下载 → 校验 sha256 → 解压 → 切换 current → 进入
///         ├─ 有代码更新 → 进入后弹窗提示，走 APK 下载
///         └─ 无更新 → 直接进入
/// ```
///
/// 为什么"资源"和"代码"要分开：
/// - **代码**（Dart 逻辑、页面）改动必须发 APK，或走 Shorebird 打补丁；
/// - **资源**（字体、提示词、知识库索引、音乐清单）改动走自有服务器热更，
///   与网页版时代一样，不重新下载安装包。
///
/// 三条硬约束（都是从网页版事故里换来的）：
/// 1. 资源包**必须校验 sha256**，校验不过一律丢弃，绝不半应用；
/// 2. 解压到**新版本目录**再切换，不做覆盖式解压——覆盖会留下旧文件残渣；
/// 3. 清单拉不到时**不阻塞启动**，走内置资源，并记下原因供"关于"页显示。
library;

import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:mojing_hot_update/mojing_hot_update.dart' as hu;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/hot_text.dart';
import '../app_version.dart';
import '../remote/api_client.dart';

export '../core/hot_text.dart' show readHotText;

/// 更新阶段
enum UpdatePhase {
  idle('待检查'),
  checking('检查更新'),
  downloading('下载资源'),
  verifying('校验资源'),
  applying('应用资源'),
  ready('准备就绪'),
  upToDate('已是最新'),
  failed('检查失败');

  const UpdatePhase(this.label);
  final String label;
}

/// 服务器清单。
///
/// 字段名与网页版 `web-latest.json` 保持同一套命名习惯，
/// 避免运维要记两套；新增 `codeVersion` 用于区分"资源版本"和"安装包版本"。
class UpdateManifest {
  const UpdateManifest({
    required this.resourceVersion,
    required this.codeVersion,
    this.versionCode = 0,
    this.packUrl,
    this.packSize = 0,
    this.packSha256,
    this.apkUrl,
    this.apkUrlArm64,
    this.apkSha256,
    this.apkSha256Arm64,
    this.iosIpaUrl,
    this.iosIpaSha256,
    this.iosIpaSize = 0,
    this.notes = '',
  });

  final String resourceVersion;
  final String codeVersion;
  final int versionCode;
  final String? packUrl;
  final int packSize;
  final String? packSha256;
  final String? apkUrl;
  final String? apkUrlArm64;
  final String? apkSha256;
  final String? apkSha256Arm64;

  /// iOS 16 兼容包直链，来自 `platforms.ios.ios16.url`。
  final String? iosIpaUrl;

  /// iOS 16 兼容包 SHA-256，来自 `platforms.ios.ios16.sha256`。
  final String? iosIpaSha256;

  /// iOS 16 兼容包大小（字节），来自 `platforms.ios.ios16.size`（或 `bytes`）。
  final int iosIpaSize;
  final String notes;

  /// 应用内下载用的安装包地址。优先 64 位直链，其次本身就是 apk 的地址。
  String? get inAppApkUrl {
    final arm = (apkUrlArm64 ?? '').trim();
    if (arm.isNotEmpty) return arm;
    final apk = (apkUrl ?? '').trim();
    if (apk.contains('.apk')) return apk;
    return null;
  }

  String? get inAppApkSha256 {
    final arm = (apkSha256Arm64 ?? '').trim();
    if (arm.isNotEmpty) return arm;
    final sha = (apkSha256 ?? '').trim();
    return sha.isEmpty ? null : sha;
  }

  /// iOS 应用内下载用的 IPA 直链。
  String? get inAppIosUrl {
    final url = (iosIpaUrl ?? '').trim();
    return url.isEmpty ? null : url;
  }

  /// iOS 应用内下载用的 IPA SHA-256。
  String? get inAppIosSha256 {
    final sha = (iosIpaSha256 ?? '').trim();
    return sha.isEmpty ? null : sha;
  }

  /// 当前运行平台的应用内直链：iOS 用 IPA，其它平台用 APK。
  String? get inAppPackageUrl => Platform.isIOS ? inAppIosUrl : inAppApkUrl;

  /// 当前运行平台的安装包 SHA-256。
  String? get inAppPackageSha256 =>
      Platform.isIOS ? inAppIosSha256 : inAppApkSha256;

  bool get hasPack => (packUrl ?? '').isNotEmpty;

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  /// `platforms.ios.ios16.size` 可能是字节数，也可能是「10.67 MB」这类展示文案。
  static int _readIos16Size(Map<String, dynamic>? ios16) {
    if (ios16 == null) return 0;
    final size = ios16['size'];
    if (size is num) return size.toInt();
    if (size is String) {
      final n = int.tryParse(size.trim());
      if (n != null) return n;
    }
    final bytes = ios16['bytes'];
    if (bytes is num) return bytes.toInt();
    return 0;
  }

  static UpdateManifest? tryParse(dynamic json) {
    if (json is! Map) return null;
    final map = Map<String, dynamic>.from(json);
    final rv = (map['resourceVersion'] ?? map['webVersion'] ?? '').toString();
    final cv = (map['codeVersion'] ?? map['versionName'] ?? '').toString();
    if (rv.isEmpty && cv.isEmpty) return null;
    final ios16 = _asMap(_asMap(_asMap(map['platforms'])?['ios'])?['ios16']);
    return UpdateManifest(
      resourceVersion: rv,
      codeVersion: cv,
      versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
      packUrl: map['packUrl'] as String? ?? map['webBundleUrl'] as String?,
      packSize: (map['packSize'] as num?)?.toInt() ?? 0,
      packSha256: map['packSha256'] as String? ?? map['sha256'] as String?,
      apkUrl: map['apkUrl'] as String?,
      apkUrlArm64: map['apkUrlArm64'] as String?,
      apkSha256: map['apkSha256'] as String?,
      apkSha256Arm64: map['apkSha256Arm64'] as String?,
      iosIpaUrl: ios16?['url'] as String?,
      iosIpaSha256: ios16?['sha256'] as String?,
      iosIpaSize: _readIos16Size(ios16),
      notes: (map['notes'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'resourceVersion': resourceVersion,
    'codeVersion': codeVersion,
    if (versionCode > 0) 'versionCode': versionCode,
    if (packUrl != null) 'packUrl': packUrl,
    'packSize': packSize,
    if (packSha256 != null) 'packSha256': packSha256,
    if (apkUrl != null) 'apkUrl': apkUrl,
    'notes': notes,
  };
}

/// 一次更新的状态快照（开屏页据此渲染）
class UpdateStatus {
  const UpdateStatus({
    required this.phase,
    required this.progress,
    required this.message,
    this.manifest,
    this.codeUpdateAvailable = false,
    this.failureReason,
  });

  final UpdatePhase phase;

  /// 0–1
  final double progress;
  final String message;
  final UpdateManifest? manifest;

  /// 是否有安装包级更新（需用户确认后下载）
  final bool codeUpdateAvailable;

  final String? failureReason;

  UpdateStatus copyWith({
    UpdatePhase? phase,
    double? progress,
    String? message,
    UpdateManifest? manifest,
    bool? codeUpdateAvailable,
    String? failureReason,
  }) => UpdateStatus(
    phase: phase ?? this.phase,
    progress: progress ?? this.progress,
    message: message ?? this.message,
    manifest: manifest ?? this.manifest,
    codeUpdateAvailable: codeUpdateAvailable ?? this.codeUpdateAvailable,
    failureReason: failureReason ?? this.failureReason,
  );
}

/// 热更执行器。
///
/// 单例，因为开屏只用一次；但如果"关于"页要手动检查，也复用同一实例，
/// 避免两处逻辑各写一遍导致行为不一致。
class AppUpdater {
  AppUpdater._() {
    // 把更新层的资源目录注入 core，供 design/data 读取热更文本，
    // 它们不再直接 import update 层。
    registerHotResourceDirProvider(activeResourceDir);
  }

  static final AppUpdater instance = AppUpdater._();

  /// 资源清单地址。
  ///
  /// **只认 Flutter 专用清单**。曾经的实现会在拿不到时回退到网页版的
  /// `web-latest` / `app-version.json`——那两套指向的是**网页热更包**（11MB 的
  /// Next.js 静态站），Flutter 端拿到既无处安放、又会白等一轮下载。
  /// 现在：拿不到就按"暂无更新"处理，直接进主界面。
  static const List<String> manifestPaths = ['/api/app/flutter-latest'];

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _sp async =>
      _prefs ??= await SharedPreferences.getInstance();

  /// 资源热更根目录
  Future<Directory> _resRoot() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'hotres'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// 当前生效的资源版本（空 = 用内置资源）
  ///
  /// v2 可用时以 v2 的生效版本为唯一权威（包括「恢复内置资源」后的空版本），
  /// 不再回退到 legacy 目录，避免旧版遗留的热更覆盖被错误复活；
  /// 只有 v2 不可用时才沿用 1.7.10 及以前的 legacy 目录。
  Future<String> currentResourceVersion() async {
    final hot = hu.MojingHotUpdate.instance;
    if (hot != null && hot.enabled) {
      return hot.manager?.store.activeVersion ?? '';
    }
    final sp = await _sp;
    return sp.getString('mj.hotres.current') ?? '';
  }

  /// 当前生效的资源目录；无热更时返回 null，调用方回退到内置 assets。
  Future<Directory?> activeResourceDir() async {
    final hot = hu.MojingHotUpdate.instance;
    if (hot != null && hot.enabled) {
      final v2Dir = hu.ResLoader.instance.activeDir;
      if (v2Dir != null && await Directory(v2Dir).exists()) {
        return Directory(v2Dir);
      }
      return null;
    }
    final sp = await _sp;
    final v = sp.getString('mj.hotres.current') ?? '';
    if (v.isEmpty) return null;
    final root = await _resRoot();
    final dir = Directory(p.join(root.path, 'versions', v));
    return await dir.exists() ? dir : null;
  }

  /// 已装安装包版本（如 "1.1.0"）
  ///
  /// 为什么要有超时：这是启动链的第一个异步调用，插件通道一旦异常挂起
  /// （不完成也不抛错），整个开屏就永远进不了主界面。3 秒拿不到就按
  /// 编译期常量走——宁可版本号显示不准，也不能卡住启动。
  Future<String> installedCodeVersion() async {
    try {
      final info = await PackageInfo.fromPlatform().timeout(
        const Duration(seconds: 3),
      );
      return info.version;
    } catch (_) {
      // 单元测试环境没有平台通道，或插件挂起——回退到编译期常量
      return kAppVersion;
    }
  }

  /// 已装安装包的 versionCode（Android buildNumber）。
  ///
  /// 与版本名同时校验：仅当服务端 versionCode 更高时才提示安装包更新，
  /// 避免「2.2.10 与 2.2.9」这类字符串比较误差。
  Future<int> installedBuildNumber() async {
    try {
      final info = await PackageInfo.fromPlatform().timeout(
        const Duration(seconds: 3),
      );
      return int.tryParse(info.buildNumber) ?? 0;
    } catch (_) {
      return kAppBuildNumber;
    }
  }

  /// 未处理的安装包更新提示（开屏检查发现新版本后由主界面弹出一次）。
  UpdateManifest? _pendingCodeUpdate;

  UpdateManifest? takePendingCodeUpdate() {
    final m = _pendingCodeUpdate;
    _pendingCodeUpdate = null;
    return m;
  }

  static const String _codePromptedKey = 'mj.update.codePrompted';

  /// 记住已经提醒过的版本：同一版本只自动提醒一次，手动检查仍会再次提示。
  Future<void> markCodePrompted(String version) async {
    final sp = await _sp;
    await sp.setString(_codePromptedKey, version);
  }

  Future<bool> _canAutoPrompt(String version) async {
    final sp = await _sp;
    return sp.getString(_codePromptedKey) != version;
  }

  Future<void> _queueCodePrompt(UpdateManifest manifest, bool manual) async {
    if (manual) return;
    if (!await _canAutoPrompt(manifest.codeVersion)) return;
    _pendingCodeUpdate = manifest;
  }

  /// 拉取安装包清单并判断是否需要更新。
  ///
  /// 清单与资源热更并行：资源包正常下载不阻塞版本检查，开屏超时也不会
  /// 拖慢启动。拉取失败按「没有安装包更新」处理，不阻塞进入主界面。
  Future<UpdateManifest?> _fetchCodeUpdate(Duration timeout) async {
    for (final path in manifestPaths) {
      try {
        final json = await MjHttp.instance
            .getJson(path, timeout: timeout)
            .timeout(timeout);
        final m = UpdateManifest.tryParse(json);
        if (m == null) continue;
        final installedVersion = await installedCodeVersion();
        final installedBuild = await installedBuildNumber();
        final newer = (m.versionCode > 0 && installedBuild > 0)
            ? m.versionCode > installedBuild
            : _isNewer(m.codeVersion, installedVersion);
        if (newer) return m;
        return null;
      } catch (_) {
        // 试下一个候选地址
      }
    }
    return null;
  }

  /// 执行一次完整检查。
  ///
  /// **不会抛异常**：任何失败都收敛为 `UpdatePhase.failed` + 原因，
  /// 因为开屏绝不能被更新流程卡死——用户至少要能进主界面。
  Future<UpdateStatus> run({
    void Function(UpdateStatus)? onStatus,
    Duration timeout = const Duration(seconds: 20),
    bool manual = false,
  }) async {
    var status = const UpdateStatus(
      phase: UpdatePhase.checking,
      progress: 0,
      message: '正在检查更新',
    );
    void emit(UpdateStatus s) {
      status = s;
      onStatus?.call(s);
    }

    emit(status);

    // 安装包版本检查与资源热更并行；v2 可用时也照样检查 codeVersion，
    // 发现新版本后由主界面弹窗提示「前往下载」，点击后跳转系统默认浏览器。
    final codeFuture = _fetchCodeUpdate(timeout);
    final hot = hu.MojingHotUpdate.instance;
    if (hot != null && hot.enabled) {
      unawaited(
        codeFuture.then((m) async {
          if (m != null) await _queueCodePrompt(m, manual);
        }, onError: (_) {}),
      );
      final v2 = await _runV2(hot.manager!, status, emit);
      UpdateManifest? codeUpdate;
      try {
        codeUpdate = await codeFuture;
      } catch (_) {
        codeUpdate = null;
      }
      if (codeUpdate != null) {
        await _queueCodePrompt(codeUpdate, manual);
        return status = v2.copyWith(
          manifest: codeUpdate,
          codeUpdateAvailable: true,
          message: '发现新版本 v${codeUpdate.codeVersion}',
        );
      }
      return status = v2;
    }

    // ---- 1) 拉清单（多个候选地址，取第一个成功的）----
    UpdateManifest? manifest;
    String? lastError;
    for (final path in manifestPaths) {
      try {
        final json = await MjHttp.instance
            .getJson(path, timeout: timeout)
            .timeout(timeout);
        manifest = UpdateManifest.tryParse(json);
        if (manifest != null) break;
      } catch (e) {
        lastError = e.toString();
      }
    }

    if (manifest == null) {
      // 服务器还没有 Flutter 清单时，这不是错误——按"无更新"进去。
      // 只有网络/服务器异常才标 failed，便于「关于」页区分两种情况。
      final noEndpoint = lastError == null || lastError.contains('404');
      return status = status.copyWith(
        phase: noEndpoint ? UpdatePhase.upToDate : UpdatePhase.failed,
        progress: 1,
        message: noEndpoint ? '暂无资源更新' : '检查失败，使用内置资源进入',
        failureReason: noEndpoint ? null : lastError,
      );
    }

    final installedCode = await installedCodeVersion();
    final installedBuild = await installedBuildNumber();
    final codeNewer = (manifest.versionCode > 0 && installedBuild > 0)
        ? manifest.versionCode > installedBuild
        : _isNewer(manifest.codeVersion, installedCode);
    if (codeNewer) await _queueCodePrompt(manifest, manual);

    emit(
      status.copyWith(
        phase: UpdatePhase.checking,
        progress: 0.15,
        message: codeNewer
            ? '发现新版本 v${manifest.codeVersion}'
            : '清单 ${manifest.resourceVersion}',
        manifest: manifest,
        codeUpdateAvailable: codeNewer,
      ),
    );

    // ---- 2) 资源包（legacy 目录，仅 v2 不可用时走这里）----
    final currentRes = await currentResourceVersion();
    if (!manifest.hasPack || manifest.resourceVersion == currentRes) {
      return status = status.copyWith(
        phase: UpdatePhase.upToDate,
        progress: 1,
        message: currentRes.isEmpty ? '使用内置资源' : '资源已是最新 · $currentRes',
      );
    }

    // ---- 3) 下载 ----
    final root = await _resRoot();
    final tmpZip = File(p.join(root.path, 'download.tmp'));
    try {
      await _download(
        url: manifest.packUrl!,
        target: tmpZip,
        expectedSize: manifest.packSize,
        onProgress: (received, total) {
          final ratio = total > 0 ? received / total : 0.0;
          emit(
            status.copyWith(
              phase: UpdatePhase.downloading,
              progress: 0.15 + ratio * 0.65,
              message: '下载资源 ${(ratio * 100).toStringAsFixed(0)}%',
            ),
          );
        },
        timeout: const Duration(minutes: 5),
      );
    } catch (e) {
      if (await tmpZip.exists()) await tmpZip.delete();
      return status = status.copyWith(
        phase: UpdatePhase.failed,
        progress: 1,
        message: '资源下载失败，使用当前资源进入',
        failureReason: e.toString(),
      );
    }

    // ---- 4) 校验 sha256 ----
    emit(
      status.copyWith(
        phase: UpdatePhase.verifying,
        progress: 0.82,
        message: '校验资源完整性',
      ),
    );

    final expected = manifest.packSha256;
    if (expected != null && expected.isNotEmpty) {
      final digest = await sha256.bind(tmpZip.openRead()).first;
      final actual = digest.toString();
      if (actual.toLowerCase() != expected.toLowerCase()) {
        await tmpZip.delete();
        return status = status.copyWith(
          phase: UpdatePhase.failed,
          progress: 1,
          message: '资源校验失败，已丢弃（不会半应用）',
          failureReason: 'sha256 不符：期望 $expected，实际 $actual',
        );
      }
    }

    // ---- 5) 解压到新版本目录 ----
    emit(
      status.copyWith(
        phase: UpdatePhase.applying,
        progress: 0.9,
        message: '应用资源',
      ),
    );

    final targetDir = Directory(
      p.join(root.path, 'versions', manifest.resourceVersion),
    );
    try {
      if (await targetDir.exists()) await targetDir.delete(recursive: true);
      await targetDir.create(recursive: true);
      await _unzip(tmpZip, targetDir);
    } catch (e) {
      return status = status.copyWith(
        phase: UpdatePhase.failed,
        progress: 1,
        message: '资源解压失败，使用当前资源进入',
        failureReason: e.toString(),
      );
    }

    await tmpZip.delete();

    // ---- 6) 切换 current（写标记文件，最后一步才生效）----
    final dirOk =
        await File(p.join(targetDir.path, 'index.json')).exists() ||
        await Directory(targetDir.path).list().length > 0;
    if (!dirOk) {
      return status = status.copyWith(
        phase: UpdatePhase.failed,
        progress: 1,
        message: '资源包为空，已忽略',
        failureReason: '解压后目录为空',
      );
    }

    final sp = await _sp;
    await sp.setString('mj.hotres.current', manifest.resourceVersion);
    await sp.setString('mj.hotres.notes', manifest.notes);

    // 只保留最近两个版本，避免长期占空间
    await _pruneVersions(root, keep: manifest.resourceVersion);

    return status = status.copyWith(
      phase: UpdatePhase.ready,
      progress: 1,
      message: '资源已更新至 ${manifest.resourceVersion}',
    );
  }

  // -------------------------------------------------------------------
  // 资源热更 v2（Rust FFI）
  // -------------------------------------------------------------------

  /// 移动网络下无需确认即可下载的资源包上限：词条/模板类包只有十几 KB，
  /// 不值得为它弹流量确认；超过此值仍按设置页「允许使用移动网络」处理。
  static const int smallPackOnCellular = 1024 * 1024;

  Future<UpdateStatus> _runV2(
    hu.UpdateManager m,
    UpdateStatus status,
    void Function(UpdateStatus) emit,
  ) async {
    final decision = await m.check();
    if (decision == null) {
      final err = m.snapshot.error;
      return status.copyWith(
        phase: UpdatePhase.failed,
        progress: 1,
        message: '资源检查失败，使用当前资源进入',
        failureReason: err?.message ?? 'unknown',
      );
    }
    final plan = decision.plan;
    final current = await currentResourceVersion();
    if (plan == null) {
      return status.copyWith(
        phase: UpdatePhase.upToDate,
        progress: 1,
        message: current.isEmpty ? '使用内置资源' : '资源已是最新 · $current',
      );
    }

    final sub = m.stream.listen((s) {
      switch (s.phase) {
        case hu.UpdatePhase.downloading:
          final r = s.progress ?? 0;
          emit(
            status.copyWith(
              phase: UpdatePhase.downloading,
              progress: 0.15 + r * 0.65,
              message: '下载资源 ${(r * 100).toStringAsFixed(0)}%',
            ),
          );
        case hu.UpdatePhase.verifying:
          emit(
            status.copyWith(
              phase: UpdatePhase.verifying,
              progress: 0.82,
              message: '校验资源完整性',
            ),
          );
        case hu.UpdatePhase.patching:
        case hu.UpdatePhase.extracting:
        case hu.UpdatePhase.switching:
          emit(
            status.copyWith(
              phase: UpdatePhase.applying,
              progress: 0.9,
              message: '应用资源',
            ),
          );
        default:
          break;
      }
    });
    final bool ok;
    try {
      ok = await m.apply(
        plan,
        userConfirmedCellular: plan.size <= smallPackOnCellular,
      );
    } finally {
      await sub.cancel();
    }
    if (!ok) {
      return status.copyWith(
        phase: UpdatePhase.failed,
        progress: 1,
        message: '资源更新未完成，使用当前资源进入',
        failureReason: m.snapshot.error?.message,
      );
    }
    final sp = await _sp;
    await sp.setString('mj.hotres.notes', plan.release.notesFor('zh-CN'));
    return status.copyWith(
      phase: UpdatePhase.ready,
      progress: 1,
      message: '资源已更新至 ${plan.targetVersion}',
    );
  }

  // -------------------------------------------------------------------
  // 内部工具
  // -------------------------------------------------------------------

  Future<void> _download({
    required String url,
    required File target,
    required int expectedSize,
    required void Function(int received, int total) onProgress,
    required Duration timeout,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final uri = Uri.parse(url);
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set('User-Agent', kUserAgent);
      final res = await req.close().timeout(timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw MjApiException(res.statusCode, uri.path, '下载失败');
      }
      final total = res.contentLength > 0 ? res.contentLength : expectedSize;
      if (!await target.parent.exists()) {
        await target.parent.create(recursive: true);
      }
      final sink = target.openWrite();
      var received = 0;
      try {
        await for (final chunk in res.timeout(timeout)) {
          sink.add(chunk);
          received += chunk.length;
          onProgress(received, total);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _unzip(File zip, Directory target) async {
    final bytes = await zip.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    for (final entry in archive) {
      final outPath = p.join(target.path, entry.name);
      // 防目录穿越：条目名里带 .. 的一律拒绝
      if (p.normalize(outPath).indexOf(p.normalize(target.path)) != 0) {
        throw const FormatException('资源包含非法路径');
      }
      if (entry.isFile) {
        final f = File(outPath);
        await f.parent.create(recursive: true);
        await f.writeAsBytes(entry.content as List<int>);
      } else {
        await Directory(outPath).create(recursive: true);
      }
    }
  }

  Future<void> _pruneVersions(Directory root, {required String keep}) async {
    final dir = Directory(p.join(root.path, 'versions'));
    if (!await dir.exists()) return;
    final entries = <MapEntry<String, DateTime>>[];
    await for (final e in dir.list()) {
      if (e is! Directory) continue;
      final name = p.basename(e.path);
      if (name == keep) continue;
      entries.add(MapEntry(name, await e.stat().then((s) => s.modified)));
    }
    entries.sort((a, b) => b.value.compareTo(a.value));
    for (var i = 1; i < entries.length; i++) {
      await Directory(p.join(dir.path, entries[i].key)).delete(recursive: true);
    }
  }

  /// 版本比较：`1.1.0` > `1.0.4`。非数字段按字符串比。
  static bool _isNewer(String remote, String local) {
    if (remote.isEmpty) return false;
    final a = remote.split('.');
    final b = local.split('.');
    final n = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < n; i++) {
      final x = int.tryParse(i < a.length ? a[i] : '0') ?? 0;
      final y = int.tryParse(i < b.length ? b[i] : '0') ?? 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
