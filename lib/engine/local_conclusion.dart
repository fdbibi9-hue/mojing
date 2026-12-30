/// 本地结论：从已有排盘/起课数据规则拼出「一句话总结 + 倾向 + 2–3 条重点」。
///
/// 硬约束：
/// - 只读本地已算出的字段与释义，绝不编造、不自动调用 AI；
/// - 措辞中性友好（吉 / 平稳 / 需留意），不使用恐吓或误导文案；
/// - 给新手看的大白话。
library;

import 'bazi/bazi_engine.dart';
import 'iztro/constants.dart' show kHeavenlyStems, fixIndex;
import 'shushu/models.dart';
import 'types.dart';
import '../domain/models/almanac.dart';

/// 整体倾向（中性措辞）。
enum LocalTendency {
  auspicious('较顺'),
  steady('平稳'),
  mindful('需留意');

  const LocalTendency(this.label);
  final String label;
}

/// 一条本地结论。
class LocalConclusion {
  const LocalConclusion({
    required this.summary,
    required this.tendency,
    required this.highlights,
    this.title = '先看结论',
  });

  final String title;

  /// 一句白话总结
  final String summary;

  /// 整体倾向
  final LocalTendency tendency;

  /// 2–3 条重点提示 / 建议
  final List<String> highlights;
}

/// 从术数通用 [ShushuResult] 拼出本地结论。
LocalConclusion concludeShushu(ShushuResult r) {
  switch (r.kind) {
    case 'tarot':
      return _concludeTarot(r);
    case 'lenormand':
      return _concludeLenormand(r);
    case 'astrology':
    case 'horary-astro':
    case 'electional':
      return _concludeAstrology(r);
    case 'xiaoliuren':
      return _concludeXiaoLiuRen(r);
    case 'meihua':
    case 'liuyao':
    case 'buqua':
      return _concludeHexagramLike(r);
    case 'rune':
    case 'dice':
    case 'numerology':
    case 'kabbalah':
    case 'mbti':
    case 'qimen':
    case 'daliuren':
    case 'taiyi':
    case 'jinkou':
    case 'heluo':
    case 'huangji':
    case 'wuyun':
    case 'qizheng':
    case 'qizheng-bu':
    case 'bazhai':
    case 'xuankong':
    case 'chenggu':
    case 'yizhangjing':
    case 'name':
    case 'cezi':
    case 'lingqian':
      return _concludeNamed(r);
    default:
      return _concludeGeneric(r);
  }
}


LocalConclusion _concludeNamed(ShushuResult r) {
  final tips = <String>[];
  for (final s in r.sections.take(3)) {
    for (final row in s.rows.take(2)) {
      final text = '${row.label}：${row.value}'.trim();
      if (text.length > 3) tips.add(text);
      if (tips.length >= 3) break;
    }
    if (tips.length >= 3) break;
  }
  while (tips.length < 2) {
    tips.add('可对照下方详细说明，结合自己的问题理解');
  }
  final title = switch (r.kind) {
    'rune' => '如尼 · 先看结论',
    'dice' => '骰子 · 先看结论',
    'numerology' => '数灵 · 先看结论',
    'kabbalah' => '卡巴拉 · 先看结论',
    'mbti' => '性格 · 先看结论',
    'qimen' => '奇门 · 先看结论',
    'daliuren' => '大六壬 · 先看结论',
    'taiyi' => '太乙 · 先看结论',
    'jinkou' => '金口诀 · 先看结论',
    'lingqian' => '灵签 · 先看结论',
    _ => '${r.title} · 先看结论',
  };
  return LocalConclusion(
    title: title,
    summary: r.headline.trim().isEmpty ? '本次「${r.title}」结果已出' : r.headline,
    tendency: LocalTendency.steady,
    highlights: tips.take(3).toList(growable: false),
  );
}

LocalConclusion _concludeGeneric(ShushuResult r) {
  final tips = <String>[];
  for (final s in r.sections.take(2)) {
    for (final row in s.rows.take(2)) {
      final text = '${row.label}：${row.value}'.trim();
      if (text.length > 4) tips.add(text);
      if (tips.length >= 3) break;
    }
    if (tips.length >= 3) break;
  }
  while (tips.length < 2) {
    tips.add(r.disclaimer?.split('。').first.trim().isNotEmpty == true
        ? r.disclaimer!.split('。').first.trim()
        : '下面还有更细的说明，可对照自己的情况来看');
  }
  return LocalConclusion(
    summary: r.headline.trim().isEmpty ? '本次「${r.title}」结果已出' : r.headline,
    tendency: LocalTendency.steady,
    highlights: tips.take(3).toList(growable: false),
  );
}

LocalConclusion _concludeTarot(ShushuResult r) {
  final cards = r.cards;
  if (cards.isEmpty) return _concludeGeneric(r);
  final reversed = cards.where((c) => c.reversed).length;
  final upright = cards.length - reversed;
  final first = cards.first;
  final tendency = reversed > upright
      ? LocalTendency.mindful
      : (reversed == 0 ? LocalTendency.auspicious : LocalTendency.steady);
  final tips = <String>[
    for (final c in cards.take(3))
      '${c.position} · ${c.name}${c.reversed ? '（逆位）' : '（正位）'}：'
          '${c.keywords.isEmpty ? '结合问事理解' : c.keywords.take(2).join('、')}',
  ];
  // Prefer meaning rows from sections if present
  for (final s in r.sections) {
    if (!s.title.contains('释义') && !s.title.contains('牌面')) continue;
    tips
      ..clear()
      ..addAll(s.rows.take(3).map((row) => '${row.label}：${row.value}'));
    break;
  }
  return LocalConclusion(
    title: '塔罗 · 先看结论',
    summary:
        '本阵以「${first.name}${first.reversed ? '逆位' : '正位'}」开局，'
        '共 ${cards.length} 张（正位 $upright / 逆位 $reversed）。',
    tendency: tendency,
    highlights: tips.take(3).toList(growable: false),
  );
}

LocalConclusion _concludeLenormand(ShushuResult r) {
  final cards = r.cards;
  if (cards.isEmpty) return _concludeGeneric(r);
  var warn = 0;
  for (final c in cards) {
    if (c.keywords.contains('警示')) warn++;
  }
  final tendency = warn >= (cards.length + 1) ~/ 2
      ? LocalTendency.mindful
      : (warn == 0 ? LocalTendency.auspicious : LocalTendency.steady);
  final tips = <String>[
    for (final c in cards.take(3))
      '${c.position} · ${c.name}'
          '${c.keywords.isEmpty ? '' : '（${c.keywords.first}）'}',
  ];
  for (final s in r.sections) {
    if (s.title.contains('组合')) {
      tips.add(s.rows.isNotEmpty ? '${s.rows.first.label}：${s.rows.first.value}' : '请结合相邻两张牌串句解读');
      break;
    }
  }
  return LocalConclusion(
    title: '雷诺曼 · 先看结论',
    summary: '雷诺曼抽出「${cards.map((c) => c.name).join(' · ')}」，'
        '以相邻牌组合读法为主。',
    tendency: tendency,
    highlights: tips.take(3).toList(growable: false),
  );
}

LocalConclusion _concludeAstrology(ShushuResult r) {
  final tips = <String>[];
  for (final s in r.sections) {
    if (s.title.contains('三核心') || s.title.contains('行星落座')) {
      tips.addAll(s.rows.take(3).map((row) => '${row.label}：${row.value}'));
      break;
    }
  }
  if (tips.isEmpty) tips.addAll(r.sections.firstOrNull?.rows.take(3).map((row) => '${row.label}：${row.value}') ?? const []);
  while (tips.length < 2) tips.add('宫位与星与星的关系，详见下方盘面');
  return LocalConclusion(
    title: '占星 · 先看结论',
    summary: r.headline.trim().isEmpty ? '西洋星盘已排成' : r.headline,
    tendency: LocalTendency.steady,
    highlights: tips.take(3).toList(growable: false),
  );
}

LocalConclusion _concludeXiaoLiuRen(ShushuResult r) {
  final hour = r.sections
      .expand((s) => s.rows)
      .where((row) => row.label.contains('时'))
      .map((row) => row.value)
      .firstOrNull;
  final god = hour ?? r.headline;
  LocalTendency tendency = LocalTendency.steady;
  if (god.contains('速喜') || god.contains('小吉') || god.contains('大安')) {
    tendency = LocalTendency.auspicious;
  } else if (god.contains('赤口') || god.contains('空亡') || god.contains('留连')) {
    tendency = LocalTendency.mindful;
  }
  final tips = r.sections
      .expand((s) => s.rows)
      .take(3)
      .map((row) => '${row.label}：${row.value}')
      .toList(growable: false);
  return LocalConclusion(
    title: '小六壬 · 先看结论',
    summary: r.headline,
    tendency: tendency,
    highlights: tips.isEmpty ? const ['看「时」宫断眼前事，「月」宫是背景，「日」宫是过程'] : tips,
  );
}

LocalConclusion _concludeHexagramLike(ShushuResult r) {
  final tips = <String>[r.headline];
  for (final s in r.sections.take(2)) {
    for (final row in s.rows.take(2)) {
      tips.add('${row.label}：${row.value}');
      if (tips.length >= 3) break;
    }
    if (tips.length >= 3) break;
  }
  return LocalConclusion(
    summary: r.headline,
    tendency: LocalTendency.steady,
    highlights: tips.skip(1).take(3).isEmpty
        ? tips.take(3).toList(growable: false)
        : tips.skip(1).take(3).toList(growable: false),
  );
}

/// 八字盘本地结论（白话强弱提示，不作定论）。
LocalConclusion concludeBazi(BaziChart c) {
  final stem = kHeavenlyStems[fixIndex(c.dayMaster, 10)];
  final strength = c.strengthNote;
  LocalTendency tendency = LocalTendency.steady;
  late final String xiYong;
  if (strength.contains('偏强')) {
    tendency = LocalTendency.mindful;
    xiYong = '代表你的「日主」力量偏强：做事宜多输出、分享与流通，别一味硬撑。';
  } else if (strength.contains('偏弱')) {
    tendency = LocalTendency.mindful;
    xiYong = '代表你的「日主」力量偏弱：宜多休息、多借外力与贵人，别硬扛。';
  } else {
    tendency = LocalTendency.auspicious;
    xiYong = '代表你的「日主」大致平衡：顺着当下节奏微调即可，不必大补大泄。';
  }
  final topEl = c.elementCounts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final strongEl = topEl.isNotEmpty ? topEl.first.key : c.dayMasterElement;
  final weakEl = topEl.isNotEmpty ? topEl.last.key : '土';
  return LocalConclusion(
    title: '八字 · 先看结论',
    summary: '你的日主（代表自己）是$stem，属${c.dayMasterElement}，$strength。',
    tendency: tendency,
    highlights: [
      xiYong,
      '五行里「$strongEl」最旺，「$weakEl」相对弱，日常可顺着旺的发挥、照顾弱的。',
      c.daYunList.isEmpty
          ? '十年运势（大运）见下方列表；先看清自己的底色，再看运势更稳。'
          : '近一段十年运势从「${c.daYunList.first.ganZhi}」起；先看清自己的底色，再看运势更稳。',
    ],
  );
}

/// 紫微盘本地结论（命宫主星白话）。
LocalConclusion concludeZiwei(ZiweiChart chart) {
  Palace? ming;
  for (final p in chart.palaces) {
    if (p.isMingGong || p.name == '命宫') {
      ming = p;
      break;
    }
  }
  final majors = ming?.stars.where((s) => s.type == 'major').toList() ?? const <Star>[];
  final names = majors.map((s) => s.name).toList(growable: false);
  final headline = names.isEmpty
      ? '命宫（代表你自己的那一格）暂时没有主星，可先看对面宫位与相关宫位的星'
      : '命宫主星（代表你气质的核心星）：${names.join('、')}';
  final tips = <String>[
    '本盘五行局是「${chart.wuxingJuName}」；把「命宫」和「身宫」一起看，性格更完整。',
    if (names.isNotEmpty)
      '先看命宫主星的气质，再结合财、官等关键宫位，不要只盯一颗星。'
    else
      '命宫没主星不等于空白，重点看它借来的星、以及对面宫位怎么互动。',
    '十年运（大限）和当年运（流年）会换舞台：底色看原盘，节奏看运势。',
  ];
  return LocalConclusion(
    title: '紫微 · 先看结论',
    summary: headline,
    tendency: LocalTendency.steady,
    highlights: tips,
  );
}


/// 黄历本地结论：从当日宜忌与吉凶评级拼白话总结。
LocalConclusion concludeAlmanac(AlmanacDay day, {String? personalNote}) {
  final yi = day.suitable.take(3).toList(growable: false);
  final ji = day.avoid.take(2).toList(growable: false);
  final rating = day.dayFortune.trim().isNotEmpty
      ? day.dayFortune.trim()
      : day.fortuneSummary.trim();
  LocalTendency tendency = LocalTendency.steady;
  if (day.fortuneScore >= 70 || (rating.contains('吉') && !rating.contains('凶'))) {
    tendency = LocalTendency.auspicious;
  } else if ((day.fortuneScore > 0 && day.fortuneScore < 45) ||
      rating.contains('凶') ||
      rating.contains('冲')) {
    tendency = LocalTendency.mindful;
  }
  final summary = rating.isEmpty
      ? '今日黄历已备好，宜忌如下，可按事项挑选时间。'
      : '今日整体「$rating」：宜${yi.isEmpty ? '从缓' : yi.take(2).join('、')}。';
  final tips = <String>[
    if (yi.isNotEmpty) '宜：${yi.join('、')}',
    if (ji.isNotEmpty) '忌：${ji.join('、')}',
    if (personalNote != null && personalNote.trim().isNotEmpty)
      personalNote.trim()
    else
      '大事可再对照自己的命盘和当天时辰，黄历只作参考，不必死记。',
  ];
  return LocalConclusion(
    title: '黄历 · 先看结论',
    summary: summary,
    tendency: tendency,
    highlights: tips.take(3).toList(growable: false),
  );
}


/// 吠陀盘本地结论。
LocalConclusion concludeVedic({
  required String lagnaName,
  required String moonNakshatraName,
  required int moonPada,
  required String currentDashaLine,
}) {
  return LocalConclusion(
    title: '吠陀 · 先看结论',
    summary: '上升（代表外在取向）在$lagnaName；月亮落在$moonNakshatraName 第 $moonPada 足。',
    tendency: LocalTendency.steady,
    highlights: [
      '当前大运阶段：${currentDashaLine.isEmpty ? '见下方运期列表' : currentDashaLine}',
      '先看上升与月亮，再对照九曜落宫，理解会更稳。',
      '运期（大运）会换节奏，底色看本盘，阶段看当前运。',
    ],
  );
}

/// 灵签本地结论。
LocalConclusion concludeDailyLot({
  required int number,
  required String grade,
  required String tip,
  required String career,
}) {
  LocalTendency tendency = LocalTendency.steady;
  if (grade.contains('上')) tendency = LocalTendency.auspicious;
  if (grade.contains('下')) tendency = LocalTendency.mindful;
  return LocalConclusion(
    title: '灵签 · 先看结论',
    summary: '第 ${number.toString().padLeft(2, '0')} 签 · $grade',
    tendency: tendency,
    highlights: [
      tip.trim().isEmpty ? '签文只作省察，不作决断。' : tip.trim(),
      career.trim().isEmpty ? '可再对照事业、感情、财运、健康四段白话。' : '事业参考：$career',
      '一天一签最稳妥；若再求一签，宜带着具体问题静心再抽。',
    ],
  );
}

/// 紫微卜卦本地结论。
LocalConclusion concludeBuqua({
  required String question,
  required String focusPalaceName,
  required String focusStars,
}) {
  final q = question.trim().isEmpty ? '未写具体问题' : question.trim();
  return LocalConclusion(
    title: '卜卦 · 先看结论',
    summary: '所问：$q',
    tendency: LocalTendency.steady,
    highlights: [
      '用神宫在「$focusPalaceName」，主星：${focusStars.isEmpty ? '空宫，可看对宫' : focusStars}',
      '先看用神宫与对宫、官禄、财帛的关系，再理解事情走向。',
      '下方还有更细的宫位说明，可对照提问来看。',
    ],
  );
}

/// 合盘本地结论（复用已有契合速览字段）。
LocalConclusion concludeHeming({
  required String summaryLine,
  required List<String> highlights,
  required List<String> tips,
}) {
  final merged = <String>[
    ...highlights.where((e) => e.trim().isNotEmpty),
    ...tips.where((e) => e.trim().isNotEmpty),
  ];
  while (merged.length < 2) {
    merged.add('双方盘面已对齐，可先看命宫与夫妻宫是否互补。');
  }
  return LocalConclusion(
    title: '合盘 · 先看结论',
    summary: summaryLine.trim().isEmpty ? '双方命盘已排出，下面是契合速览。' : summaryLine.trim(),
    tendency: tips.isNotEmpty ? LocalTendency.mindful : LocalTendency.steady,
    highlights: merged.take(3).toList(growable: false),
  );
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull {
    final it = iterator;
    if (!it.moveNext()) return null;
    return it.current;
  }
}
