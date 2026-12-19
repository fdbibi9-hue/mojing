import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/engine/lifekline.dart';
import 'package:mojing_app/engine/lifekline_more.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/widgets/life_kline.dart';

void main() {
  const birth = BirthInfo(
    year: 1990,
    month: 6,
    day: 15,
    hour: 6,
    gender: 'male',
  );

  testWidgets('人生 K 线：小屏可打开全屏，顶部有术数差异提示且可点选', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = buildNumerologyLifeKLine(birth);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LifeKLineEntry(system: KLineSystem.numerology, data: data),
          ),
        ),
      ),
    );
    await tester.tap(find.text('全屏'));
    await tester.pumpAndSettle();

    expect(find.text(kLifeKLineNotice), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    // 点击图表右侧，应选到更靠后的年份。
    final chart = find.byType(CustomPaint).last;
    final box = tester.getRect(chart);
    await tester.tapAt(Offset(box.left + box.width * 0.9, box.center.dy));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}