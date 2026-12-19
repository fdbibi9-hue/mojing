/// 流派数据与切换条：默认选第一个；单流派不显示切换。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/schools.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/widgets/school_chips.dart';

void main() {
  test('网页端登记的门都有流派', () {
    for (final m in ['liuyao', 'meihua', 'xiaoliuren', 'qimen', 'daliuren',
        'jinkou', 'astrology', 'qizheng', 'bazhai', 'xuankong', 'huangli',
        'wuyun', 'huangji', 'tarot', 'lenormand', 'ziwei', 'bazi', 'vedic']) {
      expect(schoolsOf(m).length, greaterThanOrEqualTo(2), reason: '$m 应有流派');
    }
  });

  test('用户点名的门：姓名学 / 太乙 / 签占 / 如尼 / 骰子已补流派', () {
    for (final m in ['name', 'taiyi', 'lingqian', 'rune', 'dice']) {
      expect(schoolsOf(m).length, greaterThanOrEqualTo(2), reason: '$m 应有流派');
    }
  });

  test('未登记的门返回空列表', () {
    expect(schoolsOf('ask'), isEmpty);
    expect(schoolsOf('不存在'), isEmpty);
  });

  test('单流派不显示切换条', () {
    expect(schoolsOf('dream').length, 1);
  });

  testWidgets('切换条：显示全部流派并回调选中项', (tester) async {
    var picked = -1;
    await tester.pumpWidget(
      MaterialApp(
        theme: MjTheme.build(),
        home: Scaffold(
          body: SchoolChips(
            schools: schoolsOf('liuyao'),
            index: 0,
            onChanged: (i) => picked = i,
          ),
        ),
      ),
    );
    expect(find.text('纳甲筮法'), findsOneWidget);
    expect(find.text('六爻意象'), findsOneWidget);
    expect(find.textContaining('默认 纳甲筮法'), findsOneWidget);

    await tester.tap(find.text('六爻意象'));
    await tester.pump();
    expect(picked, 1);
  });

  testWidgets('单流派时不渲染任何东西', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MjTheme.build(),
        home: Scaffold(
          body: SchoolChips(
            schools: schoolsOf('dream'),
            index: 0,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('流派'), findsNothing);
  });
}
