/// v2.4.2：个人黄历缓存、音乐搜索元数据、主壳懒加载切页。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/personal_almanac.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/main.dart';
import 'package:mojing_app/pages/catalog_page.dart';
import 'package:mojing_app/pages/home_page.dart';
import 'package:mojing_app/pages/knowledge_page.dart';
import 'package:mojing_app/pages/music_page.dart';
import 'package:mojing_app/remote/music_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/widgets/bottom_nav.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _jia = BirthInfo(
  year: 1990,
  month: 5,
  day: 17,
  hour: 5,
  gender: 'male',
  name: '青木',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PersonalAlmanac.debugReset();
  });

  test('PersonalAlmanac 单日运势缓存命中且重复调用结果一致', () {
    final date = DateTime(2026, 12, 27);
    final first = buildPersonalDayFortune(birth: _jia, date: date);
    final hitsBefore = PersonalAlmanac.debugDayHits;
    final second = buildPersonalDayFortune(birth: _jia, date: date);
    expect(PersonalAlmanac.debugDayHits, hitsBefore + 1);
    expect(second.score, first.score);
    expect(second.liuRiTenGod, first.liuRiTenGod);
    expect(second.summary, first.summary);
    expect(identical(first, second), isTrue);
  });

  test('PersonalAlmanac 趋势曲线缓存命中且重复调用结果一致', () {
    final from = DateTime(2026, 12, 27);
    final first = buildFortuneCurve(
      birth: _jia,
      period: FortunePeriod.week,
      from: from,
    );
    final hitsBefore = PersonalAlmanac.debugCurveHits;
    final second = buildFortuneCurve(
      birth: _jia,
      period: FortunePeriod.week,
      from: from,
    );
    expect(PersonalAlmanac.debugCurveHits, hitsBefore + 1);
    expect(second.points.length, first.points.length);
    expect(second.points.first.score, first.points.first.score);
    expect(identical(first, second), isTrue);
  });

  test('PersonalAlmanac 命主底盘缓存命中', () {
    final first = buildPersonalNatal(_jia);
    final hitsBefore = PersonalAlmanac.debugNatalHits;
    final second = buildPersonalNatal(_jia);
    expect(PersonalAlmanac.debugNatalHits, hitsBefore + 1);
    expect(second.dayMasterStem, first.dayMasterStem);
    expect(identical(first, second), isTrue);
  });

  test('MusicSearchResult 解析 songs / cost / balance', () {
    final result = MusicSearchResult.fromJson({
      'songs': [
        {
          'id': 347230,
          'name': '海阔天空',
          'artists': [
            {'name': 'Beyond'},
          ],
        },
      ],
      'cost': 1000,
      'balance': 8600,
      'vipEnabled': true,
    });
    expect(result.songs, hasLength(1));
    expect(result.songs.first.name, '海阔天空');
    expect(result.songs.first.artistText, 'Beyond');
    expect(result.cost, 1000);
    expect(result.balance, 8600);
    expect(result.vipEnabled, isTrue);
  });

  testWidgets('音乐搜索区域显示积分试听提示且无下载按钮', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const MusicPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('搜索会消耗少量积分，具体以页面显示为准 · 仅支持在线试听'), findsOneWidget);
    expect(find.textContaining('下载'), findsNothing);
    expect(find.byIcon(Icons.download), findsNothing);
    expect(find.byIcon(Icons.download_rounded), findsNothing);
  });

  testWidgets('主壳懒加载切页：未访问栏不构建，点击后即时切换', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(CatalogPage), findsNothing);
    expect(find.byType(KnowledgePage), findsNothing);
    expect(find.byType(IndexedStack), findsOneWidget);

    final nav = find.byType(MjBottomNav);
    final rect = tester.getRect(nav);
    final barLeft = rect.left + 12 + 6;
    final itemW = (rect.width - 36) / 5;
    await tester.tapAt(Offset(barLeft + itemW * 2.5, rect.center.dy));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));

    expect(tester.widget<MjBottomNav>(nav).current, 2);
    expect(find.byType(KnowledgePage), findsOneWidget);
    expect(find.byType(CatalogPage), findsNothing);
    expect(find.byType(HomePage, skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
