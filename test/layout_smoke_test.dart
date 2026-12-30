/// 页面版式冒烟：知识库 / 古籍库 / 紫微专题 / 命盘盘面。
///
/// 目的不是像素对比，而是把「小屏溢出」变成测试失败：
/// Flutter 在 RenderFlex 溢出时会往 `tester.takeException()` 抛异常，
/// 只要页面在 390×844 下 pump 得过去，真机上就不会出现黄黑条。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/pages/knowledge_page.dart';
import 'package:mojing_app/pages/knowledge_star_page.dart';
import 'package:mojing_app/engine/synthesis.dart';
import 'package:mojing_app/pages/library_page.dart';
import 'package:mojing_app/pages/synthesis_page.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/widgets/chart_board.dart';

Future<void> _pump(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: MjTheme.build(),
      home: page,
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 300));
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('知识库总入口：390 宽不溢出', (tester) async {
    await _pump(tester, const KnowledgePage());
    expect(find.text('知识库'), findsOneWidget);
    expect(find.text('紫微星曜'), findsWidgets);
  });

  testWidgets('紫微专题详情：原文对照与内链', (tester) async {
    await _pump(
      tester,
      const KnowledgeStarPage(star: '紫微', topicKey: 'overview'),
    );
    // 标题 + 内链各一处；这里只要求出现，不锁数量
    expect(find.text('紫微入命宫'), findsWidgets);
  });

  testWidgets('古籍库首页', (tester) async {
    await _pump(tester, const LibraryPage());
    expect(find.text('倪师方法论 · 古籍原典库'), findsOneWidget);
  });

  testWidgets('人生五问：390 宽不溢出', (tester) async {
    const birth = BirthInfo(
      year: 1990,
      month: 5,
      day: 17,
      hour: 5,
      gender: 'male',
    );
    for (final kind in SynthKind.values) {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        AppScope(
          state: AppState(),
          child: MaterialApp(
            theme: MjTheme.build(),
            home: SynthesisPage(kind: kind, birth: birth),
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: '${kind.slug} 版式溢出');
      expect(find.text(kind.label), findsWidgets);
    }
  });

  testWidgets('古籍章节阅读', (tester) async {
    await _pump(
      tester,
      const LibraryChapterPage(bookSlug: 'quanshu', chapterIndex: 0),
    );
    expect(find.textContaining('十二宫论'), findsWidgets);
  });

  testWidgets('古籍检索结果', (tester) async {
    await _pump(tester, const LibrarySearchPage(query: '紫微'));
    expect(find.textContaining('共找到'), findsOneWidget);
  });

  testWidgets('命盘盘面：十二宫 + 四化 + 三方四正', (tester) async {
    final chart = generateChart(
      BirthInfo(year: 1990, month: 5, day: 17, hour: 5, gender: 'male'),
      lunar: const LunarBridgeImpl(),
      now: DateTime(2026, 12, 13),
    );
    await _pump(
      tester,
      Scaffold(
        backgroundColor: MjColors.inkBase,
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ChartBoard(chart: chart),
        ),
      ),
    );
    expect(find.text('紫微斗数命盘'), findsOneWidget);
    expect(find.text('本命'), findsOneWidget);
    expect(find.text('复制盘面'), findsOneWidget);

    await tester.tap(find.text('命宫').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('ziwei-palace-insight')), findsOneWidget);
    expect(find.text('三方四正'), findsOneWidget);
  });
}
