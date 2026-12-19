import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Update result statistics sent to the server (no personal data).
class UpdateReport {
  final String event; // check | success | failed | rollback | reset | crash_guard
  final String? fromVersion;
  final String? toVersion;
  final String? kind;
  final String? errorKind;
  final String? message;
  final int? durationMs;

  UpdateReport({
    required this.event,
    this.fromVersion,
    this.toVersion,
    this.kind,
    this.errorKind,
    this.message,
    this.durationMs,
  });

  Map<String, dynamic> toJson() => {
        'event': event,
        'fromVersion': fromVersion,
        'toVersion': toVersion,
        'kind': kind,
        'errorKind': errorKind,
        'message': message == null || message!.length <= 300 ? message : message!.substring(0, 300),
        'durationMs': durationMs,
      };
}

abstract class UpdateReporter {
  /// Must never throw and never block the update flow.
  void report(UpdateReport r, {required String deviceId, required String appVersion, required String platform});
}

class NoopReporter implements UpdateReporter {
  @override
  void report(UpdateReport r, {required String deviceId, required String appVersion, required String platform}) {}
}

/// POSTs JSON to e.g. `https://your-server.example/api/app/res-update-report`. Fire-and-forget.
class HttpUpdateReporter implements UpdateReporter {
  final Uri endpoint;
  final Duration timeout;

  HttpUpdateReporter(this.endpoint, {this.timeout = const Duration(seconds: 8)});

  @override
  void report(UpdateReport r, {required String deviceId, required String appVersion, required String platform}) {
    unawaited(_send({
      ...r.toJson(),
      'deviceId': deviceId,
      'appVersion': appVersion,
      'platform': platform,
      'ts': DateTime.now().toUtc().toIso8601String(),
    }));
  }

  Future<void> _send(Map<String, dynamic> body) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.postUrl(endpoint).timeout(timeout);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final resp = await req.close().timeout(timeout);
      await resp.drain<void>();
    } catch (_) {
      // statistics are best-effort
    } finally {
      client.close(force: true);
    }
  }
}
