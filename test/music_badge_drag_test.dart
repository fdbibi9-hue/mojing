/// v1.7.10 回归：悬浮音乐徽标必须跟手同向移动（之前纵向反向）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/widgets/music_mini.dart';

void main() {
  testWidgets('音乐悬浮徽标拖动方向与手指一致', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Stack(children: [MusicBadge()]),
        ),
      ),
    );
    await tester.pump();

    Positioned pos() => tester.widget<Positioned>(
          find.descendant(
            of: find.byType(MusicBadge),
            matching: find.byType(Positioned),
          ).first,
        );

    final start = pos();
    expect(start.left, 400 - 44 - 16);
    expect(start.top, 800 - 186);

    DragUpdateDetails drag(double dx, double dy) =>
        DragUpdateDetails(delta: Offset(dx, dy), globalPosition: Offset.zero);

    final gd = tester.widget<GestureDetector>(
      find.descendant(
        of: find.byType(MusicBadge),
        matching: find.byType(GestureDetector),
      ).first,
    );

    // 手指向左上拖 (-20, -40)：徽标应同向左移 20、上移 40。
    // 之前纵向写成 +，会变成向下跑（反方向）。
    gd.onPanUpdate!(drag(-20, -40));
    await tester.pump();
    final afterUp = pos();
    expect(afterUp.left, closeTo(start.left! - 20, 0.01));
    expect(afterUp.top, closeTo(start.top! - 40, 0.01));

    // 再向右下拖 (10, 50)：徽标应右移 10、下移 50。
    gd.onPanUpdate!(drag(10, 50));
    await tester.pump();
    final afterDown = pos();
    expect(afterDown.left, closeTo(afterUp.left! + 10, 0.01));
    expect(afterDown.top, closeTo(afterUp.top! + 50, 0.01));
  });
}
