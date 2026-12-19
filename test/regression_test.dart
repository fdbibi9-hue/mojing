/// 回归测试：修过的 bug 必须留一条，避免下次重构又改回去。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/engine/shushu/folk_arts.dart';
import 'package:mojing_app/engine/shushu/models.dart';
import 'package:mojing_app/engine/shushu/qimen.dart';

/// 在结果的所有键值行里找一段文字
bool _hasValue(Object result, String needle) {
  final dynamic r = result;
  for (final s in r.sections) {
    for (final row in s.rows) {
      if (row.value.contains(needle)) return true;
    }
  }
  return false;
}

void main() {
  group('性别口径：BirthInfo.gender 是 male/female，不是中文', () {
    test('河洛理数：男命顺行、女命逆行', () {
      ShushuResult build(bool male) => heluoLiShu(
            yearStem: 0,
            yearBranch: 0,
            monthStem: 2,
            monthBranch: 2,
            dayStem: 4,
            dayBranch: 6,
            hourStem: 6,
            hourBranch: 5,
            male: male,
            birthLabel: '1990-1-1 巳时',
          );

      expect(_hasValue(build(true), '元堂顺行'), isTrue);
      expect(_hasValue(build(false), '元堂逆行'), isTrue);
      // 顺逆必须真的换一套：若两性结果完全相同，说明 male 没接上
      expect(build(true).aiContext['male'], isTrue);
      expect(build(false).aiContext['male'], isFalse);
    });

    test('达摩一掌经：男命顺布、女命逆布', () {
      ShushuResult build(bool male) => yiZhangJing(
            lunarMonth: 3,
            lunarDay: 12,
            hourBranch: 4,
            male: male,
            birthLabel: '1990-4-6 辰时',
          );

      expect(build(true).sections.any((s) => (s.note ?? '').contains('男命顺布')),
          isTrue);
      expect(build(false).sections.any((s) => (s.note ?? '').contains('女命逆布')),
          isTrue);
      // 命宫相同，但十二宫排布顺序应不同
      final maleRows = build(true).sections.expand((s) => s.rows).toList();
      final femaleRows = build(false).sections.expand((s) => s.rows).toList();
      expect(
        maleRows.map((r) => r.value).join('|'),
        isNot(femaleRows.map((r) => r.value).join('|')),
      );
    });
  });

  group('太乙 dayOfYear：本地时间不能拿 UTC 零点作差', () {
    test('2026-12-14 是当年第 348 天（含 08:00 前）', () {
      for (final h in [0, 1, 7, 8, 12, 23]) {
        final d = DateTime(2026, 12, 14, h);
        expect(d.difference(DateTime(d.year)).inDays + 1, 348);
      }
      // 旧的 UTC 写法在 08:00 前会少算一天，这里把它钉死
      final early = DateTime(2026, 12, 14, 7);
      expect(
        early.difference(DateTime.utc(2026)).inDays + 1,
        347,
        reason: '若这条断言失败，说明旧实现的偏差已不存在，可删掉本注释',
      );
    });

    test('dayOfYear 变化会改变太乙主客算', () {
      final a = buildTaiYi(year: 2026, dayOfYear: 348);
      final b = buildTaiYi(year: 2026, dayOfYear: 1);
      expect(a.hostCount, isNot(b.hostCount));
    });
  });

  group('版本号单一来源', () {
    test('kAppVersion / kAppBuildNumber 与 pubspec 一致', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final m = RegExp(r'^version:\s*([0-9.]+)\+(\d+)', multiLine: true)
          .firstMatch(pubspec);
      expect(m, isNotNull, reason: 'pubspec.yaml 缺少 version 行');
      expect(m!.group(1), kAppVersion);
      expect(int.parse(m.group(2)!), kAppBuildNumber);
    });

    test('UA 带 MojingApp 前缀（发卡/收款 UA 白名单靠它）', () {
      expect(kUserAgent.startsWith('MojingApp/'), isTrue);
    });
  });
}
