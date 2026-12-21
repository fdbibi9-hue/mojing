/// 核心热更文本契约：design/data 不再依赖 update，由更新层注入目录读取器。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/core/hot_text.dart';

void main() {
  test('readHotText 读取注入的热更目录，未注入时回退内置资源而不抛错', () async {
    final tmp = await Directory.systemTemp.createTemp('mj_hot_text_');
    try {
      File('${tmp.path}/tokens.json').writeAsStringSync('{"v":1}');
      registerHotResourceDirProvider(() async => tmp);
      expect(await readHotText('tokens.json'), '{"v":1}');
      expect(await readHotText('missing-file.json'), isNull);
    } finally {
      registerHotResourceDirProvider(() async => null);
      await tmp.delete(recursive: true);
    }
  });
}
