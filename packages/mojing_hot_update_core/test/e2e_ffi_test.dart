// End-to-end test: real Rust FFI library + real packaging CLI + local HTTP server.
//
// Requires (otherwise skipped):
//   MOJING_FFI_LIB = path to mojing_ffi.dll / libmojing_ffi.so / libmojing_ffi.dylib
//   MOJING_CLI     = path to mojing-res(.exe)
// See scripts/run_tests.ps1 / scripts/run_tests.sh.
import 'dart:io';
import 'dart:math';

import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';
import 'package:test/test.dart';

import 'support/test_server.dart';

final _lib = Platform.environment['MOJING_FFI_LIB'];
final _cli = Platform.environment['MOJING_CLI'];

void main() {
  final skip = (_lib == null || _cli == null) ? 'MOJING_FFI_LIB / MOJING_CLI not set' : null;

  late Directory tmp;
  late Directory src;
  late Directory pub;
  late TestFileServer server;
  late UpdateManager manager;
  late FixedNetworkInfo net;
  late MemoryKeyValueStore kv;
  late List<UpdatePhase> phases;

  Future<void> cli(List<String> args) async {
    final r = await Process.run(_cli!, args);
    if (r.exitCode != 0) fail('mojing-res ${args.join(' ')} failed: ${r.stderr}\n${r.stdout}');
  }

  Future<void> packVersion(String v, Map<String, String> files) async {
    for (final e in files.entries) {
      final f = File('${src.path}/${e.key}');
      await f.parent.create(recursive: true);
      await f.writeAsString(e.value);
    }
    await cli([
      'pack', '--src', src.path, '--version', v, '--out', pub.path,
      '--base-url', server.base.toString(), '--min-app', '1.7.10', '--rollout', '100',
      '--note', 'zh-CN=测试 $v',
    ]);
  }

  UpdateManager build() {
    final m = UpdateManager(
      config: UpdateConfig(
        manifestUrl: server.base.resolve('/manifest.json'),
        appVersion: '1.7.10',
        builtInResourceVersion: '2026.12.17.1',
        platform: 'test',
        allowHttp: true,
        minCheckInterval: Duration.zero,
      ),
      rust: FfiRustCore.load(libraryPath: _lib),
      store: UpdateStore(kv),
      paths: UpdatePaths(Directory('${tmp.path}/app')),
      log: UpdateLogger(Directory('${tmp.path}/app/mojing_res/logs'), minLevel: LogLevel.debug),
      network: net,
      downloader: ResumableDownloader(chunkSize: 16 * 1024, maxRetries: 2),
    );
    m.stream.listen((s) => phases.add(s.phase));
    return m;
  }

  String readActive(String rel) => File('${tmp.path}/app/mojing_res/hot/active/$rel').readAsStringSync();

  setUp(() async {
    if (skip != null) return;
    tmp = await Directory.systemTemp.createTemp('mj_e2e_');
    src = await Directory('${tmp.path}/src').create();
    pub = await Directory('${tmp.path}/pub').create();
    server = TestFileServer(pub);
    await server.start();
    net = FixedNetworkInfo(NetworkType.wifi);
    kv = MemoryKeyValueStore();
    phases = [];
    manager = build();
    expect(await manager.init(), isNull);
  });

  tearDown(() async {
    if (skip != null) return;
    await manager.log.flush();
    await server.stop();
    await tmp.delete(recursive: true);
  });

  test('full update, then diff update, then tamper, withdraw and rollback', () async {
    final bigText = List.generate(4000, (i) => 'entry $i: 紫微 斗数 资料').join('\n');
    await packVersion('2026.12.18.1', {'cfg/terms.json': '{"v":1}', 'text/big.txt': bigText, 'img/a.png': 'PNG1'});

    // 1. full package
    final d1 = await manager.check(manual: true);
    expect(d1!.plan!.kind, UpdateKind.full);
    expect(await manager.apply(d1.plan!), isTrue, reason: '${manager.snapshot.error}');
    expect(readActive('cfg/terms.json'), '{"v":1}');
    expect(phases, containsAllInOrder([
      UpdatePhase.checking, UpdatePhase.available, UpdatePhase.downloading, UpdatePhase.verifying,
      UpdatePhase.extracting, UpdatePhase.switching, UpdatePhase.success,
    ]));

    // 2. diff package (+ network drop during download => resumed)
    await packVersion('2026.12.19.1', {
      'cfg/terms.json': '{"v":2}',
      'text/big.txt': bigText.replaceFirst('entry 7:', 'ENTRY 7:'),
    });
    phases.clear();
    final d2 = await manager.check();
    expect(d2!.plan!.kind, UpdateKind.patch);
    server.dropOnceAfterBytes = 100;
    expect(await manager.apply(d2.plan!), isTrue, reason: '${manager.snapshot.error}');
    expect(phases, contains(UpdatePhase.patching));
    expect(readActive('cfg/terms.json'), '{"v":2}');
    expect(readActive('text/big.txt'), contains('ENTRY 7:'));
    expect((await manager.info()).backups.first.version, '2026.12.18.1');

    // 3. tampered package on the CDN => hash mismatch, active untouched
    await packVersion('2026.12.20.1', {'cfg/terms.json': '{"v":3}'});
    for (final f in pub.listSync(recursive: true).whereType<File>()) {
      if (f.path.contains('2026.12.20.1')) {
        final bytes = f.readAsBytesSync();
        bytes[bytes.length ~/ 2] ^= 0xff;
        server.overrides['packages/${f.uri.pathSegments.last}'] = bytes;
      }
    }
    final d3 = await manager.check();
    expect(await manager.apply(d3!.plan!), isFalse);
    expect(manager.snapshot.error!.kind, isIn([UpdateErrorKind.hashMismatch, UpdateErrorKind.patchFailed]));
    expect(readActive('cfg/terms.json'), '{"v":2}');
    expect(manager.hasPendingTask, isFalse);
    server.overrides.clear();

    // 4. withdraw 2026.12.19.1 and 2026.12.20.1 => client rolls back to 2026.12.18.1
    await cli(['disable', '--out', pub.path, '--version', '2026.12.20.1']);
    await cli(['disable', '--out', pub.path, '--version', '2026.12.19.1']);
    final d4 = await manager.check();
    expect(d4!.type, DecisionType.upToDate);
    expect(readActive('cfg/terms.json'), '{"v":1}');
    expect(kv.getString('mj.hu.activeVersion'), '2026.12.18.1');
  }, skip: skip);

  test('cellular blocked unless allowed, resume after app restart', () async {
    final rnd = Random(42);
    await packVersion('2026.12.18.1', {
      'a.json': String.fromCharCodes(List.generate(60000, (_) => 33 + rnd.nextInt(90))),
    });
    net.type = NetworkType.cellular;
    final d = await manager.check();
    expect(await manager.apply(d!.plan!), isFalse);
    expect(manager.snapshot.error!.kind, UpdateErrorKind.cellularNotAllowed);

    // start on wifi, cancel midway (simulates kill), new manager resumes from .part
    net.type = NetworkType.wifi;
    final sub = manager.stream.listen((s) {
      if (s.phase == UpdatePhase.downloading && s.received > 20000) manager.cancel();
    });
    expect(await manager.apply(d.plan!), isFalse);
    await sub.cancel();
    expect(manager.snapshot.error!.kind, UpdateErrorKind.cancelled);
    expect(manager.hasPendingTask, isTrue);

    manager = build();
    await manager.init();
    await manager.silentLaunchCheck(ignoreThrottle: true);
    expect(manager.snapshot.phase, UpdatePhase.success, reason: '${manager.snapshot.error}');
    expect(manager.hasPendingTask, isFalse);
  }, skip: skip);

  test('crash guard rolls back hot resources after repeated unhealthy boots', () async {
    await packVersion('2026.12.18.1', {'a.json': '1'});
    final d = await manager.check();
    expect(await manager.apply(d!.plan!), isTrue);
    // boots without markLaunchHealthy()
    for (var i = 0; i < 3; i++) {
      manager = build();
      await manager.init();
    }
    expect(await manager.init(), isNull);
    expect(kv.getString('mj.hu.activeVersion'), isNull);
  }, skip: skip);

  test('stale hot resources are dropped when built-in is newer', () async {
    await packVersion('2026.12.18.1', {'a.json': '1'});
    final d = await manager.check();
    expect(await manager.apply(d!.plan!), isTrue);
    final upgraded = UpdateManager(
      config: UpdateConfig(
        manifestUrl: server.base.resolve('/manifest.json'),
        appVersion: '1.8.0',
        builtInResourceVersion: '2026.12.18.1',
        platform: 'test',
        allowHttp: true,
      ),
      rust: FfiRustCore.load(libraryPath: _lib),
      store: UpdateStore(kv),
      paths: UpdatePaths(Directory('${tmp.path}/app')),
      log: UpdateLogger(Directory('${tmp.path}/app/mojing_res/logs')),
    );
    expect(await upgraded.init(), isNull);
  }, skip: skip);
}
