/// MBTI 两套题库：题量、维度分布与计分。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/mbti_bank.dart';
import 'package:mojing_app/engine/shushu/misc_arts.dart';

void main() {
  test('28 题简版：每维 7 题', () {
    expect(kMbtiFormG.length, 28);
    final byDim = <String, int>{};
    for (final q in kMbtiFormG) {
      byDim[q.dim] = (byDim[q.dim] ?? 0) + 1;
    }
    expect(byDim, {'EI': 7, 'SN': 7, 'TF': 7, 'JP': 7});
  });

  test('93 题完整版：四维 21 / 27 / 24 / 21', () {
    expect(kMbtiFormM.length, 93);
    final byDim = <String, int>{};
    for (final q in kMbtiFormM) {
      byDim[q.dim] = (byDim[q.dim] ?? 0) + 1;
    }
    expect(byDim['EI'], 21);
    expect(byDim['SN'], 27);
    expect(byDim['TF'], 24);
    expect(byDim['JP'], 21);
  });

  test('题目都不为空、维度合法', () {
    for (final q in [...kMbtiFormG, ...kMbtiFormM]) {
      expect(q.q.trim(), isNotEmpty);
      expect(q.a.trim(), isNotEmpty);
      expect(q.b.trim(), isNotEmpty);
      expect(['EI', 'SN', 'TF', 'JP'].contains(q.dim), isTrue);
    }
  });

  test('全选 A / 全选 B 都能算出四维得分', () {
    for (final qs in [kMbtiFormG, kMbtiFormM]) {
      final allA = mbtiScoresFromAnswers(qs, List.filled(qs.length, 0));
      final allB = mbtiScoresFromAnswers(qs, List.filled(qs.length, 1));
      expect(allA.length, 4);
      expect(allB.length, 4);
      // A 与 B 的得分互为相反数
      for (var i = 0; i < 4; i++) {
        expect(allA[i], -allB[i]);
      }
    }
  });

  test('全选 A 得到的类型与 mbtiFromScores 一致', () {
    final qs = kMbtiFormG;
    final scores = mbtiScoresFromAnswers(qs, List.filled(qs.length, 0));
    final type = mbtiFromScores(scores);
    expect(type.length, 4);
    expect('EISNTFJP'.contains(type[0]), isTrue);
  });

  test('题数不够时抛错，不静默算错', () {
    expect(
      () => mbtiScoresFromAnswers(kMbtiFormG, const [0, 1]),
      throwsArgumentError,
    );
  });
}
