/// v2.4.1：每日黄历解析 / 离线推演 / 择吉日 / 灵签 / 双主题渲染。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/daily_lots.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/domain/models/almanac.dart';
import 'package:mojing_app/engine/almanac_offline.dart';
import 'package:mojing_app/pages/almanac_page.dart';
import 'package:mojing_app/pages/daily_lot_page.dart';
import 'package:mojing_app/pages/home_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _serverJson = {
  'date': '2026-12-27',
  'weekday': '星期日',
  'lunarDate': '丙午年 冬月十九',
  'lunarMonthDay': '冬月十九',
  'zodiac': '马',
  'yearPillar': '丙午',
  'monthPillar': '庚子',
  'dayPillar': '乙亥',
  'solarTerm': {
    'current': '',
    'next': {'name': '小寒', 'date': '2027-01-05'},
  },
  'dayFortune': '凶',
  'fortuneScore': 28,
  'fortuneSummary': '今日朱雀黑道值日，建除为「闭」日，忌动大事，宜修身养性、复盘整理，静待吉日。',
  'suitable': ['入宅', '移徙', '出行', '进人口', '修造', '动土'],
  'avoid': ['嫁娶', '开市', '安床', '栽种', '安葬', '祈福'],
  'zhiShen': '朱雀（黑道·凶）',
  'zhiShenName': '朱雀',
  'zhiShenType': '黑道',
  'jianChu': '闭',
  'xiu': '昴日鸡（凶）',
  'naYin': '山头火',
  'chongSha': '冲(己巳)蛇 煞西',
  'pengZu': '乙不栽植千株不长 亥不嫁娶不利新郎',
  'taiShen': '碓磨床 外西南',
  'jiShen': ['四相', '王日'],
  'xiongSha': ['游祸', '血支', '重日', '朱雀'],
  'directions': {
    'xi': '西北',
    'fu': '西南',
    'cai': '东北',
    'yangGui': '西南',
    'yinGui': '正北',
  },
  'hours': [
    {
      'name': '子时',
      'zhi': '子',
      'range': '23:00-01:00',
      'ganZhi': '丙子',
      'luck': '凶',
      'tianShen': '白虎',
      'tianShenType': '黑道',
      'chongSha': '冲(庚午)马 煞南',
      'suitable': ['祭祀', '祈福'],
      'avoid': ['上梁'],
    },
  ],
  'festivals': <String>[],
  'updatedAt': '2026-12-27T05:40:33.868Z',
};

Future<void> _pumpThemed(
  WidgetTester tester,
  Widget home,
  MjThemeStyle style,
) async {
  MjColors.apply(style);
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  addTearDown(() => MjColors.apply(MjThemeStyle.ink));
  await tester.pumpWidget(
    AppScope(
      state: AppState(),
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

  test('AlmanacDay.fromJson 解析服务端完整 JSON', () {
    final day = AlmanacDay.fromJson(Map<String, dynamic>.from(_serverJson));
    expect(day.date, '2026-12-27');
    expect(day.weekday, '星期日');
    expect(day.lunarDate, '丙午年 冬月十九');
    expect(day.lunarMonthDay, '冬月十九');
    expect(day.zodiac, '马');
    expect(day.yearPillar, '丙午');
    expect(day.monthPillar, '庚子');
    expect(day.dayPillar, '乙亥');
    expect(day.solarTerm.next.name, '小寒');
    expect(day.solarTerm.next.date, '2027-01-05');
    expect(day.dayFortune, '凶');
    expect(day.fortuneScore, 28);
    expect(day.suitable, contains('出行'));
    expect(day.avoid, contains('嫁娶'));
    expect(day.zhiShenName, '朱雀');
    expect(day.jianChu, '闭');
    expect(day.directions.cai, '东北');
    expect(day.hours, isNotEmpty);
    expect(day.hours.first.ganZhi, '丙子');
    expect(day.offline, isFalse);
  });

  test('离线兜底计算生成完整可用黄历', () {
    final day = buildOfflineAlmanac(DateTime(2026, 12, 27));
    expect(day.offline, isTrue);
    expect(day.date, '2026-12-27');
    expect(day.weekday, '星期日');
    expect(day.yearPillar, isNotEmpty);
    expect(day.monthPillar, isNotEmpty);
    expect(day.dayPillar, isNotEmpty);
    expect(day.lunarMonthDay, isNotEmpty);
    expect(day.jianChu, isNotEmpty);
    expect(day.zhiShenName, isNotEmpty);
    expect(day.hours, hasLength(12));
    expect(day.hours.first.name, '子时');
    expect(day.suitable, isNotEmpty);
    expect(day.fortuneScore, inInclusiveRange(0, 100));
    expect(
      ['大吉', '中吉', '平', '小凶', '凶'],
      contains(day.dayFortune),
    );
    expect(day.directions.xi, isNotEmpty);
    expect(day.toPlainText(), contains('离线推演'));
  });

  test('择吉日未来 30 天筛选返回真实匹配日期', () {
    final start = DateTime(2026, 12, 27);
    final range = buildOfflineAlmanacRange(start, days: 30);
    expect(range, hasLength(30));
    expect(range.first.date, '2026-12-27');
    expect(range.last.date, '2027-01-25');

    final travel = filterLuckyDays(range, '出行');
    expect(travel, isNotEmpty, reason: '三十日内应有宜出行的真实日期');
    for (final d in travel) {
      expect(almanacMatchesActivity(d, '出行'), isTrue);
      expect(d.suitable.any((e) => e.contains('出行') || e == '出行'), isTrue);
    }
    for (var i = 1; i < travel.length; i++) {
      expect(
        travel[i - 1].fortuneScore >= travel[i].fortuneScore,
        isTrue,
      );
    }

    final marry = filterLuckyDays(range, '嫁娶');
    for (final d in marry) {
      expect(d.avoid.contains('嫁娶'), isFalse);
    }
  });

  test('每日灵签 60 签数据完整无空字段', () {
    expect(kDailyLots, hasLength(60));
    expect(dailyLotsComplete(), isTrue);
    final grades = kDailyLots.map((e) => e.grade).toSet();
    expect(grades, containsAll(['上上', '上吉', '中吉', '中平', '下签']));
    for (final lot in kDailyLots) {
      expect(lot.poem, hasLength(4));
      expect(lot.toPlainText(), contains('第${lot.numberLabel}签'));
    }
  });

  test('当日抽签持久化生效', () async {
    SharedPreferences.setMockInitialValues({});
    const ymd = '2026-12-27';
    expect(await readTodayLotNumber(ymd), isNull);
    await saveTodayLotNumber(17, ymd);
    expect(await readTodayLotNumber(ymd), 17);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('mj.dailyLot.$ymd'), 17);
    expect(lotByNumber(17).number, 17);
  });

  testWidgets('主页在 ink / light 双主题下可渲染每日黄历', (tester) async {
    for (final style in [MjThemeStyle.ink, MjThemeStyle.light]) {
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
        style,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('三盘立命'), findsOneWidget);
      expect(find.text('每日黄历'), findsOneWidget);
      expect(find.text('完整黄历'), findsOneWidget);
      expect(find.text('择吉日'), findsWidgets);
      expect(find.text('每日一签'), findsOneWidget);
    }
  });

  testWidgets('黄历页在 ink / light 双主题下可渲染', (tester) async {
    for (final style in [MjThemeStyle.ink, MjThemeStyle.light]) {
      await _pumpThemed(
        tester,
        const AlmanacPage(initialDate: '2026-12-27'),
        style,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('每日黄历'), findsWidgets);
      expect(find.text('今日黄历'), findsOneWidget);
      expect(find.text('择吉日'), findsWidgets);
    }
  });

  testWidgets('灵签页可渲染并在已有签时直接展示', (tester) async {
    SharedPreferences.setMockInitialValues({'mj.dailyLot.${beijingYmd()}': 8});
    await _pumpThemed(tester, const DailyLotPage(), MjThemeStyle.ink);
    expect(tester.takeException(), isNull);
    expect(find.text('每日灵签'), findsWidgets);
    expect(find.text('第08签'), findsOneWidget);
    expect(find.text('问事再求一签'), findsOneWidget);
  });
}
