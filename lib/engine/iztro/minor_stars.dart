/// 年系杂曜与月系星。
///
/// 逐函数移植自 `iztro@2.6.1/lib/star/location.js`
/// 的 `getYearlyStarIndex` / `getMonthlyStarIndex`（MIT）。
///
/// 与主星不同，这批星的落宫**依赖四类输入**：年干、年支、生月、生时，
/// 且**宫位索引一律以寅宫为 0**。移植时逐一对照原库口诀，
/// 特别是"顺数/逆数""起某宫"这类方向性描述——写反一宫就会全盘偏。
library;

import '../lunar_bridge.dart';
import 'constants.dart';
import 'location.dart';
import 'palace.dart' show fixLunarMonthIndex;

/// 一批杂曜的落宫索引（宫位索引，寅=0）。
///
/// 字段名保持与 iztro 一致（含 `Adj` 后缀习惯），便于追溯原始表格。
class YearlyStars {
  const YearlyStars({
    required this.xianchiIndex,
    required this.huagaiIndex,
    required this.guchenIndex,
    required this.guasuIndex,
    required this.tiancaiIndex,
    required this.tianshouIndex,
    required this.tianchuIndex,
    required this.posuiIndex,
    required this.feilianIndex,
    required this.longchiIndex,
    required this.fenggeIndex,
    required this.tiankuIndex,
    required this.tianxuIndex,
    required this.tianguanIndex,
    required this.tianfuIndex,
    required this.tiandeIndex,
    required this.yuedeIndex,
    required this.tiankongIndex,
    required this.jieluIndex,
    required this.kongwangIndex,
    required this.jiekongIndex,
    required this.xunkongIndex,
    required this.tianshiIndex,
    required this.tianshangIndex,
    required this.jieshaAdjIndex,
    required this.nianjieIndex,
    required this.dahaoAdjIndex,
  });

  final int xianchiIndex; // 咸池
  final int huagaiIndex; // 华盖
  final int guchenIndex; // 孤辰
  final int guasuIndex; // 寡宿
  final int tiancaiIndex; // 天才
  final int tianshouIndex; // 天寿
  final int tianchuIndex; // 天厨
  final int posuiIndex; // 破碎
  final int feilianIndex; // 蜚廉
  final int longchiIndex; // 龙池
  final int fenggeIndex; // 凤阁
  final int tiankuIndex; // 天哭
  final int tianxuIndex; // 天虚
  final int tianguanIndex; // 天官
  final int tianfuIndex; // 天福
  final int tiandeIndex; // 天德
  final int yuedeIndex; // 月德
  final int tiankongIndex; // 天空
  final int jieluIndex; // 截路（阳宫）
  final int kongwangIndex; // 空亡（阴宫）
  final int jiekongIndex; // 截空（中州派单一颗）
  final int xunkongIndex; // 旬空
  final int tianshiIndex; // 天使
  final int tianshangIndex; // 天伤
  final int jieshaAdjIndex; // 劫杀
  final int nianjieIndex; // 年解
  final int dahaoAdjIndex; // 大耗
}

/// 月系星落宫索引。
class MonthlyStars {
  const MonthlyStars({
    required this.yuejieIndex,
    required this.tianyaoIndex,
    required this.tianxingIndex,
    required this.yinshaIndex,
    required this.tianyueIndex,
    required this.tianwuIndex,
  });

  final int yuejieIndex; // 解神（iztro 内部叫月解）
  final int tianyaoIndex; // 天姚
  final int tianxingIndex; // 天刑
  final int yinshaIndex; // 阴煞
  final int tianyueIndex; // 天月
  final int tianwuIndex; // 天巫
}

/// 地支键 → 索引（沿用 iztro 的命名习惯，便于逐行对照原表）。
const Map<String, int> _bk = {
  'zi': 0,
  'chou': 1,
  'yin': 2,
  'mao': 3,
  'chen': 4,
  'si': 5,
  'woo': 6, // 午（原库写作 woo，避免与 wu 冲突）
  'wei': 7,
  'shen': 8,
  'you': 9,
  'xu': 10,
  'hai': 11,
};

int _b(String key) => _bk[key] ?? 0;

/// 年系杂曜。
///
/// 口诀（原库注释原样，勿改）：
/// - 天才由命宫起子，顺行至本生年支安之；天寿由身宫起子，顺行至本生年支安之。
/// - 破碎：子午卯酉年安巳宫，寅申巳亥年安酉宫，辰戌丑未年安丑宫。
/// - 天厨：甲丁食蛇口，乙戊辛马方。丙从鼠口得，己食于猴房。庚食虎头上，壬鸡癸猪堂。
/// - 蜚廉：子丑寅年在申酉戌，卯辰巳年在巳午未，午未申年在寅卯辰，酉戌亥年在亥子丑。
/// - 龙池从辰宫起子顺数；凤阁从戌宫起子逆数。
/// - 天哭天虚起午宫：哭逆行、虚顺转。
/// - 天官天福：甲喜羊鸡乙龙猴，丙年蛇鼠一窝谋……
/// - 截空：甲己申酉，乙庚午未，丙辛辰巳，丁壬寅卯，戊癸子丑。
/// - 天空：生年支顺数前一位。
YearlyStars getYearlyStars({
  required LunarSnapshot snap,
  required int soulIndex,
  required int bodyIndex,
  required String gender,
  required bool fixLeap,
}) {
  final ys = snap.yearStemIndex;
  final yb = snap.yearBranchIndex;

  final hua = getHuagaiXianchiIndex(yb);
  final gu = getGuGuaIndex(yb);

  // 天才 / 天寿：命宫/身宫起子，顺数年支
  final tiancai = fixIndex(soulIndex + yb);
  final tianshou = fixIndex(bodyIndex + yb);

  // 天厨：按年干取地支
  final tianchuBranch = [
    _b('si'), // 甲
    _b('woo'), // 乙
    _b('zi'), // 丙
    _b('si'), // 丁
    _b('woo'), // 戊
    _b('shen'), // 己
    _b('yin'), // 庚
    _b('woo'), // 辛
    _b('you'), // 壬
    _b('hai'), // 癸
  ];
  final tianchu = fixEarthlyBranchIndex(tianchuBranch[fixIndex(ys, 10)]);

  // 破碎：年支按三类
  final posuiBranch = [_b('si'), _b('chou'), _b('you')];
  final posui = fixEarthlyBranchIndex(posuiBranch[yb % 3]);

  // 蜚廉：12 位一一对应
  final feilianBranch = [
    _b('shen'), _b('you'), _b('xu'), _b('si'), _b('woo'), _b('wei'),
    _b('yin'), _b('mao'), _b('chen'), _b('hai'), _b('zi'), _b('chou'),
  ];
  final feilian = fixEarthlyBranchIndex(feilianBranch[yb]);

  // 龙池：辰起子顺数；凤阁：戌起子逆数
  final longchi = fixIndex(fixEarthlyBranchIndex(_b('chen')) + yb);
  final fengge = fixIndex(fixEarthlyBranchIndex(_b('xu')) - yb);

  // 天哭逆行、天虚顺转，均自午宫起
  final wu = fixEarthlyBranchIndex(_b('woo'));
  final tianku = fixIndex(wu - yb);
  final tianxu = fixIndex(wu + yb);

  // 天官 / 天福：按年干取地支
  final tianguanBranch = [
    _b('wei'), _b('chen'), _b('si'), _b('yin'), _b('mao'),
    _b('you'), _b('hai'), _b('you'), _b('xu'), _b('woo'),
  ];
  final tianfuBranch = [
    _b('you'), _b('shen'), _b('zi'), _b('hai'), _b('mao'),
    _b('yin'), _b('woo'), _b('si'), _b('woo'), _b('si'),
  ];
  final tianguan = fixEarthlyBranchIndex(tianguanBranch[fixIndex(ys, 10)]);
  final tianfu = fixEarthlyBranchIndex(tianfuBranch[fixIndex(ys, 10)]);

  // 天德：酉起子顺数；月德：巳起子顺数
  final tiande = fixIndex(fixEarthlyBranchIndex(_b('you')) + yb);
  final yuede = fixIndex(fixEarthlyBranchIndex(_b('si')) + yb);

  // 天空：年支顺数一位
  final tiankong = fixIndex(fixEarthlyBranchIndex(yb) + 1);

  // 截路 / 旬空（原库叫 jielu / kongwang，合称截空）
  final jieluBranch = [_b('shen'), _b('woo'), _b('chen'), _b('yin'), _b('zi')];
  final kongwangBranch = [_b('you'), _b('wei'), _b('si'), _b('mao'), _b('chou')];
  final jielu = fixIndex(fixEarthlyBranchIndex(jieluBranch[ys % 5]));
  final kongwang = fixIndex(fixEarthlyBranchIndex(kongwangBranch[ys % 5]));

  // 旬空：年支 − 癸 + 1，再按阴阳校正
  var xunkong = fixIndex(fixEarthlyBranchIndex(yb) + 9 - ys + 1);
  final yinyang = yb % 2;
  if (yinyang != xunkong % 2) {
    xunkong = fixIndex(xunkong + 1);
  }

  // 中州派只有一颗截空：阳年生人在阳宫、阴年生人在阴宫
  final jiekong = yinyang == 0 ? jielu : kongwang;

  // 天使疾厄、天伤交友：均自命宫起
  final tianshi = fixIndex(kPalaces.indexOf('疾厄') + soulIndex);
  final tianshang = fixIndex(kPalaces.indexOf('仆役') + soulIndex);

  return YearlyStars(
    xianchiIndex: hua.xianchiIndex,
    huagaiIndex: hua.huagaiIndex,
    guchenIndex: gu.guchenIndex,
    guasuIndex: gu.guasuIndex,
    tiancaiIndex: tiancai,
    tianshouIndex: tianshou,
    tianchuIndex: tianchu,
    posuiIndex: posui,
    feilianIndex: feilian,
    longchiIndex: longchi,
    fenggeIndex: fengge,
    tiankuIndex: tianku,
    tianxuIndex: tianxu,
    tianguanIndex: tianguan,
    tianfuIndex: tianfu,
    tiandeIndex: tiande,
    yuedeIndex: yuede,
    tiankongIndex: tiankong,
    jieluIndex: jielu,
    kongwangIndex: kongwang,
    jiekongIndex: jiekong,
    xunkongIndex: xunkong,
    tianshiIndex: tianshi,
    tianshangIndex: tianshang,
    jieshaAdjIndex: getJieshaAdjIndex(yb),
    nianjieIndex: nianjieOf(yb),
    dahaoAdjIndex: getDahaoIndex(yb),
  );
}

/// 月系星。
///
/// - 月解：正二在申，三四在戌，五六在子，七八在寅，九十在辰，十一十二在午。
/// - 天刑从酉起正月顺数；天姚从丑起正月顺数。
/// - 阴煞：正七在寅，二八在子，三九在戌，四十在申，五十一在午，六十二在辰。
/// - 天月：一犬二蛇三在龙，四虎五羊六兔宫，七猪八羊九在虎，十马冬犬腊寅中。
/// - 天巫：正五九在巳，二六十在申，三七十一在寅，四八十二在亥。
MonthlyStars getMonthlyStars({
  required LunarSnapshot snap,
  required bool fixLeap,
}) {
  final monthIndex = fixLunarMonthIndex(snap, fixLeap: fixLeap);

  final jieshenBranch = [
    _b('shen'), _b('xu'), _b('zi'), _b('yin'), _b('chen'), _b('woo'),
  ];
  final yuejie = fixIndex(fixEarthlyBranchIndex(jieshenBranch[monthIndex ~/ 2]));

  final tianyao = fixIndex(fixEarthlyBranchIndex(_b('chou')) + monthIndex);
  final tianxing = fixIndex(fixEarthlyBranchIndex(_b('you')) + monthIndex);

  final yinshaBranch = [
    _b('yin'), _b('zi'), _b('xu'), _b('shen'), _b('woo'), _b('chen'),
  ];
  final yinsha = fixIndex(fixEarthlyBranchIndex(yinshaBranch[monthIndex % 6]));

  final tianyueBranch = [
    _b('xu'), _b('si'), _b('chen'), _b('yin'), _b('wei'), _b('mao'),
    _b('hai'), _b('wei'), _b('yin'), _b('woo'), _b('xu'), _b('yin'),
  ];
  final tianyue = fixIndex(fixEarthlyBranchIndex(tianyueBranch[monthIndex]));

  final tianwuBranch = [_b('si'), _b('shen'), _b('yin'), _b('hai')];
  final tianwu = fixIndex(fixEarthlyBranchIndex(tianwuBranch[monthIndex % 4]));

  return MonthlyStars(
    yuejieIndex: yuejie,
    tianyaoIndex: tianyao,
    tianxingIndex: tianxing,
    yinshaIndex: yinsha,
    tianyueIndex: tianyue,
    tianwuIndex: tianwu,
  );
}

/// 年解：戌起子，逆数年支。
///
/// 原库用 12 位查找表实现（等价于逆数），此处照搬表以保证一致。
int nianjieOf(int yearBranch) {
  final table = [
    _b('xu'), _b('you'), _b('shen'), _b('wei'), _b('woo'), _b('si'),
    _b('chen'), _b('mao'), _b('yin'), _b('chou'), _b('zi'), _b('hai'),
  ];
  return fixIndex(fixEarthlyBranchIndex(table[fixIndex(yearBranch)]));
}

/// 一小批辅星（不属年系月系，按年干或年支单点定位）。
class AuxStars {
  const AuxStars({
    required this.kuiIndex,
    required this.yueIndex,
    required this.luIndex,
    required this.yangIndex,
    required this.tuoIndex,
    required this.maIndex,
  });

  final int kuiIndex;
  final int yueIndex;
  final int luIndex;
  final int yangIndex;
  final int tuoIndex;
  final int maIndex;

  /// 魁钺禄羊陀马一次算齐。
  static AuxStars of(LunarSnapshot snap) {
    final ky = getKuiYueIndex(snap.yearStemIndex);
    final lytm = getLuYangTuoMaIndex(
      snap.yearStemIndex,
      snap.yearBranchIndex,
    );
    return AuxStars(
      kuiIndex: ky.kuiIndex,
      yueIndex: ky.yueIndex,
      luIndex: lytm.luIndex,
      yangIndex: lytm.yangIndex,
      tuoIndex: lytm.tuoIndex,
      maIndex: lytm.maIndex,
    );
  }
}

/// 日系与时系杂曜（三台、八座、恩光、天贵、台辅、封诰）。
///
/// 移植自 `getDailyStarIndex` / `getTimelyStarIndex`：
/// - 三台：由左辅之宫起初一，顺行至生日
/// - 八座：由右弼之宫起初一，逆行至生日
/// - 恩光：由文昌之宫起初一，顺行至生日再退一步
/// - 天贵：由文曲之宫起初一，顺行至生日再退一步
/// - 台辅：午宫起子时顺数
/// - 封诰：寅宫起子时顺数
///
/// `dayIndex` 按 iztro 的 `fixLunarDayIndex`：非晚子时取 `lunarDay - 1`。
class DailyTimelyStars {
  const DailyTimelyStars({
    required this.santaiIndex,
    required this.bazuoIndex,
    required this.enguangIndex,
    required this.tianguiIndex,
    required this.taifuIndex,
    required this.fenggaoIndex,
  });

  final int santaiIndex;
  final int bazuoIndex;
  final int enguangIndex;
  final int tianguiIndex;
  final int taifuIndex;
  final int fenggaoIndex;
}

DailyTimelyStars getDailyTimelyStars({
  required LunarSnapshot snap,
  required bool fixLeap,
  required int hourBranch,
}) {
  final monthIndex = fixLunarMonthIndex(snap, fixLeap: fixLeap);
  final zuoYou = getZuoYouIndex(monthIndex + 1);
  final changQu = getChangQuIndex(hourBranch);

  final dayIndex = snap.lunarDay - 1;

  return DailyTimelyStars(
    santaiIndex: fixIndex((zuoYou.zuoIndex + dayIndex) % 12),
    bazuoIndex: fixIndex((zuoYou.youIndex - dayIndex) % 12),
    enguangIndex: fixIndex(((changQu.changIndex + dayIndex) % 12) - 1),
    tianguiIndex: fixIndex(((changQu.quIndex + dayIndex) % 12) - 1),
    taifuIndex: fixIndex(fixEarthlyBranchIndex(_b('woo')) + fixIndex(hourBranch)),
    fenggaoIndex: fixIndex(fixEarthlyBranchIndex(_b('yin')) + fixIndex(hourBranch)),
  );
}
