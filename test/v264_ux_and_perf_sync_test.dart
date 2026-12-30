import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/comprehensive_extras_engine.dart';
import 'package:mojing_app/engine/shushu/astro_arts.dart';
import 'package:mojing_app/engine/shushu/cards.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/engine/local_conclusion.dart';
import 'package:mojing_app/engine/bazi/bazi_engine.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/almanac_offline.dart';
import 'package:mojing_app/widgets/local_conclusion_card.dart';
import 'package:mojing_app/widgets/chart_guide.dart';
import 'package:mojing_app/pages/comprehensive_page.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/perf.dart';
import 'package:mojing_app/state/remote_config.dart';
import 'package:mojing_app/widgets/interpret_mode_bar.dart';
import 'package:mojing_app/widgets/onboarding_tip.dart';

const _sampleBirth = BirthInfo(
  year: 1996,
  month: 5,
  day: 18,
  hour: 10,
  gender: 'male',
  name: '小荆',
);

const _partnerBirth = BirthInfo(
  year: 1998,
  month: 9,
  day: 6,
  hour: 7,
  gender: 'female',
  name: '小墨',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v2.6.4 画质与特效统一同步 · 自动降一档 · 掉帧提示', () {
    test('自动模式按机型推荐再降一档，最低到 0%', () {
      const cfg = MjGlassFxConfig.defaults;
      // low -> 35 -> 20
      expect(cfg.recommendedLevelFor(PerfTier.low), 35);
      expect(cfg.autoLevelFor(PerfTier.low), 20);
      // mid -> 65 -> 50
      expect(cfg.recommendedLevelFor(PerfTier.mid), 65);
      expect(cfg.autoLevelFor(PerfTier.mid), 50);
      // high -> 80 -> 65
      expect(cfg.recommendedLevelFor(PerfTier.high), 80);
      expect(cfg.autoLevelFor(PerfTier.high), 65);
      // 0% 封底
      expect(cfg.stepDownFrom(0), 0);
    });

    test('画质档位与 7 档特效统一状态源同步变化', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.bootstrap();

      await state.setGlassFxLevel(0);
      expect(state.perfTier, PerfTier.ultralow);
      expect(state.perfFlags.blurEnabled, isFalse);

      await state.setGlassFxLevel(50);
      expect(state.perfTier, PerfTier.mid);
      expect(state.perfFlags.blurEnabled, isTrue);

      await state.setGlassFxLevel(100);
      expect(state.perfTier, PerfTier.extreme);

      // 切回自动模式：摘要文案包含「自动：当前」与「机型推荐」
      await state.setGlassFxLevel(null);
      expect(state.isGlassFxManual, isFalse);
      expect(state.glassFxSummaryLabel, contains('自动：当前'));
      expect(state.glassFxSummaryLabel, contains('机型推荐'));
    });

    test('自动模式掉帧自动降档并轻提示；手动模式温和建议且支持不再提示', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.bootstrap();
      await state.setGlassFxLevel(null);

      final beforeAuto = state.effectiveGlassFxLevel;
      final t0 = DateTime(2026, 12, 30, 12, 0, 0);
      for (var i = 0; i < 8; i++) {
        state.recordFrameDuration(
          const Duration(milliseconds: 35),
          now: t0.add(Duration(milliseconds: i * 100)),
        );
      }
      if (beforeAuto > 0) {
        expect(state.effectiveGlassFxLevel, lessThan(beforeAuto));
        expect(state.pendingJankPrompt, isNotNull);
        expect(state.pendingJankPrompt!.isAutoDowngraded, isTrue);
      }

      // 切到手动 80%：掉帧先温和建议，不擅自降档
      await state.setGlassFxLevel(80);
      final t1 = DateTime(2026, 12, 30, 12, 5, 0);
      for (var i = 0; i < 8; i++) {
        state.recordFrameDuration(
          const Duration(milliseconds: 35),
          now: t1.add(Duration(milliseconds: i * 100)),
        );
      }
      expect(state.effectiveGlassFxLevel, 80);
      expect(state.pendingJankPrompt, isNotNull);
      expect(state.pendingJankPrompt!.isAutoDowngraded, isFalse);

      // 点「不再提示」后，后续掉帧不再打扰本会话
      state.dismissJankPrompt(muteSession: true);
      expect(state.pendingJankPrompt, isNull);
      expect(state.jankPromptMutedForSession, isTrue);
      final t2 = DateTime(2026, 12, 30, 12, 10, 0);
      for (var i = 0; i < 8; i++) {
        state.recordFrameDuration(
          const Duration(milliseconds: 35),
          now: t2.add(Duration(milliseconds: i * 100)),
        );
      }
      expect(state.pendingJankPrompt, isNull);
    });
  });

  group('v2.6.4 新手引导持久化 · 大白话文案 · 远程 copy 热更新', () {
    testWidgets('MjOnboardingTip 点击「知道了」后关闭并持久化不再显示', (tester) async {
      SharedPreferences.setMockInitialValues({});
      MjColors.apply(MjThemeStyle.ink);
      final state = AppState();
      await state.bootstrap();

      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            theme: MjTheme.build(MjThemeStyle.ink),
            home: const Scaffold(
              body: MjOnboardingTip(
                hintKey: 'unit_test_tip',
                title: '新手引导标题',
                body: '这是一句大白话说明',
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('onboarding-tip-unit_test_tip')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('onboarding-dismiss-unit_test_tip')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('onboarding-tip-unit_test_tip')), findsNothing);
      expect(state.hasSeenHint('unit_test_tip'), isTrue);
    });

    test('解读开始按钮明确标出动作与积分消耗', () {
      expect(interpretStartButtonLabel(InterpretMode.local), '查看本地摘要（免费）');
      expect(
        interpretStartButtonLabel(InterpretMode.quick, costLabel: '20 分'),
        '开始快速解读（消耗 20 分）',
      );
      expect(
        interpretStartButtonLabel(InterpretMode.full, costLabel: '50 分'),
        '开始完整解读（消耗 50 分）',
      );
    });

    test('remote-config 支持解析 copy 与 glassFx.autoStepDown', () {
      final cfg = MjRemoteConfig.parse({
        'copy': {'ux.homeGuideTitle': '云端自定义标题'},
        'glassFx': {
          'autoDowngrade': {'autoStepDown': 2, 'promptCooldownSeconds': 120},
        },
      });
      expect(cfg.copy['ux.homeGuideTitle'], '云端自定义标题');
      expect(cfg.glassFx.autoStepDown, 2);
      expect(cfg.glassFx.jankPromptCooldownSeconds, 120);
    });
  });

  group('v2.6.4 综合页重构与单人绑定扩展模块 · 西方术数补齐', () {
    test('单人绑定综合扩展模块全部正常产出且无异常', () {
      ComprehensiveExtrasEngine.clearCache();
      final el = ComprehensiveExtrasEngine.buildFiveElementsBalance(_sampleBirth);
      expect(el.scores, hasLength(5));
      expect(el.strongest, isNotEmpty);
      expect(el.weakest, isNotEmpty);

      final annual = ComprehensiveExtrasEngine.buildAnnualSummary(_sampleBirth, year: 2026);
      expect(annual.months, hasLength(12));
      expect(annual.theme, isNotEmpty);

      final weekly = ComprehensiveExtrasEngine.buildWeeklyGuide(_sampleBirth, now: DateTime(2026, 12, 30));
      expect(weekly, hasLength(7));

      final luckyDays = ComprehensiveExtrasEngine.buildLuckyDaysGuide(_sampleBirth, now: DateTime(2026, 12, 30));
      expect(luckyDays, hasLength(3));

      final luckyEl = ComprehensiveExtrasEngine.buildLuckyElements(_sampleBirth);
      expect(luckyEl.colors, isNotEmpty);
      expect(luckyEl.numbers, isNotEmpty);

      final cw = ComprehensiveExtrasEngine.buildCareerWealthBrief(_sampleBirth);
      expect(cw.careerScore, inInclusiveRange(50, 100));

      final hr = ComprehensiveExtrasEngine.buildHealthRhythmBrief(_sampleBirth);
      expect(hr.focusOrgan, isNotEmpty);

      final pair = ComprehensiveExtrasEngine.buildQuickPairMatch(_sampleBirth, _partnerBirth);
      expect(pair.score, inInclusiveRange(50, 100));

      final cmp = ComprehensiveExtrasEngine.buildMultiMethodCompare(_sampleBirth);
      expect(cmp.length, greaterThanOrEqualTo(4));
    });

    test('塔罗、雷诺曼与西洋占星补齐释义、元素与宫位主题', () {
      expect(kTarotSpreads.length, greaterThanOrEqualTo(6));
      final tarot = drawTarot(spread: kTarotSpreads[1], seed: 20261230);
      expect(tarot.sections.any((s) => s.title.contains('正逆位释义')), isTrue);
      expect(tarot.sections.any((s) => s.title.contains('四元素')), isTrue);

      final leno = drawLenormand(count: 3, seed: 20261230);
      expect(leno.sections.any((s) => s.title.contains('单牌释义')), isTrue);
      expect(leno.sections.any((s) => s.title.contains('相邻组合')), isTrue);

      final west = buildWestern(
        utc: DateTime.utc(1996, 5, 18, 2, 0),
        latitude: 30.67,
        longitude: 104.07,
      );
      final westRes = westernResult(west, dateLabel: '1996-05-18');
      expect(westRes.sections.any((s) => s.title.contains('三核心')), isTrue);
      expect(westRes.sections.any((s) => s.title.contains('四元素与三模式')), isTrue);
      expect(westRes.sections.any((s) => s.title.contains('宫位主题')), isTrue);
    });

    testWidgets('综合页重构后：无盘显示引导空态，有盘后渲染 7 大分类与新模块', (tester) async {
      SharedPreferences.setMockInitialValues({});
      MjColors.apply(MjThemeStyle.ink);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final emptyState = AppState();
      await tester.pumpWidget(
        AppScope(
          state: emptyState,
          child: MaterialApp(
            theme: MjTheme.build(),
            home: const ComprehensivePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('comp-empty-state')), findsOneWidget);
      expect(find.byKey(const ValueKey('comp-annual-monthly-card')), findsNothing);

      final state = AppState();
      await state.rememberBirth(_sampleBirth);
      await state.rememberBirth(_partnerBirth);
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            theme: MjTheme.build(),
            home: const ComprehensivePage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('comp-person-picker')), findsOneWidget);
      expect(find.byKey(const ValueKey('comp-annual-monthly-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('comp-five-elements-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('comp-quick-pair-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('comp-multi-method-card')), findsOneWidget);
    });
  });

  group('v2.6.4 本地结论卡 · 综合今日概览 · 导读', () {
    test('八字/紫微/黄历结论由本地数据拼出，含倾向与 2–3 条重点', () {
      const lunar = LunarBridgeImpl();
      final now = DateTime(2026, 12, 30);
      final bazi = BaziEngine.build(_sampleBirth, lunar: lunar, now: now);
      final bc = concludeBazi(bazi);
      expect(bc.summary.isNotEmpty, isTrue);
      expect(bc.highlights.length, inInclusiveRange(2, 3));
      expect(bc.tendency.label, anyOf('较顺', '平稳', '需留意'));

      final zw = generateChart(_sampleBirth, lunar: lunar, now: now);
      final zc = concludeZiwei(zw);
      expect(zc.summary.isNotEmpty, isTrue);
      expect(zc.highlights.length, inInclusiveRange(2, 3));

      final day = buildOfflineAlmanac(DateTime(2026, 12, 30));
      final ac = concludeAlmanac(day);
      expect(ac.summary.isNotEmpty, isTrue);
      expect(ac.highlights.length, inInclusiveRange(2, 3));
    });

    test('综合今日概览本地生成', () {
      final brief = ComprehensiveExtrasEngine.buildTodayOverview(_sampleBirth);
      expect(brief.summary.isNotEmpty, isTrue);
      expect(brief.highlights.length, inInclusiveRange(1, 3));
      expect(brief.tendencyLabel, anyOf('较顺', '平稳', '需留意'));
    });

    testWidgets('LocalConclusionCard 渲染标题与倾向', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LocalConclusionCard(
              conclusion: const LocalConclusion(
                summary: '测试总结一句',
                tendency: LocalTendency.steady,
                highlights: ['重点一', '重点二'],
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('local-conclusion-card')), findsOneWidget);
      expect(find.textContaining('整体'), findsOneWidget);
      expect(find.text('测试总结一句'), findsOneWidget);
    });

    testWidgets('带我看懂这张盘 分步导读可打开', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const ValueKey('open-guide'),
                onPressed: () => showChartGuide(
                  context,
                  title: '导读测试',
                  steps: const [
                    ChartGuideStep(title: '第一步', body: '内容甲'),
                    ChartGuideStep(title: '第二步', body: '内容乙'),
                  ],
                ),
                child: const Text('开'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-guide')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chart-guide-sheet')), findsOneWidget);
      expect(find.text('第一步'), findsOneWidget);
    });
  });

}
