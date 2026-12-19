/// 「我的」两个设置面板的冒烟：点开要铺满、选项卡要全部渲染、不能有布局异常。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/pages/profile_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/perf.dart';

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: MjTheme.build(),
      home: MjPerfScope(
        flags: PerfFlags.fallback,
        child: AppScope(state: AppState(), child: const ProfilePage()),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('系统画质 · 帧率：点开铺满，八个画质档 + 五个帧率选项都在', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('系统画质 · 帧率'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    expect(find.text('自动再优化一次'), findsOneWidget);
    // 自动 + 7 档
    for (final t in PerfTier.values) {
      expect(find.text(t.label), findsWidgets, reason: '缺少档位 ${t.label}');
    }
    // 帧率选项
    for (final o in kFpsOptions) {
      expect(find.text(o.$2), findsWidgets, reason: '缺少帧率选项 ${o.$2}');
    }
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('液态玻璃 · 外观：四个滑杆与恢复默认都在', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('液态玻璃 · 外观'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    expect(find.text('玻璃不透明度'), findsOneWidget);
    expect(find.text('色散强度'), findsOneWidget);
    expect(find.text('弹性强度'), findsOneWidget);
    expect(find.text('统一圆角'), findsOneWidget);
    expect(find.textContaining('恢复默认'), findsOneWidget);
    // 冲掉 ProfilePage 启动时挂的 3 秒定时器
    await tester.pump(const Duration(seconds: 4));
  });
}
