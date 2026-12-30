/// 盘面 / 反推表单 / 画质面板的版式冒烟：390 宽不溢出。
///
/// 与 layout_smoke_test 同一套判据：RenderFlex 溢出会让 takeException 非空。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/shushu/models.dart';
import 'package:mojing_app/state/perf.dart';
import 'package:mojing_app/widgets/reverse_form.dart';
import 'package:mojing_app/widgets/shushu_result_view.dart';

Future<void> _pump(WidgetTester tester, Widget page, {PerfFlags? flags}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: MjTheme.build(),
      home: MjPerfScope(
        flags: flags ?? PerfFlags.fallback,
        child: Scaffold(body: SingleChildScrollView(child: page)),
      ),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 300));
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('六爻盘面：装卦表 + 键值，390 宽不溢出', (tester) async {
    const r = ShushuResult(
      kind: 'liuyao',
      title: '六爻',
      headline: '地天泰 · 三爻动',
      subtitle: '妻财持世',
      sections: [
        ShushuSection(
          title: '卦象',
          rows: [
            ShushuRow('本卦', '地天泰'),
            ShushuRow('变卦', '地泽临'),
          ],
        ),
      ],
      lines: [
        YaoLine(yang: true, moving: false, position: 1, ganZhi: '甲子', relation: '妻财', beast: '青龙'),
        YaoLine(yang: false, moving: true, position: 2, ganZhi: '乙丑', relation: '官鬼', beast: '玄武'),
        YaoLine(yang: true, moving: false, position: 3, ganZhi: '丙寅', relation: '子孙', beast: '白虎'),
        YaoLine(yang: true, moving: false, position: 4, ganZhi: '丁卯', relation: '父母', beast: '腾蛇'),
        YaoLine(yang: false, moving: false, position: 5, ganZhi: '戊辰', relation: '兄弟', beast: '勾陈'),
        YaoLine(yang: true, moving: false, position: 6, ganZhi: '己巳', relation: '兄弟', beast: '朱雀'),
      ],
      disclaimer: '口径：京房八宫纳甲。',
    );

    await _pump(
      tester,
      const ShushuResultView(
        result: r,
        datetime: '2026-12-14T14:00',
        methodLabel: '六爻',
      ),
    );
    expect(find.text('地天泰 · 三爻动'), findsAtLeastNWidgets(1));
    expect(find.text('上爻'), findsOneWidget);
    expect(find.text('初爻'), findsOneWidget);
    expect(find.textContaining('京房八宫纳甲'), findsOneWidget);
  });

  testWidgets('奇门九宫盘面：九宫格 3 列不溢出', (tester) async {
    const r = ShushuResult(
      kind: 'qimen',
      title: '奇门遁甲',
      headline: '阳遁三局',
      sections: [],
      grid: [
        '1宫\n天蓬 · 休门',
        '2宫\n天芮 · 死门\n九天 · 丙/丁',
        '3宫\n天冲 · 伤门',
        '4宫\n天辅 · 杜门',
        '5宫\n中宫',
        '6宫\n天心 · 开门',
        '7宫\n天柱 · 惊门',
        '8宫\n天任 · 生门',
        '9宫\n天英 · 景门',
      ],
    );
    await _pump(
      tester,
      const ShushuResultView(
        result: r,
        datetime: '2026-12-14T14:00',
        methodLabel: '奇门遁甲',
      ),
    );
    expect(find.text('阳遁三局'), findsAtLeastNWidgets(1));
    expect(find.text('九宫布局'), findsOneWidget);
  });

  testWidgets('低画质档位下盘面仍可渲染（无模糊、无动画）', (tester) async {
    const r = ShushuResult(
      kind: 'huangji',
      title: '皇极经世',
      headline: '元会运世',
      sections: [
        ShushuSection(title: '元会', rows: [ShushuRow('会', '午会')]),
      ],
    );
    await _pump(
      tester,
      const ShushuResultView(
        result: r,
        datetime: '2026-12-14T14:00',
        methodLabel: '皇极经世',
      ),
      flags: const PerfFlags(
        tier: PerfTier.ultralow,
        fps: 30,
        glass: GlassSettings.defaults,
      ),
    );
    expect(find.text('元会运世'), findsAtLeastNWidgets(1));
  });

  testWidgets('时辰反推表单：可渲染且默认带一件大事', (tester) async {
    var submitted = false;
    await _pump(
      tester,
      ReverseForm(onSubmit: (_) => submitted = true),
    );
    expect(find.text('── 出生信息（公历）──'), findsOneWidget);
    expect(find.text('反推时辰'), findsOneWidget);
    expect(submitted, isFalse);
  });
}
