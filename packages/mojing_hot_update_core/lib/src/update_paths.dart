import 'dart:io';

/// Directory convention (all under the app private support dir, same filesystem
/// so Rust `rename` based switching is atomic):
///
/// ```text
/// <base>/mojing_res/
///   hot/                       <- root passed to Rust
///     active/                  effective hot resources (+ _index.json)
///     staging/                 new version being prepared
///     backups/<ver>__<ms>/     previous versions (max N)
///     trash/                   pending deletion
///     switch.journal.json      only while switching
///   tmp/                       downloads (*.part / finished packages)
///   logs/                      update-*.log, rust-*.log
/// ```
class UpdatePaths {
  final Directory base;

  UpdatePaths(Directory appSupportDir) : base = Directory(_join(appSupportDir.path, 'mojing_res'));

  String get root => _join(base.path, 'hot');
  String get active => _join(root, 'active');
  String get tmp => _join(base.path, 'tmp');
  String get logs => _join(base.path, 'logs');
  String get lockFile => _join(tmp, '.update.lock');

  String download(String fileName) => _join(tmp, fileName);

  Future<void> ensure() async {
    for (final p in [root, tmp, logs]) {
      await Directory(p).create(recursive: true);
    }
  }

  static String _join(String a, String b) =>
      a.endsWith(Platform.pathSeparator) ? '$a$b' : '$a${Platform.pathSeparator}$b';
}
