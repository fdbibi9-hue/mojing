/// v2.0.0 回归：出生时间再次编辑必须还原用户填写的精确钟点，而不是申时固定 15:00。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/widgets/birth_form.dart';

void main() {
  testWidgets('有 origInput 时回填精确日期与钟点（16:37 不再是 15:00）', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    BirthInfo? submitted;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BirthForm(
            initial: const BirthInfo(
              year: 2008,
              month: 12,
              day: 28,
              hour: 8, // 申时，旧逻辑会反推成 15:00
              gender: 'male',
              province: '北京市',
              city: '北京',
              longitude: 116.4,
              origInput: OrigInput(
                year: 2008,
                month: 12,
                day: 28,
                clockHour: 16,
                clockMinute: 37,
              ),
            ),
            onSubmit: (b) => submitted = b,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('16时'), findsOneWidget);
    expect(find.text('37分'), findsOneWidget);
    expect(find.text('15时'), findsNothing);
    expect(find.text('北京市 · 北京'), findsOneWidget);

    await tester.tap(find.text('开始排盘'));
    await tester.pumpAndSettle();
    expect(submitted, isNotNull);
    expect(submitted!.hour, 8);
    expect(submitted!.origInput?.clockHour, 16);
    expect(submitted!.origInput?.clockMinute, 37);
    expect(submitted!.province, '北京市');
  });

  testWidgets('旧记录没有 origInput 时按原时辰起点回填，不崩溃', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BirthForm(
            initial: const BirthInfo(
              year: 1990,
              month: 5,
              day: 9,
              hour: 7, // 未时
              gender: 'female',
            ),
            onSubmit: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('13时'), findsOneWidget);
    expect(find.text('00分'), findsOneWidget);
  });
}
