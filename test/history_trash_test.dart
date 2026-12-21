/// 排盘记录回收站：删除移入回收站、可恢复、可彻底删除，并跟随本地存储持久化。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/trash_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/stores.dart';
import 'package:shared_preferences/shared_preferences.dart';

CastHistoryEntry _cast() => const CastHistoryEntry(
  method: 'liuyao',
  title: '六爻',
  headline: '测试起课',
  input: {'name': '测试起课'},
  at: 1766000000000,
);

void main() {
  test('命盘回收站：删除移入回收站，重启后仍在，可恢复与彻底删除', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await state.bootstrap();
    const birth = BirthInfo(
      year: 2008,
      month: 12,
      day: 28,
      hour: 8,
      gender: 'male',
      name: '测试命盘',
      city: '北京',
    );
    await state.rememberBirth(birth);
    await state.removeHistory(birth);
    expect(state.history, isEmpty);
    expect(state.historyTrash, hasLength(1));

    // 模拟重启：重新 bootstrap 应能从本地读回回收站
    final restarted = AppState();
    await restarted.bootstrap();
    expect(restarted.historyTrash, hasLength(1));
    expect(restarted.historyTrash.first.birth.name, '测试命盘');

    await restarted.restoreHistoryTrash(restarted.historyTrash);
    expect(restarted.history, hasLength(1));
    expect(restarted.historyTrash, isEmpty);

    await restarted.removeHistory(birth);
    await restarted.purgeHistoryTrash(restarted.historyTrash);
    expect(restarted.historyTrash, isEmpty);
    expect(restarted.history, isEmpty);
  });

  test('起课回收站：软删除、恢复排序、彻底删除与清空', () async {
    SharedPreferences.setMockInitialValues({});
    final c = _cast();
    await HistoryStore.add(c, scope: 'u1');
    await HistoryStore.removeEntry(c, scope: 'u1');
    expect(await HistoryStore.load(scope: 'u1'), isEmpty);
    expect(await HistoryStore.loadTrash(scope: 'u1'), hasLength(1));

    await HistoryStore.restoreTrash(
      await HistoryStore.loadTrash(scope: 'u1'),
      scope: 'u1',
    );
    expect(await HistoryStore.load(scope: 'u1'), hasLength(1));
    expect(await HistoryStore.loadTrash(scope: 'u1'), isEmpty);

    await HistoryStore.removeEntry(c, scope: 'u1');
    await HistoryStore.purgeTrash(
      await HistoryStore.loadTrash(scope: 'u1'),
      scope: 'u1',
    );
    expect(await HistoryStore.loadTrash(scope: 'u1'), isEmpty);
    expect(await HistoryStore.load(scope: 'u1'), isEmpty);

    await HistoryStore.add(c, scope: 'u1');
    await HistoryStore.removeEntry(c, scope: 'u1');
    await HistoryStore.emptyTrash(scope: 'u1');
    expect(await HistoryStore.loadTrash(scope: 'u1'), isEmpty);
  });

  testWidgets('回收站页面：逐条恢复并可彻底删除', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState();
    const birth = BirthInfo(
      year: 1990,
      month: 5,
      day: 17,
      hour: 5,
      gender: 'male',
      name: '回收站命盘',
    );
    await state.rememberBirth(birth);
    await state.removeHistory(birth);
    await HistoryStore.add(_cast(), scope: 'guest');
    await HistoryStore.removeEntry(_cast(), scope: 'guest');

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(theme: MjTheme.build(), home: const TrashPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('回收站'), findsOneWidget);
    expect(find.text('回收站命盘'), findsOneWidget);
    expect(find.text('测试起课'), findsOneWidget);

    // 恢复命盘
    await tester.tap(find.text('恢复').first);
    await tester.pumpAndSettle();
    expect(state.history, hasLength(1));
    expect(state.historyTrash, isEmpty);

    // 恢复起课
    await tester.tap(find.text('恢复').first);
    await tester.pumpAndSettle();
    expect(await HistoryStore.load(scope: 'guest'), hasLength(1));
    expect(find.text('回收站是空的。'), findsOneWidget);

    // 再次删除后重新进入回收站，逐条彻底删除
    await state.removeHistory(birth);
    await HistoryStore.removeEntry(_cast(), scope: 'guest');
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const TrashPage(key: ValueKey('trash-again')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('彻底删除'), findsNWidgets(2));
    await tester.tap(find.text('彻底删除').first);
    await tester.pumpAndSettle();
    expect(find.text('彻底删除记录'), findsOneWidget);
    final confirm = find.widgetWithText(TextButton, '彻底删除');
    expect(confirm, findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('彻底删除'), findsOneWidget);
  });
}
