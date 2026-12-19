import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';

enum ResSource { hot, builtIn }

/// Where a resource was finally read from.
class ResResult<T> {
  final T value;
  final ResSource source;
  const ResResult(this.value, this.source);
}

/// Resource access for the whole app.
///
/// Order: hot-update `active/<rel>` first, then built-in asset `<assetPrefix><rel>`.
/// Any problem with the hot copy (missing, unreadable, undecodable) silently
/// falls back to the built-in asset, so a bad hot resource can never white-screen
/// the app. Hashing / unzip / integrity are NOT done here (Rust did it before switch).
///
/// Usage:
/// ```dart
/// final terms = await ResLoader.instance.loadJson('cfg/terms.json');
/// Image(image: ResLoader.instance.image('img/logo.png'));
/// ```
class ResLoader {
  ResLoader._();
  static final ResLoader instance = ResLoader._();

  String? _activeDir;
  String _assetPrefix = 'assets/res/';
  AssetBundle _bundle = rootBundle;
  UpdateLogger? _log;
  void Function(String rel, Object error)? _onHotError;
  final Map<String, Object> _cache = {};
  static const int _maxCacheEntries = 128;
  int _generation = 0;

  /// Increments every time the active resource set changes (listen to rebuild).
  final ValueNotifier<int> generation = ValueNotifier<int>(0);

  String? get activeDir => _activeDir;
  String get assetPrefix => _assetPrefix;

  void configure({
    required String? activeDir,
    String? assetPrefix,
    AssetBundle? bundle,
    UpdateLogger? logger,
    void Function(String rel, Object error)? onHotError,
  }) {
    _activeDir = activeDir;
    if (assetPrefix != null) _assetPrefix = assetPrefix.endsWith('/') ? assetPrefix : '$assetPrefix/';
    if (bundle != null) _bundle = bundle;
    if (logger != null) _log = logger;
    if (onHotError != null) _onHotError = onHotError;
    clearCache();
  }

  /// Called after update / rollback / reset.
  void switchActive(String? activeDir) => configure(activeDir: activeDir);

  void clearCache() {
    _cache.clear();
    _generation++;
    generation.value = _generation;
  }

  static bool _safeRel(String rel) =>
      rel.isNotEmpty &&
      !rel.startsWith('/') &&
      !rel.startsWith('\\') &&
      !rel.contains('..') &&
      !rel.contains(':') &&
      !rel.contains('\u0000');

  /// Absolute path of the hot copy, or null if not available.
  String? hotPath(String rel) {
    final dir = _activeDir;
    if (dir == null || !_safeRel(rel)) return null;
    final p = '$dir${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}';
    return File(p).existsSync() ? p : null;
  }

  void _hotFailed(String rel, Object e) {
    _log?.w('ResLoader', 'hot resource "$rel" unusable, using built-in: $e');
    _onHotError?.call(rel, e);
  }

  Future<ResResult<Uint8List>> loadBytesWithSource(String rel) async {
    final hp = hotPath(rel);
    if (hp != null) {
      try {
        return ResResult(await File(hp).readAsBytes(), ResSource.hot);
      } catch (e) {
        _hotFailed(rel, e);
      }
    }
    final data = await _bundle.load('$_assetPrefix$rel');
    return ResResult(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), ResSource.builtIn);
  }

  Future<Uint8List> loadBytes(String rel) async => (await loadBytesWithSource(rel)).value;

  Future<String> loadString(String rel, {bool cache = true}) async {
    final key = 's:$rel';
    if (cache && _cache[key] is String) return _cache[key] as String;
    final hp = hotPath(rel);
    String? value;
    if (hp != null) {
      try {
        value = utf8.decode(await File(hp).readAsBytes());
      } catch (e) {
        _hotFailed(rel, e);
      }
    }
    value ??= await _bundle.loadString('$_assetPrefix$rel', cache: false);
    if (cache) _put(key, value);
    return value;
  }

  /// JSON with per-source validation: a hot file that fails to parse falls back
  /// to the built-in copy instead of throwing.
  Future<dynamic> loadJson(String rel, {bool cache = true}) async {
    final key = 'j:$rel';
    if (cache && _cache.containsKey(key)) return _cache[key];
    final hp = hotPath(rel);
    Object? value;
    var ok = false;
    if (hp != null) {
      try {
        value = jsonDecode(utf8.decode(await File(hp).readAsBytes()));
        ok = true;
      } catch (e) {
        _hotFailed(rel, e);
      }
    }
    if (!ok) value = jsonDecode(await _bundle.loadString('$_assetPrefix$rel', cache: false));
    if (cache && value != null) _put(key, value);
    return value;
  }

  /// Image provider: hot file when present, else asset. Pair with [ResImage]
  /// for an automatic fallback when the hot file fails to decode.
  ImageProvider image(String rel) {
    final hp = hotPath(rel);
    if (hp != null) return FileImage(File(hp));
    return AssetImage('$_assetPrefix$rel');
  }

  ImageProvider builtInImage(String rel) => AssetImage('$_assetPrefix$rel');

  /// For audio players: hot file path (use `setFilePath`) or null (use the asset key
  /// [assetKey] with `setAsset`).
  String? audioFilePath(String rel) => hotPath(rel);
  String assetKey(String rel) => '$_assetPrefix$rel';

  ResSource sourceOf(String rel) => hotPath(rel) != null ? ResSource.hot : ResSource.builtIn;

  void _put(String key, Object value) {
    if (_cache.length >= _maxCacheEntries) _cache.remove(_cache.keys.first);
    _cache[key] = value;
  }

  /// Built-in resource version from `<assetPrefix>_index.json` (written by `mojing-res index --write`).
  Future<String?> readBuiltInVersion() async {
    try {
      final j = jsonDecode(await _bundle.loadString('${_assetPrefix}_index.json')) as Map<String, dynamic>;
      return j['version'] as String?;
    } catch (_) {
      return null;
    }
  }
}
