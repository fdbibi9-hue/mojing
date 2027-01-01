import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/widgets/interpret_mode_bar.dart';

void main() {
  testWidgets('紫微三档口径完整显示且窄屏不截断', (tester) async {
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
              system: 'ziwei',
              methodId: 'ziwei',
              fullEnabled: false,
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('墨荆专属'), findsWidgets);
    expect(find.textContaining('快速'), findsWidgets);
    expect(find.textContaining('完整'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
