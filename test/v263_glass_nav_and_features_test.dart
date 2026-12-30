import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/remote_config.dart';
import 'package:mojing_app/widgets/bottom_nav.dart';
import 'package:mojing_app/widgets/page_shell.dart';

bool _isBlueDominant(Color c) {
  final r = (c.r * 255.0).round();
  final g = (c.g * 255.0).round();
  final b = (c.b * 255.0).round();
  return b > r + 12 && b > g + 8;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('顶部悬浮导航 · 7 档特效 · 双主题与远程兜底', () {
    test('7 档固定档位、双主题色板独立且严格零蓝色', () {
      expect(kGlassFxLevels, [0, 20, 35, 50, 65, 80, 100]);

      for (final style in MjThemeStyle.values) {
        final colors = MjGlassFxThemeColors.of(style);
        for (final c in [
          colors.surfaceBase,
          colors.edgeHighlight,
          colors.brandShimmer,
          colors.innerRefract,
          colors.divider,
          colors.shadow,
          colors.ambientGlow,
          colors.scrimBase,
        ]) {
          expect(_isBlueDominant(c), isFalse, reason: '${style.id} 含蓝色: $c');
        }
      }

      // ink 与 light 两套主题 65% 参数各自独立
      final ink65 = MjGlassFxConfig.defaults.resolveParams(
        style: MjThemeStyle.ink,
        level: 65,
      );
      final light65 = MjGlassFxConfig.defaults.resolveParams(
        style: MjThemeStyle.light,
        level: 65,
      );
      expect(ink65.bgOpacity, isNot(equals(light65.bgOpacity)));
      expect(ink65.highlight, isNot(equals(light65.highlight)));
      expect(ink65.blurSigma, lessThanOrEqualTo(MjGlassFxDefaults.maxBlurSigma));
    });

    test('远程 glassFx 缺失或损坏时回退本地默认值', () {
      final cfgEmpty = MjRemoteConfig.parse({});
      expect(cfgEmpty.glassFx.enabled, isTrue);
      expect(cfgEmpty.glassFx.defaultLevel, 65);
      expect(cfgEmpty.glassFx.levels, [0, 20, 35, 50, 65, 80, 100]);

      final cfgBad = MjRemoteConfig.parse({
        'glassFx': {
          'enabled': 'invalid',
          'defaultLevel': 999,
          'levels': [1, 2],
          'limits': {'maxBlurSigma': 'oops'},
        },
      });
      expect(cfgBad.glassFx.enabled, isTrue);
      expect(cfgBad.glassFx.defaultLevel, 65);
      expect(cfgBad.glassFx.levels, [0, 20, 35, 50, 65, 80, 100]);
      expect(cfgBad.glassFx.maxBlurSigma, 24.0);
    });

    test('手动选择优先、持久化保存，且持续掉帧临时降档不覆盖手动偏好', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.bootstrap();

      await state.setGlassFxLevel(80);
      expect(state.isGlassFxManual, isTrue);
      expect(state.effectiveGlassFxLevel, 80);

      // 模拟窗口内持续掉帧（8 帧均 > 22.2ms）
      final base = DateTime(2026, 12, 30, 10, 0, 0);
      for (var i = 0; i < 8; i++) {
        state.recordFrameDuration(
          const Duration(milliseconds: 35),
          now: base.add(Duration(milliseconds: i * 100)),
        );
      }
      // 手动模式下掉帧先弹温和建议，点「降低一档」后降级且不覆盖手动偏好
      expect(state.pendingJankPrompt, isNotNull);
      expect(state.pendingJankPrompt!.isAutoDowngraded, isFalse);
      state.acceptJankDowngrade(now: base.add(const Duration(seconds: 2)));
      expect(state.isGlassFxDowngraded, isTrue);
      expect(state.effectiveGlassFxLevel, 65);
      // 用户手动偏好仍保留 80
      expect(state.manualGlassFxLevel, 80);
    });

    testWidgets('0% 档关闭 BackdropFilter，65% 档受控且底部导航入口不变', (tester) async {
      SharedPreferences.setMockInitialValues({'mj.glassFxLevel': 0});
      MjColors.apply(MjThemeStyle.ink);
      final state = AppState();
      await state.bootstrap();

      await tester.pumpWidget(
        MaterialApp(
          theme: MjTheme.build(MjThemeStyle.ink),
          home: AppScope(
            state: state,
            child: MjPageShell(
              title: '测试页',
              child: const SizedBox(height: 600),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('mj-floating-disc-nav')), findsOneWidget);
      expect(tester.widgetList(find.byType(BackdropFilter)).length, 0);

      // 切到 65% 档
      await state.setGlassFxLevel(65);
      await tester.pumpAndSettle();
      final blurCount = tester.widgetList(find.byType(BackdropFilter)).length;
      expect(blurCount, greaterThanOrEqualTo(1));
      expect(blurCount, lessThanOrEqualTo(MjPerf.maxGlassPerPage));

      // 底部导航 Tab 保持不变
      expect(
        MjTab.values.map((e) => e.label).toList(),
        ['主页', '术数', '知识库', '综合', '我的'],
      );
    });
  });
}
