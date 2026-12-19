/// 黄金样本差异报告工具（`dart run test/diff_tool.dart`）。
///
/// 不是测试——测试要红/绿，这个要**看清哪里不对**：
/// 逐盘、逐宫打印"缺哪些星/多哪些星"，以及大限与标量字段的差异。
library;

import 'dart:convert';
import 'dart:io';

import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/types.dart';

void main(List<String> args) {
  final file = File('test/fixtures/golden-ziwei.json');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final cases = (data['results'] as List).cast<Map<String, dynamic>>();
  final limit = args.isNotEmpty ? int.parse(args[0]) : 3;

  var bad = 0;
  for (final c in cases.take(limit)) {
    final id = '${c['id']}';
    final input = c['input'] as Map<String, dynamic>;
    final b = input['birth'] as Map<String, dynamic>;
    final birth = BirthInfo(
      year: b['year'] as int,
      month: b['month'] as int,
      day: b['day'] as int,
      hour: b['hour'] as int,
      gender: b['gender'] as String,
    );
    final expected = c['output'] as Map<String, dynamic>;

    ZiweiChart chart;
    try {
      chart = generateChart(
        birth,
        lunar: const LunarBridgeImpl(),
        now: DateTime(2026, 12, 13),
        options: ChartOptions(leapMonth: _policyOf(input)),
      );
    } catch (e) {
      print('$id 排盘异常: $e');
      bad++;
      continue;
    }

    final issues = <String>[];

    void cmp(String field, Object? got, Object? exp) {
      if ('$got' != '$exp') issues.add('$field: 期望 $exp / 实际 $got');
    }

    cmp('命宫', chart.mingGongBranch, expected['mingGongBranch']);
    cmp('身宫', chart.shenGongBranch, expected['shenGongBranch']);
    cmp('五行局', chart.wuxingJu, expected['wuxingJu']);
    cmp('紫微位', chart.ziweiPos, expected['ziweiPos']);
    cmp('命主', chart.mingZhu, expected['mingZhu']);
    cmp('身主', chart.shenZhu, expected['shenZhu']);
    cmp('阴阳男女', chart.yinYangGender, expected['yinYangGender']);

    final expPalaces =
        (expected['palaces'] as List).cast<Map<String, dynamic>>();
    for (var i = 0; i < expPalaces.length && i < chart.palaces.length; i++) {
      final ep = expPalaces[i];
      final gp = chart.palaces[i];
      final expStars = ((ep['stars'] as List?) ?? [])
          .cast<Map<String, dynamic>>()
          .map((s) => s['name'] as String)
          .toSet();
      final gotStars = gp.stars.map((s) => s.name).toSet();

      final missing = expStars.difference(gotStars);
      final extra = gotStars.difference(expStars);
      if (missing.isNotEmpty || extra.isNotEmpty) {
        issues.add(
          '第$i宫(${ep['name']}) 缺${missing.toList()} 多${extra.toList()}',
        );
      }
      if ('${ep['name']}' != gp.name) {
        issues.add('第$i宫 宫名: 期望 ${ep['name']} / 实际 ${gp.name}');
      }
    }

    final expDaXian = ((expected['daXians'] as List?) ?? [])
        .cast<Map<String, dynamic>>();
    if (expDaXian.length != chart.daXians.length) {
      issues.add('大限数: 期望 ${expDaXian.length} / 实际 ${chart.daXians.length}');
    } else {
      for (var i = 0; i < expDaXian.length; i++) {
        final ed = expDaXian[i];
        final gd = chart.daXians[i];
        if ('${ed['startAge']}' != '${gd.startAge}' ||
            '${ed['endAge']}' != '${gd.endAge}') {
          issues.add(
            '大限$i: 期望 ${ed['startAge']}-${ed['endAge']} / '
            '实际 ${gd.startAge}-${gd.endAge}（宫 ${ed['branch']} vs ${gd.branch}）',
          );
        }
      }
    }

    if (issues.isEmpty) {
      print('✅ $id');
    } else {
      bad++;
      print('❌ $id（${issues.length} 项）');
      for (final s in issues.take(12)) {
        print('   · $s');
      }
    }
  }

  // 全局统计：最容易错的是哪几颗星
  print('\n==== 汇总：前 $limit 盘中 $bad 盘有问题 ====');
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
