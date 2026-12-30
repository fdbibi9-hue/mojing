import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/widgets/interpret_mode_bar.dart';

void main() {
  testWidgets('三档口径完整显示且窄屏不截断', (tester) async {
    MjColors.apply(MjThemeStyle.ink);
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: InterpretModeBar(
              mode: InterpretMode.quick,
              onChanged: (_) {},
              system: 'standard',
              localEnabled: false,
              fullEnabled: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text('本地 · 未收录'), findsOneWidget);
    expect(find.text('快速 · 20 分'), findsOneWidget);
    expect(find.text('完整解读 · 资料整理中'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
