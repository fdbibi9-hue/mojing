import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'update_state.dart';

class DownloadException implements Exception {
  final UpdateErrorKind kind;
  final String message;
  final int? statusCode;

  DownloadException(this.kind, this.message, {this.statusCode});

  bool get retryable =>
      kind == UpdateErrorKind.noNetwork ||
      kind == UpdateErrorKind.timeout ||
      (kind == UpdateErrorKind.httpStatus && (statusCode == null || statusCode! >= 500 || statusCode == 408 || statusCode == 429));

  @override
  String toString() => 'DownloadException(${kind.name}${statusCode == null ? '' : ' $statusCode'}): $message';
}

class CancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;

  void throwIfCancelled() {
    if (_cancelled) throw DownloadException(UpdateErrorKind.cancelled, 'cancelled');
  }
}

class DownloadProgress {
  final int received;
  final int total;
  final int bytesPerSecond;
  const DownloadProgress(this.received, this.total, this.bytesPerSecond);
}

/// HTTP downloader with:
/// - resume: bytes already in `<target>.part` are kept across app restarts
/// - chunked Range requests (each chunk retried independently with backoff)
/// - optional rate limiting
/// - connect / idle timeouts and cancellation
///
/// Integrity is NOT checked here; the manager asks Rust to verify sha256 afterwards.
class ResumableDownloader {
  final Duration connectTimeout;
  final Duration idleTimeout;
  final int chunkSize;
  final int maxRetries;

  /// 0 = unlimited.
  int maxBytesPerSecond;
  final HttpClient Function() clientFactory;

  ResumableDownloader({
    this.connectTimeout = const Duration(seconds: 15),
    this.idleTimeout = const Duration(seconds: 30),
    this.chunkSize = 1024 * 1024,
    this.maxRetries = 3,
    this.maxBytesPerSecond = 0,
    HttpClient Function()? clientFactory,
  }) : clientFactory = clientFactory ?? HttpClient.new;

  static File partFileOf(File target) => File('${target.path}.part');

  /// GET a small text document (manifest.json) with retries.
  Future<String> getText(Uri url, {int maxBytes = 2 * 1024 * 1024}) {
    return _retry(() async {
      // Text documents may arrive gzip/brotli-encoded from the CDN: let HttpClient
      // decode them (package downloads below keep identity encoding for byte ranges).
      final client = _client()..autoUncompress = true;
      try {
        final req = await client.getUrl(url).timeout(connectTimeout);
        req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
        req.headers.set(HttpHeaders.acceptHeader, 'application/json');
        final resp = await req.close().timeout(connectTimeout);
        if (resp.statusCode != HttpStatus.ok) {
          await resp.drain<void>();
          throw DownloadException(UpdateErrorKind.httpStatus, 'GET $url -> ${resp.statusCode}',
              statusCode: resp.statusCode);
        }
        final bytes = <int>[];
        await for (final chunk in resp.timeout(idleTimeout)) {
          bytes.addAll(chunk);
          if (bytes.length > maxBytes) {
            throw DownloadException(UpdateErrorKind.manifestInvalid, 'manifest larger than $maxBytes bytes');
          }
        }
        return utf8.decode(bytes);
      } finally {
        client.close(force: true);
      }
    }, null);
  }

  /// Download [url] to [target], resuming `<target>.part` when present.
  Future<void> download({
    required Uri url,
    required File target,
    required int expectedSize,
    CancelToken? cancel,
    void Function(DownloadProgress p)? onProgress,
  }) async {
    final part = partFileOf(target);
    await part.parent.create(recursive: true);
    if (await target.exists()) {
      if (await target.length() == expectedSize) return;
      await target.delete();
    }
    var offset = await part.exists() ? await part.length() : 0;
    if (offset > expectedSize) {
      await part.delete();
      offset = 0;
    }
    final meter = _SpeedMeter();
    onProgress?.call(DownloadProgress(offset, expectedSize, 0));

    while (offset < expectedSize) {
      cancel?.throwIfCancelled();
      final end = min(offset + chunkSize, expectedSize) - 1;
      final start = offset;
      offset = await _retry(
        () => _fetchRange(url, part, start, end, expectedSize, cancel, (received) {
          meter.add(received);
          onProgress?.call(DownloadProgress(received, expectedSize, meter.bytesPerSecond));
        }),
        cancel,
      );
    }
    final len = await part.length();
    if (len != expectedSize) {
      await part.delete();
      throw DownloadException(UpdateErrorKind.io, 'downloaded $len bytes, expected $expectedSize');
    }
    await part.rename(target.path);
  }

  HttpClient _client() => clientFactory()
    ..connectionTimeout = connectTimeout
    ..idleTimeout = idleTimeout
    ..autoUncompress = false;

  /// Returns the new offset (bytes present in [part]).
  Future<int> _fetchRange(
    Uri url,
    File part,
    int start,
    int end,
    int expectedSize,
    CancelToken? cancel,
    void Function(int received) progress,
  ) async {
    // The .part file may have grown during a failed attempt: always resume from its real size.
    var offset = await part.exists() ? await part.length() : 0;
    if (offset != start && offset >= expectedSize) return offset;
    final client = _client();
    RandomAccessFile? raf;
    try {
      final req = await client.getUrl(url).timeout(connectTimeout);
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-$end');
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final resp = await req.close().timeout(connectTimeout);

      if (resp.statusCode == HttpStatus.requestedRangeNotSatisfiable) {
        await resp.drain<void>();
        await part.delete();
        throw DownloadException(UpdateErrorKind.httpStatus, 'range not satisfiable, restarting', statusCode: 503);
      }
      if (resp.statusCode == HttpStatus.ok) {
        // Server ignored Range: restart from scratch and take the whole body.
        offset = 0;
        raf = await part.open(mode: FileMode.write);
      } else if (resp.statusCode == HttpStatus.partialContent) {
        final cr = resp.headers.value(HttpHeaders.contentRangeHeader) ?? '';
        final m = RegExp(r'bytes (\d+)-(\d+)/(\d+|\*)').firstMatch(cr);
        if (m == null || int.parse(m.group(1)!) != offset) {
          await resp.drain<void>();
          throw DownloadException(UpdateErrorKind.httpStatus, 'bad Content-Range "$cr"', statusCode: 502);
        }
        final total = m.group(3)!;
        if (total != '*' && int.parse(total) != expectedSize) {
          await resp.drain<void>();
          throw DownloadException(UpdateErrorKind.hashMismatch,
              'remote size $total differs from manifest $expectedSize', statusCode: 409);
        }
        raf = await part.open(mode: FileMode.append);
      } else {
        await resp.drain<void>();
        throw DownloadException(UpdateErrorKind.httpStatus, 'GET $url -> ${resp.statusCode}',
            statusCode: resp.statusCode);
      }

      final started = DateTime.now();
      var sessionBytes = 0;
      await for (final chunk in resp.timeout(idleTimeout)) {
        cancel?.throwIfCancelled();
        if (offset + chunk.length > expectedSize) {
          throw DownloadException(UpdateErrorKind.hashMismatch, 'server sent more than $expectedSize bytes');
        }
        await raf.writeFrom(chunk);
        offset += chunk.length;
        sessionBytes += chunk.length;
        progress(offset);
        if (maxBytesPerSecond > 0) {
          final minElapsedMs = sessionBytes * 1000 ~/ maxBytesPerSecond;
          final elapsedMs = DateTime.now().difference(started).inMilliseconds;
          if (minElapsedMs > elapsedMs) {
            await Future<void>.delayed(Duration(milliseconds: minElapsedMs - elapsedMs));
          }
        }
      }
      await raf.flush();
      return offset;
    } on DownloadException {
      rethrow;
    } on SocketException catch (e) {
      throw DownloadException(UpdateErrorKind.noNetwork, e.message);
    } on TimeoutException catch (e) {
      throw DownloadException(UpdateErrorKind.timeout, e.message ?? 'timeout');
    } on HttpException catch (e) {
      throw DownloadException(UpdateErrorKind.noNetwork, e.message);
    } on FileSystemException catch (e) {
      final code = e.osError?.errorCode;
      final full = code == 28 || code == 112 || code == 39;
      throw DownloadException(full ? UpdateErrorKind.diskSpace : UpdateErrorKind.io, e.toString());
    } finally {
      await raf?.close();
      client.close(force: true);
    }
  }

  Future<T> _retry<T>(Future<T> Function() op, CancelToken? cancel) async {
    var attempt = 0;
    while (true) {
      try {
        return await op();
      } on DownloadException catch (e) {
        attempt++;
        if (!e.retryable || attempt > maxRetries || (cancel?.isCancelled ?? false)) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 500 * (1 << (attempt - 1))));
      } on SocketException catch (e) {
        attempt++;
        if (attempt > maxRetries) throw DownloadException(UpdateErrorKind.noNetwork, e.message);
        await Future<void>.delayed(Duration(milliseconds: 500 * (1 << (attempt - 1))));
      } on HttpException catch (e) {
        attempt++;
        if (attempt > maxRetries) throw DownloadException(UpdateErrorKind.noNetwork, e.message);
        await Future<void>.delayed(Duration(milliseconds: 500 * (1 << (attempt - 1))));
      } on TimeoutException catch (e) {
        attempt++;
        if (attempt > maxRetries) throw DownloadException(UpdateErrorKind.timeout, e.message ?? 'timeout');
        await Future<void>.delayed(Duration(milliseconds: 500 * (1 << (attempt - 1))));
      }
    }
  }
}

class _SpeedMeter {
  int? _lastBytes;
  DateTime _lastTime = DateTime.now();
  double _bps = 0;

  void add(int totalBytes) {
    final now = DateTime.now();
    final last = _lastBytes;
    _lastBytes = totalBytes;
    final dt = now.difference(_lastTime).inMilliseconds;
    if (last == null || dt < 250) {
      if (last == null) _lastTime = now;
      if (last != null) _lastBytes = last;
      return;
    }
    final inst = (totalBytes - last) * 1000 / dt;
    _bps = _bps == 0 ? inst : _bps * 0.7 + inst * 0.3;
    _lastTime = now;
  }

  int get bytesPerSecond => _bps.round();
}
