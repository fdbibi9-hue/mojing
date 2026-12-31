import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/knowledge_page.dart';
import 'package:mojing_app/remote/knowledge_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/pages/chart_cross_nav.dart';

void main() {
  group('v2.4.6 版本与知识库模型测试', () {
    test('版本号递增为 2.4.6+2000040', () {
      expect(kAppVersion, '2.7.0');
      expect(kAppBuildNumber, 2000049);
    });

    test('filterDatasetsByCategory 正确区分东玄与西玄典籍', () {
      final east = filterDatasetsByCategory(kDatasetSets, KnowledgeCategory.eastern);
      final west = filterDatasetsByCategory(kDatasetSets, KnowledgeCategory.western);
      final all = filterDatasetsByCategory(kDatasetSets, KnowledgeCategory.all);

      expect(all.length, kDatasetSets.length);
      expect(east.isNotEmpty, isTrue);
      expect(west.isNotEmpty, isTrue);
      expect(east.length + west.length, kDatasetSets.length);
      expect(west.every((d) => d.category == '西玄'), isTrue);
      expect(east.every((d) => d.category != '西玄'), isTrue);
    });

    test('每套典籍都有清晰的一句话中文用途说明', () {
      for (final set in kDatasetSets) {
        final purpose = knowledgeDatasetPurpose(set);
        expect(purpose.trim().isNotEmpty, isTrue, reason: set.id);
      }
    });
  });

  group('v2.4.6 跨术数互通参数转换测试', () {
    const sampleBirth = BirthInfo(
      year: 1995,
      month: 6,
      day: 15,
      hour: 6,
      gender: 'male',
      name: '测试命主',
    );

    test('hourBranchFromClockHour 正确换算十二时辰', () {
      expect(ChartSwitchContext.hourBranchFromClockHour(23), 0); // 子
      expect(ChartSwitchContext.hourBranchFromClockHour(0), 0);  // 子
      expect(ChartSwitchContext.hourBranchFromClockHour(1), 1);  // 丑
      expect(ChartSwitchContext.hourBranchFromClockHour(12), 6); // 午
      expect(ChartSwitchContext.hourBranchFromClockHour(22), 11); // 亥
    });

    test('switchTargetsForGroup 自动排除当前术数并覆盖三大分组', () {
      final birthTargets = switchTargetsForGroup(
        ChartSwitchGroup.birth,
        excludeMethodId: 'ziwei',
      );
      expect(birthTargets.any((t) => t.id == 'ziwei'), isFalse);
      expect(birthTargets.any((t) => t.id == 'bazi'), isTrue);
      expect(birthTargets.any((t) => t.id == 'astrology'), isTrue);
      expect(birthTargets.length, 9);

      final momentTargets = switchTargetsForGroup(
        ChartSwitchGroup.moment,
        excludeMethodId: 'qimen',
      );
      expect(momentTargets.any((t) => t.id == 'qimen'), isFalse);
      expect(momentTargets.any((t) => t.id == 'meihua'), isTrue);
      expect(momentTargets.any((t) => t.id == 'daliuren'), isTrue);

      final otherTargets = switchTargetsForGroup(
        ChartSwitchGroup.other,
        excludeMethodId: 'tarot',
      );
      expect(otherTargets.any((t) => t.id == 'tarot'), isFalse);
      expect(otherTargets.any((t) => t.id == 'mianxiang'), isTrue);
      expect(otherTargets.any((t) => t.id == 'liuyao'), isTrue);
    });

    test('canAutoCast 遵循不造假原则：生辰类需有生辰、时间类直接重排、拍照/抽牌类不强行自动起局', () {
      final bazi = kChartSwitchTargets.firstWhere((t) => t.id == 'bazi');
      final qimen = kChartSwitchTargets.firstWhere((t) => t.id == 'qimen');
      final tarot = kChartSwitchTargets.firstWhere((t) => t.id == 'tarot');
      final mianxiang = kChartSwitchTargets.firstWhere((t) => t.id == 'mianxiang');

      expect(bazi.canAutoCast(sampleBirth), isTrue);
      expect(bazi.canAutoCast(null), isFalse);
      expect(qimen.canAutoCast(null), isTrue);
      expect(tarot.canAutoCast(sampleBirth), isFalse);
      expect(mianxiang.canAutoCast(sampleBirth), isFalse);
    });
  });

  group('v2.4.6 Widget 渲染测试', () {
    testWidgets('KnowledgePage 新版 UI 渲染清爽分类与搜索，无冗余英文标签', (tester) async {
      MjColors.apply(MjThemeStyle.ink);
      final state = AppState();
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: const MaterialApp(home: KnowledgePage()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('知识库'), findsOneWidget);
      expect(find.text('全部'), findsOneWidget);
      expect(find.text('东方命理'), findsOneWidget);
      expect(find.text('西洋占星'), findsOneWidget);
      expect(find.text('古籍原典'), findsAtLeastNWidgets(1));
      expect(find.text('紫微星曜'), findsOneWidget);
      expect(find.text('术数名录'), findsOneWidget);
      expect(find.text('01 / ALL SYSTEMS'), findsNothing);

      // 切换到西洋占星
      await tester.tap(find.text('西洋占星'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('塔罗 78 牌与经典牌阵'), findsOneWidget);
    });

    testWidgets('ChartCrossNavBar 渲染综合查看与切换术数并打开分组抽屉', (tester) async {
      MjColors.apply(MjThemeStyle.light);
      final state = AppState();
      const birth = BirthInfo(
        year: 1998,
        month: 3,
        day: 8,
        hour: 4,
        gender: 'female',
      );
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: const MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: ChartCrossNavBar(
                  switchContext: ChartSwitchContext(
                    currentMethodId: 'ziwei',
                    birth: birth,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('cross-nav-comprehensive')), findsOneWidget);
      expect(find.byKey(const ValueKey('cross-nav-switch')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cross-nav-switch')));
      await tester.pumpAndSettle();

      expect(find.text('切换其他术数'), findsOneWidget);
      expect(find.text('生辰命理'), findsOneWidget);
      expect(find.text('时间起局'), findsOneWidget);
      expect(find.text('八字命理'), findsOneWidget);
      expect(find.text('紫微斗数'), findsNothing); // 已自动排除当前术数
      MjColors.apply(MjThemeStyle.ink);
    });
  });
}
