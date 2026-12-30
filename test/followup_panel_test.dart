import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/widgets/followup_panel.dart';

void main() {
  const base = [
    {'role': 'user', 'content': '请解读这张盘'},
    {'role': 'assistant', 'content': '这是首解正文，不少于一千字的详细分析。'},
  ];

  Widget wrap(Widget child) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: child),
      ),
    );
  }

  testWidgets('追问发送完整上下文并展示回答卡片', (tester) async {
    final calls = <Map<String, dynamic>>[];
    await tester.pumpWidget(wrap(
      FollowUpPanel(
        baseMessages: base,
        onAsk: (q, history, {required requestId, onProgress}) async {
          calls.add({'q': q, 'history': history, 'reqId': requestId});
          onProgress?.call(const AiProgress(fraction: 0.2, chars: 120, etaSeconds: 12, stage: '生成中'));
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return const InterpretResult(text: '这是第一轮追问的回答', modelId: 'deepseek-test');
        },
      ),
    ));

    expect(find.byKey(const ValueKey('followup-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('followup-input')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('followup-input')), '财运怎么样？');
    await tester.tap(find.byKey(const ValueKey('followup-send-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(calls, hasLength(1));
    expect(calls[0]['q'], '财运怎么样？');
    final hist = calls[0]['history'] as List<Map<String, String>>;
    expect(hist, hasLength(3));
    expect(hist[0]['content'], '请解读这张盘');
    expect(hist[1]['content'], contains('首解正文'));
    expect(hist[2]['content'], '财运怎么样？');
    expect((calls[0]['reqId'] as String).isNotEmpty, isTrue);

    expect(find.text('追问 1 的回答'), findsOneWidget);
    expect(find.text('这是第一轮追问的回答'), findsOneWidget);
    expect(find.textContaining('deepseek-test'), findsOneWidget);
  });

  testWidgets('多轮追问历史只串联已成功轮次，推荐胶囊可直接发送', (tester) async {
    final histories = <List<Map<String, String>>>[];
    var round = 0;
    await tester.pumpWidget(wrap(
      FollowUpPanel(
        baseMessages: base,
        suggestions: const ['推荐问题甲'],
        onAsk: (q, history, {required requestId, onProgress}) async {
          round++;
          histories.add([...history.map((m) => {...m})]);
          if (round == 1) {
            return const InterpretResult(text: '', error: '模拟网络繁忙');
          }
          return InterpretResult(text: '第 $round 轮成功回答');
        },
      ),
    ));

    // 点击推荐问题 -> 失败 -> 重试复用同一 requestId
    await tester.tap(find.byKey(const ValueKey('followup-suggestion-0')));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('模拟网络繁忙'), findsOneWidget);

    await tester.tap(find.text('重试 · 不重复扣分'));
    await tester.pump();
    await tester.pump();
    expect(find.text('第 2 轮成功回答'), findsOneWidget);
    // 失败的轮次只保留重试成功后的那一份 Q/A
    expect(histories[1], hasLength(3));

    await tester.enterText(find.byKey(const ValueKey('followup-input')), '后续再问一个');
    await tester.tap(find.byKey(const ValueKey('followup-send-button')));
    await tester.pump();
    await tester.pump();
    expect(histories[2], hasLength(5));
    expect(histories[2][2]['role'], 'user');
    expect(histories[2][2]['content'], '推荐问题甲');
    expect(histories[2][3]['role'], 'assistant');
    expect(histories[2][3]['content'], '第 2 轮成功回答');
    expect(histories[2][4]['content'], '后续再问一个');
  });

  testWidgets('失败重试复用同一 requestId，进行中禁用并发发送', (tester) async {
    final reqIds = <String>[];
    final completer = Completer<InterpretResult>();
    var n = 0;
    await tester.pumpWidget(wrap(
      FollowUpPanel(
        baseMessages: base,
        onAsk: (q, history, {required requestId, onProgress}) async {
          reqIds.add(requestId);
          n++;
          if (n == 1) return completer.future;
          return const InterpretResult(text: '重试成功');
        },
      ),
    ));

    await tester.enterText(find.byKey(const ValueKey('followup-input')), '问题');
    await tester.tap(find.byKey(const ValueKey('followup-send-button')));
    await tester.pump();
    expect(find.text('回答中…'), findsOneWidget);

    // busy 时点击无效
    await tester.tap(find.byKey(const ValueKey('followup-send-button')), warnIfMissed: false);
    await tester.pump();
    expect(reqIds, hasLength(1));

    completer.completeError(StateError('socket closed'));
    await tester.pump();
    await tester.pump();
    expect(find.text('重试 · 不重复扣分'), findsOneWidget);

    await tester.tap(find.text('重试 · 不重复扣分'));
    await tester.pump();
    await tester.pump();
    expect(reqIds, hasLength(2));
    expect(reqIds[0], reqIds[1]);
    expect(find.text('重试成功'), findsOneWidget);
  });
}
