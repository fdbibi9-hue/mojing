/// 安卓防卡顿：单页实时 BackdropFilter 不得超过 MjPerf.maxGlassPerPage。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/main.dart';
import 'package:mojing_app/pages/catalog_page.dart';
import 'package:mojing_app/pages/home_page.dart';
import 'package:mojing_app/pages/knowledge_page.dart';
import 'package:mojing_app/pages/profile_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/perf.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool needState = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  Widget body = child;
  if (needState) {
    body = AppScope(state: AppState(), child: body);
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: MjTheme.build(),
      home: MjPerfScope(
        flags: PerfFlags.fallback,
        child: Scaffold(body: body),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  // 我的页版本读取有 3 秒兜底计时器，收尾前走完以免 pending timer。
  await tester.pump(const Duration(seconds: 4));
}

int _blurCount(WidgetTester tester) =>
    tester.widgetList(find.byType(BackdropFilter)).length;

void main() {
  test('单页玻璃上限为 5', () {
    expect(MjPerf.maxGlassPerPage, 5);
  });

  testWidgets('主页活跃 BackdropFilter 不超过上限', (tester) async {
    await _pump(
      tester,
      HomePage(
        onStartChart: () {},
        onOpenCatalog: () {},
        onOpenMainChart: (_) {},
        onOpenRoute: (_) {},
      ),
      needState: true,
    );
    expect(_blurCount(tester), lessThanOrEqualTo(MjPerf.maxGlassPerPage));
  });

  testWidgets('术数目录活跃 BackdropFilter 不超过上限', (tester) async {
    await _pump(
      tester,
      CatalogPage(onOpenShushu: (_) {}, onOpenMainChart: (_) {}),
    );
    expect(_blurCount(tester), lessThanOrEqualTo(MjPerf.maxGlassPerPage));
  });

  testWidgets('知识库活跃 BackdropFilter 不超过上限', (tester) async {
    await _pump(
      tester,
      KnowledgePage(onOpenShushu: (_) {}),
    );
    expect(_blurCount(tester), lessThanOrEqualTo(MjPerf.maxGlassPerPage));
  });

  testWidgets('我的页活跃 BackdropFilter 不超过上限', (tester) async {
    await _pump(tester, const ProfilePage(), needState: true);
    expect(_blurCount(tester), lessThanOrEqualTo(MjPerf.maxGlassPerPage));
  });

  testWidgets('主壳含底栏时活跃 BackdropFilter 不超过上限', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          theme: MjTheme.build(),
          home: const MjPerfScope(
            flags: PerfFlags.fallback,
            child: RootShell(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_blurCount(tester), lessThanOrEqualTo(MjPerf.maxGlassPerPage));
    await tester.pump(const Duration(seconds: 4));
  });
}
