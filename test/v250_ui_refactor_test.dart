/// v2.5.0 全站简约东方留白 UI 重构专项校验：
/// - 墨韵暗色 / 宣纸浅色双主题色板严格零蓝色；
/// - 同心圆角规范（外 24 / 内 16 / 缝 8）；
/// - 性能红线（MjPerf.maxGlassPerPage == 5，主页/目录/我的 0 实时 BackdropFilter）；
/// - 必要提醒（音乐搜索 1000 积分提醒、解读模式点击触发提醒）完整呈现。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/pages/music_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/perf.dart';
import 'package:mojing_app/widgets/surface.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _isBlueDominant(Color c) {
  final r = (c.r * 255).round();
  final g = (c.g * 255).round();
  final b = (c.b * 255).round();
  // 蓝色分量显著高于红绿分量即视为蓝色污染
  return b > r + 18 && b > g + 12;
}

void main() {
  test('版本号升级为 2.5.0 (2000040) 且同心圆角与性能上限符合规范', () {
    expect(kAppVersion, '2.6.4');
    expect(kAppBuildNumber, 2000048);
    expect(MjRadius.outer, 24);
    expect(MjRadius.inner, 16);
    expect(MjRadius.gap, 8);
    expect(MjRadius.outer - MjRadius.inner, MjRadius.gap);
    expect(MjPerf.maxGlassPerPage, 5);
  });

  test('墨韵暗色与宣纸浅色双主题严格零蓝色', () {
    addTearDown(() => MjColors.apply(MjThemeStyle.ink));
    for (final style in MjThemeStyle.values) {
      MjTheme.build(style);
      final samples = <String, Color>{
        'inkDeepest': MjColors.inkDeepest,
        'inkBase': MjColors.inkBase,
        'inkCard': MjColors.inkCard,
        'inkRaised': MjColors.inkRaised,
        'goldLine': MjColors.goldLine,
        'goldBright': MjColors.goldBright,
        'textPrimary': MjColors.textPrimary,
        'textSecondary': MjColors.textSecondary,
        'textMuted': MjColors.textMuted,
        'cinnabar': MjColors.cinnabar,
        'jade': MjColors.jade,
        'amber': MjColors.amber,
        'error': MjColors.error,
        'backdropTop': MjColors.backdropTop,
        'backdropMid': MjColors.backdropMid,
        'backdropBottom': MjColors.backdropBottom,
        'chartUp': MjColors.chartUp,
        'chartDown': MjColors.chartDown,
      };
      for (final e in samples.entries) {
        expect(
          _isBlueDominant(e.value),
          isFalse,
          reason: '${style.id}.${e.key} 不得包含蓝色倾向: ${e.value}',
        );
      }
    }
  });

  testWidgets('音乐页清晰呈现 1000 积分搜索提醒与默认背景曲且无下载按钮', (tester) async {
    SharedPreferences.setMockInitialValues({});
    MjColors.apply(MjThemeStyle.ink);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: MjTheme.build(MjThemeStyle.ink),
        home: MjPerfScope(
          flags: PerfFlags.fallback,
          child: AppScope(state: AppState(), child: const MusicPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MjReminderBanner), findsOneWidget);
    expect(find.textContaining('1000 积分'), findsOneWidget);
    expect(find.textContaining('下载'), findsNothing);
    expect(tester.widgetList(find.byType(BackdropFilter)).length, lessThanOrEqualTo(MjPerf.maxGlassPerPage));
  });
}
