/// 盲派反查时辰 —— 已知出生年月日与人生大事年份，反推未知时辰。
///
/// 口径与网页端 `lib/bazi/reverse.ts` 一致（用户要求同步策略）：
///   1. 对十二时辰各排一张完整命盘（四柱、十神、藏干、大运、强弱）；
///   2. 对每件大事（婚、添丁、财、灾、迁……），检查该事件年份的流年干支
///      与候选命盘的作用关系：配偶星到位、婚姻宫合动、财星当值、比劫夺财、
///      天克地冲、驿马发动、子女宫引动……命中记分并给白话理由；
///   3. 按总分排序，得分最高的时辰即与人生轨迹最贴合的那个。
///
/// 体征（脸型、睡姿、旋纹、小指、手足）只做同分时的参考，不参与主排序——
/// 这些对应关系来自民间说法，没有统一权威口径。
library;

import '../iztro/constants.dart'
    show kEarthlyBranches, kHeavenlyStems, fixIndex;
import '../lunar_bridge.dart';
import '../types.dart';
import 'bazi_engine.dart';

/// 事件类型
enum ReverseEventType {
  marry('结婚/确立关系'),
  child('添丁/子女出生'),
  wealthGain('明显进财'),
  promote('升职/事业跃迁'),
  wealthLoss('大额支出/损失'),
  disaster('健康事件（就医/手术）'),
  move('搬家/置业/迁居'),
  study('升学/考试/毕业'),
  careerChange('转行/创业/换赛道'),
  marryBreak('分手/离婚/解除关系'),
  bereave('至亲健康事件/离别'),
  custom('自定义事件');

  const ReverseEventType(this.label);
  final String label;

  static ReverseEventType byName(String name) => ReverseEventType.values
      .firstWhere((e) => e.name == name, orElse: () => ReverseEventType.marry);
}

/// 一件人生大事
class ReverseEvent {
  const ReverseEvent({
    required this.year,
    required this.type,
    this.label,
    this.bad = false,
  });

  final int year;
  final ReverseEventType type;

  /// 自定义事件的描述（≤40 字）
  final String? label;

  /// 自定义事件：true = 受阻，false = 利好
  final bool bad;
}

class ReverseHit {
  const ReverseHit({
    required this.year,
    required this.type,
    required this.detail,
    required this.score,
  });

  final int year;
  final ReverseEventType type;
  final String detail;
  final double score;
}

class ReverseCandidate {
  const ReverseCandidate({
    required this.hourBranch,
    required this.hourName,
    required this.clock,
    required this.score,
    required this.clueScore,
    required this.matched,
    required this.contrary,
    required this.totalEvents,
    required this.chart,
    required this.hits,
    required this.missed,
  });

  final int hourBranch;
  final String hourName;
  final String clock;

  /// 大事应期得分（主排序依据）
  final double score;

  /// 体征辅助分（只作同分参考）
  final double clueScore;

  /// 大事正向吻合数
  final int matched;

  /// 明确反证/冲突数
  final int contrary;
  final int totalEvents;
  final BaziChart chart;
  final List<ReverseHit> hits;
  final List<int> missed;
}

/// 体征选项（与网页端 REVERSE_CLUE_OPTIONS 同）
const Map<String, List<(String, String)>> reverseClueOptions = {
  'face': [('round', '圆润 / 偏圆'), ('square', '方正 / 棱角明显'), ('long', '偏长 / 上宽下窄')],
  'sleep': [('supine', '仰睡为主'), ('side', '侧睡为主'), ('prone', '趴睡为主')],
  'whorl': [
    ('center', '正中单旋'),
    ('slight', '正中微偏'),
    ('off', '明显偏斜'),
    ('double', '双旋 / 多旋'),
  ],
  'pinky': [('long', '长过无名指横纹'), ('even', '与横纹平齐'), ('short', '短于横纹')],
  'siblings': [('many', '手足较多（4+）'), ('few', '手足 2–3 人'), ('only', '独生 / 手足很少')],
};

const Map<String, String> reverseClueTitle = {
  'face': '脸型',
  'sleep': '睡姿',
  'whorl': '头顶旋纹',
  'pinky': '小指长短',
  'siblings': '手足人数',
};

/// 十二时辰 → 三组（四正 / 四生 / 四库），体征初筛用
const List<List<int>> _branchGroups = [
  [0, 6, 3, 9], // 子午卯酉
  [2, 8, 5, 11], // 寅申巳亥
  [4, 10, 1, 7], // 辰戌丑未
];

const Map<String, Map<String, int>> _clueGroup = {
  'face': {'round': 0, 'square': 1, 'long': 2},
  'sleep': {'supine': 0, 'side': 1, 'prone': 2},
  'whorl': {'center': 0, 'slight': 1, 'off': 2, 'double': 2},
  'pinky': {'long': 0, 'even': 1, 'short': 2},
  'siblings': {'many': 0, 'few': 1, 'only': 2},
};

const List<(int, int)> _liuhePairs = [(0, 1), (2, 11), (3, 10), (4, 9), (5, 8), (6, 7)];
const List<(int, int)> _chongPairs = [(0, 6), (1, 7), (2, 8), (3, 9), (4, 10), (5, 11)];
const List<List<int>> _sanheGroups = [
  [8, 0, 4],
  [2, 6, 10],
  [5, 9, 1],
  [11, 3, 7],
];

/// 驿马：申子辰→寅，寅午戌→申，巳酉丑→亥，亥卯未→巳
int _maOf(int branch) {
  for (final g in _sanheGroups) {
    if (g.contains(branch)) {
      if (g[0] == 8) return 2;
      if (g[0] == 2) return 8;
      if (g[0] == 5) return 11;
      return 5;
    }
  }
  return -1;
}

bool _liuhe(int a, int b) =>
    _liuhePairs.any((p) => (p.$1 == a && p.$2 == b) || (p.$1 == b && p.$2 == a));

bool _chong(int a, int b) =>
    _chongPairs.any((p) => (p.$1 == a && p.$2 == b) || (p.$1 == b && p.$2 == a));

bool _sanhe(int a, int b) => _sanheGroups.any((g) => g.contains(a) && g.contains(b));

/// 公历年份 → 干支（公元 4 年 = 甲子）
(int, int) _yearGanZhi(int year) {
  final i = ((year - 4) % 60 + 60) % 60;
  return (i % 10, i % 12);
}

String _stem(int i) => kHeavenlyStems[fixIndex(i, 10)];
String _branch(int i) => kEarthlyBranches[fixIndex(i)];

/// 流年天干对日主的十神
String _shenOf(int dayStem, int gan) => tenGodOf(dayStem, gan).label;

/// 流年地支藏干对日主的十神
List<String> _hideShenOf(int dayStem, int branch) =>
    [for (final h in kHiddenStems[fixIndex(branch)]) _shenOf(dayStem, h)];

/// 原局所有十神（不含日柱自身），供「有财/无财、有官杀/无官杀」判断
Set<String> _allShenOf(BaziChart c) {
  final set = <String>{};
  for (final p in [c.year, c.month, c.hour]) {
    set.add(p.tenGod.label);
    for (final t in p.hiddenTenGods) {
      set.add(t.label);
    }
  }
  for (final t in c.day.hiddenTenGods) {
    set.add(t.label);
  }
  return set;
}

/// 盲派子女星取法（段建业《盲派八字命理口诀》子女篇）
({List<String> stars, String basis}) _childStarsFor(BaziChart c, bool male) {
  final shen = _allShenOf(c);
  bool has(List<String> names) => names.any(shen.contains);
  if (male) {
    if (has(['正财', '偏财'])) {
      return (stars: ['正官', '七杀'], basis: '男命有财星，按盲派口诀以官杀为子女星');
    }
    if (has(['食神', '伤官'])) {
      return (stars: ['食神', '伤官'], basis: '男命无财星，按盲派口诀以食伤为子女星');
    }
    return (stars: const [], basis: '男命财、官杀、食伤均不显，以时柱子女宫为主');
  }
  if (has(['食神', '伤官'])) {
    return (stars: ['食神', '伤官'], basis: '女命以食伤为子女星');
  }
  if (has(['正财', '偏财'])) {
    return (stars: ['正财', '偏财'], basis: '女命无食伤，按盲派口诀以财星为子女星');
  }
  return (stars: const [], basis: '女命食伤、财星均不显，以时柱子女宫为主');
}

/// 强弱分（同党占比 ×100），与 BaziEngine 的口径一致
double _strengthScore(BaziChart c) {
  final me = elementOfStem(c.dayMaster);
  final ally = {kElements[me], kElements[(me + 4) % 5]};
  var allyScore = 0.0;
  var total = 0.0;
  c.elementCounts.forEach((k, v) {
    total += v;
    if (ally.contains(k)) allyScore += v;
  });
  return total == 0 ? 0 : allyScore / total * 100;
}

/// 大运：事件年份落在哪一步
DaYun? _dayunFor(BaziChart c, int year) {
  final birthYear = c.birthInfo.year;
  for (final d in c.daYunList) {
    final start = birthYear + d.startAge - 1;
    final end = birthYear + d.endAge - 1;
    if (year >= start && year <= end) return d;
  }
  return null;
}

/// 自定义事件关键词 → 归类；null = 走通用「以事定时」规则
({ReverseEventType? type, bool marryBreakSpecial}) _mapCustomType(
  String label,
  bool bad,
) {
  bool m(RegExp r) => r.hasMatch(label);
  if (m(RegExp(r'分手|离婚|失恋|分居|劈腿|退婚|解除|断联'))) {
    return (type: null, marryBreakSpecial: true);
  }
  if (!bad && m(RegExp(r'婚|恋|表白|订婚|领证|在一起|对象|感情'))) {
    return (type: ReverseEventType.marry, marryBreakSpecial: false);
  }
  if (!bad && m(RegExp(r'生|添丁|孕|产|孩子|小孩|儿子|女儿'))) {
    return (type: ReverseEventType.child, marryBreakSpecial: false);
  }
  if (m(RegExp(r'破财|亏损|亏|欠债|赔|负债|破产|被盗|被偷'))) {
    return (type: ReverseEventType.wealthLoss, marryBreakSpecial: false);
  }
  if (m(RegExp(r'财|钱|赚|生意|进账|收入|奖金|盈利|分红|开店|开业|开张'))) {
    return (
      type: bad ? ReverseEventType.wealthLoss : ReverseEventType.wealthGain,
      marryBreakSpecial: false,
    );
  }
  if (m(RegExp(r'病|手术|伤|住院|车祸|事故|确诊|摔'))) {
    return (type: ReverseEventType.disaster, marryBreakSpecial: false);
  }
  if (m(RegExp(r'搬|迁|买房|置业|乔迁|移居|装修|换房'))) {
    return (type: ReverseEventType.move, marryBreakSpecial: false);
  }
  if (!bad && m(RegExp(r'升|晋升|上岸|考上|录取|考过|通过|毕业|转正|编制|入职'))) {
    return (type: ReverseEventType.promote, marryBreakSpecial: false);
  }
  return (type: null, marryBreakSpecial: false);
}

/// 通用「以事定时」
ReverseHit? _scoreGeneric(BaziChart c, int year, bool bad, String label) {
  final dayStem = c.dayMaster;
  final dayZhi = c.day.branch;
  final (lyGan, lyZhi) = _yearGanZhi(year);
  final lyGanShen = _shenOf(dayStem, lyGan);
  final parts = <String>[];
  var score = 0.0;

  final ganKe = _controls(lyGan, dayStem);
  if (!bad) {
    if (_liuhe(dayZhi, lyZhi)) {
      score += 2;
      parts.add('流年支${_branch(lyZhi)}六合日支${_branch(dayZhi)}，岁运合动、喜事之象');
    } else if (_sanhe(dayZhi, lyZhi)) {
      score += 1;
      parts.add('流年支${_branch(lyZhi)}三合日支${_branch(dayZhi)}，岁运会局');
    }
    if (lyGanShen == '正官' || lyGanShen == '正印' || lyGanShen == '食神') {
      score += 1;
      parts.add('流年天干${_stem(lyGan)}为$lyGanShen，主顺遂有名');
    }
    if (_chong(dayZhi, lyZhi) && ganKe) {
      score -= 1;
      parts.add('流年${_stem(lyGan)}${_branch(lyZhi)}天克地冲日柱，顺中藏阻');
    }
  } else {
    if (_chong(dayZhi, lyZhi)) {
      score += 2;
      parts.add('流年支${_branch(lyZhi)}冲日支${_branch(dayZhi)}，岁运冲动、变动之象');
    }
    if (ganKe) {
      score += 1;
      parts.add('流年天干${_stem(lyGan)}克日干${_stem(dayStem)}，压力临身');
    }
    if (lyGanShen == '七杀' || lyGanShen == '劫财') {
      score += 1;
      parts.add('流年天干${_stem(lyGan)}为$lyGanShen，传统口诀视为阻逆之星');
    }
    if (_liuhe(dayZhi, lyZhi)) {
      score -= 1;
      parts.add('流年支${_branch(lyZhi)}合日支${_branch(dayZhi)}，阻中有缓');
    }
  }
  if (parts.isEmpty) return null;
  return ReverseHit(
    year: year,
    type: ReverseEventType.custom,
    detail: '自定义事件「$label」（$year）：${parts.join('；')}',
    score: score,
  );
}

/// 流年天干是否克日干（五行相克）
bool _controls(int gan, int dayStem) =>
    (elementOfStem(gan) + 2) % 5 == elementOfStem(dayStem);

/// 内置事件评分
({double score, List<String> parts})? _scoreBuiltin(
  BaziChart c,
  bool male,
  ReverseEventType type,
  int year,
) {
  final dayStem = c.dayMaster;
  final dayZhi = c.day.branch;
  final hourZhi = c.hour.branch;
  final strength = _strengthScore(c);
  final (lyGan, lyZhi) = _yearGanZhi(year);
  final lyGanShen = _shenOf(dayStem, lyGan);
  final lyHideShen = _hideShenOf(dayStem, lyZhi);
  final parts = <String>[];
  var score = 0.0;

  List<String> spouseStars() => male ? ['正财', '偏财'] : ['正官', '七杀'];

  switch (type) {
    case ReverseEventType.marry: {
      final stars = spouseStars();
      if (stars.contains(lyGanShen)) {
        score += 3;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，配偶星透干到位');
      }
      final hide = lyHideShen.where(stars.contains).toList();
      if (hide.isNotEmpty) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}藏干见${hide.join('、')}，配偶星暗动');
      }
      if (_liuhe(dayZhi, lyZhi)) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}与日支${_branch(dayZhi)}六合，婚姻宫合动');
      } else if (_sanhe(dayZhi, lyZhi)) {
        score += 1;
        parts.add('流年支${_branch(lyZhi)}与日支${_branch(dayZhi)}三合，婚姻宫会局');
      }
      if (_chong(dayZhi, lyZhi)) {
        score -= 2;
        parts.add('流年支${_branch(lyZhi)}冲日支${_branch(dayZhi)}，婚姻宫逢冲（传统口诀）');
      }
      break;
    }
    case ReverseEventType.child: {
      final cs = _childStarsFor(c, male);
      if (cs.stars.isNotEmpty) {
        if (cs.stars.contains(lyGanShen)) {
          score += 3;
          parts.add('${cs.basis}；流年天干${_stem(lyGan)}为$lyGanShen，子女星透干');
        }
        final hide = lyHideShen.where(cs.stars.contains).toList();
        if (hide.isNotEmpty) {
          score += 2;
          parts.add('${cs.basis}；流年支${_branch(lyZhi)}藏干见${hide.join('、')}，子女星入支');
        }
      } else {
        parts.add(cs.basis);
      }
      if (_liuhe(hourZhi, lyZhi) || _chong(hourZhi, lyZhi)) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}与'
            '${_liuhe(hourZhi, lyZhi) ? '合' : '冲'}时支${_branch(hourZhi)}，子女宫发动');
      }
      break;
    }
    case ReverseEventType.wealthGain: {
      const stars = ['正财', '偏财'];
      if (stars.contains(lyGanShen)) {
        score += 3;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，财星到位');
      }
      final hide = lyHideShen.where(stars.contains).toList();
      if (hide.isNotEmpty) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}藏干见${hide.join('、')}');
      }
      if (strength >= 50) {
        parts.add('身强可任财，传统口诀视为利于求财的年份（娱乐参考）');
      } else {
        score -= 1;
        parts.add('按传统口诀身弱不易任财（仅供娱乐）');
      }
      break;
    }
    case ReverseEventType.promote: {
      const stars = ['正官', '七杀', '正印', '偏印'];
      if (stars.contains(lyGanShen)) {
        score += 3;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，官印主名声地位');
      }
      final hide = lyHideShen.where(stars.contains).toList();
      if (hide.isNotEmpty) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}藏干见${hide.join('、')}');
      }
      if (_liuhe(dayZhi, lyZhi)) {
        score += 1;
        parts.add('流年支${_branch(lyZhi)}合日支${_branch(dayZhi)}，自身得力');
      }
      break;
    }
    case ReverseEventType.wealthLoss: {
      const stars = ['比肩', '劫财'];
      if (stars.contains(lyGanShen)) {
        score += 3;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，比劫夺财（传统口诀）');
      }
      final hide = lyHideShen.where(stars.contains).toList();
      if (hide.isNotEmpty) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}藏干见${hide.join('、')}，劫财伏支');
      }
      break;
    }
    case ReverseEventType.disaster: {
      final ganKe = _controls(lyGan, dayStem);
      if (_chong(dayZhi, lyZhi) && ganKe) {
        score += 3;
        parts.add('流年${_stem(lyGan)}${_branch(lyZhi)}与日柱天克地冲，'
            '岁运交战（传统口诀视为变动信号）');
      } else if (_chong(dayZhi, lyZhi)) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}冲日支${_branch(dayZhi)}，日柱逢冲（传统口诀）');
      }
      if (lyGanShen == '七杀' && strength < 50) {
        score += 2;
        parts.add('七杀透干而身弱（传统口诀）');
      }
      break;
    }
    case ReverseEventType.move: {
      final horse = _maOf(dayZhi);
      if (horse == lyZhi) {
        score += 3;
        parts.add('流年支${_branch(lyZhi)}正是日支${_branch(dayZhi)}的驿马，迁动之星当值');
      }
      if (_liuhe(hourZhi, lyZhi) || _chong(hourZhi, lyZhi)) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}${_liuhe(hourZhi, lyZhi) ? '合' : '冲'}'
            '时支${_branch(hourZhi)}，门户之位发动');
      }
      break;
    }
    case ReverseEventType.study: {
      const stars = ['正印', '偏印', '正官', '七杀'];
      if (stars.contains(lyGanShen)) {
        score += 3;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，印星/官星主学业与资格');
      }
      final hide = lyHideShen.where(stars.contains).toList();
      if (hide.isNotEmpty) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}藏干见${hide.join('、')}，文书与考试之象');
      }
      if (_liuhe(c.month.branch, lyZhi)) {
        score += 1;
        parts.add('流年支${_branch(lyZhi)}合月支${_branch(c.month.branch)}，学业环境有联动');
      }
      break;
    }
    case ReverseEventType.careerChange: {
      const stars = ['正官', '七杀', '正财', '偏财'];
      if (stars.contains(lyGanShen)) {
        score += 3;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，事业/财星引动换赛道');
      }
      final hide = lyHideShen.where(stars.contains).toList();
      if (hide.isNotEmpty) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}藏干见${hide.join('、')}，转岗或创业之象');
      }
      if (_chong(c.month.branch, lyZhi) || _liuhe(c.month.branch, lyZhi)) {
        score += 1;
        parts.add('流年支${_branch(lyZhi)}${_chong(c.month.branch, lyZhi) ? '冲' : '合'}'
            '月支，工作环境起变化');
      }
      break;
    }
    case ReverseEventType.marryBreak: {
      final stars = spouseStars();
      if (stars.contains(lyGanShen)) {
        score += 2;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，配偶星被引动');
      }
      if (_chong(dayZhi, lyZhi)) {
        score += 3;
        parts.add('流年支${_branch(lyZhi)}冲日支${_branch(dayZhi)}，婚姻宫逢冲，关系易生变');
      }
      if (lyGanShen == '伤官' || lyGanShen == '劫财') {
        score += 1;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，传统口诀视为关系波动之星');
      }
      if (_liuhe(dayZhi, lyZhi)) {
        score -= 1;
        parts.add('流年支${_branch(lyZhi)}合日支${_branch(dayZhi)}，变动中仍有牵绊');
      }
      break;
    }
    case ReverseEventType.bereave: {
      const stars = ['正印', '偏印', '正财', '偏财'];
      if (stars.contains(lyGanShen)) {
        score += 1;
        parts.add('流年天干${_stem(lyGan)}为$lyGanShen，亲星被引动');
      }
      if (_chong(c.year.branch, lyZhi)) {
        score += 2;
        parts.add('流年支${_branch(lyZhi)}冲年支${_branch(c.year.branch)}，年宫/长辈宫受动');
      }
      if (_chong(c.month.branch, lyZhi)) {
        score += 1;
        parts.add('流年支${_branch(lyZhi)}冲月支，家庭宫位有变动');
      }
      break;
    }
    case ReverseEventType.custom:
      return null;
  }

  // 大运是十年背景，流年是应期；只有大运与关键宫位发生合冲时才加分
  final keyBranch = switch (type) {
    ReverseEventType.child => hourZhi,
    ReverseEventType.study || ReverseEventType.bereave => c.year.branch,
    ReverseEventType.careerChange || ReverseEventType.move => c.month.branch,
    _ => dayZhi,
  };
  final dayun = _dayunFor(c, year);
  if (dayun != null) {
    final dyZhi = dayun.branch;
    final dy = '${_stem(dayun.stem)}${_branch(dyZhi)}';
    if (_liuhe(keyBranch, dyZhi) || _sanhe(keyBranch, dyZhi)) {
      score += 0.7;
      parts.add('事件落在大运$dy，与${_branch(keyBranch)}宫会合，岁运有承接');
    } else if (_chong(keyBranch, dyZhi)) {
      score += 0.4;
      parts.add('事件落在大运$dy，与${_branch(keyBranch)}宫相冲，岁运推动变化');
    }
  }

  if (parts.isEmpty) return null;
  return (score: score, parts: parts);
}

ReverseHit? _scoreEvent(BaziChart c, bool male, ReverseEvent ev) {
  if (ev.type == ReverseEventType.custom) {
    final label = (ev.label ?? '').trim().isEmpty ? '自定义事件' : ev.label!.trim();
    final mapped = _mapCustomType(label, ev.bad);
    if (mapped.marryBreakSpecial) {
      final dayZhi = c.day.branch;
      final (lyGan, lyZhi) = _yearGanZhi(ev.year);
      final parts = <String>[];
      var sc = 0.0;
      if (_chong(dayZhi, lyZhi)) {
        sc += 3;
        parts.add('流年支${_branch(lyZhi)}冲日支${_branch(dayZhi)}，婚姻宫逢冲，感情生变之象');
      }
      final shen = _shenOf(c.dayMaster, lyGan);
      if (shen == '七杀' || shen == '劫财') {
        sc += 1;
        parts.add('流年天干${_stem(lyGan)}为$shen，情绪波动之星');
      }
      if (_liuhe(dayZhi, lyZhi)) {
        sc -= 1;
        parts.add('流年支${_branch(lyZhi)}合日支${_branch(dayZhi)}，旧情难断、藕断丝连');
      }
      if (parts.isEmpty) return null;
      return ReverseHit(
        year: ev.year,
        type: ReverseEventType.custom,
        detail: '自定义事件「$label」（${ev.year}）：${parts.join('；')}',
        score: sc,
      );
    }
    if (mapped.type != null) {
      final r = _scoreBuiltin(c, male, mapped.type!, ev.year);
      if (r == null || r.parts.isEmpty) return null;
      return ReverseHit(
        year: ev.year,
        type: ReverseEventType.custom,
        score: r.score,
        detail: '自定义事件「$label」（${ev.year}）· 按「${mapped.type!.label}」归类：'
            '${r.parts.join('；')}',
      );
    }
    return _scoreGeneric(c, ev.year, ev.bad, label);
  }

  final r = _scoreBuiltin(c, male, ev.type, ev.year);
  if (r == null || r.parts.isEmpty) return null;
  return ReverseHit(
    year: ev.year,
    type: ev.type,
    detail: '${ev.type.label}（${ev.year}）：${r.parts.join('；')}',
    score: r.score,
  );
}

/// 体征辅助：命中 +0.5，封顶 1.5；不扣分
double _clueBonus(int branch, Map<String, String> clues) {
  if (clues.isEmpty) return 0;
  var group = -1;
  for (var i = 0; i < _branchGroups.length; i++) {
    if (_branchGroups[i].contains(branch)) {
      group = i;
      break;
    }
  }
  if (group < 0) return 0;
  var score = 0.0;
  for (final entry in clues.entries) {
    final map = _clueGroup[entry.key];
    if (map == null) continue;
    if (map[entry.value] == group) score += 0.5;
  }
  return _round1(score > 1.5 ? 1.5 : score);
}

double _round1(double v) => (v * 10).round() / 10;

const List<(int, String, String)> _hourTable = [
  (0, '子时', '23:00–01:00'),
  (1, '丑时', '01:00–03:00'),
  (2, '寅时', '03:00–05:00'),
  (3, '卯时', '05:00–07:00'),
  (4, '辰时', '07:00–09:00'),
  (5, '巳时', '09:00–11:00'),
  (6, '午时', '11:00–13:00'),
  (7, '未时', '13:00–15:00'),
  (8, '申时', '15:00–17:00'),
  (9, '酉时', '17:00–19:00'),
  (10, '戌时', '19:00–21:00'),
  (11, '亥时', '21:00–23:00'),
];

/// 反推时辰：十二个候选各排一张盘，按大事应期得分排序。
List<ReverseCandidate> reverseHour({
  required int year,
  required int month,
  required int day,
  required String gender,
  required LunarBridge lunar,
  required List<ReverseEvent> events,
  Map<String, String> clues = const {},
  DateTime? now,
}) {
  final male = gender == 'male';
  final out = <ReverseCandidate>[];
  for (final (hb, name, clock) in _hourTable) {
    final chart = BaziEngine.build(
      BirthInfo(year: year, month: month, day: day, hour: hb, gender: gender),
      lunar: lunar,
      now: now ?? DateTime.now(),
    );

    var eventScore = 0.0;
    final hits = <ReverseHit>[];
    final missed = <int>[];
    for (final ev in events) {
      final hit = _scoreEvent(chart, male, ev);
      if (hit != null) {
        eventScore += hit.score;
        hits.add(hit);
      } else {
        eventScore -= 0.2;
        missed.add(ev.year);
      }
    }

    out.add(ReverseCandidate(
      hourBranch: hb,
      hourName: name,
      clock: clock,
      score: _round1(eventScore),
      clueScore: _clueBonus(hb, clues),
      matched: hits.where((h) => h.score > 0).length,
      contrary: hits.where((h) => h.score < 0).length,
      totalEvents: events.length,
      chart: chart,
      hits: hits,
      missed: missed,
    ));
  }

  out.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return b.clueScore.compareTo(a.clueScore);
  });
  return out;
}
