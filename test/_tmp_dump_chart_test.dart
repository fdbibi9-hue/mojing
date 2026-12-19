import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/types.dart';

void main() {
  test('dump chart json for heming billing test', () {
    final birth = BirthInfo(
      year: 1990,
      month: 5,
      day: 20,
      hour: 8,
      gender: 'male',
      longitude: 116.4,
    );
    final chart = generateChart(
      birth,
      lunar: const LunarBridgeImpl(),
      now: DateTime(2026, 12, 15),
    );
    final dir = Directory('build/dump')..createSync(recursive: true);
    final out = '${dir.path}/chart_sample.json';
    File(out).writeAsStringSync(jsonEncode(chart.toJson()));
    // ignore: avoid_print
    print('WROTE $out ${File(out).lengthSync()} bytes');
  });
}
