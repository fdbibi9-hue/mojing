/// 液态玻璃视觉快照：仅用于本地检查全屏光场、玻璃卡片、页头与底栏的合成效果。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_flavor.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/main.dart';
import 'package:mojing_app/pages/catalog_page.dart';
import 'package:mojing_app/pages/comprehensive_page.dart';
import 'package:mojing_app/pages/home_page.dart';
import 'package:mojing_app/pages/knowledge_page.dart';
import 'package:mojing_app/pages/profile_page.dart';
import 'package:mojing_app/state/app_state.dart';

Future<void> _shoot(
  WidgetTester tester,
  String name,
  Widget child, {
  bool needState = false,
}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  Widget body = RepaintBoundary(
    key: const ValueKey('shot'),
    child: Material(color: Colors.transparent, child: child),
  );
  if (needState) {
    body = AppScope(state: AppState(), child: body);
  }
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MjTheme.build(),
      home: body,
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  final ex = tester.takeException();
  if (ex != null) {
    debugPrint('MJERR $name: $ex');
  }
  // 截图后再在下方统一断言，先看清版式再修溢出。
  await expectLater(
    find.byKey(const ValueKey('shot')),
    matchesGoldenFile('goldens/$name.png'),
  );
  expect(ex, isNull, reason: '$name: $ex');
  // 等页面里的 3 秒版本读取超时计时器走完，避免测试收尾报 pending timer。
  await tester.pump(const Duration(seconds: 4));
}

void main() {
  // 32 位无特效版在构建时关闭液态玻璃与沉浸光感，不参与全特效视觉快照比对。
  if (kNoEffectsBuild) {
    test('liquid glass visual goldens', () {}, skip: '32 位无特效版无液态玻璃特效');
    return;
  }
  testWidgets('visual home', (tester) async {
    await _shoot(
      tester,
      'liquid_home',
      HomePage(
        onStartChart: () {},
        onOpenCatalog: () {},
        onOpenMainChart: (_) {},
        onOpenRoute: (_) {},
      ),
      needState: true,
    );
  });

  testWidgets('visual catalog', (tester) async {
    await _shoot(
      tester,
      'liquid_catalog',
      CatalogPage(onOpenShushu: (_) {}, onOpenMainChart: (_) {}),
    );
  });

  testWidgets('visual knowledge', (tester) async {
    await _shoot(
      tester,
      'liquid_knowledge',
      KnowledgePage(onOpenShushu: (_) {}),
    );
  });

  testWidgets('visual comprehensive', (tester) async {
    await _shoot(
      tester,
      'liquid_comprehensive',
      ComprehensivePage(onOpenShushu: (_) {}),
      needState: true,
    );
  });

  testWidgets('visual root shell with liquid bottom nav', (tester) async {
    await _shoot(
      tester,
      'liquid_shell',
      const RootShell(),
      needState: true,
    );
  });

  testWidgets('visual profile', (tester) async {
    await _shoot(
      tester,
      'liquid_profile',
      const ProfilePage(),
      needState: true,
    );
  });
}