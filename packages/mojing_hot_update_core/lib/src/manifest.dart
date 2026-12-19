import 'dart:convert';

import 'version.dart';

/// Thrown when manifest.json is malformed or violates a validation rule.
class ManifestException implements Exception {
  final String message;
  ManifestException(this.message);
  @override
  String toString() => 'ManifestException: $message';
}

final RegExp _sha256Pattern = RegExp(r'^[0-9a-fA-F]{64}$');

T _req<T>(Map<String, dynamic> j, String key) {
  final v = j[key];
  if (v is! T) {
    throw ManifestException('field "$key" missing or not ${T.toString()}');
  }
  return v;
}

T? _opt<T>(Map<String, dynamic> j, String key) {
  final v = j[key];
  if (v == null) return null;
  if (v is! T) throw ManifestException('field "$key" is not ${T.toString()}');
  return v;
}

String _version(Map<String, dynamic> j, String key) {
  final v = _req<String>(j, key);
  if (!isValidVersion(v)) throw ManifestException('invalid $key "$v"');
  return v;
}

String _sha(Map<String, dynamic> j) {
  final v = _req<String>(j, 'sha256');
  if (!_sha256Pattern.hasMatch(v)) throw ManifestException('invalid sha256 "$v"');
  return v.toLowerCase();
}

String _url(Map<String, dynamic> j, {required bool allowHttp}) {
  final v = _req<String>(j, 'url');
  final u = Uri.tryParse(v);
  if (u == null || !(u.isScheme('https') || (allowHttp && u.isScheme('http')))) {
    throw ManifestException('url must be https: "$v"');
  }
  return v;
}

int _size(Map<String, dynamic> j, String key) {
  final v = _req<num>(j, key).toInt();
  if (v < 0) throw ManifestException('$key must be >= 0');
  return v;
}

DateTime? _time(Map<String, dynamic> j, String key) {
  final s = _opt<String>(j, key);
  if (s == null) return null;
  final t = DateTime.tryParse(s);
  if (t == null) throw ManifestException('invalid $key "$s"');
  return t.toUtc();
}

class PackageInfo {
  final String url;
  final int size;
  final String sha256;
  final int fileCount;
  final int unpackedSize;

  PackageInfo({
    required this.url,
    required this.size,
    required this.sha256,
    required this.fileCount,
    required this.unpackedSize,
  });

  factory PackageInfo.fromJson(Map<String, dynamic> j, {bool allowHttp = false}) {
    final p = PackageInfo(
      url: _url(j, allowHttp: allowHttp),
      size: _size(j, 'size'),
      sha256: _sha(j),
      fileCount: _size(j, 'fileCount'),
      unpackedSize: _size(j, 'unpackedSize'),
    );
    if (p.size == 0) throw ManifestException('full package size must be > 0');
    return p;
  }
}

class PatchInfo {
  final String fromVersion;
  final String url;
  final int size;
  final String sha256;

  PatchInfo({
    required this.fromVersion,
    required this.url,
    required this.size,
    required this.sha256,
  });

  factory PatchInfo.fromJson(Map<String, dynamic> j, {bool allowHttp = false}) => PatchInfo(
        fromVersion: _version(j, 'fromVersion'),
        url: _url(j, allowHttp: allowHttp),
        size: _size(j, 'size'),
        sha256: _sha(j),
      );
}

class RolloutInfo {
  final int percent;
  final String salt;
  final List<String> allowDevices;
  final List<String> denyDevices;

  RolloutInfo({
    required this.percent,
    required this.salt,
    this.allowDevices = const [],
    this.denyDevices = const [],
  });

  factory RolloutInfo.fromJson(Map<String, dynamic> j) {
    final p = _req<num>(j, 'percent').toInt();
    if (p < 0 || p > 100) throw ManifestException('rollout.percent out of range: $p');
    return RolloutInfo(
      percent: p,
      salt: _req<String>(j, 'salt'),
      allowDevices: (_opt<List<dynamic>>(j, 'allowDevices') ?? const []).map((e) => '$e').toList(),
      denyDevices: (_opt<List<dynamic>>(j, 'denyDevices') ?? const []).map((e) => '$e').toList(),
    );
  }
}

class Release {
  final String resourceVersion;
  final String minAppVersion;
  final String? maxAppVersion;
  final DateTime? publishedAt;
  final DateTime? expiresAt;
  final bool disabled;
  final bool forceUpdate;
  final RolloutInfo rollout;
  final Map<String, String> notes;
  final PackageInfo full;
  final List<PatchInfo> patches;

  Release({
    required this.resourceVersion,
    required this.minAppVersion,
    this.maxAppVersion,
    this.publishedAt,
    this.expiresAt,
    this.disabled = false,
    this.forceUpdate = false,
    required this.rollout,
    this.notes = const {},
    required this.full,
    this.patches = const [],
  });

  factory Release.fromJson(Map<String, dynamic> j, {bool allowHttp = false}) {
    final max = _opt<String>(j, 'maxAppVersion');
    if (max != null && !isValidVersion(max)) {
      throw ManifestException('invalid maxAppVersion "$max"');
    }
    final r = Release(
      resourceVersion: _version(j, 'resourceVersion'),
      minAppVersion: _version(j, 'minAppVersion'),
      maxAppVersion: max,
      publishedAt: _time(j, 'publishedAt'),
      expiresAt: _time(j, 'expiresAt'),
      disabled: _opt<bool>(j, 'disabled') ?? false,
      forceUpdate: _opt<bool>(j, 'forceUpdate') ?? false,
      rollout: RolloutInfo.fromJson(_req<Map<String, dynamic>>(j, 'rollout')),
      notes: (_opt<Map<String, dynamic>>(j, 'notes') ?? const {})
          .map((k, v) => MapEntry(k, '$v')),
      full: PackageInfo.fromJson(_req<Map<String, dynamic>>(j, 'full'), allowHttp: allowHttp),
      patches: (_opt<List<dynamic>>(j, 'patches') ?? const [])
          .map((e) => PatchInfo.fromJson(e as Map<String, dynamic>, allowHttp: allowHttp))
          .toList(),
    );
    for (final p in r.patches) {
      if (compareVersions(p.fromVersion, r.resourceVersion) >= 0) {
        throw ManifestException('patch from ${p.fromVersion} is not older than ${r.resourceVersion}');
      }
    }
    return r;
  }

  bool isExpired(DateTime now) => expiresAt != null && !now.toUtc().isBefore(expiresAt!);

  /// Localized notes: exact locale, then language, then zh-CN, then anything.
  String notesFor(String locale) {
    if (notes.isEmpty) return '';
    final lang = locale.split(RegExp('[-_]')).first;
    return notes[locale] ??
        notes.entries.where((e) => e.key.split('-').first == lang).map((e) => e.value).firstOrNull ??
        notes['zh-CN'] ??
        notes.values.first;
  }
}

class Manifest {
  static const int supportedSchema = 1;

  final int schemaVersion;
  final String app;
  final String channel;
  final DateTime? updatedAt;
  final String? minResourceVersion;
  final List<String> disabledVersions;

  /// Sorted newest first.
  final List<Release> releases;

  Manifest({
    required this.schemaVersion,
    required this.app,
    required this.channel,
    this.updatedAt,
    this.minResourceVersion,
    this.disabledVersions = const [],
    required this.releases,
  });

  factory Manifest.parse(String body, {String? expectApp, bool allowHttp = false}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException catch (e) {
      throw ManifestException('not JSON: ${e.message}');
    }
    if (decoded is! Map<String, dynamic>) throw ManifestException('root is not an object');
    return Manifest.fromJson(decoded, expectApp: expectApp, allowHttp: allowHttp);
  }

  factory Manifest.fromJson(Map<String, dynamic> j, {String? expectApp, bool allowHttp = false}) {
    final schema = _req<num>(j, 'schemaVersion').toInt();
    if (schema != supportedSchema) {
      throw ManifestException('unsupported schemaVersion $schema');
    }
    final app = _req<String>(j, 'app');
    if (expectApp != null && app != expectApp) {
      throw ManifestException('manifest is for app "$app", expected "$expectApp"');
    }
    final minRes = _opt<String>(j, 'minResourceVersion');
    if (minRes != null && !isValidVersion(minRes)) {
      throw ManifestException('invalid minResourceVersion "$minRes"');
    }
    final releases = _req<List<dynamic>>(j, 'releases')
        .map((e) => Release.fromJson(e as Map<String, dynamic>, allowHttp: allowHttp))
        .toList()
      ..sort((a, b) => compareVersions(b.resourceVersion, a.resourceVersion));
    final seen = <String>{};
    for (final r in releases) {
      if (!seen.add(r.resourceVersion)) {
        throw ManifestException('duplicate resourceVersion ${r.resourceVersion}');
      }
    }
    return Manifest(
      schemaVersion: schema,
      app: app,
      channel: _opt<String>(j, 'channel') ?? 'prod',
      updatedAt: _time(j, 'updatedAt'),
      minResourceVersion: minRes,
      disabledVersions: (_opt<List<dynamic>>(j, 'disabledVersions') ?? const []).map((e) => '$e').toList(),
      releases: releases,
    );
  }

  bool isWithdrawn(String version) =>
      disabledVersions.contains(version) ||
      releases.any((r) => r.resourceVersion == version && r.disabled);

  Release? find(String version) {
    for (final r in releases) {
      if (r.resourceVersion == version) return r;
    }
    return null;
  }
}
