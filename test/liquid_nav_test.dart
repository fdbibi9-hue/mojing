/// 液态玻璃底栏交互回归：按住横向滑动要跟手，松手按最近栏位立即切页。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/main.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/widgets/bottom_nav.dart';

void main() {
  testWidgets('底栏按住拖动到第 4 栏，松手切到综合', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MjTheme.build(),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    final nav = find.byType(MjBottomNav);
    expect(nav, findsOneWidget);
    final rect = tester.getRect(nav);
    // 内层玻璃条左右各 12 + 内边距 6，五项等分
    final barLeft = rect.left + 12 + 6;
    final barW = rect.width - 24 - 12;
    final itemW = barW / 5;
    final y = rect.center.dy;

    final gesture = await tester.startGesture(Offset(barLeft + itemW * 0.5, y));
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(Offset(itemW * 3 / 12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // 尚未松手：页面仍停在主页
    expect(
      tester.widget<MjBottomNav>(nav).current,
      0,
      reason: '未松手前不切页',
    );
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester.widget<MjBottomNav>(nav).current,
      3,
      reason: '松手吸附最近的「综合」栏位',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('底栏点按第 3 栏切到知识库', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MjTheme.build(),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    final nav = find.byType(MjBottomNav);
    final rect = tester.getRect(nav);
    final barLeft = rect.left + 12 + 6;
    final itemW = (rect.width - 36) / 5;
    await tester.tapAt(Offset(barLeft + itemW * 2.5, rect.center.dy));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<MjBottomNav>(nav).current, 2);
    expect(tester.takeException(), isNull);
  });
}