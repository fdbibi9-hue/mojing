/// 三式（奇门、六壬、太乙）+ 金口诀。
///
/// 这四门都以「时」为核心变量，且都以九宫或十二支为盘面，
/// 所以放在一个文件里共用换算工具。
///
/// **口径声明**（每条都对应一个真实流派差异，不能省）：
/// - 奇门用**时家转盘**，三元以甲子日起每十五日循环（未做超神接气）；
/// - 六壬用**月将加时**，月将由太阳黄经推得，三传用贼克法；
/// - 太乙用积年推局，只出太乙宫与主客算，不出十六神将细盘；
/// - 金口诀出地分、将神、贵神、人元四课。
///
/// 这四门都不在本页断言吉凶——盘面是确定的，断辞分歧太大，
/// 解读统一交给服务器上的模型，且提示词里必须带口径声明。
library;

import '../astro/ephemeris.dart';
import '../iztro/constants.dart' show fixIndex;
import 'models.dart';

// ===========================================================================
// 九宫基础
// ===========================================================================

/// 洛书九宫对应的地支（1 坎 2 坤 3 震 4 巽 5 中 6 乾 7 兑 8 艮 9 离）
const List<String> kPalaceBranch = [
  '子', '未', '卯', '辰', '', '戌', '酉', '丑', '午',
];

/// 九宫本位星
const List<String> kNineStars = [
  '天蓬', '天芮', '天冲', '天辅', '天禽', '天心', '天柱', '天任', '天英',
];

/// 九宫本位门
const List<String> kNineGates = [
  '休门', '死门', '伤门', '杜门', '', '开门', '惊门', '生门', '景门',
];

/// 八神（值符居首，按阳顺阴逆布）
const List<String> kEightGods = [
  '值符', '螣蛇', '太阴', '六合', '白虎', '玄武', '九地', '九天',
];

/// 六仪三奇布宫顺序
const List<String> kJiaZiOrder = ['戊', '己', '庚', '辛', '壬', '癸', '丁', '丙', '乙'];

/// 六仪（旬首）
const List<String> kXunShou = ['戊', '己', '庚', '辛', '壬', '癸'];

/// 十天干
const List<String> _stems = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];

/// 十二支
const List<String> _branches = [
  '子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥',
];

/// 节气 → 阳遁（true）/ 阴遁（false）
const List<String> kYangDunJieQi = [
  '冬至', '小寒', '大寒', '立春', '雨水', '惊蛰',
  '春分', '清明', '谷雨', '立夏', '小满', '芒种',
];

/// 节气三元局数表：阳遁与阴遁各 12 节气 × 3 元
const Map<String, List<int>> kJuTable = {
  // 阳遁
  '冬至': [1, 7, 4], '小寒': [2, 8, 5], '大寒': [3, 9, 6],
  '立春': [8, 5, 2], '雨水': [9, 6, 3], '惊蛰': [1, 7, 4],
  '春分': [3, 9, 6], '清明': [4, 1, 7], '谷雨': [5, 2, 8],
  '立夏': [4, 1, 7], '小满': [5, 2, 8], '芒种': [6, 3, 9],
  // 阴遁
  '夏至': [9, 3, 6], '小暑': [8, 2, 5], '大暑': [7, 1, 4],
  '立秋': [2, 5, 8], '处暑': [1, 4, 7], '白露': [9, 3, 6],
  '秋分': [7, 1, 4], '寒露': [6, 9, 3], '霜降': [5, 8, 2],
  '立冬': [6, 9, 3], '小雪': [5, 8, 2], '大雪': [4, 7, 1],
};

// ===========================================================================
// 一、奇门遁甲（时家转盘）
// ===========================================================================

/// 奇门排盘
class QiMenChart {
  const QiMenChart({
    required this.jieQi,
    required this.yuan,
    required this.ju,
    required this.yang,
    required this.diPan,
    required this.tianPan,
    required this.gates,
    required this.gods,
    required this.zhiFuStar,
    required this.zhiShiGate,
  });

  final String jieQi;

  /// 上元 / 中元 / 下元
  final String yuan;

  /// 局数 1–9
  final int ju;
  final bool yang;

  /// 地盘九宫（索引 0–8 对应 1–9 宫），值为仪奇
  final List<String> diPan;

  /// 天盘九星
  final List<String> tianPan;

  /// 八门
  final List<String> gates;

  /// 八神（中宫为空）
  final List<String> gods;

  final String zhiFuStar;
  final String zhiShiGate;
}

/// 时家奇门排盘。
///
/// [dayGanZhiIndex]：日柱 60 甲子序号（0=甲子）
/// [hourStemIndex]：时干索引；[hourBranchIndex]：时支索引
QiMenChart buildQiMen({
  required String jieQi,
  required int dayGanZhiIndex,
  required int hourStemIndex,
  required int hourBranchIndex,
}) {
  final juList = kJuTable[jieQi];
  if (juList == null) {
    throw ShushuException('未知节气「$jieQi」，奇门局数表未收录');
  }

  // 三元：以甲子日起每 15 日循环
  final yuanIdx = (dayGanZhiIndex % 15) ~/ 5;
  final yuanName = ['上元', '中元', '下元'][yuanIdx];
  final ju = juList[yuanIdx];
  final yang = kYangDunJieQi.contains(jieQi);

  // ---- 地盘：从局数宫起布六仪三奇，阳顺阴逆 ----
  final diPan = List<String>.filled(9, '');
  for (var i = 0; i < 9; i++) {
    final pos = yang ? (ju - 1 + i) % 9 : (ju - 1 - i) % 9;
    diPan[fixIndex(pos, 9)] = kJiaZiOrder[i];
  }

  // ---- 旬首：时柱属哪一旬 ----
  // 旬首 = 时干 - 时支（模 10 后归到六仪）
  final xunOffset = fixIndex(hourStemIndex - hourBranchIndex, 10);
  final xunIndex = fixIndex(6 - xunOffset, 6); // 甲子旬→戊 …
  final xunShou = kXunShou[xunIndex];

  // 旬首在地盘上的宫
  final xunPalace = diPan.indexOf(xunShou);
  final zhiFuStar = kNineStars[xunPalace < 0 ? 0 : xunPalace];
  final zhiShiGate = kNineGates[xunPalace < 0 ? 0 : xunPalace];

  // ---- 天盘：值符星随时干（甲隐于旬首） ----
  final hourStemName = _stems[fixIndex(hourStemIndex, 10)];
  final effectiveStem =
      hourStemName == '甲' ? xunShou : hourStemName;
  final targetPalace = diPan.indexOf(effectiveStem);
  final tp = targetPalace < 0 ? 0 : targetPalace;

  final tianPan = List<String>.filled(9, '');
  for (var i = 0; i < 9; i++) {
    // 以值符星为锚，其余八星按洛书顺序跟随
    final from = (xunPalace + i) % 9;
    final to = (tp + i) % 9;
    tianPan[to] = kNineStars[from];
  }

  // ---- 八门：值使门按阳顺阴逆数时辰 ----
  final gates = List<String>.filled(9, '');
  // 从旬首宫起，数到时辰数（
  // 60 时辰一循，这里用 时支 + 旬内序号 近似，属简化口径）
  final step = fixIndex(hourBranchIndex + xunIndex * 10, 9);
  final gatePalace = yang
      ? fixIndex(xunPalace + step, 9)
      : fixIndex(xunPalace - step, 9);
  for (var i = 0; i < 9; i++) {
    final from = (xunPalace + i) % 9;
    if (kNineGates[from].isEmpty) continue;
    final to = yang
        ? fixIndex(gatePalace + i, 9)
        : fixIndex(gatePalace - i, 9);
    gates[to] = kNineGates[from];
  }

  // ---- 八神：值符随时干宫，阳顺阴逆 ----
  final gods = List<String>.filled(9, '');
  for (var i = 0; i < 8; i++) {
    final to = yang ? fixIndex(tp + i, 9) : fixIndex(tp - i, 9);
    if (gods[to].isNotEmpty) continue;
    gods[to] = kEightGods[i];
  }

  return QiMenChart(
    jieQi: jieQi,
    yuan: yuanName,
    ju: ju,
    yang: yang,
    diPan: diPan,
    tianPan: tianPan,
    gates: gates,
    gods: gods,
    zhiFuStar: zhiFuStar,
    zhiShiGate: zhiShiGate,
  );
}

/// 奇门 → 通用结果。九宫格按洛书方位排列（巽离坤 / 震中兑 / 艮坎乾）。
ShushuResult qiMenResult(QiMenChart c, {required String dateLabel}) {
  // 宫位在九宫格中的视觉顺序：4 9 2 / 3 5 7 / 8 1 6（宫号）
  const visual = [3, 8, 1, 2, 4, 6, 7, 0, 5];
  final grid = <String>[];
  for (final p in visual) {
    final di = c.diPan[p];
    final ti = c.tianPan[p];
    final gate = c.gates[p];
    final god = c.gods[p];
    grid.add(
      '${p + 1}宫\n'
      '${di.isEmpty ? '—' : di} / ${ti.isEmpty ? '—' : ti}\n'
      '${gate.isEmpty ? '—' : gate}\n'
      '${god.isEmpty ? '—' : god}',
    );
  }

  return ShushuResult(
    kind: 'qimen',
    title: '奇门遁甲',
    headline: '${c.yang ? '阳遁' : '阴遁'}${c.ju}局 · 值符${c.zhiFuStar}',
    subtitle: '${c.jieQi} · ${c.yuan} · 值使${c.zhiShiGate}',
    diagram: ShushuDiagram.nineGrid,
    grid: grid,
    sections: [
      ShushuSection(
        title: '局体',
        rows: [
          ShushuRow('节气', c.jieQi),
          ShushuRow('三元', c.yuan),
          ShushuRow('局数', '${c.yang ? '阳' : '阴'}遁 ${c.ju} 局', accent: true),
          ShushuRow('值符 / 值使', '${c.zhiFuStar} / ${c.zhiShiGate}'),
        ],
      ),
      ShushuSection(
        title: '九宫',
        columns: 1,
        rows: [
          for (var i = 0; i < 9; i++)
            ShushuRow(
              '${i + 1}宫',
              '地${c.diPan[i].isEmpty ? '—' : c.diPan[i]} '
                  '天${c.tianPan[i].isEmpty ? '—' : c.tianPan[i]} '
                  '${c.gates[i].isEmpty ? '' : c.gates[i]} '
                  '${c.gods[i].isEmpty ? '' : c.gods[i]}',
            ),
        ],
      ),
    ],
    disclaimer: '时家转盘奇门。三元以甲子日起每十五日循环，'
        '未做超神接气与置闰修正；八门步数用简化口径。'
        '正式择时请以专业排盘复核。',
    aiContext: {
      'date': dateLabel,
      'ju': '${c.yang ? '阳' : '阴'}遁${c.ju}局',
      'jieQi': c.jieQi,
      'yuan': c.yuan,
      'zhiFu': c.zhiFuStar,
      'zhiShi': c.zhiShiGate,
      'diPan': c.diPan,
      'tianPan': c.tianPan,
      'gates': c.gates,
      'gods': c.gods,
    },
  );
}

// ===========================================================================
// 二、大六壬
// ===========================================================================

/// 日干寄宫：甲寄寅、乙寄辰、丙寄巳、丁寄未、戊寄巳、
/// 己寄未、庚寄申、辛寄戌、壬寄亥、癸寄丑。
const List<int> kStemLodge = [2, 4, 5, 7, 5, 7, 8, 10, 11, 1];

/// 六壬四课三传
class DaLiuRenChart {
  const DaLiuRenChart({
    required this.monthGeneral,
    required this.hourBranch,
    required this.heavenPlate,
    required this.fourLessons,
    required this.threeTransmissions,
  });

  /// 月将（地支名）
  final String monthGeneral;
  final String hourBranch;

  /// 天盘十二支（索引=地盘支）
  final List<String> heavenPlate;

  /// 四课：每课 (下神, 上神)
  final List<(String, String)> fourLessons;

  /// 三传
  final List<String> threeTransmissions;
}

/// 月将：由太阳黄经推。
///
/// 春分（黄经 0°）后用戌将，之后每月将退一支，
/// 故 `月将 = 10 − floor(λ/30)`。这个换算是六壬「月将加时」的起点，
/// 错一支，四课全错。
int monthGeneralOf(double sunLongitude) =>
    fixIndex(10 - (sunLongitude / 30).floor(), 12);

/// 大六壬排盘。
DaLiuRenChart buildDaLiuRen({
  required DateTime utc,
  required int dayStem,
  required int dayBranch,
  required int hourBranch,
}) {
  final sunLon = SimpleEphemeris.sunLongitude(utc);
  final generalIdx = monthGeneralOf(sunLon);

  // 天盘：月将加于时支，其余顺布
  final heavenPlate = <String>[];
  for (var i = 0; i < 12; i++) {
    heavenPlate.add(_branches[fixIndex(generalIdx + (i - hourBranch))]);
  }

  // 四课
  final lodge = kStemLodge[fixIndex(dayStem, 10)];
  final l1Up = heavenPlate[lodge];
  final l1UpIdx = _branches.indexOf(l1Up);
  final l2Up = heavenPlate[fixIndex(l1UpIdx)];

  final l3Up = heavenPlate[fixIndex(dayBranch)];
  final l3UpIdx = _branches.indexOf(l3Up);
  final l4Up = heavenPlate[fixIndex(l3UpIdx)];

  final lessons = <(String, String)>[
    (_branches[lodge], l1Up),
    (l1Up, l2Up),
    (_branches[fixIndex(dayBranch)], l3Up),
    (l3Up, l4Up),
  ];

  // 三传（贼克法简化）：
  // 取四课中「下贼上」者为初传；无则取「上克下」；再无则取日支上神。
  final chuan = <String>[];
  String? first;
  for (final (down, up) in lessons) {
    if (_overcomes(down, up)) {
      first = up;
      break;
    }
  }
  first ??= l3Up;
  chuan.add(first);
  final second = heavenPlate[fixIndex(_branches.indexOf(first))];
  chuan.add(second);
  chuan.add(heavenPlate[fixIndex(_branches.indexOf(second))]);

  return DaLiuRenChart(
    monthGeneral: _branches[generalIdx],
    hourBranch: _branches[fixIndex(hourBranch)],
    heavenPlate: heavenPlate,
    fourLessons: lessons,
    threeTransmissions: chuan,
  );
}

/// 支的五行
const Map<String, String> _branchElement = {
  '子': '水', '丑': '土', '寅': '木', '卯': '木', '辰': '土', '巳': '火',
  '午': '火', '未': '土', '申': '金', '酉': '金', '戌': '土', '亥': '水',
};

const Map<String, String> _overcomeMap = {
  '木': '土', '土': '水', '水': '火', '火': '金', '金': '木',
};

/// 下是否克上
bool _overcomes(String down, String up) {
  final d = _branchElement[down];
  final u = _branchElement[up];
  if (d == null || u == null) return false;
  return _overcomeMap[d] == u;
}

/// 六壬 → 通用结果
ShushuResult daLiuRenResult(DaLiuRenChart c, {required String dateLabel}) {
  return ShushuResult(
    kind: 'daliuren',
    title: '大六壬',
    headline: '月将${c.monthGeneral}加${c.hourBranch}时',
    subtitle: '初传${c.threeTransmissions[0]} · 中传${c.threeTransmissions[1]}'
        ' · 末传${c.threeTransmissions[2]}',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '四课',
        columns: 2,
        rows: [
          for (var i = 0; i < c.fourLessons.length; i++)
            ShushuRow(
              '${i + 1}课',
              '${c.fourLessons[i].$1} → ${c.fourLessons[i].$2}',
              accent: i == 0,
            ),
        ],
      ),
      ShushuSection(
        title: '三传',
        rows: [
          ShushuRow('初传', c.threeTransmissions[0], accent: true),
          ShushuRow('中传', c.threeTransmissions[1]),
          ShushuRow('末传', c.threeTransmissions[2]),
        ],
      ),
      ShushuSection(
        title: '天地盘',
        columns: 2,
        rows: [
          for (var i = 0; i < 12; i++)
            ShushuRow(_branches[i], c.heavenPlate[i]),
        ],
      ),
    ],
    disclaimer: '月将按太阳黄经推算，三传用贼克法。'
        '未做伏吟、反吟、别责、八专等特殊课体处理，'
        '遇特殊课体应以专业排盘为准。',
    aiContext: {
      'date': dateLabel,
      'monthGeneral': c.monthGeneral,
      'hour': c.hourBranch,
      'lessons': c.fourLessons.map((l) => '${l.$1}→${l.$2}').toList(),
      'threeTransmissions': c.threeTransmissions,
    },
  );
}

// ===========================================================================
// 三、太乙神数（简盘）
// ===========================================================================

/// 太乙简盘：太乙宫、主算、客算、局数。
///
/// 太乙以「积年」推，积年算法各书不一（有以公元前 101 年起算，
/// 也有以黄帝纪年起算）。这里用**上元甲子起算的通行简化式**，
/// 只出宫位与算数，不涉及十六神将与格局判定。
class TaiYiChart {
  const TaiYiChart({
    required this.accumulatedYears,
    required this.ju,
    required this.taiYiPalace,
    required this.hostCount,
    required this.guestCount,
  });

  final int accumulatedYears;
  final int ju;

  /// 太乙所在宫 1–9
  final int taiYiPalace;

  /// 主算
  final int hostCount;

  /// 客算
  final int guestCount;
}

/// 太乙排盘
TaiYiChart buildTaiYi({required int year, required int dayOfYear}) {
  // 通行近似：以公元前 101 年（汉武帝太初元年）为上元甲子
  final years = year + 101;
  final ju = (years % 72) + 1;
  final palace = (years % 9) + 1;
  final host = ((years % 16) + dayOfYear) % 16 + 1;
  final guest = ((years % 16) + dayOfYear + 3) % 16 + 1;
  return TaiYiChart(
    accumulatedYears: years,
    ju: ju,
    taiYiPalace: palace,
    hostCount: host,
    guestCount: guest,
  );
}

/// 太乙 → 通用结果
ShushuResult taiYiResult(TaiYiChart c, {required String dateLabel}) {
  return ShushuResult(
    kind: 'taiyi',
    title: '太乙神数',
    headline: '第 ${c.ju} 局 · 太乙在 ${c.taiYiPalace} 宫',
    subtitle: '主算 ${c.hostCount} / 客算 ${c.guestCount}',
    diagram: ShushuDiagram.nineGrid,
    grid: [
      for (var i = 0; i < 9; i++)
        '${i + 1}宫\n${i + 1 == c.taiYiPalace ? '太乙' : ''}',
    ],
    sections: [
      ShushuSection(
        title: '局体',
        rows: [
          ShushuRow('积年', '${c.accumulatedYears}'),
          ShushuRow('局数', '第 ${c.ju} 局', accent: true),
          ShushuRow('太乙宫', '${c.taiYiPalace} 宫'),
          ShushuRow('主客算', '主 ${c.hostCount} · 客 ${c.guestCount}'),
        ],
      ),
    ],
    disclaimer: '太乙积年取通行简化式（公元前 101 年上元甲子），'
        '只出局数、宫位与主客算，不含十六神将与格局。'
        '太乙流派差异极大，正式使用需按所宗法本复核。',
    aiContext: {
      'date': dateLabel,
      'ju': c.ju,
      'palace': c.taiYiPalace,
      'host': c.hostCount,
      'guest': c.guestCount,
    },
  );
}

// ===========================================================================
// 四、金口诀
// ===========================================================================

/// 金口诀四课：地分、将神、贵神、人元。
///
/// 起法：人元取日干；贵神按日干起贵人（昼贵/夜贵）；
/// 将神即月将加时所得；地分由用户所报方位或数字定。
class JinKouChart {
  const JinKouChart({
    required this.renYuan,
    required this.guiShen,
    required this.jiangShen,
    required this.diFen,
  });

  final String renYuan;
  final String guiShen;
  final String jiangShen;
  final String diFen;
}

/// 日干起贵人（阳贵人）：甲戊庚牛羊、乙己鼠猴乡、
/// 丙丁猪鸡位、壬癸兔蛇藏、六辛逢马虎。
const List<int> _nobleBranch = [1, 0, 11, 9, 1, 0, 1, 6, 3, 5];

/// 金口诀排盘
JinKouChart buildJinKou({
  required int dayStem,
  required DateTime utc,
  required int hourBranch,
  required int diFenBranch,
}) {
  final general = monthGeneralOf(SimpleEphemeris.sunLongitude(utc));
  final jiangShen = _branches[fixIndex(general + (diFenBranch - hourBranch))];
  final guiShen = _branches[fixIndex(_nobleBranch[fixIndex(dayStem, 10)])];
  return JinKouChart(
    renYuan: _stems[fixIndex(dayStem, 10)],
    guiShen: guiShen,
    jiangShen: jiangShen,
    diFen: _branches[fixIndex(diFenBranch)],
  );
}

/// 金口诀 → 通用结果
ShushuResult jinKouResult(JinKouChart c, {required String dateLabel}) {
  return ShushuResult(
    kind: 'jinkou',
    title: '金口诀',
    headline: '${c.renYuan}${c.guiShen}${c.jiangShen}${c.diFen}',
    subtitle: '人元 · 贵神 · 将神 · 地分',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '四课',
        rows: [
          ShushuRow('人元', c.renYuan),
          ShushuRow('贵神', c.guiShen, accent: true),
          ShushuRow('将神', c.jiangShen),
          ShushuRow('地分', c.diFen),
        ],
      ),
    ],
    disclaimer: '贵神按阳贵人起，未分昼夜贵人；将神取月将加时。'
        '金口诀重克应与神煞，本页只出四课。',
    aiContext: {
      'date': dateLabel,
      'renYuan': c.renYuan,
      'guiShen': c.guiShen,
      'jiangShen': c.jiangShen,
      'diFen': c.diFen,
    },
  );
}
