/// 二级界面毛玻璃视觉快照：命盘结果页、独立术数页。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mojing_app/app_flavor.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/chart_page.dart';
import 'package:mojing_app/pages/methods/liuyao_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/perf.dart';
import 'package:mojing_app/widgets/liquid_glass.dart';

Future<void> _openSecondary(WidgetTester tester, WidgetBuilder builder) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppScope(
      state: AppState(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MjTheme.build(),
        builder: (context, child) => RepaintBoundary(
          key: const ValueKey('shot'),
          child: MjPerfScope(
            flags: PerfFlags.fallback,
            child: MjLiquidRuntime(
              animationsEnabled: true,
              glowEnabled: true,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
        home: Builder(
          builder: (ctx) => Scaffold(
            backgroundColor: MjColors.inkBase,
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute<void>(builder: builder),
                ),
                child: const Text('打开二级页'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开二级页'));
  await tester.pumpAndSettle();
}

void main() {
  if (kNoEffectsBuild) {
    test('secondary glass visual goldens', () {}, skip: '32 位无特效版无液态玻璃特效');
    return;
  }
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('visual secondary chart', (tester) async {
    await _openSecondary(
      tester,
      (_) => const ChartPage(
        initial: BirthInfo(
          year: 2008,
          month: 12,
          day: 28,
          hour: 7,
          gender: 'male',
        ),
      ),
    );
    await tester.ensureVisible(find.text('开始排盘'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始排盘'));
    await tester.pumpAndSettle();
    expect(find.text('紫微斗数命盘'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(const ValueKey('shot')),
      matchesGoldenFile('goldens/secondary_chart.png'),
    );
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('visual secondary method page', (tester) async {
    await _openSecondary(tester, (_) => const LiuyaoMethodPage());
    expect(find.text('六爻'), findsWidgets);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(const ValueKey('shot')),
      matchesGoldenFile('goldens/secondary_method.png'),
    );
    await tester.pump(const Duration(seconds: 4));
  });
}