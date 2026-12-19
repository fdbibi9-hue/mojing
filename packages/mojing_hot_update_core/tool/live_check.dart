// Live check against production: fetch https://your-server.example/res/v2/manifest.json,
// download + verify + stage + switch with the real Rust library into a temp dir.
// dart run tool/live_check.dart   (MOJING_FFI_LIB must point to mojing_ffi.dll)
import 'dart:io';

import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';

Future<void> main() async {
  final tmp = await Directory.systemTemp.createTemp('mj_live_');
  final m = UpdateManager(
    config: UpdateConfig(
      manifestUrl: Uri.parse('https://your-server.example/res/v2/manifest.json'),
      appVersion: '1.7.11',
      builtInResourceVersion: '0',
      platform: 'live-check',
    ),
    rust: FfiRustCore.load(libraryPath: Platform.environment['MOJING_FFI_LIB']),
    store: UpdateStore(MemoryKeyValueStore()),
    paths: UpdatePaths(tmp),
    log: UpdateLogger(Directory('${tmp.path}/logs'), minLevel: LogLevel.debug),
  );
  m.stream.listen((s) => stdout.writeln('phase=${s.phase.name} ${s.received}/${s.total} ${s.error ?? ''}'));
  print('init active=${await m.init()}');
  final d = await m.check(manual: true);
  print('decision=${d?.type} plan=${d?.plan?.toJson()}');
  if (d?.plan != null) print('apply=${await m.apply(d!.plan!)}');
  final info = await m.info();
  print('active=${info.version} files=${info.fileCount} size=${info.totalSize}');
  for (final f in Directory('${tmp.path}/mojing_res/hot/active').listSync()) {
    print('  ${f.uri.pathSegments.last} ${(f as File).lengthSync()}');
  }
  final again = await m.check();
  print('second check=${again?.type}');
  await m.log.flush();
  await tmp.delete(recursive: true);
  exit(0);
}
