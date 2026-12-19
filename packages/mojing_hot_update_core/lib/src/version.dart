/// Version comparison shared by app versions ("1.7.10") and resource versions
/// ("2026.12.18.1"). Same algorithm as the Rust CLI `cmp_version`:
/// - dot separated numeric segments, missing segments count as 0
/// - an optional `-pre` release sorts BEFORE the plain version
/// - `+build` metadata is ignored
library;

final RegExp _versionPattern = RegExp(
  r'^\d{1,9}(\.\d{1,9}){0,5}(-[0-9A-Za-z.\-]+)?(\+[0-9A-Za-z.\-]+)?$',
);

bool isValidVersion(String v) => _versionPattern.hasMatch(v);

/// Returns <0 when a<b, 0 when equal, >0 when a>b.
int compareVersions(String a, String b) {
  final pa = _ParsedVersion(a);
  final pb = _ParsedVersion(b);
  final n = pa.core.length > pb.core.length ? pa.core.length : pb.core.length;
  for (var i = 0; i < n; i++) {
    final x = i < pa.core.length ? pa.core[i] : 0;
    final y = i < pb.core.length ? pb.core[i] : 0;
    if (x != y) return x < y ? -1 : 1;
  }
  if (pa.pre == null && pb.pre == null) return 0;
  if (pa.pre == null) return 1;
  if (pb.pre == null) return -1;
  return pa.pre!.compareTo(pb.pre!);
}

bool versionGreater(String a, String b) => compareVersions(a, b) > 0;
bool versionAtLeast(String a, String b) => compareVersions(a, b) >= 0;

class _ParsedVersion {
  final List<int> core;
  final String? pre;

  factory _ParsedVersion(String v) {
    final noBuild = v.split('+').first;
    final dash = noBuild.indexOf('-');
    final coreStr = dash < 0 ? noBuild : noBuild.substring(0, dash);
    final pre = dash < 0 ? null : noBuild.substring(dash + 1);
    final core = coreStr.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    return _ParsedVersion._(core, pre);
  }

  _ParsedVersion._(this.core, this.pre);
}
