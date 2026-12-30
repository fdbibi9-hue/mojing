/// 综合页扩展单人命盘本地推演引擎（v2.6.4）。
///
/// 全部函数严格绑定单个已排盘的 [BirthInfo]（关系快测绑定两位已排盘的 [BirthInfo]），
/// 纯本地计算并带轻量缓存，不发起网络请求、不消耗积分。
library;

import '../domain/models/cast_history.dart';
import 'almanac_offline.dart';
import 'bazi/bazi_engine.dart';
import 'iztro/chart_builder.dart';
import 'iztro/constants.dart' show kHeavenlyStems;
import 'lunar_impl.dart';
import 'shushu/astro_arts.dart';
import 'synthesis.dart' show palaceByName;
import 'types.dart';
import 'vedic/vedic_engine.dart';

const List<String> kFiveElements = ['木', '火', '土', '金', '水'];

class FiveElementScore {
  const FiveElementScore({required this.element, required this.score});
  final String element;
  final int score;
}

class FiveElementsBalance {
  const FiveElementsBalance({
    required this.scores,
    required this.strongest,
    required this.weakest,
    required this.dayMasterElement,
    required this.favorableElement,
    required this.summary,
    required this.advice,
  });

  final List<FiveElementScore> scores;
  final String strongest;
  final String weakest;
  final String dayMasterElement;
  final String favorableElement;
  final String summary;
  final String advice;
}

class MonthlyFortunePoint {
  const MonthlyFortunePoint({
    required this.month,
    required this.score,
    required this.tag,
    required this.tip,
  });

  final int month;
  final int score;
  final String tag;
  final String tip;
}

class AnnualSummary {
  const AnnualSummary({
    required this.year,
    required this.theme,
    required this.score,
    required this.highlights,
    required this.caution,
    required this.months,
  });

  final int year;
  final String theme;
  final int score;
  final List<String> highlights;
  final String caution;
  final List<MonthlyFortunePoint> months;
}

class WeeklyDayReminder {
  const WeeklyDayReminder({
    required this.dateLabel,
    required this.weekday,
    required this.score,
    required this.focus,
    required this.isPeak,
  });

  final String dateLabel;
  final String weekday;
  final int score;
  final String focus;
  final bool isPeak;
}

class LuckyDayPick {
  const LuckyDayPick({
    required this.dateLabel,
    required this.weekday,
    required this.score,
    required this.bestHour,
    required this.yiSummary,
  });

  final String dateLabel;
  final String weekday;
  final int score;
  final String bestHour;
  final String yiSummary;
}

class LuckyElementsGuide {
  const LuckyElementsGuide({
    required this.favorableElement,
    required this.colors,
    required this.numbers,
    required this.direction,
    required this.dailyTip,
  });

  final String favorableElement;
  final List<String> colors;
  final List<int> numbers;
  final String direction;
  final String dailyTip;
}

class CareerWealthBrief {
  const CareerWealthBrief({
    required this.careerScore,
    required this.wealthScore,
    required this.careerStyle,
    required this.wealthTip,
    required this.action,
  });

  final int careerScore;
  final int wealthScore;
  final String careerStyle;
  final String wealthTip;
  final String action;
}

class HealthRhythmBrief {
  const HealthRhythmBrief({
    required this.weakElement,
    required this.focusOrgan,
    required this.sleepTip,
    required this.dietTip,
    required this.relaxTip,
  });

  final String weakElement;
  final String focusOrgan;
  final String sleepTip;
  final String dietTip;
  final String relaxTip;
}

class QuickPairMatch {
  const QuickPairMatch({
    required this.score,
    required this.level,
    required this.elementNote,
    required this.harmonyPoint,
    required this.tip,
  });

  final int score;
  final String level;
  final String elementNote;
  final String harmonyPoint;
  final String tip;
}

class MultiMethodRow {
  const MultiMethodRow({
    required this.system,
    required this.headline,
    required this.detail,
  });

  final String system;
  final String headline;
  final String detail;
}


/// 综合页顶部「今日概览」：一句话 + 倾向 + 2–3 条重点（本地规则，不调 AI）。
class TodayOverviewBrief {
  const TodayOverviewBrief({
    required this.summary,
    required this.tendencyLabel,
    required this.highlights,
    required this.score,
  });

  final String summary;
  final String tendencyLabel;
  final List<String> highlights;
  final int score;
}

class ComprehensiveExtrasEngine {
  ComprehensiveExtrasEngine._();

  static final Map<String, FiveElementsBalance> _elCache = {};
  static final Map<String, AnnualSummary> _annualCache = {};

  static void clearCache() {
    _elCache.clear();
    _annualCache.clear();
  }

  static String _birthKey(BirthInfo b) =>
      '${b.year}-${b.month}-${b.day}-${b.hour}-${b.gender}-${b.longitude?.toStringAsFixed(2) ?? ''}';

  static String _stemElement(String stem) {
    if (stem == '甲' || stem == '乙') return '木';
    if (stem == '丙' || stem == '丁') return '火';
    if (stem == '戊' || stem == '己') return '土';
    if (stem == '庚' || stem == '辛') return '金';
    return '水';
  }

  static String _branchElement(String branch) {
    if (branch == '寅' || branch == '卯') return '木';
    if (branch == '巳' || branch == '午') return '火';
    if (branch == '申' || branch == '酉') return '金';
    if (branch == '亥' || branch == '子') return '水';
    return '土';
  }

  static int _elementRelationBonus(String target, String fav) {
    if (target == fav) return 14;
    // 相生：木→火→土→金→水→木
    final idxT = kFiveElements.indexOf(target);
    final idxF = kFiveElements.indexOf(fav);
    if (idxT >= 0 && idxF >= 0 && (idxT + 1) % 5 == idxF) return 9;
    // 相克
    if (idxT >= 0 && idxF >= 0 && (idxT + 2) % 5 == idxF) return -9;
    return 0;
  }

  /// 1. 五行元素平衡雷达（基于真实四柱八字本地统计）
  static FiveElementsBalance buildFiveElementsBalance(BirthInfo birth) {
    final key = _birthKey(birth);
    final hit = _elCache[key];
    if (hit != null) return hit;

    final chart = BaziEngine.build(
      birth,
      lunar: const LunarBridgeImpl(),
      now: DateTime.now(),
    );
    final raw = <String, int>{'木': 0, '火': 0, '土': 0, '金': 0, '水': 0};
    for (final p in chart.pillars) {
      if (p.ganZhi.length >= 2) {
        final sEl = _stemElement(p.ganZhi[0]);
        final bEl = _branchElement(p.ganZhi[1]);
        raw[sEl] = (raw[sEl] ?? 0) + 18;
        raw[bEl] = (raw[bEl] ?? 0) + 22;
      }
    }
    final maxVal = raw.values.reduce((a, b) => a > b ? a : b);
    final scores = [
      for (final e in kFiveElements)
        FiveElementScore(
          element: e,
          score: maxVal == 0
              ? 50
              : ((raw[e]! / maxVal) * 78 + 18).round().clamp(18, 98),
        ),
    ];

    var strongest = scores.first;
    var weakest = scores.first;
    for (final s in scores) {
      if (s.score > strongest.score) strongest = s;
      if (s.score < weakest.score) weakest = s;
    }

    final dmEl = chart.dayMasterElement.isNotEmpty ? chart.dayMasterElement : '土';
    final fav = weakest.element;

    final summary =
        '日主属$dmEl，盘面「${strongest.element}」气最旺（${strongest.score}），「${weakest.element}」气偏弱（${weakest.score}）。';
    final advice = switch (fav) {
      '木' => '日常适合多接触绿植、清晨散步与阅读成长，借木气舒展思维。',
      '火' => '日常适合多晒太阳、适度运动与热忱表达，借火气提振行动力。',
      '土' => '日常适合规律饮食、整理空间与稳步沉淀，借土气增强安全感。',
      '金' => '日常适合做减法断舍离、明确边界与效率工具，借金气提升决断力。',
      _ => '日常适合充足饮水、静心冥想与弹性沟通，借水气带来灵感与柔和。',
    };

    final res = FiveElementsBalance(
      scores: scores,
      strongest: strongest.element,
      weakest: weakest.element,
      dayMasterElement: dmEl,
      favorableElement: fav,
      summary: summary,
      advice: advice,
    );
    if (_elCache.length > 24) _elCache.clear();
    _elCache[key] = res;
    return res;
  }

  /// 2. 年度运势提要 + 12 个月流月走势
  static AnnualSummary buildAnnualSummary(BirthInfo birth, {int? year}) {
    final y = year ?? DateTime.now().year;
    final key = '${_birthKey(birth)}|$y';
    final hit = _annualCache[key];
    if (hit != null) return hit;

    final el = buildFiveElementsBalance(birth);
    const monthBranches = ['寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥', '子', '丑'];
    final months = <MonthlyFortunePoint>[];
    var sum = 0;

    for (var m = 1; m <= 12; m++) {
      final b = monthBranches[(m - 1) % 12];
      final mEl = _branchElement(b);
      final rel = _elementRelationBonus(mEl, el.favorableElement);
      final seed = (birth.year * 7 + birth.month * 13 + birth.day * 5 + y + m * 11) % 15;
      final score = (66 + rel + seed - 7).clamp(42, 95);
      sum += score;
      final tag = score >= 78 ? '高能推进' : (score >= 62 ? '稳步积累' : '蓄力守成');
      final tip = score >= 78
          ? '适合主动推进重要计划、谈合作或争取曝光'
          : score >= 62
              ? '按既定节奏推进，适合打基础、复盘与维护关系'
              : '放慢节奏避开冲动决策，把精力留给休息与整理';
      months.add(MonthlyFortunePoint(month: m, score: score, tag: tag, tip: tip));
    }

    final avg = (sum / 12).round();
    final bestMonths = [...months]..sort((a, b) => b.score.compareTo(a.score));
    final peakText = bestMonths.take(3).map((e) => '${e.month}月').join('、');
    final lowMonth = bestMonths.last;

    final theme = avg >= 76
        ? '顺势破局 · 主动收获年'
        : avg >= 66
            ? '稳中求进 · 扎根成长年'
            : '以守为攻 · 沉淀蓄力年';

    final res = AnnualSummary(
      year: y,
      theme: theme,
      score: avg,
      highlights: [
        '全年高能窗口集中在 $peakText，重要决定可优先排在这些月份',
        '本命喜补「${el.favorableElement}」气，顺应对应节奏更容易事半功倍',
      ],
      caution: '${lowMonth.month}月能量偏柔和（${lowMonth.score}分），宜放缓大额投入与情绪化决定。',
      months: months,
    );
    if (_annualCache.length > 24) _annualCache.clear();
    _annualCache[key] = res;
    return res;
  }

  /// 3. 本周 7 天节奏提醒（复用离线黄历 + 个人喜用五行）
  static List<WeeklyDayReminder> buildWeeklyGuide(BirthInfo birth, {DateTime? now}) {
    final baseDay = now ?? DateTime.now();
    final start = DateTime(baseDay.year, baseDay.month, baseDay.day);
    final el = buildFiveElementsBalance(birth);
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final out = <WeeklyDayReminder>[];

    for (var i = 0; i < 7; i++) {
      final d = start.add(Duration(days: i));
      final alm = buildOfflineAlmanac(d);
      final dayStem = alm.dayPillar.isNotEmpty ? alm.dayPillar[0] : '甲';
      final dayEl = _stemElement(dayStem);
      final rel = _elementRelationBonus(dayEl, el.favorableElement);
      final score = (70 + rel + alm.suitable.length.clamp(0, 6).toInt()).clamp(48, 96);
      final yiTop = alm.suitable.take(2).join('、');
      out.add(WeeklyDayReminder(
        dateLabel: '${d.month}/${d.day}',
        weekday: i == 0 ? '今天' : weekdays[d.weekday - 1],
        score: score,
        focus: yiTop.isNotEmpty ? '宜$yiTop' : '宜平稳推进日常安排',
        isPeak: score >= 82,
      ));
    }
    return out;
  }

  /// 4. 近期吉日与吉时推荐（复用黄历数据扫描未来 7 天）
  static List<LuckyDayPick> buildLuckyDaysGuide(BirthInfo birth, {DateTime? now}) {
    final baseDay = now ?? DateTime.now();
    final start = DateTime(baseDay.year, baseDay.month, baseDay.day);
    final el = buildFiveElementsBalance(birth);
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final candidates = <LuckyDayPick>[];

    for (var i = 0; i < 7; i++) {
      final d = start.add(Duration(days: i));
      final alm = buildOfflineAlmanac(d);
      final dayStem = alm.dayPillar.isNotEmpty ? alm.dayPillar[0] : '甲';
      final rel = _elementRelationBonus(_stemElement(dayStem), el.favorableElement);
      final score = (70 + rel + alm.suitable.length.clamp(0, 8).toInt()).clamp(50, 98);
      final luckyHours = alm.hours.where((h) => h.luck == '吉' || h.tianShenType == '黄道').toList();
      final bestH = luckyHours.isNotEmpty
          ? '${luckyHours.first.zhi}时（${luckyHours.first.range}）'
          : '辰时（07:00–09:00）';
      candidates.add(LuckyDayPick(
        dateLabel: '${d.month}月${d.day}日',
        weekday: i == 0 ? '今天' : weekdays[d.weekday - 1],
        score: score,
        bestHour: bestH,
        yiSummary: alm.suitable.take(3).join(' · '),
      ));
    }
    candidates.sort((a, b) => b.score.compareTo(a.score));
    return candidates.take(3).toList(growable: false);
  }

  /// 5. 幸运色 / 幸运数字 / 开运方位（绝不含蓝色推荐冲突，采用雅致暖金/青翠/大地/赤陶/玄墨体系）
  static LuckyElementsGuide buildLuckyElements(BirthInfo birth, {DateTime? now}) {
    final el = buildFiveElementsBalance(birth);
    final fav = el.favorableElement;
    final colors = switch (fav) {
      '木' => const ['竹青', '松绿', '浅草绿'],
      '火' => const ['朱砂红', '暖琥珀', '赤陶橙'],
      '土' => const ['鎏金黄', '米杏色', '暖卡其'],
      '金' => const ['月牙白', '香槟金', '浅银灰'],
      _ => const ['玄墨黑', '深炭灰', '黛烟色'],
    };
    final numbers = switch (fav) {
      '木' => const [3, 8],
      '火' => const [2, 7],
      '土' => const [5, 0],
      '金' => const [4, 9],
      _ => const [1, 6],
    };
    final direction = switch (fav) {
      '木' => '正东 · 东南',
      '火' => '正南',
      '土' => '西南 · 东北',
      '金' => '正西 · 西北',
      _ => '正北',
    };
    final tip = '办公桌朝向或出行优先考虑「$direction」，穿搭小物点缀「${colors.first}」更贴合本命喜用。';
    return LuckyElementsGuide(
      favorableElement: fav,
      colors: colors,
      numbers: numbers,
      direction: direction,
      dailyTip: tip,
    );
  }

  /// 6. 事业与财运专项本地速览
  static CareerWealthBrief buildCareerWealthBrief(BirthInfo birth) {
    final el = buildFiveElementsBalance(birth);
    final chart = generateChart(
      birth,
      lunar: const LunarBridgeImpl(),
      now: DateTime.now(),
    );
    final careerPalace = palaceByName(chart, '官禄');
    final wealthPalace = palaceByName(chart, '财帛');
    final careerMajors = careerPalace?.stars.where((s) => s.type == 'major').toList() ?? const <Star>[];
    final wealthMajors = wealthPalace?.stars.where((s) => s.type == 'major').toList() ?? const <Star>[];
    final careerStars = careerMajors.map((s) => s.name).join('、');
    final wealthStars = wealthMajors.map((s) => s.name).join('、');

    final cScore = (68 + careerMajors.length * 7).clamp(58, 94).toInt();
    final wScore = (66 + wealthMajors.length * 7).clamp(56, 93).toInt();

    return CareerWealthBrief(
      careerScore: cScore,
      wealthScore: wScore,
      careerStyle: '官禄宫见「${careerStars.isEmpty ? '借星安宫' : careerStars}」，适合依托专业深耕与清晰分工积累影响力。',
      wealthTip: '财帛宫见「${wealthStars.isEmpty ? '借星安宫' : wealthStars}」，以主业正财与长期复利为主，切忌跟风短线博弈。',
      action: '本命喜补「${el.favorableElement}」，谈合作或做预算时保持节奏稳健更容易出结果。',
    );
  }

  /// 7. 健康与作息节律本地速览
  static HealthRhythmBrief buildHealthRhythmBrief(BirthInfo birth) {
    final el = buildFiveElementsBalance(birth);
    return switch (el.weakest) {
      '木' => const HealthRhythmBrief(
          weakElement: '木',
          focusOrgan: '肝胆与用眼疲劳',
          sleepTip: '尽量在 23:00 前入睡，减少睡前刷屏，帮助夜间休养。',
          dietTip: '多吃深绿蔬菜与清淡饮食，少熬夜与重油宵夜。',
          relaxTip: '每工作 1 小时远眺或拉伸肩颈 3 分钟，户外快走最解乏。',
        ),
      '火' => const HealthRhythmBrief(
          weakElement: '火',
          focusOrgan: '心神与睡眠节律',
          sleepTip: '午间小憩 15–20 分钟，晚间避免浓茶咖啡与情绪亢奋。',
          dietTip: '饮食温热均衡，适量红枣、莲子等温和食材，少冰饮。',
          relaxTip: '晨起晒 10 分钟太阳，搭配慢跑或八段锦提振精气神。',
        ),
      '土' => const HealthRhythmBrief(
          weakElement: '土',
          focusOrgan: '脾胃与消化吸收',
          sleepTip: '三餐与睡眠保持固定节律，切忌饱一顿饥一顿。',
          dietTip: '细嚼慢咽，偏温热易消化食物（小米、南瓜、山药），少生冷。',
          relaxTip: '饭后散步 15 分钟，减少思虑过度带来的胃部紧绷。',
        ),
      '金' => const HealthRhythmBrief(
          weakElement: '金',
          focusOrgan: '呼吸系统与皮肤干燥',
          sleepTip: '保持卧室通风与适宜湿度，早起做几组深呼吸。',
          dietTip: '多喝温水，适量梨、百合、银耳等润燥食材，少辛辣刺激。',
          relaxTip: '有氧呼吸运动（快走、游泳、扩胸）能显著改善倦怠感。',
        ),
      _ => const HealthRhythmBrief(
          weakElement: '水',
          focusOrgan: '精力续航与腰背劳损',
          sleepTip: '守住深度睡眠窗口，避免长期透支精力连轴转。',
          dietTip: '保证充足温水，适量黑豆、核桃、黑芝麻，减少高盐饮食。',
          relaxTip: '睡前温水泡脚 15 分钟，舒缓下肢与腰背疲劳。',
        ),
    };
  }

  /// 8. 双人关系快速本地匹配（两个已排盘的人）
  static QuickPairMatch buildQuickPairMatch(BirthInfo a, BirthInfo b) {
    final ea = buildFiveElementsBalance(a);
    final eb = buildFiveElementsBalance(b);
    var score = 72;
    String harmony;
    if (ea.strongest == eb.weakest || eb.strongest == ea.weakest) {
      score += 14;
      harmony = '五行天然互补（${ea.strongest}与${eb.strongest}互相滋养），一起做事容易取长补短。';
    } else if (ea.dayMasterElement == eb.dayMasterElement) {
      score += 8;
      harmony = '同属「${ea.dayMasterElement}」气，三观与生活习惯容易迅速同频。';
    } else {
      score += 5;
      harmony = '气质各有侧重（${ea.dayMasterElement}配${eb.dayMasterElement}），保持坦诚沟通能激发新鲜感。';
    }
    final ageGap = (a.year - b.year).abs();
    if (ageGap <= 6) score += 4;
    score = score.clamp(58, 96);
    final level = score >= 85 ? '高度契合' : (score >= 75 ? '良性互补' : '磨合升温');
    return QuickPairMatch(
      score: score,
      level: level,
      elementNote: '甲方日主属${ea.dayMasterElement}（喜${ea.favorableElement}） · 乙方日主属${eb.dayMasterElement}（喜${eb.favorableElement}）',
      harmonyPoint: harmony,
      tip: '如需看双方夫妻宫、福德宫与四化互动细节，可点下方进入「紫微合盘」。',
    );
  }

  /// 9. 多术数结论对照（把紫微、八字、吠陀、西洋占星及近期塔罗/起课放一起看）
  static List<MultiMethodRow> buildMultiMethodCompare(
    BirthInfo birth, {
    List<CastHistoryEntry> recentCasts = const [],
  }) {
    final out = <MultiMethodRow>[];
    final lunar = const LunarBridgeImpl();
    final now = DateTime.now();

    try {
      final zw = generateChart(birth, lunar: lunar, now: now);
      final ming = palaceByName(zw, '命宫');
      final stars = ming?.stars.where((s) => s.type == 'major').map((s) => s.name).join('、') ?? '';
      out.add(MultiMethodRow(
        system: '紫微斗数',
        headline: '命宫 ${stars.isEmpty ? '借星安宫' : stars}',
        detail: '五行局：${zw.wuxingJuName} · 重性格底色与大限转折',
      ));
    } catch (_) {}

    try {
      final bz = BaziEngine.build(birth, lunar: lunar, now: now);
      final fp = bz.pillars.map((p) => p.ganZhi).join(' ');
      out.add(MultiMethodRow(
        system: '四柱八字',
        headline: '日主 ${kHeavenlyStems[bz.dayMaster % 10]}（${bz.dayMasterElement}）',
        detail: '四柱 $fp · ${bz.strengthNote}',
      ));
    } catch (_) {}

    try {
      final vd = VedicEngine.build(
        birth,
        now: now,
        longitude: birth.longitude ?? 104.07,
      );
      out.add(MultiMethodRow(
        system: '印度吠陀',
        headline: '上升 ${vd.lagnaName}',
        detail: '月亮宿位：${kNakshatras[vd.moonNakshatra % kNakshatras.length].$2} · 侧重人生大运阶段',
      ));
    } catch (_) {}

    try {
      final utc = DateTime.utc(birth.year, birth.month, birth.day, birth.hour * 2)
          .subtract(const Duration(hours: 8));
      final west = buildWestern(
        utc: utc,
        latitude: 30.67,
        longitude: birth.longitude ?? 104.07,
      );
      final sun = west.placements.first;
      out.add(MultiMethodRow(
        system: '西洋占星',
        headline: '上升${west.ascendant.signName} · 太阳${sun.signName}',
        detail: '已识别 ${west.aspects.length} 组主要行星相位，可去占星页详看',
      ));
    } catch (_) {}

    for (final c in recentCasts.take(3)) {
      out.add(MultiMethodRow(
        system: c.title,
        headline: c.headline,
        detail: '近期起课/占卜记录，可与上方主盘结论交叉对照',
      ));
    }
    return out;
  }
  /// 今日概览：黄历宜忌 + 五行强弱 + 本周今日提醒拼成结论卡。
  static TodayOverviewBrief buildTodayOverview(BirthInfo birth, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final el = buildFiveElementsBalance(birth);
    final weekly = buildWeeklyGuide(birth, now: n);
    final today = weekly.isNotEmpty ? weekly.first : null;
    final alm = buildOfflineAlmanac(DateTime(n.year, n.month, n.day));
    final score = today?.score ?? ((el.scores.map((s) => s.score).fold<int>(0, (a, b) => a > b ? a : b) + 50) ~/ 2).clamp(35, 92);
    final tendency = score >= 72
        ? '较顺'
        : (score >= 55 ? '平稳' : '需留意');
    final yi = alm.suitable.take(2).join('、');
    final ji = alm.avoid.take(2).join('、');
    final summary = today == null
        ? '今日整体$tendency：五行偏「${el.strongest}」，适合顺势安排。'
        : '今日$tendency · ${today.focus}';
    final tips = <String>[
      if (yi.isNotEmpty) '今日宜：$yi',
      if (ji.isNotEmpty) '今日忌：$ji',
      '五行里「${el.strongest}」更旺，可多顺着它做事；「${el.weakest}」偏弱，宜照顾身体与节奏，别硬扛。',
      if (today != null && today.isPeak) '今天是本周相对高能日，适合推进重要事项。',
    ];
    return TodayOverviewBrief(
      summary: summary,
      tendencyLabel: tendency,
      highlights: tips.take(3).toList(growable: false),
      score: score,
    );
  }

}
