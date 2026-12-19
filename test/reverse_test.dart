/// 八字时辰反推（与网页端 lib/bazi/reverse.ts 同策略）的回归测试。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/engine/bazi/hour_reverse.dart';
import 'package:mojing_app/engine/lunar_impl.dart';

void main() {
  List<ReverseCandidate> run({
    List<ReverseEvent> events = const [],
    Map<String, String> clues = const {},
    int year = 1990,
    int month = 6,
    int day = 15,
    String gender = 'male',
  }) =>
      reverseHour(
        year: year,
        month: month,
        day: day,
        gender: gender,
        lunar: defaultLunarBridge,
        events: events,
        clues: clues,
        now: DateTime(2026, 12, 14),
      );

  test('十二时辰全部出候选，按得分降序', () {
    final cs = run(events: const [ReverseEvent(year: 2016, type: ReverseEventType.marry)]);
    expect(cs.length, 12);
    for (var i = 1; i < cs.length; i++) {
      expect(cs[i - 1].score, greaterThanOrEqualTo(cs[i].score));
    }
    // 十二时辰不重复
    expect(cs.map((c) => c.hourBranch).toSet().length, 12);
    // 每个候选的事件总数都等于输入事件数
    expect(cs.every((c) => c.totalEvents == 1), isTrue);
  });

  test('命中与反证分开计数，未命中记 -0.2', () {
    final cs = run(events: const [
      ReverseEvent(year: 2016, type: ReverseEventType.marry),
      ReverseEvent(year: 2019, type: ReverseEventType.move),
    ]);
    for (final c in cs) {
      final positive = c.hits.where((h) => h.score > 0).length;
      final negative = c.hits.where((h) => h.score < 0).length;
      expect(c.matched, positive);
      expect(c.contrary, negative);
      // 得分 = 命中分之和 - 0.2 × 未命中数
      final hitSum = c.hits.fold<double>(0, (s, h) => s + h.score);
      expect(c.score, closeTo(hitSum - 0.2 * c.missed.length, 0.051));
    }
  });

  test('体征只在同分时参与排序，且封顶 1.5', () {
    final base = run(events: const [ReverseEvent(year: 2016, type: ReverseEventType.marry)]);
    final withClues = run(
      events: const [ReverseEvent(year: 2016, type: ReverseEventType.marry)],
      clues: const {
        'face': 'round',
        'sleep': 'supine',
        'whorl': 'center',
        'pinky': 'long',
        'siblings': 'many',
      },
    );
    // 满命中 5 × 0.5 = 2.5 → 封顶 1.5
    expect(withClues.every((c) => c.clueScore <= 1.5), isTrue);
    // 主分不因体征改变
    expect(
      withClues.map((c) => c.score).toList(),
      base.map((c) => c.score).toList(),
    );
  });

  test('自定义事件：关键词归类到内置类型（婚恋 → 结婚/确立关系）', () {
    // 逐年扫：只要有一年出现「按「结婚/确立关系」归类」的命中即说明归类生效
    var found = false;
    for (var y = 2000; y <= 2035 && !found; y++) {
      final cs = run(events: [
        ReverseEvent(
          year: y,
          type: ReverseEventType.custom,
          label: '那年结婚领证',
        ),
      ]);
      final details = cs.expand((c) => c.hits).map((h) => h.detail).join('|');
      if (details.contains('按「结婚/确立关系」归类')) found = true;
    }
    expect(found, isTrue, reason: '自定义婚恋事件应被归类为 marry 并出命中依据');
  });

  test('自定义事件：分手类走婚姻宫特殊规则，不归类到内置类型', () {
    var sawSpecial = false;
    for (var y = 2000; y <= 2035; y++) {
      final cs = run(events: [
        ReverseEvent(
          year: y,
          type: ReverseEventType.custom,
          label: '和对象分手',
          bad: true,
        ),
      ]);
      final details = cs.expand((c) => c.hits).map((h) => h.detail).toList();
      // 特殊规则不写「按「…」归类」
      expect(details.every((d) => !d.contains('按「')), isTrue);
      if (details.any((d) => d.contains('婚姻宫逢冲'))) sawSpecial = true;
    }
    expect(sawSpecial, isTrue, reason: '至少一年应触发「婚姻宫逢冲」');
  });

  test('未命中的事件年份记入 missed，并按 -0.2 计入', () {
    // 迁动类依赖时支与驿马，十二时辰里必有命中不了的；逐年找到这样的候选再核公式
    var checked = false;
    for (var y = 1995; y <= 2035 && !checked; y++) {
      final cs = run(events: [
        ReverseEvent(year: y, type: ReverseEventType.move),
      ]);
      final missedOne = cs.where((c) => c.missed.isNotEmpty).toList();
      if (missedOne.isEmpty) continue;
      checked = true;
      for (final c in missedOne) {
        final hitSum = c.hits.fold<double>(0, (s, h) => s + h.score);
        expect(c.score, closeTo(hitSum - 0.2 * c.missed.length, 0.051));
        expect(c.missed, contains(y));
      }
      // 完全没命中的候选：得分为 -0.2
      final none = missedOne.where((c) => c.hits.isEmpty).toList();
      for (final c in none) {
        expect(c.score, closeTo(-0.2, 0.051));
      }
    }
    expect(checked, isTrue, reason: '十二时辰中应存在未命中的候选');
  });
}
