/// 人生五问的回归测试。
///
/// 锁死三件事：
///   1. 五个入口对同一份出生资料都能出报告，不抛异常；
///   2. 各问的关键结构齐备（天赋 5 条以内能力簇、体检 4 维、关系 3 窗口、
///      剧场 3 幕、旺运 8 方位）；
///   3. 分数落在 0–100，方位吉凶各 4 个（八宅结构断言：东四/西四各四吉）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/engine/bazi/bazi_engine.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/synthesis.dart';
import 'package:mojing_app/engine/types.dart';

const _birth = BirthInfo(
  year: 1990,
  month: 5,
  day: 17,
  hour: 5,
  gender: 'male',
);

void main() {
  final lunar = const LunarBridgeImpl();
  final ziwei = generateChart(
    _birth,
    lunar: lunar,
    now: DateTime(2026, 12, 13),
  );
  final bazi = BaziEngine.build(
    _birth,
    lunar: lunar,
    now: DateTime(2026, 12, 13),
  );

  SynthesisReport build(SynthKind k) =>
      buildSynthesis(kind: k, ziwei: ziwei, bazi: bazi);

  test('五个入口都能出报告', () {
    for (final k in SynthKind.values) {
      final r = build(k);
      expect(r.title.isNotEmpty, isTrue, reason: '${k.slug} 缺标题');
      expect(r.summary.isNotEmpty, isTrue, reason: '${k.slug} 缺摘要');
      expect(r.caveat.isNotEmpty, isTrue, reason: '${k.slug} 缺免责声明');
      expect(r.basis.isNotEmpty, isTrue, reason: '${k.slug} 缺推导依据');
    }
  });

  test('天赋脑图：能力簇与证据', () {
    final r = build(SynthKind.talent);
    expect(r.facets, isNotEmpty);
    expect(r.facets.length, lessThanOrEqualTo(5));
    for (final f in r.facets) {
      expect(f.score, inInclusiveRange(0, 100));
      expect(f.evidence.isNotEmpty, isTrue, reason: '${f.label} 没写证据');
    }
    expect(r.blocks, isNotEmpty);
  });

  test('命理体检：四维齐全', () {
    final r = build(SynthKind.checkup);
    expect(r.facets.length, 4);
    expect(r.facets.map((f) => f.label).toList(), ['健康', '关系', '事业', '财务']);
    for (final f in r.facets) {
      expect(f.score, inInclusiveRange(0, 100));
    }
  });

  test('命定三人：三个窗口按年龄升序', () {
    final r = build(SynthKind.encounters);
    expect(r.chapters.length, 3);
    // range 形如「23–32 岁」
    final ages = r.chapters
        .map((c) => int.parse(c.range.split('–').first))
        .toList();
    final sorted = [...ages]..sort();
    expect(ages, sorted, reason: '窗口必须按年龄升序');
    for (final c in r.chapters) {
      expect(c.body.isNotEmpty, isTrue);
      expect(c.weight, inInclusiveRange(0, 100));
    }
  });

  test('前世剧场：三幕且明确是虚构', () {
    final r = build(SynthKind.theatre);
    expect(r.chapters.length, 3);
    expect(r.chapters.map((c) => c.no).toList(), ['第一幕', '第二幕', '第三幕']);
    expect(r.caveat.contains('不构成'), isTrue);
    for (final c in r.chapters) {
      expect(c.body.length, greaterThan(20));
    }
  });

  test('旺运地图：八方位、四吉四凶', () {
    final r = build(SynthKind.atlas);
    expect(r.directions.length, 8);
    final good = r.directions.where((d) => d.auspicious).length;
    expect(good, 4, reason: '八宅四吉四凶，吉方必须正好 4 个');
    // 洛书九宫：八个方位各占一格，且不重复
    final cells = r.directions.map((d) => '${d.cell.row},${d.cell.col}').toSet();
    expect(cells.length, 8);
    expect(cells.contains('1,1'), isFalse, reason: '中宫不该有方位');
    for (final d in r.directions) {
      expect(d.score, inInclusiveRange(0, 100));
      expect(d.usage.isNotEmpty, isTrue);
    }
    expect(r.facets.first.label, '命卦');
  });

  test('命卦边界：余 5 男寄坤、女寄艮', () {
    // 1990 男：100−90=10，余 1 → 坎；女：90−4=86，余 5 → 艮
    final male = _mingGuaOf(const BirthInfo(
      year: 1990,
      month: 6,
      day: 1,
      hour: 5,
      gender: 'male',
    ));
    final female = _mingGuaOf(const BirthInfo(
      year: 1990,
      month: 6,
      day: 1,
      hour: 5,
      gender: 'female',
    ));
    expect(male, '坎');
    expect(female, '艮');
  });
}

/// 从旺运报告里读出命卦（报告第一根分数条的证据里带「余数…对应X」）。
String _mingGuaOf(BirthInfo b) {
  final lunar = const LunarBridgeImpl();
  final chart = generateChart(b, lunar: lunar, now: DateTime(2026, 12, 13));
  final r = buildSynthesis(kind: SynthKind.atlas, ziwei: chart);
  // grade 形如「坎命 · 东四命」
  return r.facets.first.grade.split('命').first;
}
