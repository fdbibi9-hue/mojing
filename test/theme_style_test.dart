/// 整体颜色风格（墨金深色 / 水墨淡灰）的色板、持久化与「我的」入口测试。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/pages/profile_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/perf.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('两套色板切换：默认墨金深色，水墨为淡灰宣纸底与墨黑字', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.bootstrap();
    addTearDown(() => MjColors.apply(MjThemeStyle.ink));

    expect(state.themeStyle, MjThemeStyle.ink);
    final dark = MjTheme.build(state.themeStyle);
    expect(dark.brightness, Brightness.dark);
    expect(MjColors.inkBase, const Color(0xFF0F0B08));
    expect(MjColors.textPrimary, const Color(0xFFF6EAD0));

    await state.setThemeStyle(MjThemeStyle.light);
    expect(state.themeStyle, MjThemeStyle.light);
    expect(MjColors.isLight, isTrue);
    final light = MjTheme.build(state.themeStyle);
    expect(light.brightness, Brightness.light);
    expect(MjColors.inkBase, const Color(0xFFF5F1E8));
    expect(MjColors.textPrimary, const Color(0xFF1A1510));
    expect(MjColors.goldBright, const Color(0xFF231C15));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('mj.themeStyle'), 'light');

    await state.setThemeStyle(MjThemeStyle.ink);
    expect(MjColors.isLight, isFalse);
    expect(prefs.getString('mj.themeStyle'), 'ink');
  });

  testWidgets('「我的」：点击水墨卡片切换风格并立即重绘，无布局异常', (tester) async {
    SharedPreferences.setMockInitialValues({});
    MjColors.apply(MjThemeStyle.ink);
    addTearDown(() => MjColors.apply(MjThemeStyle.ink));
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final state = AppState();
    Widget app() => MaterialApp(
          theme: MjTheme.build(state.themeStyle),
          home: MjPerfScope(
            flags: PerfFlags.fallback,
            child: AppScope(state: state, child: const ProfilePage()),
          ),
        );
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 300));

    final lightOption = find.byKey(const ValueKey('theme-option-light'));
    await tester.ensureVisible(lightOption);
    await tester.pump();
    expect(find.text('界面颜色风格'), findsOneWidget);
    expect(find.text('墨韵暗色'), findsOneWidget);
    expect(find.text('宣纸浅色'), findsOneWidget);

    await tester.tap(lightOption);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.themeStyle, MjThemeStyle.light);
    expect(MjColors.isLight, isTrue);
    expect(tester.takeException(), isNull);

    // 换回默认墨金深色
    await tester.ensureVisible(find.byKey(const ValueKey('theme-option-ink')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('theme-option-ink')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.themeStyle, MjThemeStyle.ink);
    expect(MjColors.isLight, isFalse);
    expect(tester.takeException(), isNull);

    // 冲掉 ProfilePage 启动时挂的 3 秒定时器
    await tester.pump(const Duration(seconds: 4));
  });
}
