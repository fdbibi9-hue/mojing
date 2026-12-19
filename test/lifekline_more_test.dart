/// K 线 10 命类：每门都能出 100 年 OHLC，且每点都带可解释的标签与说明。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/engine/lifekline.dart';
import 'package:mojing_app/engine/lifekline_more.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/types.dart';

const _birth = BirthInfo(
  year: 1990,
  month: 6,
  day: 15,
  hour: 6,
  gender: 'male',
);

void _check(LifeKLineData d, KLineSystem system) {
  expect(d.system, system);
  expect(d.points.length, 100);
  for (final p in d.points) {
    expect(p.high, greaterThanOrEqualTo(p.low));
    expect(p.high, greaterThanOrEqualTo(p.close));
    expect(p.low, lessThanOrEqualTo(p.close));
    expect(p.close, inInclusiveRange(15, 95));
    expect(p.tag.trim(), isNotEmpty, reason: '${system.name} 缺年度标签');
    expect(p.note.trim(), isNotEmpty, reason: '${system.name} 缺年度解释');
  }
  expect(d.method.trim(), isNotEmpty);
  expect(d.summary.trim(), isNotEmpty);
}

void main() {
  test('枚举共 10 个命类', () {
    expect(KLineSystem.values.length, 10);
  });

  test('五运六气：岁运与日主关系写进解释', () {
    final d = buildWuyunLifeKLine(_birth, defaultLunarBridge);
    _check(d, KLineSystem.wuyun);
    expect(d.points.first.note, contains('司天'));
    expect(d.points.first.tag, contains('运'));
  });

  test('皇极经世：世卦写进解释', () {
    final d = buildHuangjiLifeKLine(_birth, defaultLunarBridge);
    _check(d, KLineSystem.huangji);
    expect(d.points.first.note, contains('世'));
    expect(d.points.first.tag, contains('卦'));
  });

  test('达摩一掌经：每宫十年，天星写进解释', () {
    final d = buildYiZhangLifeKLine(_birth, defaultLunarBridge);
    _check(d, KLineSystem.yizhang);
    expect(d.points.first.note, contains('岁'));
    // 第 11 年应换宫
    expect(d.points[10].tag, isNot(equals(d.points[0].tag)));
  });

  test('数灵学：流年数 1–9 / 11 / 22 / 33', () {
    final d = buildNumerologyLifeKLine(_birth);
    _check(d, KLineSystem.numerology);
    final nums = d.points.map((p) => p.tag.replaceAll('流年数 ', '')).toSet();
    for (final n in nums) {
      expect([1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 22, 33].contains(int.parse(n)), isTrue);
    }
  });

  test('河洛理数：本命卦写进解释', () {
    final d = buildHeluoLifeKLine(_birth, defaultLunarBridge);
    _check(d, KLineSystem.heluo);
    expect(d.points.first.note, contains('本命卦'));
  });

  test('西洋占星：木星土星相位写进解释', () {
    final d = buildWesternLifeKLine(_birth);
    _check(d, KLineSystem.western);
    expect(d.points.first.note, contains('木星'));
    expect(d.points.first.note, contains('土星'));
  });

  test('七政四余：宿与命度相位写进解释', () {
    final d = buildQizhengLifeKLine(_birth);
    _check(d, KLineSystem.qizheng);
    expect(d.points.first.note, contains('宿'));
    expect(d.points.first.tag, contains('宿'));
  });

  test('紫微流年命宫：2026 丙午年落在午宫', () {
    final chart = generateChart(
      _birth,
      lunar: defaultLunarBridge,
      now: DateTime.utc(2026, 12, 19),
    );
    final d = buildZiweiLifeKLine(chart);
    _check(d, KLineSystem.ziwei);
    final p2026 = d.points.firstWhere((p) => p.year == 2026);
    // 2026 丙午年，流年命宫落在午宫（地支索引 6），即该宫在本命盘中的宫名。
    final wuPalace = chart.palaces.firstWhere((p) => p.branch == 6);
    expect(p2026.note, contains('流年命宫在${wuPalace.name}'));
  });

  test('皇极经世：元会运世四级单位齐全', () {
    final d = buildHuangjiLifeKLine(_birth, defaultLunarBridge);
    expect(d.points.first.note, contains('元'));
    expect(d.points.first.note, contains('会'));
    expect(d.points.first.note, contains('运'));
    expect(d.points.first.note, contains('世'));
  });

  test('西洋占星 / 七政四余：出生时刻口径写明原始钟点与 UTC+8', () {
    final w = buildWesternLifeKLine(_birth);
    final q = buildQizhengLifeKLine(_birth);
    expect(w.method, contains('UTC+8'));
    expect(q.method, contains('UTC+8'));
    expect(w.method, contains('土星合'));
    expect(q.method, contains('计都'));
  });

  test('同一出生资料各门结果不同（不是同一套数）', () {
    final a = buildWuyunLifeKLine(_birth, defaultLunarBridge);
    final b = buildHuangjiLifeKLine(_birth, defaultLunarBridge);
    final c = buildNumerologyLifeKLine(_birth);
    expect(a.points.map((p) => p.close).toList(),
        isNot(b.points.map((p) => p.close).toList()));
    expect(b.points.map((p) => p.close).toList(),
        isNot(c.points.map((p) => p.close).toList()));
  });
}
