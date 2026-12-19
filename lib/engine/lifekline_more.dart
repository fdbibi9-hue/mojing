/// 人生 K 线扩展：7 门命类的年度走势（可解释口径）。
///
/// 用户口径：K 线覆盖 10 个命类——原有紫微 / 八字 / 吠陀，加这 7 门；
/// MBTI、卡巴拉、姓名学、袁天罡称骨因没有时间维度或本地引擎，按「资料不全就删」不进 K 线。
///
/// 每门都给出**可解释**的年度信号：tag 是这一年的主标签，note 写明
/// 「凭什么这么算」（岁运与日主的关系、世卦、落宫天星、流年数、卦气、星曜相位）。
/// 指数统一 15–95、50 为平；收 ≥ 开 = 吉，与主盘 K 线同一套口径。
library;

import 'dart:math' as math;

import 'astro/ephemeris.dart';
import 'iztro/constants.dart' show fixIndex, kEarthlyBranches, kHeavenlyStems;
import 'lifekline.dart'
    show KLinePoint, KLineSystem, LifeKLineData, finalizeLifeKLine;
import 'lunar_bridge.dart';
import 'shushu/folk_arts.dart' show heluoLiShu, kYiZhangBrief, kYiZhangStars;
import 'types.dart';

// ── 五行与干支 ───────────────────────────────────────────────
const Map<String, String> _stemEl = {
  '甲': '木', '乙': '木', '丙': '火', '丁': '火', '戊': '土',
  '己': '土', '庚': '金', '辛': '金', '壬': '水', '癸': '水',
};
const Map<String, String> _branchEl = {
  '子': '水', '丑': '土', '寅': '木', '卯': '木', '辰': '土', '巳': '火',
  '午': '火', '未': '土', '申': '金', '酉': '金', '戌': '土', '亥': '水',
};
const Map<String, String> _gen = {'木': '火', '火': '土', '土': '金', '金': '水', '水': '木'};
const Map<String, String> _ctl = {'木': '土', '土': '水', '水': '火', '火': '金', '金': '木'};

/// 流年/岁运五行 对 日主五行 的关系（可解释）
({double w, String text}) _relToDay(String yearEl, String dayEl) {
  if (yearEl == dayEl) return (w: 8, text: '同气相求');
  if (_gen[yearEl] == dayEl) return (w: 12, text: '岁生身，得助');
  if (_gen[dayEl] == yearEl) return (w: 2, text: '身生岁，泄气');
  if (_ctl[yearEl] == dayEl) return (w: -10, text: '岁克身，受制');
  if (_ctl[dayEl] == yearEl) return (w: -4, text: '身克岁，耗力');
  return (w: 0, text: '无明显生克');
}

double _clamp(double v) => v.clamp(15.0, 95.0);
double _r1(double v) => (v * 10).round() / 10;

String _gz(int stem, int branch) =>
    '${kHeavenlyStems[fixIndex(stem, 10)]}${kEarthlyBranches[fixIndex(branch)]}';

typedef _YearFn = ({double score, String tag, String note}) Function(int year);
typedef _MonthFn = double Function(int year, int month);

/// 通用装配：年分为主、月分为辅，生成百年 OHLC。
LifeKLineData _assemble({
  required KLineSystem system,
  required String title,
  required String subtitle,
  required String method,
  required int birthYear,
  required _YearFn yearFn,
  required _MonthFn monthFn,
}) {
  final points = <KLinePoint>[];
  var prevClose = 50.0;
  for (var i = 0; i < 100; i++) {
    final year = birthYear + i;
    final y = yearFn(year);
    final months = <double>[
      for (var m = 1; m <= 12; m++) _clamp(monthFn(year, m)),
    ];
    final mAvg = months.fold(0.0, (a, b) => a + b) / 12;
    final close = _r1(_clamp(y.score * 0.6 + mAvg * 0.4));
    final open = _r1(prevClose);
    final hi = math.max(open, math.max(close, months.reduce(math.max)));
    final lo = math.min(open, math.min(close, months.reduce(math.min)));
    points.add(KLinePoint(
      year: year,
      age: i + 1,
      open: open,
      high: _r1(hi),
      low: _r1(lo),
      close: close,
      tag: y.tag,
      note: y.note,
    ));
    prevClose = close;
  }
  return finalizeLifeKLine(system, title, subtitle, points, method);
}

/// 取出生资料的四柱与农历（各门共用）。
({int yearStem, int yearBranch, int monthStem, int monthBranch, int dayStem,
        int dayBranch, int hourStem, int hourBranch, int lunarMonth, int lunarDay})
    _pillars(BirthInfo b, LunarBridge lunar) {
  final s = lunar.fromSolar(b.year, b.month, b.day, b.hour);
  return (
    yearStem: s.baziYearStem,
    yearBranch: s.baziYearBranch,
    monthStem: s.baziMonthStem,
    monthBranch: s.baziMonthBranch,
    dayStem: s.dayStemIndex,
    dayBranch: s.dayBranchIndex,
    hourStem: s.hourStemIndex,
    hourBranch: s.hourBranchIndex,
    lunarMonth: s.lunarMonth.abs(),
    lunarDay: s.lunarDay,
  );
}

/// 流月干支（取月中，避免节气边界）。
({String stem, String branch}) _monthGz(LunarBridge lunar, int year, int month) {
  final s = lunar.fromSolar(year, month, 15, 0);
  return (
    stem: kHeavenlyStems[fixIndex(s.baziMonthStem, 10)],
    branch: kEarthlyBranches[fixIndex(s.baziMonthBranch)],
  );
}

// ══════════════════════════ 五运六气 ══════════════════════════

const Map<String, String> _siTian = {
  '子': '少阴君火', '午': '少阴君火', '丑': '太阴湿土', '未': '太阴湿土',
  '寅': '少阳相火', '申': '少阳相火', '卯': '阳明燥金', '酉': '阳明燥金',
  '辰': '太阳寒水', '戌': '太阳寒水', '巳': '厥阴风木', '亥': '厥阴风木',
};
const Map<String, String> _zaiQuan = {
  '子': '阳明燥金', '午': '阳明燥金', '丑': '太阳寒水', '未': '太阳寒水',
  '寅': '厥阴风木', '申': '厥阴风木', '卯': '少阴君火', '酉': '少阴君火',
  '辰': '太阴湿土', '戌': '太阴湿土', '巳': '少阳相火', '亥': '少阳相火',
};
const Map<String, String> _qiEl = {
  '少阴君火': '火', '少阳相火': '火', '太阴湿土': '土', '阳明燥金': '金',
  '太阳寒水': '水', '厥阴风木': '木',
};

LifeKLineData buildWuyunLifeKLine(BirthInfo birth, LunarBridge lunar) {
  final p = _pillars(birth, lunar);
  final dayEl = _stemEl[kHeavenlyStems[fixIndex(p.dayStem, 10)]]!;
  final dayName = kHeavenlyStems[fixIndex(p.dayStem, 10)];

  double yearScore(int year) {
    final s = lunar.fromSolar(year, 6, 15, 0);
    final stem = kHeavenlyStems[fixIndex(s.baziYearStem, 10)];
    final branch = kEarthlyBranches[fixIndex(s.baziYearBranch)];
    final zhong = _stemEl[stem]!;
    final taiGuo = '甲丙戊庚壬'.contains(stem);
    final r = _relToDay(zhong, dayEl);
    final st = _siTian[branch]!;
    final stEl = _qiEl[st]!;
    final r2 = _relToDay(stEl, dayEl);
    var raw = 50 + r.w + r2.w * 0.5;
    raw = 50 + (raw - 50) * (taiGuo ? 1.15 : 0.9);
    return _clamp(raw);
  }

  return _assemble(
    system: KLineSystem.wuyun,
    title: '五运六气 · 人生 K 线',
    subtitle: '岁运太过不及 × 司天在泉 × 日主五行',
    method: '以流年中运（岁运）的五行与太过/不及为年度主信号，'
        '叠加司天在泉之气与日主五行的生克；太过放大波动、不及收敛。'
        '月内节奏用流月干支与日主的生克采样。',
    birthYear: birth.year,
    yearFn: (year) {
      final s = lunar.fromSolar(year, 6, 15, 0);
      final stem = kHeavenlyStems[fixIndex(s.baziYearStem, 10)];
      final branch = kEarthlyBranches[fixIndex(s.baziYearBranch)];
      final zhong = _stemEl[stem]!;
      final taiGuo = '甲丙戊庚壬'.contains(stem);
      final r = _relToDay(zhong, dayEl);
      final st = _siTian[branch]!;
      final zq = _zaiQuan[branch]!;
      return (
        score: yearScore(year),
        tag: '$stem$branch · ${zhong}运${taiGuo ? '太过' : '不及'}',
        note: '岁运${zhong}（${taiGuo ? '太过' : '不及'}）与日主$dayName${dayEl}：${r.text}；'
            '司天$st、在泉$zq',
      );
    },
    monthFn: (year, month) {
      final m = _monthGz(lunar, year, month);
      final r = _relToDay(_branchEl[m.branch]!, dayEl);
      return yearScore(year) + r.w * 0.5;
    },
  );
}

// ══════════════════════════ 皇极经世 ══════════════════════════

const List<String> _baGua = ['乾', '兑', '离', '震', '巽', '坎', '艮', '坤'];
const Map<String, String> _baGuaEl = {
  '乾': '金', '兑': '金', '离': '火', '震': '木', '巽': '木',
  '坎': '水', '艮': '土', '坤': '土',
};
const Map<String, String> _branchGua = {
  '子': '坎', '丑': '艮', '寅': '艮', '卯': '震', '辰': '巽', '巳': '巽',
  '午': '离', '未': '坤', '申': '坤', '酉': '兑', '戌': '乾', '亥': '乾',
};

LifeKLineData buildHuangjiLifeKLine(BirthInfo birth, LunarBridge lunar) {
  final p = _pillars(birth, lunar);
  final dayEl = _stemEl[kHeavenlyStems[fixIndex(p.dayStem, 10)]]!;

  // 元会运世：1 元 = 12 会 = 129600 年，1 会 = 30 运 = 10800 年，
  // 1 运 = 12 世 = 360 年，1 世 = 30 年。取通行历元：公元前 67017 年为第 1 年。
  const epochOffset = 67017; // 公元 1 年对应历元后第 67018 年
  ({int yuan, int hui, int yun, int shi, String gua}) _frame(int year) {
    final n = year + epochOffset; // 自历元起已过年数（0-based）
    final yuan = n ~/ 129600 + 1;
    final hui = (n % 129600) ~/ 10800 + 1;
    final yun = (n % 10800) ~/ 360 + 1;
    final shi = (n % 360) ~/ 30 + 1;
    return (yuan: yuan, hui: hui, yun: yun, shi: shi, gua: _baGua[(shi - 1) % 8]);
  }

  double yearScore(int year) {
    final f = _frame(year);
    final r = _relToDay(_baGuaEl[f.gua]!, dayEl);
    final yunGua = _baGua[(f.yun - 1) % 8];
    final r2 = _relToDay(_baGuaEl[yunGua]!, dayEl);
    return _clamp(50 + r.w + r2.w * 0.4);
  }

  return _assemble(
    system: KLineSystem.huangji,
    title: '皇极经世 · 人生 K 线',
    subtitle: '元会运世 × 世卦卦气 × 日主五行',
    method: '以公元前 67017 年为历元，按 1 元 129600 年、1 会 10800 年、'
        '1 运 360 年、1 世 30 年推算流年所在之世；取世卦与运卦的五行，'
        '与日主五行论生克。世卦采用先天八卦序的简化取法（非六十四卦圆图），'
        '月内节奏用流月地支化卦采样。',
    birthYear: birth.year,
    yearFn: (year) {
      final f = _frame(year);
      final el = _baGuaEl[f.gua]!;
      final r = _relToDay(el, dayEl);
      final s = lunar.fromSolar(year, 6, 15, 0);
      final gz = _gz(s.baziYearStem, s.baziYearBranch);
      return (
        score: yearScore(year),
        tag: '$gz · 第${f.shi}世${f.gua}卦',
        note: '第${f.yuan}元第${f.hui}会第${f.yun}运第${f.shi}世，'
            '世卦${f.gua}（$el）与日主：${r.text}',
      );
    },
    monthFn: (year, month) {
      final m = _monthGz(lunar, year, month);
      final g = _branchGua[m.branch]!;
      final r = _relToDay(_baGuaEl[g]!, dayEl);
      return yearScore(year) + r.w * 0.4;
    },
  );
}

// ══════════════════════════ 达摩一掌经 ══════════════════════════

const Map<String, double> _starWeight = {
  '天贵': 12, '天福': 10, '天寿': 8, '天艺': 7, '天文': 7, '天权': 4,
  '天驿': 2, '天破': -2, '天奸': -4, '天孤': -6, '天刃': -8, '天厄': -10,
};
const List<String> _yzPalaces = [
  '命宫', '财帛', '兄弟', '田宅', '男女', '奴仆',
  '夫妻', '疾厄', '迁移', '官禄', '福德', '相貌',
];

LifeKLineData buildYiZhangLifeKLine(BirthInfo birth, LunarBridge lunar) {
  final p = _pillars(birth, lunar);
  final male = birth.gender == 'male';
  final monthPalace = fixIndex(2 + (p.lunarMonth - 1));
  final lifePalace = fixIndex(monthPalace + fixIndex(p.hourBranch));

  ({int palace, int branch, String star}) _at(int age) {
    final i = ((age - 1) ~/ 10).clamp(0, 11);
    final step = male ? i : -i;
    final b = fixIndex(lifePalace + step);
    return (palace: i, branch: b, star: kYiZhangStars[b]);
  }

  return _assemble(
    system: KLineSystem.yizhang,
    title: '达摩一掌经 · 人生 K 线',
    subtitle: '十二天星每宫十年 × 流月地支关系',
    method: '寅上起正月数至生月、生月宫起子时数至生时定命宫；十二宫按男顺女逆布，'
        '每宫十年。年度分取所在宫的天星性味吉凶，月内节奏用流月地支与该宫地支的合冲刑采样。',
    birthYear: birth.year,
    yearFn: (year) {
      final age = year - birth.year + 1;
      final a = _at(age);
      final w = _starWeight[a.star] ?? 0;
      final from = 1 + a.palace * 10;
      return (
        score: _clamp(50 + w),
        tag: a.star,
        note: '${_yzPalaces[a.palace]} · ${kEarthlyBranches[a.branch]}宫 · ${a.star}'
            '（${kYiZhangBrief[a.star] ?? ''}）· $from–${from + 9} 岁',
      );
    },
    monthFn: (year, month) {
      final age = year - birth.year + 1;
      final a = _at(age);
      final m = _monthGz(lunar, year, month);
      final mb = fixIndex(kEarthlyBranches.indexOf(m.branch));
      var d = 0.0;
      if (mb == a.branch) {
        d = 4;
      } else if ((mb - a.branch).abs() == 6) {
        d = -6; // 六冲
      } else if ((mb - a.branch).abs() % 4 == 0) {
        d = 5; // 三合
      }
      return 50 + (_starWeight[a.star] ?? 0) + d;
    },
  );
}

// ══════════════════════════ 数灵学 ══════════════════════════

const Map<int, double> _numWeight = {
  1: 10, 2: 6, 3: 8, 4: -2, 5: -6, 6: 6, 7: 0, 8: 10, 9: 8, 11: 12, 22: 12, 33: 10,
};
const Map<int, String> _numMeaning = {
  1: '开创与独立', 2: '合作与协调', 3: '表达与创造', 4: '稳固与秩序', 5: '变动与自由',
  6: '责任与照顾', 7: '内省与求真', 8: '权责与成就', 9: '完成与博爱',
  11: '启发与直觉', 22: '构建与实现', 33: '服务与奉献',
};

int _reduce(int n) {
  var v = n.abs();
  while (v > 9 && v != 11 && v != 22 && v != 33) {
    var s = 0;
    var t = v;
    while (t > 0) {
      s += t % 10;
      t ~/= 10;
    }
    v = s;
  }
  return v == 0 ? 1 : v;
}

int _digits(int n) {
  var s = 0;
  var t = n.abs();
  while (t > 0) {
    s += t % 10;
    t ~/= 10;
  }
  return s;
}

LifeKLineData buildNumerologyLifeKLine(BirthInfo birth) {
  final life = _reduce(_digits(birth.year) + _digits(birth.month) + _digits(birth.day));
  int personalYear(int year) => _reduce(birth.month + birth.day + _digits(year));

  return _assemble(
    system: KLineSystem.numerology,
    title: '数灵学 · 人生 K 线',
    subtitle: '个人流年数 × 生命灵数',
    method: '个人流年数 = 出生月 + 出生日 + 流年各位数字之和，约简到 1–9（11/22/33 不约简），'
        '按通行数理取吉凶权重；月内节奏用个人流月数采样。',
    birthYear: birth.year,
    yearFn: (year) {
      final n = personalYear(year);
      return (
        score: _clamp(50 + (_numWeight[n] ?? 0)),
        tag: '流年数 $n',
        note: '个人流年数 $n（生命灵数 $life）：${_numMeaning[n] ?? ''}',
      );
    },
    monthFn: (year, month) {
      final py = personalYear(year);
      final pm = _reduce(py + _reduce(month));
      return 50 + (_numWeight[pm] ?? 0) * 0.5 + (_numWeight[py] ?? 0) * 0.5;
    },
  );
}

// ══════════════════════════ 河洛理数 ══════════════════════════

LifeKLineData buildHeluoLifeKLine(BirthInfo birth, LunarBridge lunar) {
  final p = _pillars(birth, lunar);
  final r = heluoLiShu(
    yearStem: p.yearStem,
    yearBranch: p.yearBranch,
    monthStem: p.monthStem,
    monthBranch: p.monthBranch,
    dayStem: p.dayStem,
    dayBranch: p.dayBranch,
    hourStem: p.hourStem,
    hourBranch: p.hourBranch,
    male: birth.gender == 'male',
    birthLabel: '${birth.year}-${birth.month}-${birth.day}',
  );
  final ctx = r.aiContext;
  final upper = '${ctx['upper'] ?? ''}';
  final lower = '${ctx['lower'] ?? ''}';
  final hexagram = '${ctx['hexagram'] ?? r.headline}';
  final baseEl = _baGuaEl[upper] ?? _baGuaEl[lower] ?? '土';

  double yearScore(int year) {
    final s = lunar.fromSolar(year, 6, 15, 0);
    final branch = kEarthlyBranches[fixIndex(s.baziYearBranch)];
    final g = _branchGua[branch]!;
    final rel = _relToDay(_baGuaEl[g]!, baseEl);
    return _clamp(50 + rel.w);
  }

  return _assemble(
    system: KLineSystem.heluo,
    title: '河洛理数 · 人生 K 线',
    subtitle: '本命卦 × 流年卦气',
    method: '以四柱纳甲化数定本命卦（取上卦五行），流年地支化卦，'
        '按两卦五行的生克给年度分；月内节奏用流月地支化卦采样。',
    birthYear: birth.year,
    yearFn: (year) {
      final s = lunar.fromSolar(year, 6, 15, 0);
      final branch = kEarthlyBranches[fixIndex(s.baziYearBranch)];
      final g = _branchGua[branch]!;
      final rel = _relToDay(_baGuaEl[g]!, baseEl);
      return (
        score: yearScore(year),
        tag: '$branch年 · $g卦',
        note: '本命卦$hexagram（$upper上$lower下，本命五行$baseEl）'
            '遇流年$branch化$g卦（${_baGuaEl[g]}）：${rel.text}',
      );
    },
    monthFn: (year, month) {
      final m = _monthGz(lunar, year, month);
      final g = _branchGua[m.branch]!;
      final rel = _relToDay(_baGuaEl[g]!, baseEl);
      return yearScore(year) + rel.w * 0.4;
    },
  );
}

// ══════════════════════════ 西洋占星 ══════════════════════════

const List<String> _signs = [
  '白羊', '金牛', '双子', '巨蟹', '狮子', '处女',
  '天秤', '天蝎', '射手', '摩羯', '水瓶', '双鱼',
];

/// 出生时刻的 UTC（优先用原始钟点；旧资料没有 origInput 时按中国时区与时辰起点估算）。
DateTime _birthUtc(BirthInfo birth) {
  final o = birth.origInput;
  if (o != null) {
    return DateTime.utc(o.year, o.month, o.day, o.clockHour, o.clockMinute)
        .subtract(const Duration(hours: 8));
  }
  final clockHour = birth.hour == 0 ? 23 : birth.hour * 2 - 1;
  return DateTime.utc(birth.year, birth.month, birth.day, clockHour)
      .subtract(const Duration(hours: 8));
}

/// 主要相位及其权重。吉星（木星）与凶星（土星、计都）不可用同一套正负号：
/// 例如土星合太阳是压力与责任，不应与木星合太阳一样记为吉。
({double w, String text}) _aspectOf(
  double a,
  double b, {
  String body = 'sun',
}) {
  var d = (a - b).abs() % 360;
  if (d > 180) d = 360 - d;
  String text;
  double w;
  if (d <= 8) {
    text = '合相';
    w = switch (body) {
      'jupiter' => 9,
      'saturn' => -8,
      'ketu' => -7,
      _ => 6,
    };
  } else if ((d - 60).abs() <= 6) {
    text = '六合';
    w = switch (body) {
      'jupiter' => 5,
      'saturn' => -2,
      'ketu' => -2,
      _ => 3,
    };
  } else if ((d - 90).abs() <= 8) {
    text = '刑相';
    w = switch (body) {
      'jupiter' => -6,
      'saturn' => -9,
      'ketu' => -5,
      _ => -5,
    };
  } else if ((d - 120).abs() <= 8) {
    text = '三合';
    w = switch (body) {
      'jupiter' => 8,
      'saturn' => 3,
      'ketu' => -3,
      _ => 5,
    };
  } else if ((d - 180).abs() <= 8) {
    text = '冲相';
    w = switch (body) {
      'jupiter' => -6,
      'saturn' => -8,
      'ketu' => -6,
      _ => -4,
    };
  } else {
    text = '无主要相位';
    w = 0;
  }
  return (w: w, text: text);
}

String _sign(double lon) => _signs[(lon % 360) ~/ 30];

LifeKLineData buildWesternLifeKLine(BirthInfo birth) {
  const eph = SimpleEphemeris();
  final birthUtc = _birthUtc(birth);
  final sun0 = eph.tropicalLongitude(Body.sun, birthUtc);
  final moon0 = eph.tropicalLongitude(Body.moon, birthUtc);

  double yearScore(int year) {
    final mid = DateTime.utc(year, 7, 1);
    final jl = eph.tropicalLongitude(Body.jupiter, mid);
    final sl = eph.tropicalLongitude(Body.saturn, mid);
    final js = _aspectOf(jl, sun0, body: 'jupiter');
    final jm = _aspectOf(jl, moon0, body: 'jupiter');
    final ss = _aspectOf(sl, sun0, body: 'saturn');
    final sm = _aspectOf(sl, moon0, body: 'saturn');
    return _clamp(50 + js.w * 0.65 + jm.w * 0.35 + ss.w * 0.7 + sm.w * 0.3);
  }

  return _assemble(
    system: KLineSystem.western,
    title: '西洋占星 · 人生 K 线',
    subtitle: '流年木星 / 土星 × 命盘太阳与月亮相位',
    method: '以流年木星（约 12 年一周，吉星）与土星（约 29.5 年一周，凶星）'
        '相对命盘太阳、月亮的相位给年度分：木星合、三合、六合为吉，刑、冲为凶；'
        '土星合、刑、冲为压力，三合为稳进；不再把土星合相当作吉相加分。'
        '出生时刻优先采用原始填写钟点（中国时区 UTC+8），无原始钟点时按时辰起点估算。'
        '月内节奏用太阳逐月过宫与命盘太阳的相位采样。',
    birthYear: birth.year,
    yearFn: (year) {
      final mid = DateTime.utc(year, 7, 1);
      final jl = eph.tropicalLongitude(Body.jupiter, mid);
      final sl = eph.tropicalLongitude(Body.saturn, mid);
      final js = _aspectOf(jl, sun0, body: 'jupiter');
      final ss = _aspectOf(sl, sun0, body: 'saturn');
      return (
        score: yearScore(year),
        tag: '木${_sign(jl)} 土${_sign(sl)}',
        note: '流年木星在${_sign(jl)}（与命盘太阳${js.text}）、'
            '土星在${_sign(sl)}（${ss.text}）',
      );
    },
    monthFn: (year, month) {
      final d = DateTime.utc(year, month, 15);
      final a = _aspectOf(eph.tropicalLongitude(Body.sun, d), sun0, body: 'sun');
      return yearScore(year) + a.w * 0.5;
    },
  );
}

// ══════════════════════════ 七政四余 ══════════════════════════

const List<String> _xiu = [
  '角', '亢', '氐', '房', '心', '尾', '箕',
  '斗', '牛', '女', '虚', '危', '室', '壁',
  '奎', '娄', '胃', '昴', '毕', '觜', '参',
  '井', '鬼', '柳', '星', '张', '翼', '轸',
];

String _xiuOf(double siderealLon) {
  final norm = ((siderealLon % 360) + 360) % 360;
  return _xiu[(norm / (360 / 28)).floor() % 28];
}

LifeKLineData buildQizhengLifeKLine(BirthInfo birth) {
  const eph = SimpleEphemeris();
  final birthUtc = _birthUtc(birth);
  final mingDu = eph.siderealLongitude(Body.moon, birthUtc);

  double yearScore(int year) {
    final mid = DateTime.utc(year, 7, 1);
    final j = _aspectOf(eph.siderealLongitude(Body.jupiter, mid), mingDu, body: 'jupiter');
    final s = _aspectOf(eph.siderealLongitude(Body.saturn, mid), mingDu, body: 'saturn');
    final k = _aspectOf(eph.siderealLongitude(Body.ketu, mid), mingDu, body: 'ketu');
    return _clamp(50 + j.w + s.w + k.w * 0.5);
  }

  return _assemble(
    system: KLineSystem.qizheng,
    title: '七政四余 · 人生 K 线',
    subtitle: '流年木星 / 土星 / 计都 × 命度相位',
    method: '以恒星黄道（岁差修正）取流年木星（吉）、土星与计都（凶）相对命度'
        '（本命月亮恒星黄经）的相位给年度分，凶星合冲不再按吉相加分；'
        '出生时刻优先采用原始填写钟点（中国时区 UTC+8）。'
        '月内节奏用太阳逐月过宿与命度的相位采样。',
    birthYear: birth.year,
    yearFn: (year) {
      final mid = DateTime.utc(year, 7, 1);
      final jl = eph.siderealLongitude(Body.jupiter, mid);
      final sl = eph.siderealLongitude(Body.saturn, mid);
      final kl = eph.siderealLongitude(Body.ketu, mid);
      final j = _aspectOf(jl, mingDu, body: 'jupiter');
      final s = _aspectOf(sl, mingDu, body: 'saturn');
      final k = _aspectOf(kl, mingDu, body: 'ketu');
      return (
        score: yearScore(year),
        tag: '木${_xiuOf(jl)}宿 土${_xiuOf(sl)}宿',
        note: '流年木星在${_xiuOf(jl)}宿（与命度${j.text}）、'
            '土星在${_xiuOf(sl)}宿（${s.text}）、计都在${_xiuOf(kl)}宿（${k.text}）',
      );
    },
    monthFn: (year, month) {
      final d = DateTime.utc(year, month, 15);
      final a = _aspectOf(eph.siderealLongitude(Body.sun, d), mingDu, body: 'sun');
      return yearScore(year) + a.w * 0.5;
    },
  );
}
