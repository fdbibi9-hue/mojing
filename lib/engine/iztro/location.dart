/// 星曜定位。
///
/// 逐函数移植自 `iztro@2.6.1/lib/star/location.js`（MIT）。
/// 每个函数保留原库口诀——口诀即算法，顺/逆数不能凭感觉改。
///
/// 坐标约定：**全部返回宫位索引，且以寅宫为 0**（紫微斗数宫位从寅起）。
/// 地支绝对索引（子=0）与宫位索引（寅=0）差 2，务必分清。
library;

import 'constants.dart';

/// 紫微星与天府星所在宫位索引。
class StartIndex {
  const StartIndex({required this.ziweiIndex, required this.tianfuIndex});
  final int ziweiIndex;
  final int tianfuIndex;
}

/// 起紫微星诀。
///
/// - 六五四三二，酉午亥辰丑，
/// - 局数除日数，商数宫前走；
/// - 若见数无余，便要起虎口，
/// - 日数小於局，还直宫中守。
///
/// 例：27 日生木三局 → 27÷3=9，循环 0 次可整除，从寅进 9 格，紫微在戌。
/// 例：13 日生火六局 → 需加 5 才整除（18÷6=3），从寅进 3 格为辰，
///     加数 5 为奇数，逆回 5 宫，紫微在亥。
/// 例：6 日生土五局 → 需加 4 整除（10÷5=2），从寅进 2 格为卯，
///     加数 4 为偶数，顺行 4 格，紫微在未。
///
/// [ju] 五行局数值 2-6；[lunarDay] 农历日；[monthDays] 该农历月天数。
StartIndex getStartIndex({
  required int ju,
  required int lunarDay,
  required int monthDays,
}) {
  // 晚子时已由调用方并入次日，这里不再二次加一天
  var day = lunarDay;
  if (day > monthDays) day -= monthDays;

  var offset = -1;
  int quotient;
  int remainder;
  do {
    offset++;
    final divisor = day + offset;
    quotient = divisor ~/ ju;
    remainder = divisor % ju;
  } while (remainder != 0);

  quotient %= 12;
  var ziweiIndex = quotient - 1;

  if (offset.isEven) {
    ziweiIndex += offset;
  } else {
    ziweiIndex -= offset;
  }
  ziweiIndex = fixIndex(ziweiIndex);

  // 天府与紫微相对（关于寅申轴对称）
  final tianfuIndex = fixIndex(12 - ziweiIndex);
  return StartIndex(ziweiIndex: ziweiIndex, tianfuIndex: tianfuIndex);
}

/// 禄存、擎羊、陀罗、天马索引。
///
/// 定禄存、羊、陀诀（按年干）：
/// - 甲禄到寅宫，乙禄居卯府。
/// - 丙戊禄在巳，丁己禄在午。
/// - 庚禄定居申，辛禄酉上补。
/// - 壬禄亥中藏，癸禄居子户。
/// - 禄前羊刃当，禄后陀罗府。
///
/// 安天马（按年支），只出现在四马地（寅申巳亥）：
/// - 寅午戌流马在申，申子辰流马在寅。
/// - 巳酉丑流马在亥，亥卯未流马在巳。
class LuYangTuoMa {
  const LuYangTuoMa({
    required this.luIndex,
    required this.yangIndex,
    required this.tuoIndex,
    required this.maIndex,
  });
  final int luIndex;
  final int yangIndex;
  final int tuoIndex;
  final int maIndex;
}

LuYangTuoMa getLuYangTuoMaIndex(int yearStem, int yearBranch) {
  // 禄存：按年干，地支绝对索引减 2 得宫位索引
  const luBranch = [
    2, // 甲 → 寅
    3, // 乙 → 卯
    5, // 丙 → 巳
    6, // 丁 → 午
    5, // 戊 → 巳
    6, // 己 → 午
    8, // 庚 → 申
    9, // 辛 → 酉
    11, // 壬 → 亥
    0, // 癸 → 子
  ];
  final luIndex = fixEarthlyBranchIndex(luBranch[fixIndex(yearStem, 10)]);

  // 天马：按三合局
  final int maBranch;
  if (const [2, 6, 10].contains(yearBranch)) {
    maBranch = 8; // 寅午戌 → 申
  } else if (const [8, 0, 4].contains(yearBranch)) {
    maBranch = 2; // 申子辰 → 寅
  } else if (const [5, 9, 1].contains(yearBranch)) {
    maBranch = 11; // 巳酉丑 → 亥
  } else {
    maBranch = 5; // 亥卯未 → 巳
  }

  return LuYangTuoMa(
    luIndex: luIndex,
    yangIndex: fixIndex(luIndex + 1),
    tuoIndex: fixIndex(luIndex - 1),
    maIndex: fixEarthlyBranchIndex(maBranch),
  );
}

/// 天魁、天钺索引（按年干）。
///
/// - 甲戊庚之年丑未
/// - 乙己之年子申
/// - 辛年午寅
/// - 壬癸之年卯巳
/// - 丙丁之年亥酉
class KuiYue {
  const KuiYue({required this.kuiIndex, required this.yueIndex});
  final int kuiIndex;
  final int yueIndex;
}

KuiYue getKuiYueIndex(int yearStem) {
  // 地支绝对索引对
  const table = [
    [1, 7], // 甲 → 丑未
    [0, 8], // 乙 → 子申
    [11, 9], // 丙 → 亥酉
    [11, 9], // 丁 → 亥酉
    [1, 7], // 戊 → 丑未
    [0, 8], // 己 → 子申
    [1, 7], // 庚 → 丑未
    [6, 2], // 辛 → 午寅
    [3, 5], // 壬 → 卯巳
    [3, 5], // 癸 → 卯巳
  ];
  final pair = table[fixIndex(yearStem, 10)];
  return KuiYue(
    kuiIndex: fixEarthlyBranchIndex(pair[0]),
    yueIndex: fixEarthlyBranchIndex(pair[1]),
  );
}

/// 左辅、右弼索引（按生月）。
///
/// - 辰上顺正寻左辅
/// - 戌上逆正右弼当
class ZuoYou {
  const ZuoYou({required this.zuoIndex, required this.youIndex});
  final int zuoIndex;
  final int youIndex;
}

ZuoYou getZuoYouIndex(int lunarMonth) {
  final zuo = fixIndex(fixEarthlyBranchIndex(4) + (lunarMonth - 1)); // 辰
  final you = fixIndex(fixEarthlyBranchIndex(10) - (lunarMonth - 1)); // 戌
  return ZuoYou(zuoIndex: zuo, youIndex: you);
}

/// 文昌、文曲索引（按时支）。
///
/// - 辰上顺时文曲位
/// - 戌上逆时觅文昌
class ChangQu {
  const ChangQu({required this.changIndex, required this.quIndex});
  final int changIndex;
  final int quIndex;
}

ChangQu getChangQuIndex(int hourBranch) {
  final chang = fixIndex(fixEarthlyBranchIndex(10) - fixIndex(hourBranch)); // 戌逆
  final qu = fixIndex(fixEarthlyBranchIndex(4) + fixIndex(hourBranch)); // 辰顺
  return ChangQu(changIndex: chang, quIndex: qu);
}

/// 地空、地劫索引（按时支）。
///
/// - 亥上子时顺安劫
/// - 逆回便是地空亡
class KongJie {
  const KongJie({required this.kongIndex, required this.jieIndex});
  final int kongIndex;
  final int jieIndex;
}

KongJie getKongJieIndex(int hourBranch) {
  final t = fixIndex(hourBranch);
  final hai = fixEarthlyBranchIndex(11);
  return KongJie(
    kongIndex: fixIndex(hai - t),
    jieIndex: fixIndex(hai + t),
  );
}

/// 火星、铃星索引（按年支 + 时支）。
///
/// - 申子辰人寅戌扬
/// - 寅午戌人丑卯方
/// - 巳酉丑人卯戌位
/// - 亥卯未人酉戌房
///
/// 先按年支定"子时位"，再顺数到生时。
class HuoLing {
  const HuoLing({required this.huoIndex, required this.lingIndex});
  final int huoIndex;
  final int lingIndex;
}

HuoLing getHuoLingIndex(int yearBranch, int hourBranch) {
  final t = fixIndex(hourBranch);
  int huoBase;
  int lingBase;

  if (const [2, 6, 10].contains(yearBranch)) {
    // 寅午戌 → 丑卯
    huoBase = fixEarthlyBranchIndex(1);
    lingBase = fixEarthlyBranchIndex(3);
  } else if (const [8, 0, 4].contains(yearBranch)) {
    // 申子辰 → 寅戌
    huoBase = fixEarthlyBranchIndex(2);
    lingBase = fixEarthlyBranchIndex(10);
  } else if (const [5, 9, 1].contains(yearBranch)) {
    // 巳酉丑 → 卯戌
    huoBase = fixEarthlyBranchIndex(3);
    lingBase = fixEarthlyBranchIndex(10);
  } else {
    // 亥卯未 → 酉戌
    huoBase = fixEarthlyBranchIndex(9);
    lingBase = fixEarthlyBranchIndex(10);
  }

  return HuoLing(
    huoIndex: fixIndex(huoBase + t),
    lingIndex: fixIndex(lingBase + t),
  );
}

/// 红鸾、天喜索引（按年支）。
///
/// - 卯上起子逆数之
/// - 数到当生太岁支
/// - 坐守此宫红鸾位
/// - 对宫天喜不差移
class LuanXi {
  const LuanXi({required this.hongluanIndex, required this.tianxiIndex});
  final int hongluanIndex;
  final int tianxiIndex;
}

LuanXi getLuanXiIndex(int yearBranch) {
  final hl = fixIndex(fixEarthlyBranchIndex(3) - yearBranch); // 卯逆数
  return LuanXi(hongluanIndex: hl, tianxiIndex: fixIndex(hl + 6));
}

/// 华盖、咸池索引（按年支）。
///
/// 安华盖：子辰申年在辰，丑巳酉年在丑，寅午戌年在戌，卯未亥年在未。
/// 安咸池：子辰申年在酉，丑巳酉年在午，寅午戌年在卯，卯未亥年在子。
class HuaGaiXianChi {
  const HuaGaiXianChi({required this.huagaiIndex, required this.xianchiIndex});
  final int huagaiIndex;
  final int xianchiIndex;
}

HuaGaiXianChi getHuagaiXianchiIndex(int yearBranch) {
  if (const [2, 6, 10].contains(yearBranch)) {
    // 寅午戌 → 戌 / 卯
    return HuaGaiXianChi(
      huagaiIndex: fixEarthlyBranchIndex(10),
      xianchiIndex: fixEarthlyBranchIndex(3),
    );
  } else if (const [8, 0, 4].contains(yearBranch)) {
    // 申子辰 → 辰 / 酉
    return HuaGaiXianChi(
      huagaiIndex: fixEarthlyBranchIndex(4),
      xianchiIndex: fixEarthlyBranchIndex(9),
    );
  } else if (const [5, 9, 1].contains(yearBranch)) {
    // 巳酉丑 → 丑 / 午
    return HuaGaiXianChi(
      huagaiIndex: fixEarthlyBranchIndex(1),
      xianchiIndex: fixEarthlyBranchIndex(6),
    );
  } else {
    // 亥卯未 → 未 / 子
    return HuaGaiXianChi(
      huagaiIndex: fixEarthlyBranchIndex(7),
      xianchiIndex: fixEarthlyBranchIndex(0),
    );
  }
}

/// 孤辰、寡宿索引（按年支）。
///
/// - 寅卯辰年安巳丑
/// - 巳午未年安申辰
/// - 申酉戌年安亥未
/// - 亥子丑年安寅戌
class GuGua {
  const GuGua({required this.guchenIndex, required this.guasuIndex});
  final int guchenIndex;
  final int guasuIndex;
}

GuGua getGuGuaIndex(int yearBranch) {
  if (const [2, 3, 4].contains(yearBranch)) {
    return GuGua(
      guchenIndex: fixEarthlyBranchIndex(5),
      guasuIndex: fixEarthlyBranchIndex(1),
    );
  } else if (const [5, 6, 7].contains(yearBranch)) {
    return GuGua(
      guchenIndex: fixEarthlyBranchIndex(8),
      guasuIndex: fixEarthlyBranchIndex(4),
    );
  } else if (const [8, 9, 10].contains(yearBranch)) {
    return GuGua(
      guchenIndex: fixEarthlyBranchIndex(11),
      guasuIndex: fixEarthlyBranchIndex(7),
    );
  } else {
    return GuGua(
      guchenIndex: fixEarthlyBranchIndex(2),
      guasuIndex: fixEarthlyBranchIndex(10),
    );
  }
}

/// 劫杀索引（按年支）。原库直接返回宫位索引常量。
///
/// - 申子辰人蛇开口 → 3（巳）
/// - 亥卯未人猴速走 → 6（申）
/// - 寅午戌人猪面黑 → 9（亥）
/// - 巳酉丑人虎咆哮 → 0（寅）
int getJieshaAdjIndex(int yearBranch) {
  if (const [8, 0, 4].contains(yearBranch)) return 3;
  if (const [11, 3, 7].contains(yearBranch)) return 6;
  if (const [2, 6, 10].contains(yearBranch)) return 9;
  return 0;
}

/// 大耗索引（按年支）。
///
/// 在年支对宫，阳支顺行前一位、阴支逆行后一位。
/// 原库用一张置换表实现，此处照搬表以保证一致。
int getDahaoIndex(int yearBranch) {
  // 地支绝对索引 → 目标地支绝对索引
  const table = [
    7, // 子 → 未
    6, // 丑 → 午
    9, // 寅 → 酉
    8, // 卯 → 申
    11, // 辰 → 亥
    10, // 巳 → 戌
    1, // 午 → 丑
    0, // 未 → 子
    3, // 申 → 卯
    2, // 酉 → 寅
    5, // 戌 → 巳
    4, // 亥 → 辰
  ];
  return fixIndex(table[fixIndex(yearBranch)] - 2);
}

/// 天使、天伤索引。
///
/// 天使顺行、天伤逆行，均自命宫起。
int getNianjieIndex(int yearBranch) {
  // 原库：年解以戌宫起子，逆数年支
  return fixIndex(fixEarthlyBranchIndex(10) - yearBranch);
}

/// 农历月索引 → 当月天数（供起紫微星跨月修正）。
int monthDaysOf(int lunarMonth, int year) {
  // 29/30 天由农历库给出；此处仅作兜底，实际以 LunarBridge 为准
  return lunarMonth.isEven ? 30 : 29;
}
