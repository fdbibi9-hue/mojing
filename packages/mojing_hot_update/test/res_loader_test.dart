import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_hot_update/mojing_hot_update.dart';

class _FakeBundle extends CachingAssetBundle {
  final Map<String, String> files;
  _FakeBundle(this.files);

  @override
  Future<ByteData> load(String key) async {
    final s = files[key];
    if (s == null) throw FlutterError('asset not found: $key');
    final bytes = Uint8List.fromList(utf8.encode(s));
    return ByteData.view(bytes.buffer);
  }
}

void main() {
  late Directory tmp;
  final loader = ResLoader.instance;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('mj_res_');
    loader.configure(
      activeDir: tmp.path,
      assetPrefix: 'assets/res/',
      bundle: _FakeBundle({
        'assets/res/cfg/a.json': '{"from":"builtin"}',
        'assets/res/cfg/b.json': '{"from":"builtin-b"}',
        'assets/res/_index.json': '{"version":"2026.12.17.1"}',
      }),
    );
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('hot file wins over built-in', () async {
    File('${tmp.path}/cfg/a.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"from":"hot"}');
    expect((await loader.loadJson('cfg/a.json') as Map)['from'], 'hot');
    expect(loader.sourceOf('cfg/a.json'), ResSource.hot);
  });

  test('missing hot file falls back to built-in', () async {
    expect((await loader.loadJson('cfg/b.json') as Map)['from'], 'builtin-b');
    expect(loader.sourceOf('cfg/b.json'), ResSource.builtIn);
  });

  test('corrupted hot json falls back to built-in and reports', () async {
    final errors = <String>[];
    loader.configure(activeDir: tmp.path, onHotError: (rel, _) => errors.add(rel));
    File('${tmp.path}/cfg/a.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{broken');
    expect((await loader.loadJson('cfg/a.json') as Map)['from'], 'builtin');
    expect(errors, ['cfg/a.json']);
  });

  test('path traversal never reads outside active dir', () async {
    expect(loader.hotPath('../secret.json'), isNull);
    expect(loader.hotPath('/etc/passwd'), isNull);
  });

  test('no active dir => built-in only; switchActive clears cache', () async {
    File('${tmp.path}/cfg/a.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"from":"hot"}');
    expect((await loader.loadJson('cfg/a.json') as Map)['from'], 'hot');
    final gen = loader.generation.value;
    loader.switchActive(null);
    expect(loader.generation.value, gen + 1);
    expect((await loader.loadJson('cfg/a.json') as Map)['from'], 'builtin');
    expect(await loader.readBuiltInVersion(), '2026.12.17.1');
  });
}
