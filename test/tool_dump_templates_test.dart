import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/local_templates.dart';
import 'package:mojing_app/engine/bazi/bazi_engine.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/engine/vedic/vedic_engine.dart';

/// 工具：把三篇本地模板导出成热更资源包里的 local_templates.json。
/// （平时 skip；导出资源包时用 `flutter test --dart-define` 或改 skip 手动跑。）
void main() {
  test('dump local_templates.json for hot resource pack', () {
    const birth = BirthInfo(
        year: 1990, month: 5, day: 20, hour: 8, gender: 'male', longitude: 116.4);
    final now = DateTime(2026, 12, 15);
    final z = generateChart(birth, lunar: const LunarBridgeImpl(), now: now);
    final b = BaziEngine.build(birth, lunar: const LunarBridgeImpl(), now: now);
    final v = VedicEngine.build(birth,
        now: now, latitude: 39.9, longitude: 116.4);
    final out = {
      'version': 1,
      'localTemplates': {
        'ziwei': ziweiLocalText(z),
        'bazi': baziLocalText(b),
        'vedic': vedicLocalText(v),
      },
    };
    final dir = Directory('build/dump')..createSync(recursive: true);
    final f = File('${dir.path}/local_templates.json');
    f.writeAsStringSync(jsonEncode(out));
    // ignore: avoid_print
    print('WROTE ${f.path} ${f.lengthSync()}');
  });
}
