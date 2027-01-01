import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/widgets/interpret_result.dart';

void main() {
  group('解读结果缓存', () {
    test('三档各自独立，互不覆盖', () {
      final cache = InterpretCache();
      cache.setSuccess(InterpretMode.quick, '快速正文');
      cache.setSuccess(InterpretMode.full, '完整正文');
      cache.setSuccess(InterpretMode.exclusive, '专属正文');
      expect(cache.textFor(InterpretMode.quick), '快速正文');
      expect(cache.textFor(InterpretMode.full), '完整正文');
      expect(cache.textFor(InterpretMode.exclusive), '专属正文');
    });

    test('忙碌 / 错误 / 请求号按档位隔离，重试复用请求号', () {
      final cache = InterpretCache();
      cache.setBusy(InterpretMode.quick, true);
      expect(cache.isBusy(InterpretMode.quick), isTrue);
      expect(cache.isBusy(InterpretMode.full), isFalse);

      var created = 0;
      String make() => 'req-${++created}';
      final first = cache.requestIdFor(InterpretMode.quick, make);
      final retry = cache.requestIdFor(InterpretMode.quick, make);
      expect(first, 'req-1');
      expect(retry, 'req-1');
      expect(created, 1);

      cache.setError(InterpretMode.quick, '超时');
      expect(cache.errorFor(InterpretMode.quick), '超时');
      expect(cache.errorFor(InterpretMode.full), isNull);

      cache.setBusy(InterpretMode.quick, false);
      cache.setSuccess(InterpretMode.quick, '快速正文');
      expect(cache.isBusy(InterpretMode.quick), isFalse);
      expect(cache.errorFor(InterpretMode.quick), isNull);
      expect(cache.textFor(InterpretMode.quick), '快速正文');
    });


    test('finish 只结算当前请求，旧请求晚到不误关新请求的忙碌态', () {
      final cache = InterpretCache();
      final oldId = cache.requestIdFor(InterpretMode.quick, () => 'req-old');
      cache.setBusy(InterpretMode.quick, true);
      cache.clear();
      final newId = cache.requestIdFor(InterpretMode.quick, () => 'req-new');
      cache.setBusy(InterpretMode.quick, true);
      expect(newId, isNot(oldId));

      cache.finish(InterpretMode.quick, oldId, success: true);
      expect(cache.isBusy(InterpretMode.quick), isTrue,
          reason: '旧请求收尾不能关掉新请求');

      cache.finish(InterpretMode.quick, newId, success: true);
      expect(cache.isBusy(InterpretMode.quick), isFalse);
      expect(cache.requestIdFor(InterpretMode.quick, () => 'req-next'), 'req-next',
          reason: '成功后请求号清空，下次是新请求');
    });
    test('clear 清空所有档位', () {
      final cache = InterpretCache();
      cache.setSuccess(InterpretMode.quick, '本地正文');
      cache.setError(InterpretMode.quick, '错误');
      cache.setBusy(InterpretMode.full, true);
      cache.clear();
      expect(cache.textFor(InterpretMode.quick), isNull);
      expect(cache.errorFor(InterpretMode.quick), isNull);
      expect(cache.isBusy(InterpretMode.full), isFalse);
    });
  });

  testWidgets('解读结果卡：正文可选择 + 一键复制全文', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: InterpretResultCard(
              title: '紫微斗数 · 快速',
              text: '第一段解读正文。\n第二段解读正文。',
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('interpret-result-card')), findsOneWidget);
    expect(find.text('紫微斗数 · 快速'), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('长按正文可选择任意片段复制'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('interpret-copy-all')));
    await tester.pump();
    expect(copied, '第一段解读正文。\n第二段解读正文。');
    expect(find.text('已复制解读全文'), findsOneWidget);
  });
}
