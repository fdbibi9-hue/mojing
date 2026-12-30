/// v2.4.0 专项：阅读偏好、历史置顶/标签、长文阅读器、追问面板、公农历预览。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/design/tokens.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/state/app_state.dart';
import 'package:mojing_app/state/stores.dart';
import 'package:mojing_app/widgets/birth_form.dart';
import 'package:mojing_app/widgets/followup_panel.dart';
import 'package:mojing_app/widgets/interpret_result.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('阅读偏好持久化', () {
    test('字号、护眼、触感写入本机并可在下次启动读回', () async {
      final state = AppState();
      await state.bootstrap();
      expect(state.readingFontScale, 1.0);
      expect(state.eyeCareMode, isFalse);
      expect(state.hapticEnabled, isTrue);

      await state.setReadingFontScale(1.15);
      await state.setEyeCareMode(true);
      await state.setHapticEnabled(false);

      final again = AppState();
      await again.bootstrap();
      expect(again.readingFontScale, 1.15);
      expect(again.eyeCareMode, isTrue);
      expect(again.hapticEnabled, isFalse);
    });

    test('字号只落在 0.9 / 1.0 / 1.15 / 1.3 四档', () async {
      final state = AppState();
      await state.bootstrap();
      await state.setReadingFontScale(1.22);
      expect(state.readingFontScale, 1.15);
      await state.setReadingFontScale(2.0);
      expect(state.readingFontScale, 1.3);
    });
  });

  group('排盘历史置顶 / 标签与旧 JSON 兼容', () {
    test('旧起课 JSON 没有 pinned/tag 时仍能读回', () {
      final parsed = CastHistoryEntry.tryParse({
        'method': 'liuyao',
        'title': '六爻',
        'headline': '旧记录',
        'input': {'name': '旧记录'},
        'at': 1,
      });
      expect(parsed, isNotNull);
      expect(parsed!.pinned, isFalse);
      expect(parsed.tag, '');
    });

    test('起课记录可置顶并写标签，读回保持', () async {
      const entry = CastHistoryEntry(
        method: 'qimen',
        title: '奇门',
        headline: '问事业',
        input: {'question': '问事业'},
        at: 42,
      );
      await HistoryStore.add(entry, scope: 'guest');
      await HistoryStore.togglePin(entry, scope: 'guest');
      await HistoryStore.setTag(entry, '案例', scope: 'guest');
      final loaded = await HistoryStore.load(scope: 'guest');
      expect(loaded, hasLength(1));
      expect(loaded.first.pinned, isTrue);
      expect(loaded.first.tag, '案例');
    });

    test('旧命盘 JSON 没有 pinned/tag/kind 时仍能读回，并可置顶写标签', () async {
      SharedPreferences.setMockInitialValues({
        'mj.history': jsonEncode([
          {'y': 1990, 'm': 5, 'd': 17, 'h': 5, 'g': 'male', 'n': '旧档'},
        ]),
      });
      final state = AppState();
      await state.bootstrap();
      expect(state.history, hasLength(1));
      expect(state.history.first.name, '旧档');
      expect(state.isBirthPinned(state.history.first), isFalse);
      expect(state.birthTag(state.history.first), '');
      expect(state.birthKind(state.history.first), '');

      await state.toggleBirthPin(state.history.first);
      await state.setBirthTag(state.history.first, '本人');
      expect(state.isBirthPinned(state.history.first), isTrue);
      expect(state.birthTag(state.history.first), '本人');

      final again = AppState();
      await again.bootstrap();
      expect(again.isBirthPinned(again.history.first), isTrue);
      expect(again.birthTag(again.history.first), '本人');
    });
  });

  group('AI 历史容量与置顶', () {
    test('最多 100 条，置顶后读回仍在且标记为收藏', () async {
      for (var i = 0; i < 105; i++) {
        await AiHistoryStore.add(
          method: 'ziwei',
          title: '第 $i 条',
          mode: 'quick',
          text: '正文 $i',
          scope: 'cap',
        );
      }
      final all = await AiHistoryStore.load(scope: 'cap');
      expect(all.length, AiHistoryStore.max);
      expect(all.last.title, '第 5 条');

      final target = all.first;
      await AiHistoryStore.togglePin(target.id, scope: 'cap');
      final pinned = await AiHistoryStore.load(scope: 'cap');
      expect(pinned.firstWhere((e) => e.id == target.id).pinned, isTrue);

      await AiHistoryStore.togglePin(target.id, scope: 'cap');
      final unpinned = await AiHistoryStore.load(scope: 'cap');
      expect(unpinned.firstWhere((e) => e.id == target.id).pinned, isFalse);
    });

    test('旧 AI 历史 JSON 没有 pinned 字段时视为未收藏', () {
      final parsed = AiHistoryEntry.tryParse({
        'id': 'old-1',
        'method': 'bazi',
        'title': '四柱八字',
        'mode': 'full',
        'text': '旧解读正文',
        'at': 9,
      });
      expect(parsed, isNotNull);
      expect(parsed!.pinned, isFalse);
    });
  });

  group('长文阅读器', () {
    const longText = '''
开篇总述命盘气势。

一、命宫格局
紫微坐命，三方四正见左辅右弼。

二、事业财帛
官禄宫与财帛宫互相引动，宜守成中求进。

【流年提示】
今年四化落在迁移宫，外出合作需核对合同。
''';

    test('章节目录能解析出至少两节标题', () {
      final chapters = parseInterpretChapters(longText);
      expect(chapters.length, greaterThanOrEqualTo(2));
      expect(chapters.any((c) => c.title.contains('命宫格局')), isTrue);
      expect(chapters.any((c) => c.title.contains('事业财帛')), isTrue);
    });

    testWidgets('关键词检索组件可展开并统计命中', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MjTheme.build(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: InterpretResultCard(title: '完整解读', text: longText),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('interpret-result-card')),
        findsOneWidget,
      );
      expect(find.textContaining('章节目录'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('interpret-search-toggle')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('interpret-search-input')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('interpret-search-input')),
        '财帛',
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('interpret-search-count')),
        findsOneWidget,
      );
      expect(find.textContaining('处'), findsWidgets);
    });
  });

  group('追问面板', () {
    testWidgets('渲染追问面板并展示专属推荐问题', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FollowUpPanel(
                baseMessages: const [
                  {'role': 'user', 'content': '请解读这张盘'},
                  {'role': 'assistant', 'content': '这是首解正文。'},
                ],
                suggestions: const [
                  '命宫三方四正格局如何？请结合主星与四化说明',
                  '当前大限与今年流年四化重点是什么？',
                ],
                suggestionCategories: const {
                  '命宫格局': ['命宫三方四正格局如何？请结合主星与四化说明', '命宫空宫或借星时该怎么理解？'],
                },
                onAsk: (q, history, {required requestId, onProgress}) async {
                  return const InterpretResult(text: '追问回答');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('followup-panel')), findsOneWidget);
      expect(find.text('继续追问'), findsOneWidget);
      expect(find.text('命宫三方四正格局如何？请结合主星与四化说明'), findsOneWidget);
      expect(find.text('当前大限与今年流年四化重点是什么？'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('followup-more-toggle')),
        findsOneWidget,
      );
      expect(find.text('更多快捷追问'), findsOneWidget);
    });
  });

  group('BirthForm 公农历互转', () {
    testWidgets('填入公历日期后实时显示对应农历', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: MjTheme.build(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: BirthForm(
                initial: const BirthInfo(
                  year: 1990,
                  month: 5,
                  day: 17,
                  hour: 5,
                  gender: 'male',
                  origInput: OrigInput(
                    year: 1990,
                    month: 5,
                    day: 17,
                    clockHour: 8,
                    clockMinute: 0,
                  ),
                ),
                onSubmit: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('birth-calendar-preview')),
        findsOneWidget,
      );
      expect(find.textContaining('对应农历'), findsOneWidget);
      expect(find.textContaining('公历 1990年5月17日'), findsOneWidget);
    });
  });
}
