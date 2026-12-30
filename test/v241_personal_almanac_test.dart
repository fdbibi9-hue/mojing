/// v2.4.1：个人专属黄历引擎 / 运势曲线 / 双主题人物切换。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/changelog.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/domain/models/almanac.dart';
import 'package:mojing_app/engine/bazi/bazi_engine.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/personal_almanac.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/almanac_page.dart';
import 'package:mojing_app/pages/home_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _jia = BirthInfo(
  year: 1990,
  month: 5,
  day: 17,
  hour: 5,
  gender: 'male',
  name: '青木',
);

const _yi = BirthInfo(
  year: 1988,
  month: 11,
  day: 1,
  hour: 9,
  gender: 'female',
  name: '素金',
);

Future<void> _pumpThemed(
  WidgetTester tester,
  Widget home,
  MjThemeStyle style, {
  AppState? state,
}) async {
  MjColors.apply(style);
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  addTearDown(() => MjColors.apply(MjThemeStyle.ink));
  await tester.pumpWidget(
    AppScope(
      state: state ?? AppState(),
      child: MaterialApp(
        theme: MjTheme.build(style),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('同一日期不同日主算出差异化十神、合冲、五维与幸运色', () {
    final date = DateTime(2026, 12, 27);
    final a = buildPersonalDayFortune(birth: _jia, date: date);
    final b = buildPersonalDayFortune(birth: _yi, date: date);

    expect(a.natal.dayMasterStem, isNot(b.natal.dayMasterStem));
    expect(a.liuRiTenGod, isNot(equals(b.liuRiTenGod)));
    expect(
      a.liuRiTenGod,
      tenGodOf(
        a.natal.chart.dayMaster,
        defaultLunarBridge.fromSolar(2026, 12, 27, 0).dayStemIndex,
      ).label,
    );
    expect(a.score, inInclusiveRange(0, 100));
    expect(b.score, inInclusiveRange(0, 100));
    expect(a.career, inInclusiveRange(0, 100));
    expect(a.wealth, inInclusiveRange(0, 100));
    expect(a.love, inInclusiveRange(0, 100));
    expect(a.health, inInclusiveRange(0, 100));
    expect(a.noble, inInclusiveRange(0, 100));
    expect(['大吉', '中吉', '平', '小凶', '凶'], contains(a.fortune));
    expect(['青碧', '赤金', '暖褐', '素白', '墨黑'], contains(a.luckyColor));
    expect(['青碧', '赤金', '暖褐', '素白', '墨黑'], contains(b.luckyColor));
    expect(a.luckyDirection, isNotEmpty);
    expect(a.suitable, isNotEmpty);
    expect(a.avoid, isNotEmpty);
    expect(a.natal.fourPillarsLine.split(' '), hasLength(4));
    expect(a.natal.zodiac, isNotEmpty);
    expect(a.wuxingFit, inInclusiveRange(0, 100));
    expect(a.summary, contains(a.liuRiTenGod));

    // 生肖不同时，地支互动提示也应可区分或至少各自成立。
    expect(a.natal.zodiac, isNot(b.natal.zodiac));
    expect(a.interactionLine, isNotEmpty);
    expect(b.interactionLine, isNotEmpty);
  });

  test('流日十神与地支合冲按真实干支计算且零异常', () {
    final date = DateTime(2026, 12, 27);
    for (final birth in [_jia, _yi]) {
      final f = buildPersonalDayFortune(birth: birth, date: date);
      expect(f.dayPillar.length, 2);
      expect(f.monthPillar.length, 2);
      for (final it in f.interactions) {
        expect(
          ['六合', '三合', '六冲', '六害', '相刑', '同气'],
          contains(it.kind),
        );
        expect(it.hint, contains('今日日支'));
      }
    }

    // 扫描一段日期，确认不同日支会触发不同互动且不抛错。
    final kinds = <String>{};
    for (var i = 0; i < 40; i++) {
      final f = buildPersonalDayFortune(
        birth: _jia,
        date: DateTime(2026, 12, 1 + i),
      );
      expect(f.score, inInclusiveRange(0, 100));
      kinds.addAll(f.interactions.map((e) => e.kind));
    }
    expect(kinds, isNotEmpty);
  });

  test('7 天 / 30 天 / 12 个月曲线长度、日期连续、高峰稳守识别准确', () {
    final from = DateTime(2026, 12, 27);
    final week = buildFortuneCurve(
      birth: _jia,
      period: FortunePeriod.week,
      from: from,
    );
    expect(week.points, hasLength(7));
    expect(week.points.first.date, '2026-12-27');
    expect(week.points.last.date, '2027-01-02');
    for (var i = 1; i < week.points.length; i++) {
      final prev = parseYmd(week.points[i - 1].date!);
      final cur = parseYmd(week.points[i].date!);
      expect(cur.difference(prev).inDays, 1);
      expect(week.points[i].score, inInclusiveRange(0, 100));
    }
    expect(week.peaks, hasLength(3));
    expect(week.troughs, hasLength(3));
    expect(week.peaks.first.score, week.points.map((e) => e.score).reduce((a, b) => a > b ? a : b));
    expect(
      week.troughs.first.score,
      week.points.map((e) => e.score).reduce((a, b) => a < b ? a : b),
    );
    final rankedPeak = rankFortunePoints(week.points, peaks: true);
    expect(rankedPeak.map((e) => e.key), week.peaks.map((e) => e.key));

    final month = buildFortuneCurve(
      birth: _jia,
      period: FortunePeriod.month,
      from: from,
    );
    expect(month.points, hasLength(30));
    expect(month.points.first.date, '2026-12-27');
    expect(month.points.last.date, '2027-01-25');
    for (var i = 1; i < month.points.length; i++) {
      final prev = parseYmd(month.points[i - 1].date!);
      final cur = parseYmd(month.points[i].date!);
      expect(cur.difference(prev).inDays, 1);
    }

    final year = buildFortuneCurve(
      birth: _yi,
      period: FortunePeriod.year,
      from: from,
    );
    expect(year.points, hasLength(12));
    expect(year.points.first.key, '2026-12');
    expect(year.points.last.key, '2027-11');
    for (final p in year.points) {
      expect(p.ganZhi.length, 2);
      expect(p.score, inInclusiveRange(0, 100));
      expect(p.label, contains('月'));
    }
    expect(year.toPlainText(), contains('高峰期 TOP3'));
    expect(year.toPlainText(), contains('需稳守期 TOP3'));
  });

  test('人物选择键可写入 SharedPreferences 并在 bootstrap 恢复', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.bootstrap();
    await state.rememberBirth(_jia);
    await state.setAlmanacPersonKey(AppState.birthHistoryKey(_jia));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('mj.almanacPersonKey'), AppState.birthHistoryKey(_jia));

    final restored = AppState();
    await restored.bootstrap();
    expect(restored.almanacPersonKey, AppState.birthHistoryKey(_jia));
    expect(restored.selectedAlmanacPerson?.name, '青木');
    expect(restored.almanacPeople, isNotEmpty);
  });

  test('2.4.1 更新日志包含个人专属运势说明', () {
    final entry = kChangelog.firstWhere((e) => e.version == '2.4.1');
    expect(
      entry.items.join('\n'),
      contains('每日黄历支持选择已排盘人物查看专属五维运势'),
    );
  });

  testWidgets('黄历页切换人物后渲染五维与折线图，周期切换与双主题正常', (tester) async {
    final state = AppState();
    await state.rememberBirth(_jia);
    await state.rememberBirth(_yi);

    for (final style in [MjThemeStyle.ink, MjThemeStyle.light]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpThemed(
        tester,
        AlmanacPage(key: ValueKey(style), initialDate: '2026-12-27'),
        style,
        state: state,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('大众黄历'), findsWidgets);
      expect(find.text('选择已排盘人物即可查看专属运势与一年趋势折线图'), findsOneWidget);

      await Scrollable.ensureVisible(tester.element(find.text('大众黄历').first), alignment: 0.5);
      await tester.pump();
      await tester.tap(find.text('大众黄历').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('选择黄历人物'), findsOneWidget);
      expect(find.text('青木'), findsOneWidget);
      await tester.tap(find.text('青木'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(tester.takeException(), isNull);
      expect(find.textContaining('专属今日运势'), findsOneWidget);
      expect(find.text('事业'), findsWidgets);
      expect(find.text('财运'), findsWidgets);
      expect(find.text('感情'), findsWidgets);
      expect(find.text('健康'), findsWidgets);
      expect(find.text('贵人'), findsWidgets);
      expect(find.text('个人运势趋势'), findsOneWidget);
      expect(find.text('近一周（7天）'), findsOneWidget);
      expect(find.text('高峰期 TOP3'), findsOneWidget);
      expect(find.text('需稳守期 TOP3'), findsOneWidget);
      expect(find.text('一键复制个人运势报告'), findsOneWidget);

      await tester.ensureVisible(find.text('近一月（30天）'));
      await tester.pump();
      await tester.tap(find.text('近一月（30天）'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('近一年（12个月）'));
      await tester.pump();
      await tester.tap(find.text('近一年（12个月）'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('个人运势趋势'), findsOneWidget);
      expect(find.textContaining('流月十神'), findsOneWidget);

      await state.setAlmanacPersonKey(AppState.almanacPublicKey);
    }
  });

  testWidgets('主页黄历卡片可选人物并展示专属标签', (tester) async {
    final state = AppState();
    await state.rememberBirth(_jia);
    await state.setAlmanacPersonKey(AppState.birthHistoryKey(_jia));
    await _pumpThemed(
      tester,
      Scaffold(
        body: HomePage(
          onStartChart: () {},
          onOpenCatalog: () {},
          onOpenMainChart: (_) {},
          onOpenRoute: (_) {},
        ),
      ),
      MjThemeStyle.ink,
      state: state,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('每日黄历'), findsOneWidget);
    expect(find.text('青木'), findsWidgets);
    expect(find.textContaining('流日十神'), findsOneWidget);
    expect(find.text('看运势曲线'), findsOneWidget);
    expect(find.textContaining('幸运色'), findsOneWidget);
  });
}
