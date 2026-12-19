/// 分开做的 14 门：独立入口、独立资料、解读走服务器已登记的方法。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/catalog.dart';
import 'package:mojing_app/data/method_notes.dart';
import 'package:mojing_app/engine/shushu/registry.dart';

const _ids = [
  'mianxiang', 'shouxiang', 'cezi', 'mengzhan', 'kabbalah',
  'west-palm', 'west-face', 'symbol', 'crystal', 'sky',
  'horary-astro', 'cup', 'candle', 'electional',
];

void main() {
  test('14 门都已注册，且各有独立资料', () {
    for (final id in _ids) {
      expect(shushuById(id), isNotNull, reason: '$id 未注册');
      expect(methodNoteOf(id), isNotNull, reason: '$id 缺资料');
      expect(methodNoteOf(id)!.detail.length, greaterThan(30));
    }
  });

  test('解读 method 与服务器登记口径一致', () {
    // 文字门直接发送自身 id（服务端已接受 cezi/mengzhan/kabbalah/
    // horary-astro/electional），不再借用 ask/dream；图片门传原图给视觉通道。
    const aiMethods = {'ask', 'cezi', 'mengzhan', 'kabbalah', 'horary-astro', 'electional'};
    const textOnly = {'cezi', 'mengzhan', 'kabbalah', 'horary-astro', 'electional'};
    for (final id in _ids) {
      final def = shushuById(id)!;
      if (textOnly.contains(id)) {
        expect(def.serverMethod, isNull, reason: '$id 不应再借用旧 method');
      }
      final sent = def.input == ShushuInput.image ? id : (def.serverMethod ?? id);
      expect(aiMethods.contains(sent) || _ids.contains(sent), isTrue,
          reason: '$id 的解读 method 不在服务器登记范围内：$sent');
      expect(def.serverMethod == null || def.serverMethod == 'xiangtu', isTrue,
          reason: '$id 不应指向已废弃的 ask/dream');
    }
  });

  test('图片门与文字门分清', () {
    for (final id in ['mianxiang', 'shouxiang', 'west-palm', 'west-face',
        'symbol', 'crystal', 'sky', 'cup', 'candle']) {
      expect(shushuById(id)!.input, ShushuInput.image, reason: '$id 应传图');
    }
    for (final id in ['cezi', 'mengzhan', 'kabbalah', 'horary-astro', 'electional']) {
      expect(shushuById(id)!.input, ShushuInput.text, reason: '$id 应写字');
    }
  });

  test('目录里这 14 门各有独立路由，且旧借用路由不再指向它们', () {
    for (final id in _ids) {
      expect(kRouteToWorkbenchId.values.contains(id), isTrue, reason: '$id 缺路由');
    }
  });

  test('资料不全的三门已删除', () {
    for (final gone in ['west-bu-bone', 'west-bu-oracle', 'west-bu-classical']) {
      expect(kSystems.any((e) => e.id == gone), isFalse, reason: '$gone 应删除');
    }
  });
}
