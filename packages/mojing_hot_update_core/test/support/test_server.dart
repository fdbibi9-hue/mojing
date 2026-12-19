import 'dart:async';
import 'dart:io';

/// Tiny static file server with Range support for tests.
/// - [dropOnceAfterBytes]: abort the first response after N body bytes (simulates network loss)
/// - [ignoreRange]: answer 200 with the full body even for Range requests
class TestFileServer {
  final Directory root;
  int? dropOnceAfterBytes;
  bool ignoreRange = false;

  /// Serve *.json gzip-encoded (like Cloudflare does for the manifest).
  bool gzipJson = false;
  int requests = 0;
  final Map<String, List<int>> overrides = {};
  late HttpServer _server;

  TestFileServer(this.root);

  Uri get base => Uri.parse('http://127.0.0.1:${_server.port}');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest req) async {
    requests++;
    final rel = req.uri.path.replaceFirst('/', '');
    List<int> data;
    if (overrides.containsKey(rel)) {
      data = overrides[rel]!;
    } else {
      final f = File('${root.path}/$rel');
      if (!await f.exists()) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      data = await f.readAsBytes();
    }
    var start = 0;
    var end = data.length - 1;
    final range = req.headers.value(HttpHeaders.rangeHeader);
    if (gzipJson && rel.endsWith('.json')) {
      final z = gzip.encode(data);
      req.response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
      req.response.contentLength = z.length;
      req.response.add(z);
      await req.response.close();
      return;
    }
    if (range != null && !ignoreRange) {
      final m = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(range)!;
      start = int.parse(m.group(1)!);
      if (m.group(2)!.isNotEmpty) end = int.parse(m.group(2)!);
      if (start >= data.length) {
        req.response.statusCode = 416;
        await req.response.close();
        return;
      }
      if (end >= data.length) end = data.length - 1;
      req.response.statusCode = 206;
      req.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/${data.length}');
    }
    final body = data.sublist(start, end + 1);
    req.response.contentLength = body.length;
    final drop = dropOnceAfterBytes;
    if (drop != null && body.length > drop) {
      dropOnceAfterBytes = null;
      final socket = await req.response.detachSocket(writeHeaders: true);
      socket.add(body.sublist(0, drop));
      await socket.flush();
      socket.destroy();
      return;
    }
    req.response.add(body);
    await req.response.close();
  }
}
