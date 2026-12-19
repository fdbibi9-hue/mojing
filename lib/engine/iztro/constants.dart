/// iztro 基础数据表（中文直出版）
///
/// 移植自 `iztro@2.6.1/lib/data/*`（MIT）。
/// 原库用 i18n key（`jiaHeavenly` / `ziEarthly`）做多语言，
/// 本项目只出中文，因此直接以中文与索引为核心，
/// **保留与 iztro 完全一致的数组顺序**——顺序即算法的一部分。
library;

/// 十天干。索引 0-9。
const List<String> kHeavenlyStems = [
  '甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸',
];

/// 十二地支。索引 0-11。
const List<String> kEarthlyBranches = [
  '子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥',
];

/// 十二生肖（按地支顺序）
const List<String> kZodiac = [
  '鼠', '牛', '虎', '兔', '龙', '蛇', '马', '羊', '猴', '鸡', '狗', '猪',
];

/// 紫微斗数十二宫名，**顺序与 iztro PALACES 一致**。
///
/// 注意：这个数组不是"从寅宫开始"的物理顺序，
/// 而是"从命宫开始"的语义顺序，排宫名时靠 `fixIndex(i - fromIndex)` 旋转。
const List<String> kPalaces = [
  '命宫', // soulPalace
  '父母', // parentsPalace
  '福德', // spiritPalace
  '田宅', // propertyPalace
  '官禄', // careerPalace
  '仆役', // friendsPalace
  '迁移', // surfacePalace
  '疾厄', // healthPalace
  '财帛', // wealthPalace
  '子女', // childrenPalace
  '夫妻', // spousePalace
  '兄弟', // siblingsPalace
];

/// 五行局数值。几局就从几岁（虚岁）起运。
const int kWater2nd = 2; // 水二局
const int kWood3rd = 3; // 木三局
const int kMetal4th = 4; // 金四局
const int kEarth5th = 5; // 土五局
const int kFire6th = 6; // 火六局

/// 五行局数值 → 名称
const Map<int, String> kFiveElementsName = {
  kWater2nd: '水二局',
  kWood3rd: '木三局',
  kMetal4th: '金四局',
  kEarth5th: '土五局',
  kFire6th: '火六局',
};

/// 时辰名（0-11 对应子…亥）。用于展示。
const List<String> kHourNames = [
  '子时', '丑时', '寅时', '卯时', '辰时', '巳时',
  '午时', '未时', '申时', '酉时', '戌时', '亥时',
];

/// 时辰时间段（0-11）
const List<String> kTimeRanges = [
  '23:00~01:00', '01:00~03:00', '03:00~05:00', '05:00~07:00',
  '07:00~09:00', '09:00~11:00', '11:00~13:00', '13:00~15:00',
  '15:00~17:00', '17:00~19:00', '19:00~21:00', '21:00~23:00',
];

/// 五虎遁：由年干起月干（正月建寅）。
///
/// - 甲己之年丙作首，乙庚之岁戊为头
/// - 丙辛必定寻庚起，丁壬壬位顺行流
/// - 若问戊癸何方发，甲寅之上好追求
///
/// key = 年干索引，value = 寅宫天干索引
const Map<int, int> kTigerRule = {
  0: 2, // 甲 → 丙
  1: 4, // 乙 → 戊
  2: 6, // 丙 → 庚
  3: 8, // 丁 → 壬
  4: 0, // 戊 → 甲
  5: 2, // 己 → 丙
  6: 4, // 庚 → 戊
  7: 6, // 辛 → 庚
  8: 8, // 壬 → 壬
  9: 0, // 癸 → 甲
};

/// 五鼠遁：由日干起时干（子时起）。
///
/// - 甲己还加甲，乙庚丙作初
/// - 丙辛从戊起，丁壬庚子居
/// - 戊癸起壬子，周而复始求
const Map<int, int> kRatRule = {
  0: 0, // 甲 → 甲
  1: 2, // 乙 → 丙
  2: 4, // 丙 → 戊
  3: 6, // 丁 → 庚
  4: 8, // 戊 → 壬
  5: 0, // 己 → 甲
  6: 2, // 庚 → 丙
  7: 4, // 辛 → 戊
  8: 6, // 壬 → 庚
  9: 8, // 癸 → 壬
};

/// 地支阴阳：子(0)阳、丑(1)阴、寅(2)阳 …… 偶数为阳。
bool isYangBranch(int branchIndex) => branchIndex.isEven;

/// 天干阴阳：甲(0)阳、乙(1)阴 …… 偶数为阳。
bool isYangStem(int stemIndex) => stemIndex.isEven;

/// 纳音五行取数（定五行局用）。
///
/// 口诀：
/// - 甲乙丙丁一到五，子丑午未一来数
/// - 寅卯申酉二上走，辰巳戌亥三为足
/// - 干支相加多减五，五行木金水火土
const List<String> _fiveElementsTable = ['木', '金', '水', '火', '土'];

/// 由命宫天干地支定五行局。
///
/// 口诀（iztro 注释原样）：
/// - 甲乙丙丁一到五：天干取数 甲乙1 丙丁2 戊己3 庚辛4 壬癸5
/// - 子丑午未一来数，寅卯申酉二上走，辰巳戌亥三为足：地支取数
/// - 干支相加多减五，五行木金水火土：差值对应五行
///
/// 举例：丙子 → 丙2+子1=3 → 水 → 水二局
int fiveElementsClassOf(int stemIndex, int branchIndex) {
  final stemNum = (stemIndex ~/ 2) + 1;
  final branchNum = (fixIndex(branchIndex, 6) ~/ 2) + 1;
  var idx = stemNum + branchNum;
  while (idx > 5) {
    idx -= 5;
  }
  final element = _fiveElementsTable[idx - 1];
  switch (element) {
    case '木':
      return kWood3rd;
    case '金':
      return kMetal4th;
    case '水':
      return kWater2nd;
    case '火':
      return kFire6th;
    default:
      return kEarth5th;
  }
}

/// 把索引锁在 0~max-1。
///
/// 移植自 iztro `utils.fixIndex`。原实现是递归，这里等价改为取模——
/// **注意**：Dart 的 `%` 对负数返回非负，正好符合需求。
int fixIndex(int index, [int max = 12]) {
  if (max <= 0) return 0;
  var r = index % max;
  if (r < 0) r += max;
  return r;
}

/// 地支索引 → 宫位索引（宫位以寅宫为 0）。
///
/// 移植自 `fixEarthlyBranchIndex`：地支数组里寅的索引是 2，减去 2 即宫位序号。
int fixEarthlyBranchIndex(int branchIndex) => fixIndex(branchIndex - 2);
