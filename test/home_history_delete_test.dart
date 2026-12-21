/// 主页 03 排盘记录删除 / 批量删除回归。
///
/// - 单条删除必须先弹确认框，取消不删，确认才删；
/// - 批量删除可全选或逐条勾选，删除前同样弹确认框。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/home_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _pumpHome(
  WidgetTester tester, {
  required void Function() onOpened,
}) async {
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
            onOpenLastChart: (_) => onOpened(),
            lastBirth: birth,
            lastCast: '2008-12-28 · 男',
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('主页排盘记录：单条删除先弹确认，取消不删、确认才删且不误触打开', (tester) async {
    var opened = 0;
    final state = await _pumpHome(tester, onOpened: () => opened++);

    expect(state.history, hasLength(1));
    expect((await HistoryStore.load(scope: 'guest')), hasLength(1));
    final deleteIcons = find.byIcon(Icons.delete_outline_rounded);
    await tester.ensureVisible(deleteIcons.first);
    await tester.pumpAndSettle();
    expect(deleteIcons, findsNWidgets(2));

    // 删除命盘记录：先弹窗；点取消不删
    await tester.tap(deleteIcons.first);
    await tester.pumpAndSettle();
    expect(find.text('删除排盘记录'), findsOneWidget);
    expect(state.history, hasLength(1));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(state.history, hasLength(1), reason: '取消后记录应保留');
    expect(opened, 0);

    // 再点删除并确认
    await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(opened, 0, reason: '点删除不应命中卡片的打开手势');
    expect(state.history, isEmpty, reason: '确认后命盘记录应被删除');

    // 删除起课记录：同样需确认
    final castDelete = find.byIcon(Icons.delete_outline_rounded);
    expect(castDelete, findsOneWidget);
    await tester.ensureVisible(castDelete);
    await tester.pumpAndSettle();
    await tester.tap(castDelete);
    await tester.pumpAndSettle();
    expect(find.text('删除起课记录'), findsOneWidget);
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(
      await HistoryStore.load(scope: 'guest'),
      isEmpty,
      reason: '确认后起课记录应被删除',
    );
    expect(opened, 0, reason: '删除起课记录也不应误触打开命盘');

    // 删除后进入回收站，两条记录都在，可恢复
    expect(find.text('回收站 2'), findsOneWidget);
    await tester.tap(find.text('回收站 2'));
    await tester.pumpAndSettle();
    expect(find.text('回收站'), findsOneWidget);
    expect(find.text('命盘记录'), findsOneWidget);
    expect(find.text('起课记录'), findsOneWidget);
    expect(find.text('恢复'), findsNWidgets(2));
    await tester.tap(find.text('恢复').first);
    await tester.pumpAndSettle();
    expect(state.history, hasLength(1), reason: '回收站恢复后命盘记录回到主页列表');
  });

  testWidgets('主页排盘记录：批量删除支持全选与单选，删除前弹确认', (tester) async {
    var opened = 0;
    final state = await _pumpHome(tester, onOpened: () => opened++);

    // 进入批量模式
    await tester.tap(find.text('批量删除'));
    await tester.pumpAndSettle();
    expect(find.text('全选'), findsOneWidget);
    expect(find.text('删除所选'), findsOneWidget);

    // 只勾选一条（第一条的勾选圈）
    final circles = find.byIcon(Icons.radio_button_unchecked);
    expect(circles, findsNWidgets(2));
    await tester.ensureVisible(circles.first);
    await tester.tap(circles.first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('删除所选（1）'), findsOneWidget);

    // 点删除所选 → 弹确认；取消不删
    await tester.tap(find.text('删除所选（1）'));
    await tester.pumpAndSettle();
    expect(find.text('批量删除记录'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(state.history, hasLength(1));
    expect(await HistoryStore.load(scope: 'guest'), hasLength(1));

    // 全选 → 两条都勾上
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    expect(find.text('取消全选'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(2));
    expect(find.text('删除所选（2）'), findsOneWidget);

    // 确认批量删除
    await tester.tap(find.text('删除所选（2）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(state.history, isEmpty);
    expect(await HistoryStore.load(scope: 'guest'), isEmpty);
    expect(find.text('还没有排盘记录。排一张盘就会自动记在这里。'), findsOneWidget);
    expect(opened, 0);
  });
}
