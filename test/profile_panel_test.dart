/// 「我的」统一「画质与特效」设置面板冒烟：点开铺满、自动与 7 档都在、高级微调展开后四滑杆与恢复默认都在。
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
  testWidgets('画质与特效合并面板：自动推荐、7 档手动与同步参数都在', (tester) async {
    await _pump(tester);
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const ValueKey('profile-glass-fx-entry'))),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('profile-glass-fx-entry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    expect(find.byKey(const ValueKey('glass-fx-current-label')), findsOneWidget);
    expect(find.byKey(const ValueKey('glass-fx-level-auto')), findsOneWidget);
    for (final lvl in [0, 20, 35, 50, 65, 80, 100]) {
      expect(find.byKey(ValueKey('glass-fx-level-$lvl')), findsOneWidget);
    }
    expect(find.text('当前同步生效的参数'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('画质与特效高级微调折叠展开：四个滑杆与恢复默认都在', (tester) async {
    await _pump(tester);
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const ValueKey('profile-glass-fx-entry'))),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('profile-glass-fx-entry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await Scrollable.ensureVisible(
      tester.element(find.text('高级外观微调（一般不用改）')),
      alignment: 0.5,
    );
    await tester.tap(find.text('高级外观微调（一般不用改）'));
    await tester.pumpAndSettle();

    expect(find.text('玻璃不透明度'), findsOneWidget);
    expect(find.text('色散强度'), findsOneWidget);
    expect(find.text('弹性强度'), findsOneWidget);
    expect(find.text('统一圆角'), findsOneWidget);
    expect(find.textContaining('恢复高级微调默认值'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });
}
