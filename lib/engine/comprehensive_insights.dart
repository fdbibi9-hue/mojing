/// 综合页三项创意功能的纯计算引擎。
///
/// - 三盘共振雷达：紫微 / 八字 / 吠陀交叉印证五维评分
/// - 今日决策罗盘：黄历 + 流日 + 十二时辰，按事项给出可行度
/// - 人生大运关键节点：未来十年流年机遇 / 稳守
///
/// 全部带 LRU / key 缓存，避免页面 build 时反复重算。
library;

import '../domain/models/almanac.dart';
import 'almanac_offline.dart';
import 'astro/ephemeris.dart' show Body;
import 'bazi/bazi_engine.dart';
import 'iztro/chart_builder.dart';
import 'lunar_bridge.dart';
import 'lunar_impl.dart';
import 'personal_almanac.dart';
import 'synthesis.dart' show palaceByName;
import 'types.dart';
import 'vedic/vedic_engine.dart';

const List<String> kRadarAxes = [
  '事业格局',
  '财富能量',
  '情感人际',
  '身心韧性',
  '贵人机缘',
];

enum DecisionMatter {
  cooperate,
  contract,
  confess,
  interview,
  invest,
  travel,
}

extension DecisionMatterX on DecisionMatter {
  String get label => switch (this) {
        DecisionMatter.cooperate => '谈合作',
        DecisionMatter.contract => '签合同',
        DecisionMatter.confess => '表白约会',
        DecisionMatter.interview => '求职面试',
        DecisionMatter.invest => '投资理财',
        DecisionMatter.travel => '远行搬迁',
      };

  List<String> get yiHints => switch (this) {
        DecisionMatter.cooperate => const ['会友', '见贵', '交易', '开市', '订盟'],
        DecisionMatter.contract => const ['订盟', '交易', '立券', '纳财', '签约'],
        DecisionMatter.confess => const ['嫁娶', '订盟', '会友', '祈福', '纳采'],
        DecisionMatter.interview => const ['见贵', '赴任', '求嗣', '入学', '上官'],
        DecisionMatter.invest => const ['纳财', '开市', '交易', '立券', '求财'],
        DecisionMatter.travel => const ['出行', '移徙', '搬移', '解除', '赴任'],
      };

  List<String> get jiHints => switch (this) {
        DecisionMatter.cooperate => const ['诉讼', '口舌', '争执'],
        DecisionMatter.contract => const ['词讼', '破土', '诉讼'],
        DecisionMatter.confess => const ['解除', '破土', '安葬'],
        DecisionMatter.interview => const ['词讼', '出行'],
        DecisionMatter.invest => const ['开仓', '破土', '安葬'],
        DecisionMatter.travel => const ['安葬', '破土', '词讼'],
      };
}

class RadarAxisScore {
  const RadarAxisScore({
    required this.label,
    required this.score,
    required this.ziwei,
    required this.bazi,
    required this.vedic,
  });

  final String label;
  final int score;
  final int ziwei;
  final int bazi;
  final int vedic;
}

class TripleResonanceReport {
  const TripleResonanceReport({
    required this.birth,
    required this.axes,
    required this.consensus,
    required this.divergence,
    required this.usedZiwei,
    required this.usedBazi,
    required this.usedVedic,
    required this.dayAssist,
  });

  final BirthInfo birth;
  final List<RadarAxisScore> axes;
  final List<String> consensus;
  final List<String> divergence;
  final bool usedZiwei;
  final bool usedBazi;
  final bool usedVedic;
  final bool dayAssist;

  int get average {
    if (axes.isEmpty) return 0;
    final sum = axes.fold<int>(0, (a, b) => a + b.score);
    return (sum / axes.length).round();
  }

  String get aiQuestion {
    final name = (birth.name != null && birth.name!.trim().isNotEmpty)
        ? birth.name!.trim()
        : '当前命盘';
    final axisLine = axes.map((e) => '${e.label}${e.score}').join('、');
    return '请结合$name 的紫微、八字与吠陀三盘，深度合参五维共振：$axisLine。'
        '共识：${consensus.join('；')}。分歧：${divergence.join('；')}。'
        '请给出事业、财富、情感、身心与贵人方面的合参要点，供我手动开始解读。';
  }

  String toPlainText() {
    final buf = StringBuffer()
      ..writeln('墨荆 · 三盘共振 · 命理雷达')
      ..writeln(
        '${birth.name ?? '未命名'}  ${birth.year}-${birth.month}-${birth.day}',
      )
      ..writeln('综合均分 $average')
      ..writeln(
        '取用：${[
          if (usedZiwei) '紫微',
          if (usedBazi) '八字',
          if (usedVedic) '吠陀',
          if (dayAssist) '今日流日协同',
        ].join(' / ')}',
      );
    for (final a in axes) {
      buf.writeln(
        '${a.label} ${a.score}（紫微${a.ziwei} / 八字${a.bazi} / 吠陀${a.vedic}）',
      );
    }
    buf
      ..writeln('共识亮点：${consensus.join('；')}')
      ..writeln('分歧提醒：${divergence.join('；')}')
      ..writeln('仅为传统文化算法演示，不构成预测或决策建议。');
    return buf.toString().trim();
  }
}

class DecisionCompassReport {
  const DecisionCompassReport({
    required this.birth,
    required this.date,
    required this.matter,
    required this.score,
    required this.seal,
    required this.bestHour,
    required this.bestHourRange,
    required this.direction,
    required this.advice,
    required this.pitfall,
    required this.dayPillar,
    required this.liuRiTenGod,
  });

  final BirthInfo birth;
  final DateTime date;
  final DecisionMatter matter;
  final int score;
  final String seal;
  final String bestHour;
  final String bestHourRange;
  final String direction;
  final String advice;
  final String pitfall;
  final String dayPillar;
  final String liuRiTenGod;

  String toPlainText() {
    return [
      '墨荆 · 今日决策罗盘 · ${matter.label}',
      '${birth.name ?? '未命名'}  ${formatYmd(date)}  流日 $dayPillar  十神 $liuRiTenGod',
      '可行度 $score  $seal',
      '黄金时辰 $bestHour $bestHourRange',
      '有利方位 $direction',
      '行动建议 $advice',
      '避坑提醒 $pitfall',
    ].join('\n');
  }
}

enum DecadeNodeKind { opportunity, steady }

class DecadeYearNode {
  const DecadeYearNode({
    required this.year,
    required this.ganZhi,
    required this.tenGod,
    required this.daYun,
    required this.score,
    required this.kind,
    required this.advice,
  });

  final int year;
  final String ganZhi;
  final String tenGod;
  final String daYun;
  final int score;
  final DecadeNodeKind kind;
  final String advice;

  String get kindLabel =>
      kind == DecadeNodeKind.opportunity ? '机遇年' : '稳守年';
}

class DecadeOutlookReport {
  const DecadeOutlookReport({
    required this.birth,
    required this.startYear,
    required this.years,
  });

  final BirthInfo birth;
  final int startYear;
  final List<DecadeYearNode> years;
}

/// LRU 缓存入口。
class ComprehensiveInsights {
  ComprehensiveInsights._();

  static const int _radarCap = 24;
  static const int _compassCap = 64;
  static const int _decadeCap = 24;

  static final Map<String, TripleResonanceReport> _radar = {};
  static final Map<String, DecisionCompassReport> _compass = {};
  static final Map<String, DecadeOutlookReport> _decade = {};

  static int debugRadarHits = 0;
  static int debugCompassHits = 0;
  static int debugDecadeHits = 0;

  static void debugReset() {
    _radar.clear();
    _compass.clear();
    _decade.clear();
    debugRadarHits = 0;
    debugCompassHits = 0;
    debugDecadeHits = 0;
  }

  static T _lruGet<T>(Map<String, T> map, String key) {
    final value = map.remove(key) as T;
    map[key] = value;
    return value;
  }

  static void _lruPut<T>(Map<String, T> map, String key, T value, int cap) {
    map.remove(key);
    map[key] = value;
    while (map.length > cap) {
      map.remove(map.keys.first);
    }
  }

  static TripleResonanceReport radar(
    BirthInfo birth, {
    DateTime? now,
    LunarBridge? lunar,
  }) {
    final day = now ?? DateTime.now();
    final key =
        '${almanacPersonKeyOf(birth)}|${day.year}-${day.month}-${day.day}';
    final hit = _radar[key];
    if (hit != null) {
      debugRadarHits++;
      return _lruGet(_radar, key);
    }
    final built = _buildRadar(birth, day, lunar ?? defaultLunarBridge);
    _lruPut(_radar, key, built, _radarCap);
    return built;
  }

  static DecisionCompassReport compass({
    required BirthInfo birth,
    required DecisionMatter matter,
    DateTime? date,
    AlmanacDay? almanac,
    LunarBridge? lunar,
  }) {
    final day = date ?? DateTime.now();
    final origin = DateTime(day.year, day.month, day.day);
    final almanacStamp = almanac == null
        ? 'offline'
        : '${almanac.date}|${almanac.dayPillar}|${almanac.fortuneScore}';
    final key =
        '${almanacPersonKeyOf(birth)}|${formatYmd(origin)}|${matter.name}|$almanacStamp';
    final hit = _compass[key];
    if (hit != null) {
      debugCompassHits++;
      return _lruGet(_compass, key);
    }
    final built = _buildCompass(
      birth: birth,
      matter: matter,
      date: origin,
      almanac: almanac,
      lunar: lunar ?? defaultLunarBridge,
    );
    _lruPut(_compass, key, built, _compassCap);
    return built;
  }

  static DecadeOutlookReport decade(
    BirthInfo birth, {
    DateTime? now,
    LunarBridge? lunar,
  }) {
    final day = now ?? DateTime.now();
    final key = '${almanacPersonKeyOf(birth)}|${day.year}';
    final hit = _decade[key];
    if (hit != null) {
      debugDecadeHits++;
      return _lruGet(_decade, key);
    }
    final built = _buildDecade(birth, day, lunar ?? defaultLunarBridge);
    _lruPut(_decade, key, built, _decadeCap);
    return built;
  }
}

TripleResonanceReport buildTripleResonance(
  BirthInfo birth, {
  DateTime? now,
  LunarBridge? lunar,
}) =>
    ComprehensiveInsights.radar(birth, now: now, lunar: lunar);

DecisionCompassReport buildDecisionCompass({
  required BirthInfo birth,
  required DecisionMatter matter,
  DateTime? date,
  AlmanacDay? almanac,
  LunarBridge? lunar,
}) =>
    ComprehensiveInsights.compass(
      birth: birth,
      matter: matter,
      date: date,
      almanac: almanac,
      lunar: lunar,
    );

DecadeOutlookReport buildDecadeOutlook(
  BirthInfo birth, {
  DateTime? now,
  LunarBridge? lunar,
}) =>
    ComprehensiveInsights.decade(birth, now: now, lunar: lunar);

int _clampScore(num v) => v.round().clamp(0, 100);

int _palaceScore(Palace? palace) {
  if (palace == null) return 50;
  var s = 54.0;
  final stars = palace.stars;
  for (final star in stars) {
    if (star.type == 'major') {
      s += switch (star.brightness) {
        'bright' => 8,
        'dim' => -5,
        _ => 3,
      };
    } else if (star.type == 'lucky') {
      s += 3.5;
    } else if (star.type == 'sha') {
      s -= 4.5;
    }
    final hua = star.siHua;
    if (hua != null) {
      s += switch (hua) {
        SiHua.lu => 6,
        SiHua.quan => 5,
        SiHua.ke => 4,
        SiHua.ji => -7,
      };
    }
  }
  return _clampScore(s);
}

List<int> _ziweiDims(ZiweiChart chart) {
  final guan = _palaceScore(palaceByName(chart, '官禄'));
  final ming = _palaceScore(palaceByName(chart, '命宫'));
  final cai = _palaceScore(palaceByName(chart, '财帛'));
  final tian = _palaceScore(palaceByName(chart, '田宅'));
  final qi = _palaceScore(palaceByName(chart, '夫妻'));
  final pu = _palaceScore(palaceByName(chart, '仆役'));
  final ji = _palaceScore(palaceByName(chart, '疾厄'));
  final fu = _palaceScore(palaceByName(chart, '福德'));
  return [
    _clampScore(guan * 0.62 + ming * 0.38),
    _clampScore(cai * 0.7 + tian * 0.3),
    _clampScore(qi * 0.62 + pu * 0.38),
    _clampScore(ji * 0.58 + fu * 0.42),
    _clampScore(ming * 0.4 + pu * 0.35 + fu * 0.25),
  ];
}

int _countTenGod(BaziChart chart, Set<TenGod> wanted) {
  var n = 0;
  for (final p in chart.pillars) {
    if (wanted.contains(p.tenGod)) n += 2;
    for (final h in p.hiddenTenGods) {
      if (wanted.contains(h)) n += 1;
    }
  }
  return n;
}

List<int> _baziDims(BaziChart chart, PersonalNatal natal) {
  final careerGods = _countTenGod(chart, {TenGod.zhengGuan, TenGod.qiSha, TenGod.zhengYin, TenGod.pianYin});
  final wealthGods = _countTenGod(chart, {TenGod.zhengCai, TenGod.pianCai, TenGod.shiShen});
  final loveGods = _countTenGod(chart, {TenGod.zhengCai, TenGod.zhengGuan, TenGod.shiShen});
  final bodyGods = _countTenGod(chart, {TenGod.biJian, TenGod.zhengYin, TenGod.shiShen});
  final nobleGods = _countTenGod(chart, {TenGod.zhengYin, TenGod.zhengGuan, TenGod.pianYin});
  final strengthBoost = natal.strengthLevel.contains('弱') ? -4 : 4;
  return [
    _clampScore(48 + careerGods * 4 + strengthBoost),
    _clampScore(46 + wealthGods * 4),
    _clampScore(47 + loveGods * 3.5),
    _clampScore(50 + bodyGods * 3 + strengthBoost),
    _clampScore(46 + nobleGods * 4),
  ];
}

bool _benefic(Body b) =>
    b == Body.jupiter || b == Body.venus || b == Body.mercury || b == Body.moon;

bool _malefic(Body b) =>
    b == Body.saturn ||
    b == Body.mars ||
    b == Body.rahu ||
    b == Body.ketu;

int _houseScore(VedicChart chart, List<int> houses) {
  var s = 52.0;
  for (final g in chart.grahas) {
    if (!houses.contains(g.house)) continue;
    if (_benefic(g.body)) s += 7;
    if (_malefic(g.body)) s -= 6;
    if (g.body == Body.sun) s += 2;
    final d = g.dignity ?? '';
    if (d.contains('庙') || d.contains('旺') || d.contains('自')) s += 4;
    if (d.contains('陷')) s -= 4;
  }
  return _clampScore(s);
}

List<int> _vedicDims(VedicChart chart) {
  return [
    _houseScore(chart, const [10, 1]),
    _houseScore(chart, const [2, 11]),
    _houseScore(chart, const [7, 5]),
    _houseScore(chart, const [1, 6]),
    _houseScore(chart, const [9, 11]),
  ];
}

List<int> _dayDims(PersonalDayFortune day) =>
    [day.career, day.wealth, day.love, day.health, day.noble];

List<int> _blend(List<List<int>> parts) {
  if (parts.isEmpty) return List<int>.filled(5, 50);
  return [
    for (var i = 0; i < 5; i++)
      _clampScore(
        parts.fold<int>(0, (a, p) => a + p[i]) / parts.length,
      ),
  ];
}

TripleResonanceReport _buildRadar(
  BirthInfo birth,
  DateTime now,
  LunarBridge lunar,
) {
  ZiweiChart? ziwei;
  BaziChart? bazi;
  VedicChart? vedic;
  PersonalNatal? natal;
  PersonalDayFortune? dayFortune;

  try {
    ziwei = generateChart(birth, lunar: lunar, now: now);
  } catch (_) {}
  try {
    natal = buildPersonalNatal(birth, lunar: lunar, now: now);
    bazi = natal.chart;
  } catch (_) {
    try {
      bazi = BaziEngine.build(birth, lunar: lunar, now: now);
    } catch (_) {}
  }
  try {
    vedic = VedicEngine.build(
      birth,
      now: now,
      longitude: birth.longitude ?? 104.07,
    );
  } catch (_) {}
  try {
    dayFortune = buildPersonalDayFortune(birth: birth, date: now, lunar: lunar);
  } catch (_) {}

  final ziweiDims = ziwei == null ? null : _ziweiDims(ziwei);
  var baziDims = (bazi != null && natal != null) ? _baziDims(bazi, natal) : null;
  if (bazi != null && baziDims == null) {
    try {
      natal = buildPersonalNatal(birth, lunar: lunar, now: now);
      baziDims = _baziDims(bazi, natal);
    } catch (_) {}
  }
  final vedicDims = vedic == null ? null : _vedicDims(vedic);
  final dayDims = dayFortune == null ? null : _dayDims(dayFortune);

  final available = <List<int>>[
    if (ziweiDims != null) ziweiDims,
    if (baziDims != null) baziDims,
    if (vedicDims != null) vedicDims,
  ];
  final dayAssist = available.length < 3 && dayDims != null;
  if (dayAssist) available.add(dayDims);
  if (available.isEmpty && dayDims != null) available.add(dayDims);

  final blended = _blend(available);
  final fallback = dayDims ?? List<int>.filled(5, 50);
  final axes = <RadarAxisScore>[
    for (var i = 0; i < 5; i++)
      RadarAxisScore(
        label: kRadarAxes[i],
        score: blended[i],
        ziwei: ziweiDims?[i] ?? fallback[i],
        bazi: baziDims?[i] ?? fallback[i],
        vedic: vedicDims?[i] ?? fallback[i],
      ),
  ];

  final consensus = <String>[];
  final divergence = <String>[];
  for (final a in axes) {
    final vals = [a.ziwei, a.bazi, a.vedic];
    final maxV = vals.reduce((x, y) => x > y ? x : y);
    final minV = vals.reduce((x, y) => x < y ? x : y);
    if (a.score >= 70 && (maxV - minV) <= 14) {
      consensus.add('${a.label}三盘同向偏强（${a.score}）');
    } else if (a.score >= 62 && (maxV - minV) <= 10) {
      consensus.add('${a.label}三盘口径接近，可稳步推进');
    }
    if ((maxV - minV) >= 16) {
      divergence.add('${a.label}三盘差距 ${maxV - minV} 分，宜交叉核对后再下判断');
    }
  }
  if (consensus.isEmpty) {
    consensus.add('三盘尚未形成一边倒的强共识，宜把雷达当作对照清单而非结论');
  }
  if (divergence.isEmpty) {
    divergence.add('五维差距不大，分歧主要在节奏快慢，不在方向本身');
  }
  if (dayAssist) {
    consensus.add('有盘未能即时排出，已用今日流日五维协同补足');
  }

  return TripleResonanceReport(
    birth: birth,
    axes: axes,
    consensus: consensus,
    divergence: divergence,
    usedZiwei: ziwei != null,
    usedBazi: bazi != null,
    usedVedic: vedic != null,
    dayAssist: dayAssist,
  );
}

int _keywordHits(List<String> source, List<String> hints) {
  var n = 0;
  for (final item in source) {
    for (final h in hints) {
      if (item.contains(h)) n++;
    }
  }
  return n;
}

String _sealOf(int score) {
  if (score >= 82) return '大吉';
  if (score >= 70) return '中吉';
  if (score >= 55) return '平';
  if (score >= 40) return '小慎';
  return '不宜强推';
}

DecisionCompassReport _buildCompass({
  required BirthInfo birth,
  required DecisionMatter matter,
  required DateTime date,
  AlmanacDay? almanac,
  required LunarBridge lunar,
}) {
  final dayAlmanac = almanac ?? buildOfflineAlmanac(date);
  final fortune = buildPersonalDayFortune(
    birth: birth,
    date: date,
    almanac: dayAlmanac,
    lunar: lunar,
  );

  final dim = switch (matter) {
    DecisionMatter.cooperate => ((fortune.career + fortune.noble) / 2).round(),
    DecisionMatter.contract => ((fortune.career + fortune.wealth) / 2).round(),
    DecisionMatter.confess => fortune.love,
    DecisionMatter.interview => ((fortune.career + fortune.noble) / 2).round(),
    DecisionMatter.invest => fortune.wealth,
    DecisionMatter.travel => ((fortune.health + fortune.noble) / 2).round(),
  };

  final yiHit = _keywordHits(dayAlmanac.suitable, matter.yiHints) +
      _keywordHits(fortune.suitable, matter.yiHints);
  final jiHit = _keywordHits(dayAlmanac.avoid, matter.jiHints) +
      _keywordHits(fortune.avoid, matter.jiHints);

  var score = _clampScore(
    dim * 0.46 +
        fortune.score * 0.28 +
        dayAlmanac.fortuneScore * 0.16 +
        yiHit * 4 -
        jiHit * 5,
  );
  if (dayAlmanac.zhiShenType == '黄道') score = _clampScore(score + 3);
  if (fortune.interactions.any((e) => e.kind == '六冲')) {
    score = _clampScore(score - 6);
  }

  AlmanacHour? best;
  var bestScore = -999;
  for (final h in dayAlmanac.hours) {
    var hs = 0;
    if (h.luck.contains('吉')) hs += 8;
    if (h.luck.contains('凶')) hs -= 8;
    if (h.tianShenType == '黄道') hs += 4;
    hs += _keywordHits(h.suitable, matter.yiHints) * 3;
    hs -= _keywordHits(h.avoid, matter.jiHints) * 3;
    // 白天办事时辰略加权，便于给出可执行建议。
    if (const ['辰时', '巳时', '午时', '未时', '申时'].contains(h.name)) {
      hs += 1;
    }
    if (hs > bestScore) {
      bestScore = hs;
      best = h;
    }
  }
  best ??= dayAlmanac.hours.isEmpty ? null : dayAlmanac.hours.first;

  final direction = switch (matter) {
    DecisionMatter.invest => dayAlmanac.directions.cai.isEmpty
        ? fortune.luckyDirection
        : dayAlmanac.directions.cai,
    DecisionMatter.confess => dayAlmanac.directions.xi.isEmpty
        ? fortune.luckyDirection
        : dayAlmanac.directions.xi,
    DecisionMatter.interview || DecisionMatter.cooperate =>
      dayAlmanac.directions.yangGui.isEmpty
          ? fortune.luckyDirection
          : dayAlmanac.directions.yangGui,
    DecisionMatter.contract => dayAlmanac.directions.fu.isEmpty
        ? fortune.luckyDirection
        : dayAlmanac.directions.fu,
    DecisionMatter.travel => fortune.luckyDirection,
  };

  final seal = _sealOf(score);
  final hourName = best?.name ?? '巳时';
  final hourRange = best?.range ?? '09:00-11:00';
  final advice = score >= 70
      ? '今日「${matter.label}」气机较顺，优先在$hourName前后推进关键一步，方位取$direction。'
      : score >= 55
          ? '今日「${matter.label}」可做准备与试探，把拍板放到$hourName，先对齐条件再落定。'
          : '今日「${matter.label}」宜缓不宜急，先收集信息、改期或缩小承诺范围。';
  final pitfall = jiHit > 0
      ? '黄历对此类事项有忌项，避免口头承诺过度、临时改条款或情绪用事。${fortune.pitfall}'
      : fortune.pitfall;

  return DecisionCompassReport(
    birth: birth,
    date: date,
    matter: matter,
    score: score,
    seal: seal,
    bestHour: hourName,
    bestHourRange: hourRange,
    direction: direction.isEmpty ? fortune.luckyDirection : direction,
    advice: advice,
    pitfall: pitfall,
    dayPillar: fortune.dayPillar,
    liuRiTenGod: fortune.liuRiTenGod,
  );
}

int _tenGodScore(TenGod god) => switch (god) {
      TenGod.zhengGuan => 78,
      TenGod.zhengYin => 76,
      TenGod.shiShen => 74,
      TenGod.zhengCai => 73,
      TenGod.pianCai => 68,
      TenGod.pianYin => 64,
      TenGod.biJian => 60,
      TenGod.qiSha => 52,
      TenGod.shangGuan => 50,
      TenGod.jieCai => 48,
    };

DecadeOutlookReport _buildDecade(
  BirthInfo birth,
  DateTime now,
  LunarBridge lunar,
) {
  BaziChart? chart;
  try {
    chart = BaziEngine.build(
      birth,
      lunar: lunar,
      now: now,
      liuNianSpan: 24,
    );
  } catch (_) {}

  final startYear = now.year;
  final years = <DecadeYearNode>[];
  for (var i = 0; i < 10; i++) {
    final year = startYear + i;
    LiuNian? liu;
    if (chart != null) {
      for (final item in chart.liuNianList) {
        if (item.year == year) {
          liu = item;
          break;
        }
      }
    }
    final ganZhi = liu?.ganZhi ?? _yearGanZhi(year);
    final tenGod = liu?.tenGod ?? TenGod.biJian;
    DaYun? daYun;
    if (chart != null) {
      final age = year - birth.year;
      for (final d in chart.daYunList) {
        if (age >= d.startAge && age <= d.endAge) {
          daYun = d;
          break;
        }
      }
      daYun ??= chart.daYunList.isEmpty
          ? null
          : chart.daYunList[chart.currentDaYunIndex.clamp(0, chart.daYunList.length - 1)];
    }
    var score = _tenGodScore(tenGod);
    if (daYun != null) {
      score = _clampScore(score * 0.62 + _tenGodScore(daYun.tenGod) * 0.38);
    }
    if (year == startYear) {
      try {
        final today = buildPersonalDayFortune(
          birth: birth,
          date: DateTime(year, now.month, now.day),
          lunar: lunar,
        );
        score = _clampScore(score * 0.75 + today.score * 0.25);
      } catch (_) {}
    }
    final kind =
        score >= 66 ? DecadeNodeKind.opportunity : DecadeNodeKind.steady;
    final advice = kind == DecadeNodeKind.opportunity
        ? '$year 年 $ganZhi，流年十神${tenGod.label}，动能偏开，适合把准备已久的计划往前推一步。'
        : '$year 年 $ganZhi，流年十神${tenGod.label}，宜稳守节奏、补齐短板，不宜同时铺开太多战线。';
    years.add(
      DecadeYearNode(
        year: year,
        ganZhi: ganZhi,
        tenGod: tenGod.label,
        daYun: daYun?.ganZhi ?? '—',
        score: score,
        kind: kind,
        advice: advice,
      ),
    );
  }

  return DecadeOutlookReport(
    birth: birth,
    startYear: startYear,
    years: years,
  );
}

String _yearGanZhi(int year) {
  const stems = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
  const branches = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
  final s = (year - 4) % 10;
  final b = (year - 4) % 12;
  return '${stems[s < 0 ? s + 10 : s]}${branches[b < 0 ? b + 12 : b]}';
}
