/// 黄金样本对拍测试。
///
/// 数据来源：`test/fixtures/golden-ziwei.json`
/// （64 个用例，五行局 2-6 全覆盖，四化全覆盖）。
///
/// 用法：
/// 1. 把 golden-ziwei.json 复制到 `test/fixtures/`；
/// 2. `flutter test test/golden_test.dart`；
/// 3. 任何字段不一致都算失败，**不允许"相差不大"**。
///
/// 当前状态：`LunarBridge` 尚未接入 `lunar` 包，测试会以
/// "bridge 未实现" 作为 skip 原因，而不是假装通过。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_bridge.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/types.dart';

/// 加载黄金样本
List<Map<String, dynamic>> _loadCases() {
  final f = File('test/fixtures/golden-ziwei.json');
  if (!f.existsSync()) return [];
  final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  return (json['results'] as List).cast<Map<String, dynamic>>();
}

void main() {
  final cases = _loadCases();

  group('紫微黄金样本对拍', () {
    if (cases.isEmpty) {
      test('样本文件缺失', () {
        fail('缺少 test/fixtures/golden-ziwei.json，'
            '请从 test/fixtures/ 复制');
      });
      return;
    }

    for (final c in cases) {
      final id = c['id'] as String;
      final note = c['note'] as String;

      test('$id — $note', () {
        final input = c['input'] as Map<String, dynamic>;
        final birthRaw = input['birth'] as Map<String, dynamic>;

        final birth = BirthInfo(
          year: birthRaw['year'] as int,
          month: birthRaw['month'] as int,
          day: birthRaw['day'] as int,
          hour: birthRaw['hour'] as int,
          gender: birthRaw['gender'] as String,
          longitude: (birthRaw['longitude'] as num?)?.toDouble(),
        );

        final expected = c['output'] as Map<String, dynamic>;

        // 农历桥接未实现时，明确 skip，不伪造通过
        final chart = generateChart(
          birth,
          lunar: const LunarBridgeImpl(),
          now: DateTime(2026, 12, 13),
          options: ChartOptions(leapMonth: _policyOf(c['input'] as Map<String, dynamic>)),
        );

        // ---- 逐字段比对 ----
        final got = chart.toJson();

        // 骨架字段：命宫、身宫、五行局、紫微位
        expect(got['mingGongBranch'], expected['mingGongBranch'],
            reason: '$id 命宫地支');
        expect(got['shenGongBranch'], expected['shenGongBranch'],
            reason: '$id 身宫地支');
        expect(got['wuxingJu'], expected['wuxingJu'], reason: '$id 五行局');
        expect(got['ziweiPos'], expected['ziweiPos'], reason: '$id 紫微位');
        expect(got['mingZhu'], expected['mingZhu'], reason: '$id 命主');
        expect(got['shenZhu'], expected['shenZhu'], reason: '$id 身主');
        expect(got['yinYangGender'], expected['yinYangGender'],
            reason: '$id 阴阳性别');

        // 农历五字段
        final expLunar = expected['lunarInfo'] as Map<String, dynamic>;
        final gotLunar = got['lunarInfo'] as Map<String, dynamic>;
        for (final k in [
          'lunarYear',
          'lunarMonth',
          'lunarDay',
          'yearStem',
          'yearBranch',
          'isLeapMonth',
        ]) {
          expect(gotLunar[k], expLunar[k], reason: '$id lunarInfo.$k');
        }

        // 十二宫：宫名 + 每宫主星集合（顺序无关，用集合比）
        final expPalaces = (expected['palaces'] as List).cast<Map<String, dynamic>>();
        expect(chart.palaces.length, expPalaces.length, reason: '$id 宫数');

        for (var i = 0; i < expPalaces.length; i++) {
          final ep = expPalaces[i];
          final gp = chart.palaces[i];

          expect(gp.branch, ep['branch'], reason: '$id 宫$i branch');
          expect(gp.name, ep['name'], reason: '$id 宫$i 宫名');
          expect(gp.isEmpty, ep['isEmpty'], reason: '$id 宫$i 是否空宫');

          final expStars = ((ep['stars'] as List?) ?? [])
              .cast<Map<String, dynamic>>()
              .map((s) => s['name'] as String)
              .toSet();
          final gotStars = gp.stars.map((s) => s.name).toSet();
          expect(gotStars, expStars, reason: '$id 宫$i 星曜集合');
        }

        // 大限
        final expDaXian = (expected['daXians'] as List?) ?? [];
        expect(chart.daXians.length, expDaXian.length, reason: '$id 大限数');
        for (var i = 0; i < expDaXian.length; i++) {
          final ed = expDaXian[i] as Map<String, dynamic>;
          final gd = chart.daXians[i];
          expect(gd.startAge, ed['startAge'], reason: '$id 大限$i 起始岁');
          expect(gd.endAge, ed['endAge'], reason: '$id 大限$i 结束岁');
        }
      });
    }
  });

  group('输入校验（必须抛错，不许静默出错盘）', () {
    test('hour 越界', () {
      expect(
        () => generateChart(
          const BirthInfo(year: 1990, month: 1, day: 1, hour: 12, gender: 'male'),
          lunar: const UnimplementedLunarBridge(),
          now: DateTime(2026),
        ),
        throwsA(isA<MjEngineException>()),
      );
    });

    test('gender 非法', () {
      expect(
        () => generateChart(
          const BirthInfo(year: 1990, month: 1, day: 1, hour: 1, gender: 'x'),
          lunar: const UnimplementedLunarBridge(),
          now: DateTime(2026),
        ),
        throwsA(isA<MjEngineException>()),
      );
    });

    test('不存在的公历日期 2 月 30 日', () {
      expect(
        () => generateChart(
          const BirthInfo(year: 1990, month: 2, day: 30, hour: 1, gender: 'male'),
          lunar: const UnimplementedLunarBridge(),
          now: DateTime(2026),
        ),
        throwsA(isA<MjEngineException>()),
      );
    });

    test('非闰年 2 月 29 日', () {
      expect(
        () => generateChart(
          const BirthInfo(year: 1990, month: 2, day: 29, hour: 1, gender: 'male'),
          lunar: const UnimplementedLunarBridge(),
          now: DateTime(2026),
        ),
        throwsA(isA<MjEngineException>()),
      );
    });
  });
}

LeapMonthPolicy _policyOf(Map<String, dynamic> input) {
  switch ('${input['leapMonth'] ?? 'default'}') {
    case 'split':
      return LeapMonthPolicy.split;
    case 'next-month':
      return LeapMonthPolicy.nextMonth;
    case 'origin-month':
      return LeapMonthPolicy.originMonth;
    case 'prev-month':
    case 'default':
    default:
      return LeapMonthPolicy.prevMonth;
  }
}
