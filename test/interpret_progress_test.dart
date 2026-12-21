import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/widgets/interpret_result.dart';

void main() {
  test('429 与限流文案识别为可重试失败，不当作正常解读', () {
    expect(isRetryableAnswerText(''), isTrue);
    expect(isRetryableAnswerText('HTTP 429 Too Many Requests'), isTrue);
    expect(isRetryableAnswerText('{"error":"rate_limit_exceeded"}'), isTrue);
    expect(isRetryableAnswerText('【解读未完成】AI 服务响应超时，请稍后重试'), isTrue);
    final longAnswer = '命宫紫微坐子，属于安稳厚重的底色。' * 40;
    expect(isRetryableAnswerText(longAnswer), isFalse);
  });

  test('解读缓存按档位记录并清理进度', () {
    final cache = InterpretCache();
    const m = InterpretMode.quick;
    cache.setBusy(m, true);
    cache.setProgress(
      m,
      const AiProgress(
        fraction: 0.42,
        etaSeconds: 18,
        elapsedSeconds: 7,
        stage: '正在生成解读…',
        chars: 320,
      ),
    );
    expect(cache.progressFor(m)?.etaSeconds, 18);
    final id = cache.requestIdFor(m, () => 'req-1');
    cache.finish(m, id, success: true);
    expect(cache.isBusy(m), isFalse);
    expect(cache.progressFor(m), isNull);
  });

  testWidgets('解读进度卡片展示进度条与预计等待时间', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: InterpretProgressCard(
            progress: AiProgress(
              fraction: 0.42,
              etaSeconds: 18,
              elapsedSeconds: 7,
              stage: '正在生成解读…',
              chars: 320,
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('interpret-progress-bar')), findsOneWidget);
    expect(find.textContaining('预计还需 18 秒'), findsOneWidget);
    expect(find.textContaining('已等待 7 秒'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byKey(const ValueKey('interpret-progress-bar')),
    );
    expect(bar.value, closeTo(0.42, 0.001));
  });
}
