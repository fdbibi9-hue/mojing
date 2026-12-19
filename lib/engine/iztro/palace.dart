/// 命身宫、五行局、宫名、大限。
///
/// 逐函数移植自 `iztro@2.6.1/lib/astro/palace.js`（MIT）。
/// 每个函数上方保留原库口诀注释——这些口诀就是算法本身，
/// 移植时不能只看代码不看注释，否则会把"顺数/逆数"弄反。
library;

import '../lunar_bridge.dart';
import 'constants.dart';

/// 命身宫结果
class SoulAndBody {
  const SoulAndBody({
    required this.soulIndex,
    required this.bodyIndex,
    required this.heavenlyStemOfSoul,
    required this.earthlyBranchOfSoul,
  });

  /// 命宫索引（以寅宫为 0）
  final int soulIndex;

  /// 身宫索引（以寅宫为 0）
  final int bodyIndex;

  /// 命宫天干索引 0-9
  final int heavenlyStemOfSoul;

  /// 命宫地支索引 0-11（绝对地支，不是宫位序号）
  final int earthlyBranchOfSoul;
}

/// 调整农历月份索引。
///
/// 移植自 `utils.fixLunarMonthIndex`。正月建寅；fixLeap 为真时，
/// 闰月前 15 天按上月算、之后按下月算（**当月不是闰月则无效**）。
///
/// 注意原库条件：`isLeap && fixLeap && lunarDay > 15 && timeIndex !== 12`。
/// 其中 `timeIndex === 12` 是"晚子时"，此时不推进月份。
int fixLunarMonthIndex(LunarSnapshot snap, {required bool fixLeap}) {
  const firstIndex = 2; // 寅在地支数组中的索引
  final needToAdd = snap.isLeapMonth && fixLeap && snap.lunarDay > 15;
  return fixIndex(snap.lunarMonth + 1 - firstIndex + (needToAdd ? 1 : 0));
}

/// 获取命宫与身宫。
///
/// 1. 定寅首（五虎遁）：甲己年生起丙寅，乙庚起戊寅，丙辛起庚寅，
///    丁壬起壬寅，戊癸起甲寅。
/// 2. 安命身宫诀：
///    - 寅起正月，顺数至生月，**逆数生时**为命宫。
///    - 寅起正月，顺数至生月，**顺数生时**为身宫。
SoulAndBody getSoulAndBody({
  required LunarSnapshot snap,
  required bool fixLeap,
}) {
  final hourBranchIndex = snap.hourBranchIndex;
  final monthIndex = fixLunarMonthIndex(snap, fixLeap: fixLeap);

  // 命宫：顺数到生月，再逆数到生时
  final soulIndex = fixIndex(monthIndex - hourBranchIndex);
  // 身宫：顺数到生月，再顺数到生时
  final bodyIndex = fixIndex(monthIndex + hourBranchIndex);

  // 五虎遁得寅宫天干，再加命宫索引得命宫天干（天干循环 10）
  final startStem = kTigerRule[snap.yearStemIndex] ?? 0;
  final stemOfSoul = fixIndex(startStem + soulIndex, 10);
  final branchOfSoul = fixIndex(soulIndex + 2);

  return SoulAndBody(
    soulIndex: soulIndex,
    bodyIndex: bodyIndex,
    heavenlyStemOfSoul: stemOfSoul,
    earthlyBranchOfSoul: branchOfSoul,
  );
}

/// 宫名排列。
///
/// 移植自 `getPalaceNames`：返回**从寅宫开始**的 12 个宫名。
/// 命宫在 `fromIndex`，其余按语义顺序旋转。
List<String> getPalaceNames(int fromIndex) {
  final names = List<String>.filled(12, '');
  for (var i = 0; i < kPalaces.length; i++) {
    names[i] = kPalaces[fixIndex(i - fromIndex)];
  }
  return names;
}

/// 一宫的大限信息
class Decadal {
  const Decadal({
    required this.index,
    required this.startAge,
    required this.endAge,
    required this.heavenlyStem,
    required this.earthlyBranch,
  });

  /// 宫位索引（以寅宫为 0）
  final int index;

  /// 起始虚岁
  final int startAge;

  /// 结束虚岁
  final int endAge;
  final int heavenlyStem;
  final int earthlyBranch;
}

/// 起大限。
///
/// - 大限由命宫起，阳男阴女顺行；
/// - 阴男阳女逆行，每十年过一宫限。
///
/// 返回按宫位索引（寅=0）排列的 12 个大限。
List<Decadal?> getHoroscope({
  required LunarSnapshot snap,
  required bool fixLeap,
  required String gender, // 'male' | 'female'
}) {
  final soul = getSoulAndBody(snap: snap, fixLeap: fixLeap);
  final ju = fiveElementsClassOf(
    soul.heavenlyStemOfSoul,
    soul.earthlyBranchOfSoul,
  );

  // 用五虎遁取大限起始天干
  final startStem = kTigerRule[snap.yearStemIndex] ?? 0;

  // 阳男阴女顺行，阴男阳女逆行
  final yearYang = isYangBranch(snap.yearBranchIndex);
  final genderYang = gender == 'male';
  final forward = (yearYang && genderYang) || (!yearYang && !genderYang);

  final result = List<Decadal?>.filled(12, null);
  for (var i = 0; i < 12; i++) {
    final idx = forward
        ? fixIndex(soul.soulIndex + i)
        : fixIndex(soul.soulIndex - i);
    final start = ju + 10 * i;
    final stemIdx = fixIndex(startStem + idx, 10);
    final branchIdx = fixIndex(2 + idx); // 寅 + idx
    result[idx] = Decadal(
      index: idx,
      startAge: start,
      endAge: start + 9,
      heavenlyStem: stemIdx,
      earthlyBranch: branchIdx,
    );
  }
  return result;
}

/// 命主星（按命宫地支查表）。
///
/// 移植自 `iztro/data/earthlyBranches` 的 `soul` 字段。
/// 注意：中州派用年支找命主，通用派用命宫地支——这里按通用派。
const List<String> _soulStars = [
  '贪狼', // 子
  '巨门', // 丑
  '禄存', // 寅
  '文曲', // 卯
  '廉贞', // 辰
  '武曲', // 巳
  '破军', // 午
  '武曲', // 未
  '廉贞', // 申
  '文曲', // 酉
  '禄存', // 戌
  '巨门', // 亥
];

/// 身主星（按生年地支查表）
const List<String> _bodyStars = [
  '火星', // 子
  '天相', // 丑
  '天梁', // 寅
  '天同', // 卯
  '文昌', // 辰
  '天机', // 巳
  '火星', // 午
  '天相', // 未
  '天梁', // 申
  '天同', // 酉
  '文昌', // 戌
  '天机', // 亥
];

String soulStarOf(int earthlyBranchIndex) =>
    _soulStars[fixIndex(earthlyBranchIndex)];

String bodyStarOf(int yearBranchIndex) =>
    _bodyStars[fixIndex(yearBranchIndex)];

/// 阴阳性别：阳男 / 阴男 / 阳女 / 阴女
String yinYangGenderOf(int yearStemIndex, String gender) {
  final yang = isYangStem(yearStemIndex);
  if (gender == 'male') return yang ? '阳男' : '阴男';
  return yang ? '阳女' : '阴女';
}
