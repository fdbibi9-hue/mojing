/// 主页 03 排盘记录删除按钮回归。
///
/// 修复前：MjGlassPanel 把 InkWell 用 Positioned.fill 盖在内容上层，
/// 点击删除图标实际命中整张卡片的打开手势，删除完全无效。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/home_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('主页排盘记录：命盘与起课记录都能点删除，且不误触打开', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState();
    final birth = BirthInfo(
      year: 2008,
      month: 12,
      day: 28,
      hour: 8,
      gender: 'male',
      city: '北京',
    );
    await state.rememberBirth(birth);
    await HistoryStore.add(
      CastHistoryEntry(
        method: 'liuyao',
        title: '六爻',
        headline: '测试起课',
        input: const {'name': '测试起课'},
        at: 1766000000000,
      ),
      scope: 'guest',
    );

    var opened = 0;
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: MjTheme.build(),
          home: Scaffold(
            backgroundColor: MjColors.inkDeepest,
            body: HomePage(
              onStartChart: () {},
              onOpenCatalog: () {},
              onOpenMainChart: (_) {},
              onOpenRoute: (_) {},
              onOpenLastChart: (_) => opened++,
              lastBirth: birth,
              lastCast: '2008-12-28 · 男',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(state.history, hasLength(1));
    expect((await HistoryStore.load(scope: 'guest')), hasLength(1));
    final deleteIcons = find.byIcon(Icons.delete_outline_rounded);
    await tester.ensureVisible(deleteIcons.first);
    await tester.pumpAndSettle();
    expect(deleteIcons, findsNWidgets(2));

    // 删除命盘记录：不能触发打开命盘
    await tester.tap(deleteIcons.first);
    await tester.pumpAndSettle();
    expect(opened, 0, reason: '点删除不应命中卡片的打开手势');
    expect(state.history, isEmpty, reason: '命盘记录应被删除');

    // 删除起课记录
    final castDelete = find.byIcon(Icons.delete_outline_rounded);
    expect(castDelete, findsOneWidget);
    await tester.ensureVisible(castDelete);
    await tester.pumpAndSettle();
    await tester.tap(castDelete);
    await tester.pumpAndSettle();
    expect(await HistoryStore.load(scope: 'guest'), isEmpty,
        reason: '起课记录应被删除');
    expect(opened, 0, reason: '删除起课记录也不应误触打开命盘');
  });
}