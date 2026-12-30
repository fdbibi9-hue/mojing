/// 个人专属黄历运势引擎。
///
/// 以命主真实八字为底盘（四柱、日主、身强弱、喜用参考），
/// 再叠当日流日干支、月柱、值神、建除与通用宜忌，推演十神、地支合冲、
/// 五行契合、五维评分与幸运色/方位。全部由历法与命理规则算出，不写死分数。
library;

import '../domain/models/almanac.dart';
import 'almanac_offline.dart';
import 'bazi/bazi_engine.dart';
import 'iztro/constants.dart'
    show kEarthlyBranches, kHeavenlyStems, kHourNames, kZodiac, fixIndex;
import 'lunar_bridge.dart';
import 'lunar_impl.dart';
import 'types.dart';

/// 大众黄历（不绑定命主）的持久化键。
const String kAlmanacPublicPersonKey = 'public';

/// 运势曲线周期。
enum FortunePeriod { week, month, year }

extension FortunePeriodX on FortunePeriod {
  String get label => switch (this) {
        FortunePeriod.week => '近一周（7天）',
        FortunePeriod.month => '近一月（30天）',
        FortunePeriod.year => '近一年（12个月）',
      };

  int get length => switch (this) {
        FortunePeriod.week => 7,
        FortunePeriod.month => 30,
        FortunePeriod.year => 12,
      };
}

/// 地支六合。
const Map<int, int> kBranchLiuHe = {
  0: 1, 1: 0, 2: 11, 11: 2, 3: 10, 10: 3,
  4: 9, 9: 4, 5: 8, 8: 5, 6: 7, 7: 6,
};

/// 地支六冲。
const Map<int, int> kBranchLiuChong = {
  0: 6, 6: 0, 1: 7, 7: 1, 2: 8, 8: 2,
  3: 9, 9: 3, 4: 10, 10: 4, 5: 11, 11: 5,
};

/// 地支六害。
const Map<int, int> kBranchLiuHai = {
  0: 7, 7: 0, 1: 6, 6: 1, 2: 5, 5: 2,
  3: 4, 4: 3, 8: 11, 11: 8, 9: 10, 10: 9,
};

/// 地支相刑（含自刑）。
const Map<int, List<int>> kBranchXing = {
  0: [3],
  3: [0],
  2: [5, 8],
  5: [2, 8],
  8: [2, 5],
  1: [10, 7],
  10: [1, 7],
  7: [1, 10],
  4: [4],
  6: [6],
  9: [9],
  11: [11],
};

/// 三合局：申子辰、亥卯未、寅午戌、巳酉丑。
const List<List<int>> kBranchSanHe = [
  [8, 0, 4],
  [11, 3, 7],
  [2, 6, 10],
  [5, 9, 1],
];

const Map<String, String> _luckyColorOf = {
  '木': '青碧',
  '火': '赤金',
  '土': '暖褐',
  '金': '素白',
  '水': '墨黑',
};

const Map<String, String> _elemDirection = {
  '木': '正东',
  '火': '正南',
  '土': '西南',
  '金': '正西',
  '水': '正北',
};

/// 命主底盘。
class PersonalNatal {
  const PersonalNatal({
    required this.birth,
    required this.chart,
    required this.displayName,
    required this.genderLabel,
    required this.zodiac,
    required this.dayMasterStem,
    required this.dayMasterElement,
    required this.strengthLevel,
    required this.favorElements,
    required this.avoidElements,
    required this.strengthNote,
    required this.favorNote,
  });

  final BirthInfo birth;
  final BaziChart chart;
  final String displayName;
  final String genderLabel;
  final String zodiac;
  final String dayMasterStem;
  final String dayMasterElement;
  final String strengthLevel;
  final List<String> favorElements;
  final List<String> avoidElements;
  final String strengthNote;
  final String favorNote;

  String get fourPillarsLine => chart.fourPillars.join(' ');

  String get birthLine {
    final hour = (birth.hour >= 0 && birth.hour < kHourNames.length)
        ? kHourNames[birth.hour]
        : '';
    return '${birth.year}年${birth.month}月${birth.day}日 $hour';
  }
}

/// 流日地支与命局的一条互动。
class BranchInteraction {
  const BranchInteraction({
    required this.kind,
    required this.against,
    required this.hint,
    required this.delta,
  });

  /// 六合 / 三合 / 六冲 / 六害 / 相刑 / 同气
  final String kind;

  /// 生肖 或 日支
  final String against;
  final String hint;
  final int delta;
}

/// 一日个人专属运势。
class PersonalDayFortune {
  const PersonalDayFortune({
    required this.date,
    required this.almanac,
    required this.natal,
    required this.dayPillar,
    required this.monthPillar,
    required this.liuRiTenGod,
    required this.interactions,
    required this.wuxingFit,
    required this.wuxingNote,
    required this.score,
    required this.fortune,
    required this.career,
    required this.wealth,
    required this.love,
    required this.health,
    required this.noble,
    required this.careerNote,
    required this.wealthNote,
    required this.loveNote,
    required this.healthNote,
    required this.nobleNote,
    required this.suitable,
    required this.avoid,
    required this.luckyColor,
    required this.luckyDirection,
    required this.pitfall,
    required this.advice,
    required this.summary,
  });

  final String date;
  final AlmanacDay almanac;
  final PersonalNatal natal;
  final String dayPillar;
  final String monthPillar;
  final String liuRiTenGod;
  final List<BranchInteraction> interactions;
  final int wuxingFit;
  final String wuxingNote;
  final int score;
  final String fortune;
  final int career;
  final int wealth;
  final int love;
  final int health;
  final int noble;
  final String careerNote;
  final String wealthNote;
  final String loveNote;
  final String healthNote;
  final String nobleNote;
  final List<String> suitable;
  final List<String> avoid;
  final String luckyColor;
  final String luckyDirection;
  final String pitfall;
  final String advice;
  final String summary;

  String get interactionLine {
    if (interactions.isEmpty) return '今日地支与命局无显著合冲';
    return interactions.map((e) => e.hint).join('；');
  }

  String toPlainText() {
    final buf = StringBuffer()
      ..writeln('墨荆个人专属黄历 · ${natal.displayName}')
      ..writeln('$date  ${almanac.weekday}')
      ..writeln('${natal.fourPillarsLine}  日主${natal.dayMasterStem}${natal.dayMasterElement}  属${natal.zodiac}')
      ..writeln('流日 $dayPillar  十神 $liuRiTenGod')
      ..writeln(interactionLine)
      ..writeln('综合 $score  $fortune')
      ..writeln('事业 $career  财运 $wealth  感情 $love  健康 $health  贵人 $noble')
      ..writeln('宜：${suitable.join('、')}')
      ..writeln('忌：${avoid.join('、')}')
      ..writeln('幸运色 $luckyColor  幸运方位 $luckyDirection')
      ..writeln(pitfall)
      ..writeln(advice)
      ..writeln(summary);
    return buf.toString().trim();
  }
}

/// 曲线上的一个节点。
class FortuneCurvePoint {
  const FortuneCurvePoint({
    required this.key,
    required this.label,
    required this.ganZhi,
    required this.score,
    required this.fortune,
    required this.tenGod,
    required this.interaction,
    required this.note,
    required this.isAnchor,
    this.date,
  });

  /// 日模式为 yyyy-MM-dd；月模式为 yyyy-MM。
  final String key;
  final String label;
  final String ganZhi;
  final int score;
  final String fortune;
  final String tenGod;
  final String interaction;
  final String note;
  final bool isAnchor;
  final String? date;
}

/// 一段运势曲线。
class FortuneCurve {
  const FortuneCurve({
    required this.period,
    required this.natal,
    required this.points,
    required this.peaks,
    required this.troughs,
  });

  final FortunePeriod period;
  final PersonalNatal natal;
  final List<FortuneCurvePoint> points;
  final List<FortuneCurvePoint> peaks;
  final List<FortuneCurvePoint> troughs;

  String toPlainText() {
    final buf = StringBuffer()
      ..writeln('墨荆个人运势报告 · ${natal.displayName}')
      ..writeln(period.label)
      ..writeln(
        '${natal.fourPillarsLine}  日主${natal.dayMasterStem}${natal.dayMasterElement}'
        '  ${natal.strengthLevel}  属${natal.zodiac}',
      )
      ..writeln(natal.favorNote)
      ..writeln()
      ..writeln('高峰期 TOP3：');
    for (var i = 0; i < peaks.length; i++) {
      final p = peaks[i];
      buf.writeln(
        '${i + 1}. ${p.label}  ${p.ganZhi}  ${p.score}分 ${p.fortune}  ${p.tenGod}',
      );
    }
    buf
      ..writeln()
      ..writeln('需稳守期 TOP3：');
    for (var i = 0; i < troughs.length; i++) {
      final p = troughs[i];
      buf.writeln(
        '${i + 1}. ${p.label}  ${p.ganZhi}  ${p.score}分 ${p.fortune}  ${p.tenGod}',
      );
    }
    buf
      ..writeln()
      ..writeln('仅为历法与命理规则推演，供文化研习参考。');
    return buf.toString().trim();
  }
}

/// 命盘记录键，与 [AppState.birthHistoryKey] 同口径。
String almanacPersonKeyOf(BirthInfo b) =>
    '${b.year}-${b.month}-${b.day}-${b.hour}-${b.gender}';

String _dateKeyOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// 个人黄历强内存缓存：命主底盘、单日运势、趋势曲线。
class PersonalAlmanac {
  PersonalAlmanac._();

  static const int _natalCap = 32;
  static const int _dayCap = 192;
  static const int _curveCap = 48;

  static final Map<String, PersonalNatal> _natal = <String, PersonalNatal>{};
  static final Map<String, PersonalDayFortune> _day =
      <String, PersonalDayFortune>{};
  static final Map<String, FortuneCurve> _curve = <String, FortuneCurve>{};

  static int debugNatalHits = 0;
  static int debugDayHits = 0;
  static int debugCurveHits = 0;

  static void debugReset() {
    _natal.clear();
    _day.clear();
    _curve.clear();
    debugNatalHits = 0;
    debugDayHits = 0;
    debugCurveHits = 0;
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

  static PersonalNatal natal(
    BirthInfo birth, {
    LunarBridge? lunar,
    DateTime? now,
  }) {
    final key = almanacPersonKeyOf(birth);
    final hit = _natal[key];
    if (hit != null) {
      debugNatalHits++;
      return _lruGet(_natal, key);
    }
    final built = _buildPersonalNatalUncached(birth, lunar: lunar, now: now);
    _lruPut(_natal, key, built, _natalCap);
    return built;
  }

  static PersonalDayFortune dayFortune({
    required BirthInfo birth,
    required DateTime date,
    AlmanacDay? almanac,
    PersonalNatal? natal,
    LunarBridge? lunar,
  }) {
    final day = DateTime(date.year, date.month, date.day);
    final personKey = almanacPersonKeyOf(birth);
    final dateKey = _dateKeyOf(day);
    final almanacStamp = almanac == null
        ? 'offline'
        : '${almanac.date}|${almanac.dayPillar}|${almanac.fortuneScore}';
    final key = '$personKey|$dateKey|$almanacStamp';
    final hit = _day[key];
    if (hit != null) {
      debugDayHits++;
      return _lruGet(_day, key);
    }
    final natalChart = natal ?? PersonalAlmanac.natal(birth, lunar: lunar, now: day);
    final almanacDay = almanac ?? buildOfflineAlmanac(day);
    final built = _fortuneOf(
      natalChart,
      almanacDay,
      day,
      lunar ?? defaultLunarBridge,
    );
    _lruPut(_day, key, built, _dayCap);
    return built;
  }

  static FortuneCurve curve({
    required BirthInfo birth,
    required FortunePeriod period,
    DateTime? from,
    LunarBridge? lunar,
  }) {
    final start = from ?? beijingNow();
    final origin = DateTime(start.year, start.month, start.day);
    final key =
        '${almanacPersonKeyOf(birth)}|${_dateKeyOf(origin)}|${period.name}';
    final hit = _curve[key];
    if (hit != null) {
      debugCurveHits++;
      return _lruGet(_curve, key);
    }
    final built = _buildFortuneCurveUncached(
      birth: birth,
      period: period,
      from: origin,
      lunar: lunar,
    );
    _lruPut(_curve, key, built, _curveCap);
    return built;
  }
}

String fortuneOfScore(int score) {
  if (score >= 85) return '大吉';
  if (score >= 70) return '中吉';
  if (score >= 50) return '平';
  if (score >= 35) return '小凶';
  return '凶';
}

/// 排出高峰或需稳守节点。同分取更早者，结果稳定可复现。
List<FortuneCurvePoint> rankFortunePoints(
  List<FortuneCurvePoint> points, {
  required bool peaks,
  int take = 3,
}) {
  final ranked = [...points]..sort((a, b) {
      final byScore = peaks ? b.score.compareTo(a.score) : a.score.compareTo(b.score);
      if (byScore != 0) return byScore;
      return a.key.compareTo(b.key);
    });
  final out = <FortuneCurvePoint>[];
  for (final p in ranked) {
    if (out.any((e) => e.key == p.key)) continue;
    out.add(p);
    if (out.length >= take) break;
  }
  return out;
}

/// 排出命主真实底盘。
PersonalNatal buildPersonalNatal(
  BirthInfo birth, {
  LunarBridge? lunar,
  DateTime? now,
}) =>
    PersonalAlmanac.natal(birth, lunar: lunar, now: now);

PersonalNatal _buildPersonalNatalUncached(
  BirthInfo birth, {
  LunarBridge? lunar,
  DateTime? now,
}) {
  final bridge = lunar ?? defaultLunarBridge;
  final chart = BaziEngine.build(
    birth,
    lunar: bridge,
    now: now ?? DateTime.now(),
  );
  final favor = _favorOf(chart);
  final name = (birth.name ?? '').trim();
  return PersonalNatal(
    birth: birth,
    chart: chart,
    displayName: name.isEmpty ? '命主' : name,
    genderLabel: birth.gender == 'female' ? '女' : '男',
    zodiac: kZodiac[fixIndex(chart.year.branch)],
    dayMasterStem: kHeavenlyStems[fixIndex(chart.dayMaster, 10)],
    dayMasterElement: chart.dayMasterElement,
    strengthLevel: favor.level,
    favorElements: favor.favor,
    avoidElements: favor.avoid,
    strengthNote: chart.strengthNote,
    favorNote: favor.note,
  );
}

/// 计算某日个人专属运势。[almanac] 缺省时走离线黄历。
PersonalDayFortune buildPersonalDayFortune({
  required BirthInfo birth,
  required DateTime date,
  AlmanacDay? almanac,
  PersonalNatal? natal,
  LunarBridge? lunar,
}) =>
    PersonalAlmanac.dayFortune(
      birth: birth,
      date: date,
      almanac: almanac,
      natal: natal,
      lunar: lunar,
    );

/// 近一周 / 近一月 / 近一年曲线。起点默认北京今日。
FortuneCurve buildFortuneCurve({
  required BirthInfo birth,
  required FortunePeriod period,
  DateTime? from,
  LunarBridge? lunar,
}) =>
    PersonalAlmanac.curve(
      birth: birth,
      period: period,
      from: from,
      lunar: lunar,
    );

FortuneCurve _buildFortuneCurveUncached({
  required BirthInfo birth,
  required FortunePeriod period,
  DateTime? from,
  LunarBridge? lunar,
}) {
  final bridge = lunar ?? defaultLunarBridge;
  final start = from ?? beijingNow();
  final origin = DateTime(start.year, start.month, start.day);
  final natal = PersonalAlmanac.natal(birth, lunar: bridge, now: origin);
  final points = <FortuneCurvePoint>[];

  if (period == FortunePeriod.year) {
    for (var i = 0; i < 12; i++) {
      final monthDate = DateTime(origin.year, origin.month + i, 1);
      points.add(_monthPoint(natal, monthDate, origin, bridge, isAnchor: i == 0));
    }
  } else {
    final n = period.length;
    for (var i = 0; i < n; i++) {
      final d = DateTime(origin.year, origin.month, origin.day + i);
      final f = buildPersonalDayFortune(
        birth: birth,
        date: d,
        natal: natal,
        lunar: bridge,
      );
      points.add(
        FortuneCurvePoint(
          key: f.date,
          label: '${d.month}/${d.day}',
          ganZhi: f.dayPillar,
          score: f.score,
          fortune: f.fortune,
          tenGod: f.liuRiTenGod,
          interaction: f.interactionLine,
          note: f.advice,
          isAnchor: i == 0,
          date: f.date,
        ),
      );
    }
  }

  return FortuneCurve(
    period: period,
    natal: natal,
    points: points,
    peaks: rankFortunePoints(points, peaks: true),
    troughs: rankFortunePoints(points, peaks: false),
  );
}

PersonalDayFortune _fortuneOf(
  PersonalNatal natal,
  AlmanacDay almanac,
  DateTime date,
  LunarBridge lunar,
) {
  final snap = lunar.fromSolar(date.year, date.month, date.day, 0);
  final dayStem = snap.dayStemIndex;
  final dayBranch = snap.dayBranchIndex;
  final dayPillar = almanac.dayPillar.isNotEmpty
      ? almanac.dayPillar
      : '${kHeavenlyStems[fixIndex(dayStem, 10)]}${kEarthlyBranches[fixIndex(dayBranch)]}';
  final monthPillar = almanac.monthPillar.isNotEmpty
      ? almanac.monthPillar
      : '${kHeavenlyStems[fixIndex(snap.baziMonthStem, 10)]}${kEarthlyBranches[fixIndex(snap.baziMonthBranch)]}';

  final tenGod = tenGodOf(natal.chart.dayMaster, dayStem);
  final interactions = _interactionsOf(
    flowBranch: dayBranch,
    yearBranch: natal.chart.year.branch,
    natalDayBranch: natal.chart.day.branch,
    zodiac: natal.zodiac,
  );
  final wuxing = _wuxingFit(natal, dayStem, dayBranch);
  final score = _composeScore(
    publicScore: almanac.fortuneScore,
    tenGod: tenGod,
    interactions: interactions,
    wuxingFit: wuxing.score,
    huangDao: almanac.zhiShenType == '黄道',
    jianChu: almanac.jianChu,
  );
  final fortune = fortuneOfScore(score);
  final dims = _fiveDims(
    natal: natal,
    tenGod: tenGod,
    interactions: interactions,
    wuxingFit: wuxing.score,
    base: score,
  );
  final yiJi = _personalYiJi(almanac, tenGod, interactions, natal);
  final lucky = _luckyOf(natal, almanac);
  final pitfall = _pitfallOf(tenGod, interactions, almanac, natal);
  final advice = _adviceOf(fortune, tenGod, interactions, lucky.color);
  final summary = _summaryOf(
    natal: natal,
    tenGod: tenGod,
    interactions: interactions,
    fortune: fortune,
    score: score,
    wuxingNote: wuxing.note,
    almanac: almanac,
  );

  return PersonalDayFortune(
    date: formatYmd(date),
    almanac: almanac,
    natal: natal,
    dayPillar: dayPillar,
    monthPillar: monthPillar,
    liuRiTenGod: tenGod.label,
    interactions: interactions,
    wuxingFit: wuxing.score,
    wuxingNote: wuxing.note,
    score: score,
    fortune: fortune,
    career: dims.career,
    wealth: dims.wealth,
    love: dims.love,
    health: dims.health,
    noble: dims.noble,
    careerNote: dims.careerNote,
    wealthNote: dims.wealthNote,
    loveNote: dims.loveNote,
    healthNote: dims.healthNote,
    nobleNote: dims.nobleNote,
    suitable: yiJi.suitable,
    avoid: yiJi.avoid,
    luckyColor: lucky.color,
    luckyDirection: lucky.direction,
    pitfall: pitfall,
    advice: advice,
    summary: summary,
  );
}

FortuneCurvePoint _monthPoint(
  PersonalNatal natal,
  DateTime monthDate,
  DateTime origin,
  LunarBridge lunar, {
  required bool isAnchor,
}) {
  final y = monthDate.year;
  final m = monthDate.month;
  final lastDay = DateTime(y, m + 1, 0).day;
  final samples = <DateTime>{
    DateTime(y, m, 1),
    DateTime(y, m, lastDay < 8 ? lastDay : 8),
    DateTime(y, m, lastDay < 15 ? lastDay : 15),
    DateTime(y, m, lastDay < 22 ? lastDay : 22),
    DateTime(y, m, lastDay),
  };
  // 若本月有节气，把节气日也纳入汇总。
  for (var d = 1; d <= lastDay; d++) {
    final snap = lunar.fromSolar(y, m, d, 0);
    final name = snap.jieQiName ?? '';
    if (name.isNotEmpty) {
      samples.add(DateTime(y, m, d));
      break;
    }
  }
  if (isAnchor) {
    samples.add(DateTime(origin.year, origin.month, origin.day));
  }

  final fortunes = [
    for (final d in samples)
      buildPersonalDayFortune(
        birth: natal.birth,
        date: d,
        natal: natal,
        lunar: lunar,
      ),
  ];
  final avg = fortunes.isEmpty
      ? 50
      : (fortunes.map((e) => e.score).reduce((a, b) => a + b) / fortunes.length)
          .round()
          .clamp(0, 100);
  final mid = DateTime(y, m, lastDay < 15 ? lastDay : 15);
  final midSnap = lunar.fromSolar(mid.year, mid.month, mid.day, 0);
  final monthGanZhi =
      '${kHeavenlyStems[fixIndex(midSnap.baziMonthStem, 10)]}${kEarthlyBranches[fixIndex(midSnap.baziMonthBranch)]}';
  final monthTenGod = tenGodOf(natal.chart.dayMaster, midSnap.baziMonthStem);
  final midFortune = fortunes.firstWhere(
    (e) => e.date == formatYmd(mid),
    orElse: () => fortunes.first,
  );
  final ym =
      '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}';
  return FortuneCurvePoint(
    key: ym,
    label: '$m月',
    ganZhi: monthGanZhi,
    score: avg,
    fortune: fortuneOfScore(avg),
    tenGod: monthTenGod.label,
    interaction: midFortune.interactionLine,
    note: '$m月流月$monthGanZhi，月干为${monthTenGod.label}，综合$avg分。',
    isAnchor: isAnchor,
    date: formatYmd(mid),
  );
}

class _Favor {
  const _Favor(this.level, this.favor, this.avoid, this.note);
  final String level;
  final List<String> favor;
  final List<String> avoid;
  final String note;
}

_Favor _favorOf(BaziChart chart) {
  final me = chart.dayMasterElement;
  final meIdx = kElements.indexOf(me);
  final shengMe = kElements[(meIdx + 4) % 5];
  final woSheng = kElements[(meIdx + 1) % 5];
  final woKe = kElements[(meIdx + 2) % 5];
  final keMe = kElements[(meIdx + 3) % 5];

  final counts = chart.elementCounts;
  final total = counts.values.fold(0.0, (a, b) => a + b);
  final ally = (counts[me] ?? 0) + (counts[shengMe] ?? 0);
  final ratio = total <= 0 ? 0.0 : ally / total;
  final level = ratio >= 0.55
      ? '偏强'
      : ratio >= 0.45
          ? '中和'
          : '偏弱';

  late final List<String> favor;
  late final List<String> avoid;
  if (level == '偏强') {
    favor = [woSheng, woKe, keMe];
    avoid = [me, shengMe];
  } else if (level == '偏弱') {
    favor = [shengMe, me];
    avoid = [keMe, woKe];
  } else {
    favor = [woSheng, woKe];
    avoid = [shengMe];
  }
  final note =
      '日主$me$level，喜${favor.join('、')}，忌${avoid.join('、')}。此为粗判参考，不作定用神。';
  return _Favor(level, favor, avoid, note);
}

({int score, String note}) _wuxingFit(
  PersonalNatal natal,
  int dayStem,
  int dayBranch,
) {
  final stemEl = kElements[elementOfStem(dayStem)];
  final branchEl = kElements[elementOfBranch(dayBranch)];
  var s = 50;
  void apply(String el, int weight) {
    if (natal.favorElements.contains(el)) s += 12 * weight;
    if (natal.avoidElements.contains(el)) s -= 12 * weight;
  }

  apply(stemEl, 1);
  apply(branchEl, 1);
  // 流日五行生扶喜用，也算助益。
  for (final xi in natal.favorElements) {
    final xiIdx = kElements.indexOf(xi);
    if (xiIdx < 0) continue;
    final shengXi = kElements[(xiIdx + 4) % 5];
    if (stemEl == shengXi) s += 6;
    if (branchEl == shengXi) s += 4;
  }
  s = s.clamp(0, 100);
  final hit = <String>[];
  if (natal.favorElements.contains(stemEl) ||
      natal.favorElements.contains(branchEl)) {
    hit.add('流日五行贴近喜用');
  }
  if (natal.avoidElements.contains(stemEl) ||
      natal.avoidElements.contains(branchEl)) {
    hit.add('流日五行触到忌神');
  }
  if (hit.isEmpty) hit.add('流日五行与喜忌大体相安');
  return (score: s, note: '${hit.join('，')}（契合 $s）。');
}

List<BranchInteraction> _interactionsOf({
  required int flowBranch,
  required int yearBranch,
  required int natalDayBranch,
  required String zodiac,
}) {
  final out = <BranchInteraction>[];
  void against(int natalBranch, String who) {
    final a = fixIndex(flowBranch);
    final b = fixIndex(natalBranch);
    if (a == b) {
      out.add(
        BranchInteraction(
          kind: '同气',
          against: who,
          hint: '今日日支与你$who同气 · 气场相近宜同心',
          delta: 6,
        ),
      );
      return;
    }
    if (kBranchLiuHe[a] == b) {
      out.add(
        BranchInteraction(
          kind: '六合',
          against: who,
          hint: '今日日支与你$who六合 · 贵人助力',
          delta: 14,
        ),
      );
    }
    if (_isSanHe(a, b)) {
      out.add(
        BranchInteraction(
          kind: '三合',
          against: who,
          hint: '今日日支与你$who三合 · 人事较顺',
          delta: 10,
        ),
      );
    }
    if (kBranchLiuChong[a] == b) {
      out.add(
        BranchInteraction(
          kind: '六冲',
          against: who,
          hint: '今日日支与你$who相冲 · 宜稳守避争执',
          delta: -16,
        ),
      );
    }
    if (kBranchLiuHai[a] == b) {
      out.add(
        BranchInteraction(
          kind: '六害',
          against: who,
          hint: '今日日支与你$who相害 · 防口舌暗耗',
          delta: -10,
        ),
      );
    }
    if ((kBranchXing[a] ?? const <int>[]).contains(b)) {
      out.add(
        BranchInteraction(
          kind: '相刑',
          against: who,
          hint: '今日日支与你$who相刑 · 宜收敛锋芒',
          delta: -12,
        ),
      );
    }
  }

  against(yearBranch, '生肖');
  against(natalDayBranch, '日支');
  return out;
}

bool _isSanHe(int a, int b) {
  if (a == b) return false;
  for (final g in kBranchSanHe) {
    if (g.contains(a) && g.contains(b)) return true;
  }
  return false;
}

int _tenGodScore(TenGod g) => switch (g) {
      TenGod.zhengYin => 78,
      TenGod.shiShen => 76,
      TenGod.zhengCai => 74,
      TenGod.zhengGuan => 72,
      TenGod.pianCai => 68,
      TenGod.pianYin => 62,
      TenGod.biJian => 60,
      TenGod.jieCai => 48,
      TenGod.shangGuan => 46,
      TenGod.qiSha => 42,
    };

int _composeScore({
  required int publicScore,
  required TenGod tenGod,
  required List<BranchInteraction> interactions,
  required int wuxingFit,
  required bool huangDao,
  required String jianChu,
}) {
  var branch = 58;
  for (final it in interactions) {
    branch += it.delta;
  }
  branch = branch.clamp(0, 100);
  var s = (publicScore * 0.32 +
          _tenGodScore(tenGod) * 0.26 +
          branch * 0.22 +
          wuxingFit * 0.20)
      .round();
  if (huangDao) s += 3;
  if (jianChu == '破' || jianChu == '闭') s -= 3;
  if (jianChu == '成' || jianChu == '开') s += 2;
  return s.clamp(0, 100);
}

class _Dims {
  const _Dims({
    required this.career,
    required this.wealth,
    required this.love,
    required this.health,
    required this.noble,
    required this.careerNote,
    required this.wealthNote,
    required this.loveNote,
    required this.healthNote,
    required this.nobleNote,
  });
  final int career;
  final int wealth;
  final int love;
  final int health;
  final int noble;
  final String careerNote;
  final String wealthNote;
  final String loveNote;
  final String healthNote;
  final String nobleNote;
}

_Dims _fiveDims({
  required PersonalNatal natal,
  required TenGod tenGod,
  required List<BranchInteraction> interactions,
  required int wuxingFit,
  required int base,
}) {
  var career = base;
  var wealth = base;
  var love = base;
  var health = base;
  var noble = base;
  final he = interactions.any((e) => e.kind == '六合' || e.kind == '三合');
  final chong = interactions.any((e) => e.kind == '六冲');
  final xingHai = interactions.any((e) => e.kind == '相刑' || e.kind == '六害');
  final male = natal.birth.gender != 'female';

  switch (tenGod) {
    case TenGod.zhengGuan:
      career += 12;
      noble += 6;
      if (!male) love += 10;
    case TenGod.qiSha:
      career += 6;
      health -= 6;
      if (!male) love += 4;
    case TenGod.zhengCai:
      wealth += 12;
      if (male) love += 10;
    case TenGod.pianCai:
      wealth += 10;
      if (male) love += 6;
    case TenGod.shiShen:
      career += 4;
      health += 6;
      wealth += 4;
    case TenGod.shangGuan:
      career -= 6;
      noble -= 4;
    case TenGod.zhengYin:
      noble += 12;
      health += 8;
      career += 4;
    case TenGod.pianYin:
      noble += 6;
      health += 3;
    case TenGod.biJian:
      career += 2;
      wealth -= 4;
    case TenGod.jieCai:
      wealth -= 10;
      love -= 4;
  }
  if (he) {
    noble += 8;
    love += 6;
  }
  if (chong) {
    love -= 10;
    health -= 6;
    career -= 4;
  }
  if (xingHai) {
    health -= 4;
    noble -= 4;
  }
  career += ((wuxingFit - 50) / 8).round();
  wealth += ((wuxingFit - 50) / 10).round();

  int clip(int v) => v.clamp(0, 100);
  career = clip(career);
  wealth = clip(wealth);
  love = clip(love);
  health = clip(health);
  noble = clip(noble);

  String band(int v, String high, String mid, String low) {
    if (v >= 75) return high;
    if (v >= 55) return mid;
    return low;
  }

  return _Dims(
    career: career,
    wealth: wealth,
    love: love,
    health: health,
    noble: noble,
    careerNote: band(career, '事业气场较顺，宜推进要务', '事业平稳，按部就班即可', '事业宜守成，少做冒进决定'),
    wealthNote: band(wealth, '财气有承接，可处理账目往来', '财运平常，量入为出', '财上宜谨慎，忌担保借贷'),
    loveNote: band(love, '感情互动较温，宜坦诚沟通', '感情平稳，细水长流', '感情易生摩擦，宜少争对错'),
    healthNote: band(health, '身心较安，可适度活动', '健康平稳，作息规律为上', '宜早休息，避免过劳与争执耗神'),
    nobleNote: band(noble, '贵人缘较显，可拜访请益', '人际平常，守礼即可', '人际宜低调，少卷入是非'),
  );
}

({List<String> suitable, List<String> avoid}) _personalYiJi(
  AlmanacDay almanac,
  TenGod tenGod,
  List<BranchInteraction> interactions,
  PersonalNatal natal,
) {
  final yi = <String>[...almanac.suitable];
  final ji = <String>[...almanac.avoid];
  void addYi(String s) {
    if (!yi.contains(s) && !ji.contains(s)) yi.add(s);
  }

  void addJi(String s) {
    if (!ji.contains(s)) ji.add(s);
    yi.remove(s);
  }

  switch (tenGod) {
    case TenGod.zhengCai:
    case TenGod.pianCai:
      addYi('求财');
      addYi('交易');
    case TenGod.zhengGuan:
      addYi('见贵');
      addYi('谋事');
    case TenGod.zhengYin:
    case TenGod.pianYin:
      addYi('学习');
      addYi('请益');
    case TenGod.shiShen:
      addYi('会友');
    case TenGod.qiSha:
      addJi('硬碰');
    case TenGod.jieCai:
      addJi('借贷');
      addJi('担保');
    case TenGod.shangGuan:
      addJi('口舌争胜');
    case TenGod.biJian:
      addYi('协作');
  }
  if (interactions.any((e) => e.kind == '六合')) {
    addYi('会友');
    addYi('订盟');
  }
  if (interactions.any((e) => e.kind == '六冲')) {
    addJi('争执');
    addJi('远行冒进');
  }
  if (natal.strengthLevel == '偏弱') addYi('休整');
  return (
    suitable: yi.take(8).toList(),
    avoid: ji.take(8).toList(),
  );
}

({String color, String direction}) _luckyOf(
  PersonalNatal natal,
  AlmanacDay almanac,
) {
  final primary = natal.favorElements.isEmpty
      ? natal.dayMasterElement
      : natal.favorElements.first;
  final color = _luckyColorOf[primary] ?? '暖褐';
  final elemDir = _elemDirection[primary] ?? '西南';
  final cai = almanac.directions.cai;
  final xi = almanac.directions.xi;
  final parts = <String>[elemDir];
  if (cai.isNotEmpty) parts.add('财神$cai');
  if (xi.isNotEmpty && xi != cai) parts.add('喜神$xi');
  return (color: color, direction: parts.join(' · '));
}

String _pitfallOf(
  TenGod tenGod,
  List<BranchInteraction> interactions,
  AlmanacDay almanac,
  PersonalNatal natal,
) {
  final chong = interactions.where((e) => e.kind == '六冲').toList();
  if (chong.isNotEmpty) {
    return '避坑：${chong.first.hint}。今日不宜硬刚人事，重要决定可缓一日。';
  }
  if (tenGod == TenGod.jieCai) {
    return '避坑：流日见劫财，钱财往来宜留痕，勿轻易替人担保。';
  }
  if (tenGod == TenGod.qiSha) {
    return '避坑：流日七杀气紧，职场与规则相关事务宜按章办事。';
  }
  if (tenGod == TenGod.shangGuan) {
    return '避坑：流日伤官，言语宜留余地，避免当众顶撞。';
  }
  if (almanac.zhiShenType == '黑道') {
    return '避坑：今日${almanac.zhiShenName}黑道值日，大事缓行，先把旧事收束。';
  }
  if (natal.avoidElements.isNotEmpty) {
    return '避坑：命局忌${natal.avoidElements.join('、')}过旺，今日穿着与出行可避开过燥过寒的极端。';
  }
  return '避坑：吉中亦有反复，签约与承诺仍需核对细节。';
}

String _adviceOf(
  String fortune,
  TenGod tenGod,
  List<BranchInteraction> interactions,
  String color,
) {
  if (interactions.any((e) => e.kind == '六合')) {
    return '今日宜借六合之气温和推进，穿戴近$color，主动联络一位能帮上忙的人。';
  }
  if (interactions.any((e) => e.kind == '六冲')) {
    return '今日宜稳守，把争执往后放，先完成手头已开始的事。';
  }
  return switch (tenGod) {
    TenGod.zhengYin || TenGod.pianYin => '今日宜学习请益，把不懂的地方问清楚再行动。',
    TenGod.zhengCai || TenGod.pianCai => '今日宜处理账目与务实安排，花费先记账再决定。',
    TenGod.zhengGuan => '今日宜按计划推进公务，守时守信更容易得到回应。',
    TenGod.shiShen => '今日宜把想法写成步骤，会友交流也容易有收获。',
    _ => fortune == '大吉' || fortune == '中吉'
        ? '今日气机较顺，可把拖延的一件小事办完。'
        : '今日宜收敛节奏，先照顾身体与情绪，再谈扩张。',
  };
}

String _summaryOf({
  required PersonalNatal natal,
  required TenGod tenGod,
  required List<BranchInteraction> interactions,
  required String fortune,
  required int score,
  required String wuxingNote,
  required AlmanacDay almanac,
}) {
  final rel = interactions.isEmpty
      ? '地支与命局无显著合冲'
      : interactions.first.hint;
  return '${natal.displayName}日主${natal.dayMasterStem}${natal.dayMasterElement}，'
      '今日流日${almanac.dayPillar}，十神为${tenGod.label}。$rel。'
      '$wuxingNote综合$score分，评为$fortune。';
}

/// 从干支串取天干索引；无法识别时返回 0。
int stemIndexOfGanZhi(String ganZhi) {
  if (ganZhi.isEmpty) return 0;
  final i = kHeavenlyStems.indexOf(ganZhi.substring(0, 1));
  return i < 0 ? 0 : i;
}

/// 从干支串取地支索引；无法识别时返回 0。
int branchIndexOfGanZhi(String ganZhi) {
  if (ganZhi.length < 2) return 0;
  final i = kEarthlyBranches.indexOf(ganZhi.substring(1, 2));
  return i < 0 ? 0 : i;
}
