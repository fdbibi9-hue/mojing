import 'dart:async';
import 'dart:collection';
import 'dart:io';

enum LogLevel { debug, info, warn, error }

class LogRecord {
  final DateTime time;
  final LogLevel level;
  final String tag;
  final String message;

  LogRecord(this.time, this.level, this.tag, this.message);

  @override
  String toString() =>
      '${time.toIso8601String()} ${level.name.toUpperCase().padRight(5)} [$tag] $message';
}

/// Local file logger for the hot-update module.
///
/// Files: `<logs>/update-YYYYMMDD.log` (Dart business log) and
/// `<logs>/rust-YYYYMMDD.log` (errors returned by the Rust layer, tag RUST).
/// Keeps [retainDays] days. Never throws: logging must not break updates.
class UpdateLogger {
  final Directory dir;
  final LogLevel minLevel;
  final int retainDays;
  final int memoryLines;
  final Queue<LogRecord> _recent = Queue();
  Future<void> _pending = Future.value();

  UpdateLogger(this.dir, {this.minLevel = LogLevel.info, this.retainDays = 7, this.memoryLines = 300});

  List<LogRecord> get recent => List.unmodifiable(_recent);

  void d(String tag, String msg) => log(LogLevel.debug, tag, msg);
  void i(String tag, String msg) => log(LogLevel.info, tag, msg);
  void w(String tag, String msg) => log(LogLevel.warn, tag, msg);
  void e(String tag, String msg, [Object? error, StackTrace? st]) =>
      log(LogLevel.error, tag, error == null ? msg : '$msg | $error${st == null ? '' : '\n$st'}');

  void log(LogLevel level, String tag, String msg) {
    if (level.index < minLevel.index) return;
    final r = LogRecord(DateTime.now(), level, tag, _redact(msg));
    _recent.addLast(r);
    while (_recent.length > memoryLines) {
      _recent.removeFirst();
    }
    final file = tag == 'RUST' ? 'rust' : 'update';
    _pending = _pending.then((_) => _append(file, r)).catchError((Object _) {});
  }

  /// Strip query strings (may carry tokens) from URLs before persisting.
  static String _redact(String s) => s.replaceAllMapped(
        RegExp(r'(https?://[^\s?]+)\?[^\s]*'),
        (m) => '${m.group(1)}?<redacted>',
      );

  String _day(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}${t.month.toString().padLeft(2, '0')}${t.day.toString().padLeft(2, '0')}';

  Future<void> _append(String prefix, LogRecord r) async {
    await dir.create(recursive: true);
    final f = File('${dir.path}${Platform.pathSeparator}$prefix-${_day(r.time)}.log');
    await f.writeAsString('$r\n', mode: FileMode.append, flush: false);
  }

  Future<void> flush() => _pending;

  Future<void> purgeOld() async {
    try {
      if (!await dir.exists()) return;
      final limit = DateTime.now().subtract(Duration(days: retainDays));
      await for (final e in dir.list()) {
        if (e is File && (await e.lastModified()).isBefore(limit)) {
          await e.delete();
        }
      }
    } catch (_) {}
  }

  /// Concatenate all log files into one text file for sharing / bug reports.
  Future<File> export(File target) async {
    await flush();
    final sink = target.openWrite();
    try {
      sink.writeln('# Mojing hot-update logs exported ${DateTime.now().toIso8601String()}');
      if (await dir.exists()) {
        final files = await dir.list().where((e) => e is File && e.path.endsWith('.log')).cast<File>().toList();
        files.sort((a, b) => a.path.compareTo(b.path));
        for (final f in files) {
          sink.writeln('\n===== ${f.uri.pathSegments.last} =====');
          sink.write(await f.readAsString());
        }
      }
    } finally {
      await sink.close();
    }
    return target;
  }
}
