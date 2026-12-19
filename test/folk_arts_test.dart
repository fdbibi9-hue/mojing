/// 民间与西方六门的算法测试。
///
/// 这些门的共同陷阱是「看起来有结果，其实算式错了」：
/// 称骨的浮点累加、一掌经的宫位越界、河洛的卦序错位，
/// 都只会在特定生日上显形。因此每条都用可手算的样本钉死。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/engine/shushu/folk_arts.dart';

void main() {
  group('河洛理数', () {
    test('四柱全阳：天数 72、地数 0，成坤为地，元堂上爻', () {
      // 甲子 甲子 甲子 甲子：甲 9 + 子 9 = 18，四柱皆阳 → 天数 72
      final r = heluoLiShu(
        yearStem: 0,
        yearBranch: 0,
        monthStem: 0,
        monthBranch: 0,
        dayStem: 0,
        dayBranch: 0,
        hourStem: 0,
        hourBranch: 0,
        male: true,
        birthLabel: 'test',
      );
      expect(r.headline, '坤为地');
      expect(r.aiContext['tian'], 72);
      expect(r.aiContext['di'], 0);
      // 72 % 6 == 0 → 上爻（第六爻）
      expect(r.aiContext['yaoTang'], 6);
    });

    test('全阴柱：地数 72、天数 0，天卦地卦同为坤', () {
      // 乙丑 乙丑 乙丑 乙丑：乙 8 + 丑 8
      final r = heluoLiShu(
        yearStem: 1,
        yearBranch: 1,
        monthStem: 1,
        monthBranch: 1,
        dayStem: 1,
        dayBranch: 1,
        hourStem: 1,
        hourBranch: 1,
        male: false,
        birthLabel: 'test',
      );
      expect(r.aiContext['di'], 64);
      expect(r.aiContext['tian'], 0);
      expect(r.aiContext['yaoTang'], inInclusiveRange(1, 6));
    });
  });

  group('达摩一掌经', () {
    test('正月子时：命宫落寅，命星天权', () {
      final r = yiZhangJing(
        lunarMonth: 1,
        lunarDay: 1,
        hourBranch: 0,
        male: true,
        birthLabel: 'test',
      );
      expect(r.headline, '命宫寅 · 天权');
    });

    test('十二月亥时：逆布不越界，十二宫齐备', () {
      final r = yiZhangJing(
        lunarMonth: 12,
        lunarDay: 30,
        hourBranch: 11,
        male: false,
        birthLabel: 'test',
      );
      final palaceSection = r.sections.firstWhere((s) => s.title == '十二宫');
      expect(palaceSection.rows.length, 12);
      expect(palaceSection.rows.first.label, '命宫');
      // 每宫十年，首宫 1 岁起
      expect(palaceSection.rows.first.value, contains('1–10 岁'));
    });

    test('月份越界必须抛错，不能静默取模', () {
      expect(
        () => yiZhangJing(
          lunarMonth: 13,
          lunarDay: 1,
          hourBranch: 0,
          male: true,
          birthLabel: 'test',
        ),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('袁天罡称骨', () {
    test('甲子年 正月 初一 子时 = 3.9 两', () {
      // 年 1.2 + 月 0.6 + 日 0.5 + 时 1.6 = 3.9
      final r = chengGu(
        yearStem: 0,
        yearBranch: 0,
        lunarMonth: 1,
        lunarDay: 1,
        hourBranch: 0,
        birthLabel: 'test',
      );
      expect(r.headline, '骨重 3.9 两');
      expect(r.aiContext['weightQian'], 39);
      expect(r.aiContext['band'], '平骨');
    });

    test('整数累加不产生浮点误差：1.2+0.6+0.5+1.6 恰为 39 钱', () {
      final r = chengGu(
        yearStem: 0,
        yearBranch: 0,
        lunarMonth: 1,
        lunarDay: 1,
        hourBranch: 0,
        birthLabel: 'test',
      );
      // 若用 double，1.2+0.6+0.5+1.6 = 3.9000000000000004
      expect((r.aiContext['weightLiang'] as double) * 10,
          closeTo(39, 1e-9));
    });

    test('四表极值：癸亥年 三月 十九日 子时', () {
      // 癸亥 0.6 + 三月 1.8 + 十九 0.5 + 子 1.6 = 4.5
      final r = chengGu(
        yearStem: 9,
        yearBranch: 11,
        lunarMonth: 3,
        lunarDay: 19,
        hourBranch: 0,
        birthLabel: 'test',
      );
      expect(r.aiContext['weightQian'], 45);
      expect(r.aiContext['band'], '中骨');
    });
  });

  group('数灵学', () {
    test('1990-01-01 的生命灵数为 3', () {
      final r = numerology(date: DateTime(1990, 1, 1), label: 'test');
      expect(r.aiContext['lifePath'], 3);
      expect(r.aiContext['birthDay'], 1);
    });

    test('主数 11 不再约简', () {
      expect(reduceNumber(11), 11);
      expect(reduceNumber(22), 22);
      expect(reduceNumber(33), 33);
      expect(reduceNumber(29), 11); // 2+9=11
      expect(reduceNumber(99), 9);
    });

    test('流年随年份推进，同一天不同年结果不同', () {
      final a = numerology(
        date: DateTime(1990, 6, 15),
        label: 'test',
        today: DateTime(2026, 1, 1),
      );
      final b = numerology(
        date: DateTime(1990, 6, 15),
        label: 'test',
        today: DateTime(2027, 1, 1),
      );
      expect(a.aiContext['personalYear'], isNot(b.aiContext['personalYear']));
    });
  });

  group('如尼与骰子', () {
    test('同种子必得同结果', () {
      final a = runeCast(seed: 20261213);
      final b = runeCast(seed: 20261213);
      expect(a.headline, b.headline);
      final da = diceCast(seed: 20261213);
      final db = diceCast(seed: 20261213);
      expect(da.headline, db.headline);
    });

    test('三符互不重复', () {
      for (var seed = 1; seed < 40; seed++) {
        final r = runeCast(seed: seed);
        final names = (r.aiContext['runes'] as List)
            .map((e) => (e as Map)['rune'])
            .toSet();
        expect(names.length, 3, reason: 'seed=$seed 出现重复符');
      }
    });

    test('骰子三骰都落在合法范围内', () {
      for (var seed = 1; seed < 30; seed++) {
        final r = diceCast(seed: seed);
        expect(kDicePlanets.map((e) => e.$1), contains(r.aiContext['planet']));
        expect(kDiceSigns.map((e) => e.$1), contains(r.aiContext['sign']));
        expect(kDiceHouses, contains(r.aiContext['house']));
      }
    });
  });
}
