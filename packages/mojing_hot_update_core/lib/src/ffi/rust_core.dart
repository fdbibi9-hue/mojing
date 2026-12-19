import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

/// Error codes returned by the Rust library (must match `ErrorCode` in mojing_core).
abstract final class RustCode {
  static const ok = 0;
  static const invalidArgument = 1;
  static const io = 2;
  static const notFound = 3;
  static const hashMismatch = 4;
  static const zipCorrupt = 5;
  static const pathTraversal = 6;
  static const sizeLimit = 7;
  static const patchFailed = 8;
  static const diskSpace = 9;
  static const switchFailed = 10;
  static const rolledBack = 11;
  static const panic = 12;
  static const indexInvalid = 13;
  static const alreadyExists = 14;
  static const libraryNotLoaded = -1;
}

/// A non-zero return code from Rust, with the readable message it produced.
class RustException implements Exception {
  final int code;
  final String name;
  final String message;
  RustException(this.code, this.name, this.message);

  @override
  String toString() => 'RustException($code $name): $message';
}

/// Typed results.
class DirInfo {
  final String version;
  final int fileCount;
  final int totalSize;
  DirInfo(this.version, this.fileCount, this.totalSize);
  factory DirInfo.fromJson(Map<String, dynamic> j) =>
      DirInfo(j['version'] as String, (j['fileCount'] as num).toInt(), (j['totalSize'] as num).toInt());
}

class SwitchOutcome {
  final String? previousVersion;
  final String? currentVersion;
  final String? backup;
  final List<String> pruned;
  SwitchOutcome(this.previousVersion, this.currentVersion, this.backup, this.pruned);
  factory SwitchOutcome.fromJson(Map<String, dynamic> j) => SwitchOutcome(
        j['previousVersion'] as String?,
        j['currentVersion'] as String?,
        j['backup'] as String?,
        ((j['pruned'] as List<dynamic>?) ?? const []).map((e) => '$e').toList(),
      );
}

class RecoverOutcome {
  /// none | completed | restored | cleared
  final String action;
  final String? currentVersion;
  RecoverOutcome(this.action, this.currentVersion);
  factory RecoverOutcome.fromJson(Map<String, dynamic> j) =>
      RecoverOutcome(j['action'] as String, j['currentVersion'] as String?);
}

class BackupEntry {
  final String name;
  final String version;
  final int createdAt;
  BackupEntry(this.name, this.version, this.createdAt);
}

class ActiveState {
  final String? version;
  final int fileCount;
  final int totalSize;
  final List<BackupEntry> backups;
  final bool switchPending;
  ActiveState(this.version, this.fileCount, this.totalSize, this.backups, this.switchPending);
  factory ActiveState.fromJson(Map<String, dynamic> j) => ActiveState(
        j['version'] as String?,
        (j['fileCount'] as num).toInt(),
        (j['totalSize'] as num).toInt(),
        ((j['backups'] as List<dynamic>?) ?? const [])
            .map((e) => e as Map<String, dynamic>)
            .map((b) => BackupEntry(b['name'] as String, b['version'] as String, (b['createdAt'] as num).toInt()))
            .toList(),
        j['switchPending'] as bool? ?? false,
      );
}

class CleanOutcome {
  final List<String> prunedBackups;
  final int removedEntries;
  final int freedBytes;
  CleanOutcome(this.prunedBackups, this.removedEntries, this.freedBytes);
  factory CleanOutcome.fromJson(Map<String, dynamic> j) => CleanOutcome(
        ((j['prunedBackups'] as List<dynamic>?) ?? const []).map((e) => '$e').toList(),
        (j['removedEntries'] as num).toInt(),
        (j['freedBytes'] as num).toInt(),
      );
}

/// Everything Dart needs from the Rust layer. The manager depends on this
/// interface only, so tests can substitute a fake.
abstract class RustCore {
  String get libraryVersion;
  Future<String> sha256File(String path);
  Future<String> sha256Text(String text);
  Future<void> verifyFile(String path, String sha256, int expectedSize);
  Future<int> diskAvailable(String path);
  Future<void> checkDiskSpace(String path, int requiredBytes);
  Future<DirInfo> verifyDir(String dir);
  Future<DirInfo> stageFull(String root, String zipPath, {int maxTotalBytes = 0});
  Future<DirInfo> stageDiff(String root, String diffZipPath, {int maxTotalBytes = 0});
  Future<SwitchOutcome> commitSwitch(String root, int maxBackups);
  Future<SwitchOutcome> rollback(String root);
  Future<RecoverOutcome> recover(String root);
  Future<void> resetToBuiltin(String root);
  Future<ActiveState> activeInfo(String root);
  Future<CleanOutcome> clean(String root, {required int keepBackups, String? tmpDir, int tmpMaxAgeSecs = 0});
}

// ---------------------------------------------------------------------------
// FFI implementation
// ---------------------------------------------------------------------------

typedef _Out = Pointer<Pointer<Utf8>>;
typedef _S = Pointer<Utf8>;

typedef _Fn1N = Int32 Function(_S, _Out);
typedef _Fn1D = int Function(_S, _Out);
typedef _FnSU64N = Int32 Function(_S, Uint64, _Out);
typedef _FnSU64D = int Function(_S, int, _Out);
typedef _FnSU32N = Int32 Function(_S, Uint32, _Out);
typedef _FnSU32D = int Function(_S, int, _Out);
typedef _FnSSU64N = Int32 Function(_S, _S, Uint64, _Out);
typedef _FnSSU64D = int Function(_S, _S, int, _Out);
typedef _FnCleanN = Int32 Function(_S, Uint32, _S, Uint64, _Out);
typedef _FnCleanD = int Function(_S, int, _S, int, _Out);

/// Locate the native library for the current platform.
/// - Android: `libmojing_ffi.so` packaged in jniLibs
/// - iOS: static library linked into Runner => symbols are in the process
/// - desktop (tests): explicit path or default dylib name
DynamicLibrary openMojingLibrary([String? path]) {
  if (path != null && path.isNotEmpty) return DynamicLibrary.open(path);
  if (Platform.isAndroid) return DynamicLibrary.open('libmojing_ffi.so');
  if (Platform.isIOS) return DynamicLibrary.process();
  if (Platform.isMacOS) return DynamicLibrary.open('libmojing_ffi.dylib');
  if (Platform.isWindows) return DynamicLibrary.open('mojing_ffi.dll');
  return DynamicLibrary.open('libmojing_ffi.so');
}

class _Native {
  final DynamicLibrary lib;
  _Native(this.lib);

  late final free = lib.lookupFunction<Void Function(_S), void Function(_S)>('mj_free_string');
  late final version = lib.lookupFunction<_S Function(), _S Function()>('mj_version');
  late final sha256File = lib.lookupFunction<_Fn1N, _Fn1D>('mj_sha256_file');
  late final sha256Text = lib.lookupFunction<_Fn1N, _Fn1D>('mj_sha256_text');
  late final verifyFile = lib.lookupFunction<_FnSSU64N, _FnSSU64D>('mj_verify_file');
  late final diskAvailable = lib.lookupFunction<_Fn1N, _Fn1D>('mj_disk_available');
  late final checkDiskSpace = lib.lookupFunction<_FnSU64N, _FnSU64D>('mj_check_disk_space');
  late final verifyDir = lib.lookupFunction<_Fn1N, _Fn1D>('mj_verify_dir');
  late final stageFull = lib.lookupFunction<_FnSSU64N, _FnSSU64D>('mj_stage_full');
  late final stageDiff = lib.lookupFunction<_FnSSU64N, _FnSSU64D>('mj_stage_diff');
  late final commitSwitch = lib.lookupFunction<_FnSU32N, _FnSU32D>('mj_commit_switch');
  late final rollback = lib.lookupFunction<_Fn1N, _Fn1D>('mj_rollback');
  late final recover = lib.lookupFunction<_Fn1N, _Fn1D>('mj_recover');
  late final reset = lib.lookupFunction<_Fn1N, _Fn1D>('mj_reset_to_builtin');
  late final activeInfo = lib.lookupFunction<_Fn1N, _Fn1D>('mj_active_info');
  late final clean = lib.lookupFunction<_FnCleanN, _FnCleanD>('mj_clean');
  // Low-level helpers, exported for tools / advanced use.
  late final unzip = lib.lookupFunction<Int32 Function(_S, _S, Uint64, Uint64, Uint32, _Out),
      int Function(_S, _S, int, int, int, _Out)>('mj_unzip');
  late final applyDiff = lib.lookupFunction<Int32 Function(_S, _S, _S, _Out), int Function(_S, _S, _S, _Out)>(
      'mj_apply_diff');
}

/// Result transported back from the worker isolate: (code, json text).
typedef _Raw = (int, String);

/// Runs one native call inside the current isolate. Must be static / top-level
/// so the closure sent to [Isolate.run] captures only sendable values.
_Raw _invoke(String? libPath, int Function(_Native n, _Out out, Arena arena) body) {
  final n = _Native(openMojingLibrary(libPath));
  return using((arena) {
    final out = arena<Pointer<Utf8>>();
    out.value = nullptr;
    final code = body(n, out, arena);
    var text = '{}';
    if (out.value != nullptr) {
      text = out.value.toDartString();
      n.free(out.value);
    }
    return (code, text);
  });
}

/// Called with the Rust error (code, name, message) so the caller can log it
/// to `rust-*.log`.
typedef RustErrorSink = void Function(String op, RustException e);

/// FFI backed [RustCore]. Every call runs in a short-lived background isolate:
/// hashing / unzip / patch never block the UI isolate.
class FfiRustCore implements RustCore {
  final String? libraryPath;
  final RustErrorSink? onError;

  FfiRustCore({this.libraryPath, this.onError});

  /// Fails fast (on the calling isolate) if the library or a symbol is missing.
  static FfiRustCore load({String? libraryPath, RustErrorSink? onError}) {
    final n = _Native(openMojingLibrary(libraryPath));
    n.version();
    n.clean;
    n.commitSwitch;
    return FfiRustCore(libraryPath: libraryPath, onError: onError);
  }

  @override
  String get libraryVersion => _Native(openMojingLibrary(libraryPath)).version().toDartString();

  Future<Map<String, dynamic>> _call(String op, _Raw Function() job) async {
    final (code, text) = await Isolate.run(job);
    Map<String, dynamic> json;
    try {
      json = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      json = {'message': text};
    }
    if (code != RustCode.ok) {
      final e = RustException(code, json['name'] as String? ?? 'UNKNOWN', json['message'] as String? ?? text);
      onError?.call(op, e);
      throw e;
    }
    return json;
  }

  static _Raw Function() _job1(String? lib, String a, int Function(_Native, _S, _Out) f) =>
      () => _invoke(lib, (n, out, arena) => f(n, a.toNativeUtf8(allocator: arena), out));

  @override
  Future<String> sha256File(String path) async =>
      (await _call('sha256File', _job1(libraryPath, path, (n, a, o) => n.sha256File(a, o))))['sha256'] as String;

  @override
  Future<String> sha256Text(String text) async =>
      (await _call('sha256Text', _job1(libraryPath, text, (n, a, o) => n.sha256Text(a, o))))['sha256'] as String;

  @override
  Future<void> verifyFile(String path, String sha256, int expectedSize) =>
      _call('verifyFile', _verifyJob(libraryPath, path, sha256, expectedSize));

  static _Raw Function() _verifyJob(String? lib, String path, String sha, int size) => () => _invoke(
      lib, (n, out, a) => n.verifyFile(path.toNativeUtf8(allocator: a), sha.toNativeUtf8(allocator: a), size, out));

  @override
  Future<int> diskAvailable(String path) async =>
      ((await _call('diskAvailable', _job1(libraryPath, path, (n, a, o) => n.diskAvailable(a, o))))['available']
              as num)
          .toInt();

  @override
  Future<void> checkDiskSpace(String path, int requiredBytes) =>
      _call('checkDiskSpace', _spaceJob(libraryPath, path, requiredBytes));

  static _Raw Function() _spaceJob(String? lib, String path, int req) =>
      () => _invoke(lib, (n, out, a) => n.checkDiskSpace(path.toNativeUtf8(allocator: a), req, out));

  @override
  Future<DirInfo> verifyDir(String dir) async =>
      DirInfo.fromJson(await _call('verifyDir', _job1(libraryPath, dir, (n, a, o) => n.verifyDir(a, o))));

  @override
  Future<DirInfo> stageFull(String root, String zipPath, {int maxTotalBytes = 0}) async =>
      DirInfo.fromJson(await _call('stageFull', _stageJob(libraryPath, root, zipPath, maxTotalBytes, false)));

  @override
  Future<DirInfo> stageDiff(String root, String diffZipPath, {int maxTotalBytes = 0}) async =>
      DirInfo.fromJson(await _call('stageDiff', _stageJob(libraryPath, root, diffZipPath, maxTotalBytes, true)));

  static _Raw Function() _stageJob(String? lib, String root, String zip, int max, bool diff) => () => _invoke(lib,
      (n, out, a) => (diff ? n.stageDiff : n.stageFull)(root.toNativeUtf8(allocator: a), zip.toNativeUtf8(allocator: a), max, out));

  @override
  Future<SwitchOutcome> commitSwitch(String root, int maxBackups) async =>
      SwitchOutcome.fromJson(await _call('commitSwitch', _commitJob(libraryPath, root, maxBackups)));

  static _Raw Function() _commitJob(String? lib, String root, int keep) =>
      () => _invoke(lib, (n, out, a) => n.commitSwitch(root.toNativeUtf8(allocator: a), keep, out));

  @override
  Future<SwitchOutcome> rollback(String root) async =>
      SwitchOutcome.fromJson(await _call('rollback', _job1(libraryPath, root, (n, a, o) => n.rollback(a, o))));

  @override
  Future<RecoverOutcome> recover(String root) async =>
      RecoverOutcome.fromJson(await _call('recover', _job1(libraryPath, root, (n, a, o) => n.recover(a, o))));

  @override
  Future<void> resetToBuiltin(String root) =>
      _call('resetToBuiltin', _job1(libraryPath, root, (n, a, o) => n.reset(a, o)));

  @override
  Future<ActiveState> activeInfo(String root) async =>
      ActiveState.fromJson(await _call('activeInfo', _job1(libraryPath, root, (n, a, o) => n.activeInfo(a, o))));

  @override
  Future<CleanOutcome> clean(String root, {required int keepBackups, String? tmpDir, int tmpMaxAgeSecs = 0}) async =>
      CleanOutcome.fromJson(await _call('clean', _cleanJob(libraryPath, root, keepBackups, tmpDir, tmpMaxAgeSecs)));

  static _Raw Function() _cleanJob(String? lib, String root, int keep, String? tmp, int age) => () => _invoke(
      lib,
      (n, out, a) => n.clean(root.toNativeUtf8(allocator: a), keep,
          tmp == null ? nullptr : tmp.toNativeUtf8(allocator: a), age, out));
}
