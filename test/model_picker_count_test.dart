import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/widgets/model_picker.dart';

AiModel _m(String label, {bool smart = false}) => AiModel(
      id: label,
      label: label,
      smart: smart,
    );

void main() {
  test('款数只统计当前可见模型（群组过滤后）', () {
    final visible = [
      _m('✦ 智能', smart: true),
      _m('GPT 6.3 Astra'),
      _m('Claude Sonnet 4.5'),
      _m('DeepSeek V4.1 Flash 0731'),
      _m('未收录的新模型'),
    ];
    final groups = groupModelsByTier(visible);
    final byTitle = {for (final g in groups) g.title: g.items.length};
    expect(byTitle['轻羽'], 1);
    expect(byTitle['长河'], 2);
    expect(byTitle['其他'], 1);
    expect(byTitle.containsKey('汉风'), isFalse);
  });

  testWidgets('档位标题显示动态款数', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ModelTierHeader(title: '长河', count: 2),
              ModelTierHeader(title: '其他', count: 3),
            ],
          ),
        ),
      ),
    );
    expect(find.text('长河 · 2 款'), findsOneWidget);
    expect(find.text('其他 · 3 款'), findsOneWidget);
  });
}
