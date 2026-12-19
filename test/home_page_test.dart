/// 主页点击回归（v1.7.8 液态玻璃改版后）。
///
/// 锁死三件事：
///   1. 「开始排盘」必须回调 onStartChart；
///   2. 01 三盘立命：紫微直开主盘，其余命类点开「其他」后按路由打开；
///   3. 02 站内概览已删除；03 排盘记录在 AppScope 下可正常构建（空记录不崩）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/home_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('主页入口全部可点', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var starts = 0;
    var catalogs = 0;
    final kinds = <String>[];
    final routes = <String>[];
    BirthInfo? lastOpened;

    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          theme: MjTheme.build(),
          home: Scaffold(
            backgroundColor: MjColors.inkDeepest,
            body: HomePage(
            onStartChart: () => starts++,
            onOpenCatalog: () => catalogs++,
            onOpenMainChart: kinds.add,
            onOpenRoute: routes.add,
            onOpenLastChart: (b) => lastOpened = b,
            lastBirth: BirthInfo(
              year: 1990,
              month: 5,
              day: 17,
              hour: 5,
              gender: 'male',
            ),
            lastCast: '1990-05-17 · 男',
          ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('开始排盘'));
    await tester.pump();
    expect(starts, 1, reason: '「开始排盘」必须可点');

    // 旧入口「三盘与全部术数」与 02 站内概览已删除
    expect(find.text('三盘与全部术数'), findsNothing);
    expect(find.text('站内概览'), findsNothing, reason: '02 站内概览板块应已删除');
    expect(find.text('LOCAL'), findsNothing, reason: '站内概览三格统计不应再出现');

    // 01 三盘立命：紫微斗数直接开主盘
    await tester.ensureVisible(find.text('紫微斗数'));
    await tester.pump();
    await tester.tap(find.text('紫微斗数'));
    await tester.pump();
    expect(kinds, ['ziwei'], reason: '紫微一行必须打开主盘');

    // 其余命类点开「其他」后按路由打开
    final other = find.textContaining('其他 ·');
    await tester.ensureVisible(other);
    await tester.pump();
    await tester.tap(other);
    await tester.pump();
    final bazi = find.text('四柱八字');
    expect(bazi, findsOneWidget, reason: '点开后应列出其余命类');
    await tester.ensureVisible(bazi);
    await tester.pump();
    await tester.tap(bazi);
    await tester.pump();
    expect(routes, ['/bazi'], reason: '其余命类按路由打开');

    // 03 全部排盘记录：新增入口位于模型介绍之后
    final records = find.textContaining('排盘记录');
    await tester.ensureVisible(records.last);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(lastOpened, isNull, reason: '未点击时不会误触打开记录');
    expect(catalogs, 0, reason: '旧目录入口不再出现在主页');
  });
}