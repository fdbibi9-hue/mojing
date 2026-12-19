/// 人生 K 线（Life K-Line）——把三套主盘的运势量化为年度 OHLC 走势。
///
/// 与网页版 `lib/lifekline.ts` 逐式移植，口径完全一致：
/// - 统一指数 15–95，50 为平；**收 ≥ 开 = 吉（绿）**，收 < 开 = 凶（红）——
///   与网页版配色一致，不采用股市红涨绿跌习惯。
/// - 每根年 K：open = 上一年 close；close = 十二节气月得分均值；
///   high/low = 十二个月采样与开收的极值。月份采样用各体系自带的「流月」口径：
///   八字 → 五虎遁流月干支；紫微 → 流月命宫顺行；吠陀 → 太阳逐月过宫。
/// - 仅为算法演示与文化研究，不构成任何预测。
library;

import 'dart:math' as math;

import '../data/cities.dart' show kProvinces;
import 'astro/ephemeris.dart' show Body;
import 'bazi/bazi_engine.dart';
import 'iztro/constants.dart' show kEarthlyBranches, kHeavenlyStems;
import 'types.dart';
import 'vedic/vedic_engine.dart';

/// K 线体系。
enum KLineSystem {
  bazi,
  ziwei,
  vedic,
  wuyun,
  huangji,
  yizhang,
  numerology,
  heluo,
  western,
  qizheng,
}

/// 供扩展门（lifekline_more.dart）复用的收尾装配。
LifeKLineData finalizeLifeKLine(
  KLineSystem system,
  String title,
  String subtitle,
  List<KLinePoint> points,
  String method,
) =>
    _finalize(system, title, subtitle, points, method);

/// 一根年 K。
class KLinePoint {
  const KLinePoint({
    required this.year,
    required this.age,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.tag,
    required this.note,
  });

  final int year;
  final int age;
  final double open;
  final double high;
  final double low;
  final double close;

  /// 该年的主标签（干支 / 大限 / 大运）
  final String tag;

  /// 明细一句话
  final String note;
}

/// 人生 K 线完整数据。
class LifeKLineData {
  const LifeKLineData({
    required this.system,
    required this.title,
    required this.subtitle,
    required this.points,
    required this.peak,
    required this.valley,
    required this.avg,
    required this.upYears,
    required this.summary,
    required this.method,
  });

  final KLineSystem system;
  final String title;
  final String subtitle;
  final List<KLinePoint> points;
  final KLinePoint? peak;
  final KLinePoint? valley;
  final double avg;
  final int upYears;
  final String summary;
  final String method;
}

// ── 干支与五行基础表 ─────────────────────────────────────────

const List<String> _stems = kHeavenlyStems;
const List<String> _branches = kEarthlyBranches;
const List<String> _elems = ['木', '火', '土', '金', '水'];

const Map<String, String> _stemElem = {
  '甲': '木', '乙': '木', '丙': '火', '丁': '火', '戊': '土',
  '己': '土', '庚': '金', '辛': '金', '壬': '水', '癸': '水',
};
const Map<String, String> _branchElem = {
  '子': '水', '丑': '土', '寅': '木', '卯': '木', '辰': '土', '巳': '火',
  '午': '火', '未': '土', '申': '金', '酉': '金', '戌': '土', '亥': '水',
};
const Map<String, String> _generates = {
  '木': '火', '火': '土', '土': '金', '金': '水', '水': '木',
};
const Map<String, String> _controls = {
  '木': '土', '土': '水', '水': '火', '火': '金', '金': '木',
};

/// 六合
const Map<String, String> _liuHe = {
  '子': '丑', '丑': '子', '寅': '亥', '亥': '寅', '卯': '戌', '戌': '卯',
  '辰': '酉', '酉': '辰', '巳': '申', '申': '巳', '午': '未', '未': '午',
};

/// 六冲
const Map<String, String> _liuChong = {
  '子': '午', '午': '子', '丑': '未', '未': '丑', '寅': '申', '申': '寅',
  '卯': '酉', '酉': '卯', '辰': '戌', '戌': '辰', '巳': '亥', '亥': '巳',
};

/// 相刑（简表：自刑与三刑主支）
const Map<String, List<String>> _xing = {
  '子': ['卯'], '卯': ['子'], '寅': ['巳', '申'], '巳': ['寅', '申'],
  '申': ['寅', '巳'], '丑': ['戌', '未'], '戌': ['丑', '未'],
  '未': ['丑', '戌'], '辰': ['辰'], '午': ['午'], '酉': ['酉'], '亥': ['亥'],
};

/// 六害
const Map<String, String> _liuHai = {
  '子': '未', '未': '子', '丑': '午', '午': '丑', '寅': '巳', '巳': '寅',
  '卯': '辰', '辰': '卯', '申': '亥', '亥': '申', '酉': '戌', '戌': '酉',
};

double _clamp(double v, [double lo = 15, double hi = 95]) =>
    math.max(lo, math.min(hi, v));

double _round1(double v) => (v * 10).roundToDouble() / 10;

/// 60 甲子序号（以公元 4 年为甲子年）
int _gzIndex(int year) => ((year - 4) % 60 + 60) % 60;

String _gzOf(int year) {
  final i = _gzIndex(year);
  return _stems[i % 10] + _branches[i % 12];
}

/// 五虎遁：由年干推寅月干，m=0..11 → 寅..丑
({String gan, String zhi}) _monthGanZhi(int yearStemIdx, int m) {
  final gan0 = ((yearStemIdx % 5) * 2 + 2) % 10;
  return (
    gan: _stems[(gan0 + m) % 10],
    zhi: _branches[(2 + m) % 12],
  );
}

/// 十神（与 lib/bazi/calc 同口径的本地精简版，避免循环依赖）
String _shiShenOf(int dayGanIdx, int targetGanIdx) {
  final dayGan = _stems[dayGanIdx % 10];
  final targetGan = _stems[targetGanIdx % 10];
  final me = _stemElem[dayGan];
  final t = _stemElem[targetGan];
  if (me == null || t == null) return '';
  final samePolarity = dayGanIdx % 2 == targetGanIdx % 2;
  if (t == me) return samePolarity ? '比肩' : '劫财';
  if (_generates[me] == t) return samePolarity ? '食神' : '伤官';
  if (_controls[me] == t) return samePolarity ? '偏财' : '正财';
  if (_controls[t] == me) return samePolarity ? '七杀' : '正官';
  if (_generates[t] == me) return samePolarity ? '偏印' : '正印';
  return '';
}

/// 十神吉凶微调（相对日主）
double _shiShenTone(String s) {
  if (s == '正官' || s == '正印' || s == '正财' || s == '食神') return 1;
  if (s == '七杀' || s == '偏印' || s == '劫财' || s == '伤官') return -1;
  return 0;
}

// ══════════════════════════ 八字 ══════════════════════════

class _ElemFavor {
  const _ElemFavor(this.map, this.basis);
  final Map<String, double> map;
  final String basis;
}

/// 喜忌判定：同党占比（日主 + 生我）/ 全盘加权。
///
/// 与网页口径一致：strengthScore ≥55 身强、<45 身弱、其余中和；
/// 再按五行偏枯（最旺 -0.5、最弱 +0.5）修正。
_ElemFavor _baziFavor(BaziChart chart) {
  final dayGan = _stems[chart.dayMaster % 10];
  final me = _stemElem[dayGan] ?? '土';
  final shengMe =
      _elems.firstWhere((e) => _generates[e] == me, orElse: () => '火');
  final keMe =
      _elems.firstWhere((e) => _controls[e] == me, orElse: () => '木');
  final woSheng = _generates[me] ?? '土';
  final woKe = _controls[me] ?? '木';

  // 权重 → 百分比（藏干加权计数归一化）
  final counts = chart.elementCounts;
  final total = counts.values.fold(0.0, (a, b) => a + b);
  final percent = <String, double>{
    for (final e in _elems) e: total <= 0 ? 0 : (counts[e] ?? 0) / total * 100,
  };
  final strengthScore = ((percent[me] ?? 0) + (percent[shengMe] ?? 0));

  final frag = <String, double>{};
  void add(String e, double v) => frag[e] = (frag[e] ?? 0) + v;

  final strong = strengthScore >= 55;
  final weak = strengthScore < 45;
  if (strong) {
    add(woSheng, 1);
    add(woKe, 1);
    add(keMe, 0.8);
    add(shengMe, -0.6);
    add(me, -1);
  } else if (weak) {
    add(shengMe, 1);
    add(me, 0.8);
    add(woSheng, -0.3);
    add(keMe, -0.6);
    add(woKe, -0.5);
  } else {
    add(woSheng, 0.7);
    add(woKe, 0.7);
    add(shengMe, 0.2);
    add(keMe, 0.2);
    add(me, -0.2);
  }

  // 五行偏枯修正：过旺再减、过弱再补
  final sorted = _elems.toList()
    ..sort((a, b) => (percent[b] ?? 0).compareTo(percent[a] ?? 0));
  if (sorted.isNotEmpty) {
    frag[sorted.first] = (frag[sorted.first] ?? 0) - 0.5;
    frag[sorted.last] = (frag[sorted.last] ?? 0) + 0.5;
  }

  final map = <String, double>{
    for (final e in _elems)
      e: (frag[e] ?? 0).clamp(-1.0, 1.0).toDouble(),
  };
  final level = strong ? '身强' : weak ? '身弱' : '中和';
  final xi = _elems.where((e) => (map[e] ?? 0) > 0.15).join('、');
  final ji = _elems.where((e) => (map[e] ?? 0) < -0.15).join('、');
  return _ElemFavor(
    map,
    '$level（同党 ${strengthScore.toStringAsFixed(1)}%），日主$me；'
    '喜${xi.isEmpty ? '—' : xi}，忌${ji.isEmpty ? '—' : ji}',
  );
}

/// 八字 · 人生 K 线。
LifeKLineData buildBaziLifeKLine(BaziChart chart) {
  final favor = _baziFavor(chart);
  final dayZhi = _branches[chart.day.branch];
  final yearZhi = _branches[chart.year.branch];
  final birthYear = chart.birthInfo.year;
  final daYun = chart.daYunList;

  double elemDelta(String e) => favor.map[e] ?? 0;

  ({double score, String dy, String ss}) scoreOf(int year, int? monthIdx) {
    final gi = _gzIndex(year);
    final yGan = _stems[gi % 10];
    final yZhi = _branches[gi % 12];
    // 虚岁 → 公历年：虚岁 1 = 出生年
    DaYun? dy;
    for (final d in daYun) {
      final sy = birthYear + d.startAge - 1;
      final ey = birthYear + d.endAge - 1;
      if (year >= sy && year <= ey) {
        dy = d;
        break;
      }
    }
    final dyGz = dy == null ? '' : _stems[dy.stem] + _branches[dy.branch];
    var s = 50.0;
    if (dyGz.isNotEmpty) {
      s += 7 * elemDelta(_stemElem[dyGz[0]] ?? '土');
      s += 6 * elemDelta(_branchElem[dyGz[1]] ?? '土');
    }
    s += 5 * elemDelta(_stemElem[yGan] ?? '土');
    s += 4 * elemDelta(_branchElem[yZhi] ?? '土');
    // 流年与日支/年支的刑冲合害
    if (_liuChong[yZhi] == dayZhi) {
      s -= 6;
    } else if (_liuHe[yZhi] == dayZhi) {
      s += 4;
    }
    if ((_xing[yZhi] ?? const []).contains(dayZhi)) s -= 3;
    if (_liuHai[yZhi] == dayZhi) s -= 2;
    if (_liuChong[yZhi] == yearZhi) s -= 3;
    s += 2 * _shiShenTone(_shiShenOf(chart.dayMaster, gi % 10));
    if (monthIdx != null) {
      final mg = _monthGanZhi(gi % 10, monthIdx);
      s += 2.5 * elemDelta(_stemElem[mg.gan] ?? '土');
      s += 2 * elemDelta(_branchElem[mg.zhi] ?? '土');
    }
    return (
      score: _clamp(s),
      dy: dyGz,
      ss: _shiShenOf(chart.dayMaster, gi % 10),
    );
  }

  final points = <KLinePoint>[];
  var prevClose = 50.0;
  for (var i = 0; i < 100; i++) {
    final year = birthYear + i;
    final months = <double>[];
    for (var m = 0; m < 12; m++) {
      months.add(scoreOf(year, m).score);
    }
    final annual = scoreOf(year, null);
    final close =
        _round1(months.fold(0.0, (a, b) => a + b) / 12);
    final open = _round1(prevClose);
    final high =
        _round1(math.max(open, math.max(close, months.reduce(math.max))));
    final low =
        _round1(math.min(open, math.min(close, months.reduce(math.min))));
    points.add(KLinePoint(
      year: year,
      age: i + 1,
      open: open,
      high: high,
      low: low,
      close: close,
      tag: _gzOf(year),
      note: '${annual.ss.isEmpty ? '—' : annual.ss}'
          '${annual.dy.isNotEmpty ? ' · 大运${annual.dy}' : ' · 童限'}',
    ));
    prevClose = close;
  }

  return _finalize(
    KLineSystem.bazi,
    '八字 · 人生 K 线',
    '流年干支 × 大运 × 喜用神',
    points,
    '喜忌：${favor.basis}。年 K 由流年干支（含刑冲合害与十神）、大运干支叠加计分；'
        '开/高/低/收按五虎遁流月采样。',
  );
}

// ══════════════════════════ 紫微 ══════════════════════════

double _starWeight(Palace p) {
  var s = 0.0;
  for (final st in p.stars) {
    if (st.type == 'major') {
      final b = st.brightnessRaw;
      s += b == StarBrightness.miao || b == StarBrightness.wang
          ? 10
          : b == StarBrightness.xian2
              ? -3
              : 5;
    } else if (st.type == 'lucky') {
      s += 2.5;
    } else if (st.type == 'sha') {
      s -= 5;
    }
    switch (st.siHua) {
      case SiHua.lu:
        s += 9;
      case SiHua.quan:
        s += 7;
      case SiHua.ke:
        s += 5.5;
      case SiHua.ji:
        s -= 10;
      case null:
        break;
    }
  }
  return s;
}

/// 宫位分：本宫 60% + 三方四正 40%
double _palaceScore(List<Palace> palaces, int branch) {
  Palace? get(int b) {
    final key = ((b % 12) + 12) % 12;
    for (final p in palaces) {
      if (p.branch == key) return p;
    }
    return null;
  }

  final self = get(branch);
  final ring = <Palace?>[get(branch + 4), get(branch + 8), get(branch + 6)]
      .whereType<Palace>()
      .toList();
  final ringAvg = ring.isEmpty
      ? 0.0
      : ring.map(_starWeight).fold(0.0, (a, b) => a + b) / ring.length;
  return (self == null ? 0 : _starWeight(self)) * 0.6 + ringAvg * 0.4;
}

/// 紫微 · 人生 K 线。
LifeKLineData buildZiweiLifeKLine(ZiweiChart chart) {
  final birthYear = chart.birthInfo.year;
  final ming = chart.mingGongBranch;

  String nameOf(int b) {
    final key = ((b % 12) + 12) % 12;
    for (final p in chart.palaces) {
      if (p.branch == key) return p.name;
    }
    return '—';
  }

  DaXian? daxianAt(int age) {
    for (final d in chart.daXians) {
      if (age >= d.startAge && age <= d.endAge) return d;
    }
    return null;
  }

  ({double score, String dx, int ln}) scoreOf(int year, int age, int? monthIdx) {
    final yBranch = _gzIndex(year) % 12;
    // 流年命宫以当年地支所在宫位为准（并非从本命宫按生年支平移）。
    final liunian = yBranch;
    final dx = daxianAt(age);
    var s = 50.0;
    if (dx != null) s += 0.85 * _palaceScore(chart.palaces, dx.branch);
    s += 0.5 * _palaceScore(chart.palaces, liunian);
    if (monthIdx != null) {
      final mBranch = (liunian + monthIdx) % 12;
      s += 0.26 * _palaceScore(chart.palaces, mBranch);
    }
    return (
      score: _clamp(s),
      dx: dx == null ? '童限' : nameOf(dx.branch),
      ln: liunian,
    );
  }

  final points = <KLinePoint>[];
  var prevClose = 50.0;
  for (var i = 0; i < 100; i++) {
    final year = birthYear + i;
    final age = i + 1;
    final months = <double>[];
    for (var m = 0; m < 12; m++) {
      months.add(scoreOf(year, age, m).score);
    }
    final close =
        _round1(months.fold(0.0, (a, b) => a + b) / 12);
    final open = _round1(prevClose);
    final head = scoreOf(year, age, null);
    points.add(KLinePoint(
      year: year,
      age: age,
      open: open,
      high: _round1(math.max(open, math.max(close, months.reduce(math.max)))),
      low: _round1(math.min(open, math.min(close, months.reduce(math.min)))),
      close: close,
      tag: head.dx == '童限' ? '童限' : '${head.dx}限',
      note: '流年命宫在${nameOf(head.ln)} · ${_gzOf(year)}年',
    ));
    prevClose = close;
  }

  return _finalize(
    KLineSystem.ziwei,
    '紫微 · 人生 K 线',
    '大限宫 × 流年命宫 × 三方四正',
    points,
    '流年命宫取当年地支所在宫位；以年度大限宫得分（本宫 60% + 三方四正 40%）'
        '与流年命宫得分加权；宫分由主星亮度、生年四化（禄权科忌）与吉煞星加减。'
        '年内节奏按流月命宫自流年命宫顺行采样。本命宫在${nameOf(ming)}。',
  );
}

// ══════════════════════════ 吠陀 ══════════════════════════

/// 网页版标签用的星体全名。
String _vedicLordName(Body b) => switch (b) {
      Body.sun => '太阳',
      Body.moon => '月亮',
      Body.mars => '火星',
      Body.mercury => '水星',
      Body.jupiter => '木星',
      Body.venus => '金星',
      Body.saturn => '土星',
      Body.rahu => '罗睺',
      Body.ketu => '计都',
    };

bool _isBenefic(Body b) =>
    b == Body.jupiter || b == Body.venus || b == Body.mercury || b == Body.moon;

bool _isMalefic(Body b) =>
    b == Body.saturn ||
    b == Body.mars ||
    b == Body.sun ||
    b == Body.rahu ||
    b == Body.ketu;

double _houseTone(int h) {
  if (h == 1 || h == 5 || h == 9) return 5;
  if (h == 4 || h == 7 || h == 10) return 3;
  if (h == 6 || h == 8 || h == 12) return -5;
  if (h == 3 || h == 11) return 2;
  if (h == 2) return 1;
  return 0;
}

double _sunToneFromMoon(int h) {
  if (h == 3 || h == 6 || h == 10 || h == 11) return 4;
  if (h == 1 || h == 2 || h == 5 || h == 9) return 2;
  if (h == 4 || h == 7 || h == 8 || h == 12) return -4;
  return 0;
}

/// 吠陀 · 人生 K 线。
LifeKLineData buildVedicLifeKLine(VedicChart chart) {
  final birthYear = chart.birthInfo.year;
  final byBody = <Body, GrahaPosition>{
    for (final g in chart.grahas) g.body: g,
  };
  final moonSign = byBody[Body.moon]?.rashiIndex ?? 0;
  int houseOf(Body name) {
    final p = byBody[name];
    if (p == null) return 1;
    return ((p.rashiIndex - moonSign + 12) % 12) + 1;
  }

  double tone(Body n) => _isBenefic(n) ? 1 : _isMalefic(n) ? -1 : 0;

  Mahadasha? mahaAt(int year) {
    for (final p in chart.mahadashas) {
      if (year >= p.start.year && year <= p.end.year) return p;
    }
    return null;
  }

  Antardasha? antarAt(Mahadasha? p, int year) {
    if (p == null) return null;
    for (final s in p.antardashas) {
      if (year >= s.start.year && year <= s.end.year) return s;
    }
    return null;
  }

  ({double score, String maha, String antar, Body mahaBody}) scoreOf(
      int year, int? monthIdx) {
    final mp = mahaAt(year);
    final ap = antarAt(mp, year);
    final ml = mp?.lord ?? Body.jupiter;
    final al = ap?.lord ?? ml;
    var s = 50 +
        9 * tone(ml) +
        7 * tone(al) +
        0.9 * _houseTone(houseOf(ml)) +
        0.7 * _houseTone(houseOf(al));
    if (monthIdx != null) {
      final sunSign = ((byBody[Body.sun]?.rashiIndex ?? 0) + monthIdx) % 12;
      final h = ((sunSign - moonSign + 12) % 12) + 1;
      s += 1.1 * _sunToneFromMoon(h);
    }
    return (
      score: _clamp(s),
      maha: _vedicLordName(ml),
      antar: _vedicLordName(al),
      mahaBody: ml,
    );
  }

  final points = <KLinePoint>[];
  var prevClose = 50.0;
  for (var i = 0; i < 100; i++) {
    final year = birthYear + i;
    final months = <double>[];
    for (var m = 0; m < 12; m++) {
      months.add(scoreOf(year, m).score);
    }
    final close =
        _round1(months.fold(0.0, (a, b) => a + b) / 12);
    final open = _round1(prevClose);
    final head = scoreOf(year, null);
    points.add(KLinePoint(
      year: year,
      age: i + 1,
      open: open,
      high: _round1(math.max(open, math.max(close, months.reduce(math.max)))),
      low: _round1(math.min(open, math.min(close, months.reduce(math.min)))),
      close: close,
      tag: '${head.maha}/${head.antar}',
      note: '${head.maha}大运 · ${head.antar}小运'
          '（月亮起算第 ${houseOf(head.mahaBody)} 宫）',
    ));
    prevClose = close;
  }

  return _finalize(
    KLineSystem.vedic,
    '吠陀 · 人生 K 线',
    'Vimshottari 大运 × 小运 × 月亮宫位',
    points,
    '按 Vimshottari 大运（mahadasha）与小运（antardasha）主星的自然吉凶、'
        '以及该星从月亮起算的宫位吉凶加权；年内节奏用太阳逐月过宫（Chandra 视角）采样。',
  );
}

// ══════════════════════════ 公共收尾 ══════════════════════════

LifeKLineData _finalize(
  KLineSystem system,
  String title,
  String subtitle,
  List<KLinePoint> points,
  String method,
) {
  KLinePoint? peak;
  KLinePoint? valley;
  var sum = 0.0;
  var up = 0;
  for (final p in points) {
    sum += p.close;
    if (p.close >= p.open) up += 1;
    if (peak == null || p.high > peak.high) peak = p;
    if (valley == null || p.low < valley.low) valley = p;
  }
  final avg = _round1(sum / math.max(1, points.length));
  var headSum = 0.0;
  var tailSum = 0.0;
  for (var i = 0; i < 20 && i < points.length; i++) {
    headSum += points[i].close;
    tailSum += points[points.length - 1 - i].close;
  }
  final head = headSum / 20;
  final tail = tailSum / 20;
  final trend = tail - head > 3
      ? '整体先抑后扬'
      : head - tail > 3
          ? '整体先扬后抑'
          : '整体起伏相间';
  final summary = '峰值在 ${peak?.year} 年（${peak?.age} 岁，最高 ${_fmt(peak?.high)}）；'
      '谷底在 ${valley?.year} 年（${valley?.age} 岁，最低 ${_fmt(valley?.low)}）；'
      '$trend，百年均分 $avg，上行年份 $up/100。';
  return LifeKLineData(
    system: system,
    title: title,
    subtitle: subtitle,
    points: points,
    peak: peak,
    valley: valley,
    avg: avg,
    upYears: up,
    summary: summary,
    method: method,
  );
}

String _fmt(double? v) =>
    v == null ? '—' : (v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1));

/// 综合页 vedic 输入的城市经纬表（与网页 /comprehensive 的 CITY_GEO 同源）。
const Map<String, ({double lat, double lon, String tz})> kCityGeo = {
  '北京': (lat: 39.9042, lon: 116.4074, tz: 'Asia/Shanghai'),
  '上海': (lat: 31.2304, lon: 121.4737, tz: 'Asia/Shanghai'),
  '广州': (lat: 23.1291, lon: 113.2644, tz: 'Asia/Shanghai'),
  '深圳': (lat: 22.5431, lon: 114.0579, tz: 'Asia/Shanghai'),
  '杭州': (lat: 30.2741, lon: 120.1551, tz: 'Asia/Shanghai'),
  '南京': (lat: 32.0603, lon: 118.7969, tz: 'Asia/Shanghai'),
  '成都': (lat: 30.5728, lon: 104.0668, tz: 'Asia/Shanghai'),
  '重庆': (lat: 29.563, lon: 106.5516, tz: 'Asia/Shanghai'),
  '武汉': (lat: 30.5928, lon: 114.3055, tz: 'Asia/Shanghai'),
  '西安': (lat: 34.3416, lon: 108.9398, tz: 'Asia/Shanghai'),
  '天津': (lat: 39.3434, lon: 117.3616, tz: 'Asia/Shanghai'),
  '青岛': (lat: 36.0671, lon: 120.3826, tz: 'Asia/Shanghai'),
  '厦门': (lat: 24.4798, lon: 118.0894, tz: 'Asia/Shanghai'),
  '昆明': (lat: 25.0389, lon: 102.7183, tz: 'Asia/Shanghai'),
  '哈尔滨': (lat: 45.8038, lon: 126.535, tz: 'Asia/Shanghai'),
  '乌鲁木齐': (lat: 43.8256, lon: 87.6168, tz: 'Asia/Shanghai'),
  '拉萨': (lat: 29.652, lon: 91.1721, tz: 'Asia/Shanghai'),
  '香港': (lat: 22.3193, lon: 114.1694, tz: 'Asia/Hong Kong'),
  '台北': (lat: 25.033, lon: 121.5654, tz: 'Asia/Taipei'),
  '新加坡': (lat: 1.3521, lon: 103.8198, tz: 'Asia/Singapore'),
  '吉隆坡': (lat: 3.139, lon: 101.6869, tz: 'Asia/Kuala Lumpur'),
  '东京': (lat: 35.6762, lon: 139.6503, tz: 'Asia/Tokyo'),
  '纽约': (lat: 40.7128, lon: -74.006, tz: 'America/New York'),
  '伦敦': (lat: 51.5074, lon: -0.1278, tz: 'Europe/London'),
  '洛杉矶': (lat: 34.0522, lon: -118.2437, tz: 'America/Los Angeles'),
  '悉尼': (lat: -33.8688, lon: 151.2093, tz: 'Australia/Sydney'),
};

/// 省份 → 参考纬度（与网页 PROV_LAT 同源；用于城市不在 CITY_GEO 时的粗估）。
const List<(String, double)> kProvLat = [
  ('北京', 39.90), ('天津', 39.13), ('上海', 31.23), ('重庆', 29.56),
  ('河北', 38.04), ('山西', 37.87), ('内蒙古', 40.84), ('辽宁', 41.80),
  ('吉林', 43.88), ('黑龙江', 45.80), ('江苏', 32.06), ('浙江', 30.27),
  ('安徽', 31.82), ('福建', 26.08), ('江西', 28.68), ('山东', 36.65),
  ('河南', 34.75), ('湖北', 30.59), ('湖南', 28.23), ('广东', 23.13),
  ('广西', 22.82), ('海南', 20.04), ('四川', 30.57), ('贵州', 26.65),
  ('云南', 25.04), ('西藏', 29.65), ('陕西', 34.34), ('甘肃', 36.06),
  ('青海', 36.62), ('宁夏', 38.49), ('新疆', 43.83),
  ('香港', 22.32), ('澳门', 22.20), ('台湾', 25.03),
];

/// 由省/市名查纬度；找不到返回 null。
double? provinceLatitude(String? province, String? city) {
  if (city != null && city.isNotEmpty) {
    for (final p in kProvinces) {
      if (p.name == province) {
        for (final c in p.cities) {
          if (c.name == city) return null; // 纬度不在城市表里，走省纬度
        }
      }
    }
  }
  if (province != null) {
    for (final (k, v) in kProvLat) {
      if (province.contains(k)) return v;
    }
  }
  return null;
}
