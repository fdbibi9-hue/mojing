import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/local_templates.dart';
import 'package:mojing_app/engine/bazi/bazi_engine.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/engine/vedic/vedic_engine.dart';

void main() {
  test('本地模板每篇 >= 1000 字', () {
    const birth = BirthInfo(
      year: 1990,
      month: 5,
      day: 20,
      hour: 8,
      gender: 'male',
      longitude: 116.4,
    );
    final now = DateTime(2026, 12, 15);

    final z = generateChart(birth, lunar: const LunarBridgeImpl(), now: now);
    final zt = ziweiLocalText(z);
    // ignore: avoid_print
    print('ziwei local length: ${zt.length}');
    expect(zt.length, greaterThanOrEqualTo(1000));

    final b = BaziEngine.build(birth, lunar: const LunarBridgeImpl(), now: now);
    final bt = baziLocalText(b);
    // ignore: avoid_print
    print('bazi local length: ${bt.length}');
    expect(bt.length, greaterThanOrEqualTo(1000));

    final v = VedicEngine.build(birth,
        now: now, latitude: 39.9, longitude: 116.4);
    final vt = vedicLocalText(v);
    // ignore: avoid_print
    print('vedic local length: ${vt.length}');
    expect(vt.length, greaterThanOrEqualTo(1000));
  });
}
