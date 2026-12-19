import 'dart:io';

import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';
import 'package:test/test.dart';

import 'support/test_server.dart';

void main() {
  late Directory tmp;
  late TestFileServer server;
  final payload = List<int>.generate(300 * 1024 + 7, (i) => (i * 31) % 251);

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('mj_dl_');
    await File('${tmp.path}/pkg.zip').writeAsBytes(payload);
    server = TestFileServer(tmp);
    await server.start();
  });

  tearDown(() async {
    await server.stop();
    await tmp.delete(recursive: true);
  });

  ResumableDownloader dl() => ResumableDownloader(chunkSize: 64 * 1024, maxRetries: 2);

  test('chunked download', () async {
    final target = File('${tmp.path}/out/a.zip');
    final progress = <int>[];
    await dl().download(
      url: server.base.resolve('/pkg.zip'),
      target: target,
      expectedSize: payload.length,
      onProgress: (p) => progress.add(p.received),
    );
    expect(await target.readAsBytes(), payload);
    expect(progress.last, payload.length);
    expect(server.requests, greaterThanOrEqualTo(5));
  });

  test('resumes after connection drop', () async {
    server.dropOnceAfterBytes = 10000;
    final target = File('${tmp.path}/out/b.zip');
    await dl().download(url: server.base.resolve('/pkg.zip'), target: target, expectedSize: payload.length);
    expect(await target.readAsBytes(), payload);
  });

  test('resumes existing .part file from a previous app run', () async {
    final target = File('${tmp.path}/out/c.zip');
    final part = ResumableDownloader.partFileOf(target);
    await part.parent.create(recursive: true);
    await part.writeAsBytes(payload.sublist(0, 200 * 1024));
    server.requests = 0;
    await dl().download(url: server.base.resolve('/pkg.zip'), target: target, expectedSize: payload.length);
    expect(await target.readAsBytes(), payload);
    expect(server.requests, 2); // only the remaining ~100 KiB
  });

  test('server without Range support', () async {
    server.ignoreRange = true;
    final target = File('${tmp.path}/out/d.zip');
    final part = ResumableDownloader.partFileOf(target);
    await part.parent.create(recursive: true);
    await part.writeAsBytes(payload.sublist(0, 1000));
    await dl().download(url: server.base.resolve('/pkg.zip'), target: target, expectedSize: payload.length);
    expect(await target.readAsBytes(), payload);
  });

  test('size mismatch and 404 are not retried forever', () async {
    final target = File('${tmp.path}/out/e.zip');
    await expectLater(
      dl().download(url: server.base.resolve('/pkg.zip'), target: target, expectedSize: payload.length + 5),
      throwsA(isA<DownloadException>().having((e) => e.kind, 'kind', UpdateErrorKind.hashMismatch)),
    );
    await expectLater(
      dl().download(url: server.base.resolve('/missing.zip'), target: target, expectedSize: 10),
      throwsA(isA<DownloadException>().having((e) => e.statusCode, 'status', 404)),
    );
  });

  test('cancel keeps partial data for later resume', () async {
    final target = File('${tmp.path}/out/f.zip');
    final token = CancelToken();
    await expectLater(
      dl().download(
        url: server.base.resolve('/pkg.zip'),
        target: target,
        expectedSize: payload.length,
        cancel: token,
        onProgress: (p) {
          if (p.received > 100 * 1024) token.cancel();
        },
      ),
      throwsA(isA<DownloadException>().having((e) => e.kind, 'kind', UpdateErrorKind.cancelled)),
    );
    expect(await ResumableDownloader.partFileOf(target).length(), greaterThan(0));
    await dl().download(url: server.base.resolve('/pkg.zip'), target: target, expectedSize: payload.length);
    expect(await target.readAsBytes(), payload);
  });

  test('getText fetches manifest', () async {
    await File('${tmp.path}/manifest.json').writeAsString('{"a":1}');
    expect(await dl().getText(server.base.resolve('/manifest.json')), '{"a":1}');
  });

  test('getText decodes gzip-encoded manifest (CDN compression)', () async {
    await File('${tmp.path}/manifest.json').writeAsString('{"名":"墨荆"}');
    server.gzipJson = true;
    expect(await dl().getText(server.base.resolve('/manifest.json')), '{"名":"墨荆"}');
  });
}
