/// 综合页「人生五问」的本地推导引擎。
///
/// 五问原先在网页端只是五张「筹备中」空卡片。这里把它们做成**可算、可解释**
/// 的本地报告：每一条结论都带证据（哪一宫、哪颗星、亮度、四化），
/// 不联网也能出结果，AI 只做二次深读。
///
/// 规则口径（均为通行文献的可编程复述，非预测）：
/// - 三方四正：本宫 + 三合两宫 + 对宫；影响力 本宫 1.0 > 对宫 0.5 > 三方 0.3
///   （《命理智慧书》「本宫吉谓由内自强，对宫吉为迎面春风，合宫吉为左右逢源」）。
/// - 庙旺利陷七级乘子：庙 1.3 / 旺 1.15 / 得 1.0 / 利 0.9 / 平 0.8 / 不 0.65 / 陷 0.5。
/// - 六吉成对才成气候，单见力量有限；六煞得庙旺主星驾驭可化为冲劲。
/// - 四维体检：健康看疾厄（辅福德、父母），关系看夫妻（辅财帛、福德、子女），
///   事业看官禄（辅命、财帛），财务看财帛×福德×田宅（收入—调度—留存三段式）。
/// - 关系窗口：大限闸门 → 大限夫妻宫吉化 → 流年层加分，北斗应前五年、南斗应后五年。
/// - 旺运方位：八宅命卦（立春分年、余 0 作 9、余 5 男寄坤女寄艮）+ 八字用神；
///   床位以命卦为主，书桌/出差以用神为主（两者冲突时按场景分工，不强行统一）。
library;

import 'bazi/bazi_engine.dart';
import 'iztro/constants.dart';
import 'iztro/mutagen.dart';
import 'types.dart';

// ===========================================================================
// 一、报告模型
// ===========================================================================

enum SynthKind { talent, checkup, encounters, theatre, atlas }

extension SynthKindX on SynthKind {
  /// 路由短名
  String get slug => switch (this) {
        SynthKind.talent => 'talent',
        SynthKind.checkup => 'checkup',
        SynthKind.encounters => 'encounters',
        SynthKind.theatre => 'theatre',
        SynthKind.atlas => 'atlas',
      };

  String get label => switch (this) {
        SynthKind.talent => '天赋脑图',
        SynthKind.checkup => '命理体检',
        SynthKind.encounters => '命定三人',
        SynthKind.theatre => '前世剧场',
        SynthKind.atlas => '旺运地图',
      };

  String get en => switch (this) {
        SynthKind.talent => 'TALENT MAP',
        SynthKind.checkup => 'LIFE CHECKUP',
        SynthKind.encounters => 'THREE ENCOUNTERS',
        SynthKind.theatre => 'PAST-LIFE THEATRE',
        SynthKind.atlas => 'FORTUNE ATLAS',
      };

  static SynthKind? fromSlug(String s) {
    for (final k in SynthKind.values) {
      if (k.slug == s) return k;
    }
    return null;
  }
}

/// 一根能力/维度条。
class SynthFacet {
  const SynthFacet({
    required this.label,
    required this.en,
    required this.score,
    required this.grade,
    required this.evidence,
    this.note,
  });

  final String label;
  final String en;

  /// 0-100（同一份报告内相对可比，不是绝对量表）
  final int score;

  /// 上/中上/中/偏弱 之类
  final String grade;

  /// 证据：哪一宫、哪颗星、什么亮度
  final String evidence;

  final String? note;
}

/// 一幕 / 一个窗口 / 一个阶段。
class SynthChapter {
  const SynthChapter({
    required this.no,
    required this.range,
    required this.title,
    required this.body,
    required this.weight,
    this.tags = const [],
  });

  final String no;

  /// 年龄区间或「第一幕」
  final String range;
  final String title;
  final String body;

  /// 0-100，用于渲染强弱
  final int weight;
  final List<String> tags;
}

/// 纯文本段落。
class SynthBlock {
  const SynthBlock({required this.title, required this.body});
  final String title;
  final String body;
}

/// 方位格（旺运地图）。
class SynthDirection {
  const SynthDirection({
    required this.gua,
    required this.dir,
    required this.star,
    required this.auspicious,
    required this.score,
    required this.usage,
  });

  final String gua;
  final String dir;

  /// 生气 / 天医 / 延年 / 伏位 / 绝命 / 五鬼 / 六煞 / 祸害
  final String star;
  final bool auspicious;
  final int score;

  /// 这一格该怎么用（床头、书桌、办公、厕所…）
  final String usage;

  /// 洛书位置（行, 列），南在上
  ({int row, int col}) get cell => switch (gua) {
        '巽' => (row: 0, col: 0),
        '离' => (row: 0, col: 1),
        '坤' => (row: 0, col: 2),
        '震' => (row: 1, col: 0),
        '兑' => (row: 1, col: 2),
        '艮' => (row: 2, col: 0),
        '坎' => (row: 2, col: 1),
        '乾' => (row: 2, col: 2),
        _ => (row: 1, col: 1),
      };
}

/// 一份完整报告。
class SynthesisReport {
  const SynthesisReport({
    required this.kind,
    required this.kicker,
    required this.title,
    required this.headline,
    required this.summary,
    this.facets = const [],
    this.chapters = const [],
    this.blocks = const [],
    this.directions = const [],
    this.flags = const [],
    this.basis = const [],
    required this.caveat,
    this.aside,
  });

  final SynthKind kind;
  final String kicker;
  final String title;
  final String headline;
  final String summary;
  final List<SynthFacet> facets;
  final List<SynthChapter> chapters;
  final List<SynthBlock> blocks;
  final List<SynthDirection> directions;

  /// 需要留意的事项（不是吉凶判定，是提醒清单）
  final List<String> flags;

  /// 规则依据
  final List<String> basis;
  final String caveat;
  final String? aside;
}

// ===========================================================================
// 二、常量表
// ===========================================================================

/// 十四主星的天赋映射：五行 / 化气 / 能力 / 适配场景 / 能力簇。
const Map<String, ({String element, String qi, String ability, String scene, String cluster})>
    kStarTalent = {
  '紫微': (element: '土', qi: '尊', ability: '统筹与定调，习惯站在主导位置', scene: '平台、组织、需要拍板的岗位', cluster: '领导统筹'),
  '天机': (element: '木', qi: '善', ability: '推演与机变，善把复杂问题拆开', scene: '参谋、技术、咨询、流程设计', cluster: '谋略策划'),
  '太阳': (element: '火', qi: '贵', ability: '外显与照应，愿意把事摆到台面上', scene: '媒体、公职、教育、对外窗口', cluster: '表达沟通'),
  '武曲': (element: '金', qi: '财', ability: '执行与算账，认结果不认情绪', scene: '金融、实业、需要落地的项目', cluster: '执行落地'),
  '天同': (element: '水', qi: '福', ability: '协调与服务，能让场面松弛下来', scene: '服务、生活产业、团队润滑', cluster: '服务共情'),
  '廉贞': (element: '火', qi: '囚', ability: '专精与原则，对细节有洁癖', scene: '艺术、法务、技术专精', cluster: '审美才艺'),
  '天府': (element: '土', qi: '库', ability: '管理与守成，善把资源存住', scene: '运营、财务、行政管理', cluster: '领导统筹'),
  '太阴': (element: '水', qi: '富', ability: '积累与细算，擅长长期主义', scene: '财务、规划、不动产', cluster: '谋略策划'),
  '贪狼': (element: '木', qi: '桃花', ability: '交际与多线经营，学什么都快', scene: '销售、娱乐、多元副业', cluster: '表达沟通'),
  '巨门': (element: '水', qi: '暗', ability: '辨析与追问，靠口才与钻研吃饭', scene: '律师、教师、传媒、研究', cluster: '谋略策划'),
  '天相': (element: '水', qi: '印', ability: '辅佐与守规，能把流程做顺', scene: '行政、法务、幕僚', cluster: '服务共情'),
  '天梁': (element: '土', qi: '荫', ability: '庇荫与把关，天然带长辈感', scene: '医疗、法律、顾问', cluster: '服务共情'),
  '七杀': (element: '金', qi: '肃杀', ability: '开创与决断，敢在没路的地方走', scene: '创业、军警、工程', cluster: '执行落地'),
  '破军': (element: '水', qi: '耗', ability: '破旧立新，擅长把盘子推翻重做', scene: '创新、技术、外贸', cluster: '执行落地'),
};

/// 六吉 / 六煞
const Set<String> kSixLucky = {'左辅', '右弼', '文昌', '文曲', '天魁', '天钺'};
const Set<String> kSixSha = {'擎羊', '陀罗', '火星', '铃星', '地空', '地劫'};

/// 成对吉星（成对才成气候）
const List<List<String>> kLuckyPairs = [
  ['左辅', '右弼'],
  ['文昌', '文曲'],
  ['天魁', '天钺'],
];

/// 亮度乘子
const Map<String, double> kBrightMul = {
  '庙': 1.30,
  '旺': 1.15,
  '得': 1.00,
  '利': 0.90,
  '平': 0.80,
  '不': 0.65,
  '陷': 0.50,
};

/// 八宅大游年歌（自本卦之后按 坎→艮→震→巽→离→坤→兑→乾 循环）
const List<String> kGuaCycle = ['坎', '艮', '震', '巽', '离', '坤', '兑', '乾'];

const Map<String, String> kDaYouNianSong = {
  '乾': '六天五祸绝延生',
  '坎': '五天生延绝祸六',
  '艮': '六绝祸生延天五',
  '震': '延生祸绝五天六',
  '巽': '天五六祸生绝延',
  '离': '六五绝延祸生天',
  '坤': '天延绝生祸五六',
  '兑': '生祸延绝六五天',
};

const Map<String, ({String star, bool good})> kYunNianCode = {
  '生': (star: '生气', good: true),
  '天': (star: '天医', good: true),
  '延': (star: '延年', good: true),
  '伏': (star: '伏位', good: true),
  '绝': (star: '绝命', good: false),
  '五': (star: '五鬼', good: false),
  '六': (star: '六煞', good: false),
  '祸': (star: '祸害', good: false),
};

const Map<String, String> kGuaDir = {
  '坎': '北',
  '艮': '东北',
  '震': '东',
  '巽': '东南',
  '离': '南',
  '坤': '西南',
  '兑': '西',
  '乾': '西北',
};

const Map<String, String> kGuaElement = {
  '坎': '水',
  '离': '火',
  '震': '木',
  '巽': '木',
  '乾': '金',
  '兑': '金',
  '艮': '土',
  '坤': '土',
};

/// 五行 → 方位（用神用）
const Map<String, String> kElementDir = {
  '木': '东 / 东南',
  '火': '南',
  '土': '东北 / 西南',
  '金': '西 / 西北',
  '水': '北',
};

/// 五行相生：key 生 value
const Map<String, String> kGenerates = {
  '木': '火',
  '火': '土',
  '土': '金',
  '金': '水',
  '水': '木',
};

/// 五行相克：key 克 value
const Map<String, String> kOvercomes = {
  '木': '土',
  '土': '水',
  '水': '火',
  '火': '金',
  '金': '木',
};

/// 命宫主星的前世意象（前世剧场用，明确是文学素材）
const Map<String, ({String scene, String figure, String lesson})> kPastLife = {
  '紫微': (scene: '城楼上执灯的人', figure: '掌印的旧臣', lesson: '学会把权柄放下一次'),
  '天机': (scene: '灯下改图的匠人', figure: '观星的幕僚', lesson: '学会在不完美处收手'),
  '太阳': (scene: '渡口的摆渡人', figure: '开仓赈济的乡绅', lesson: '学会先照亮自己'),
  '武曲': (scene: '账房里的执笔人', figure: '守城的军需官', lesson: '学会把话说软'),
  '天同': (scene: '巷口开茶摊的人', figure: '庙里管香火的执事', lesson: '学会拒绝'),
  '廉贞': (scene: '作坊里打磨的人', figure: '修订律条的书记', lesson: '学会原谅自己的失手'),
  '天府': (scene: '仓廪的守门人', figure: '掌管户籍的主簿', lesson: '学会动一次'),
  '太阴': (scene: '绣楼里记账的人', figure: '掌灯抄经的女官', lesson: '学会把心事说出来'),
  '贪狼': (scene: '夜市的说书人', figure: '走江湖的乐师', lesson: '学会只做一件'),
  '巨门': (scene: '书院里辩经的人', figure: '替人写状纸的讼师', lesson: '学会沉默一次'),
  '天相': (scene: '官道上递印的人', figure: '印房里的副手', lesson: '学会自己署名'),
  '天梁': (scene: '山门外施药的人', figure: '背药箱的游医', lesson: '学会接受照顾'),
  '七杀': (scene: '关隘上换旗的人', figure: '前锋营的校尉', lesson: '学会等待'),
  '破军': (scene: '拆城墙的工匠', figure: '开新河的工头', lesson: '学会留下一样东西'),
};

// ===========================================================================
// 三、公共底座
// ===========================================================================

/// 宫位基础强度：本宫 1.0、对宫 0.5、三方 0.3，主星按亮度加权；
/// 六吉 +0.25/颗、六煞 −0.30/颗；空宫借对宫主星（亮度按原宫）。
double palaceStrength(ZiweiChart chart, Palace palace) {
  double s = 0;

  double majors(List<Star> stars, double w) {
    var v = 0.0;
    for (final st in stars) {
      if (st.type != 'major') continue;
      v += (kBrightMul[st.brightnessRaw?.label] ?? 1.0) * w;
    }
    return v;
  }

  s += majors(palace.stars, 1.0);

  final opp = chart.palaces.firstWhere(
    (p) => p.branch == (palace.branch + 6) % 12,
    orElse: () => palace,
  );
  s += majors(opp.stars, 0.5);

  for (final d in [4, 8]) {
    final tri = chart.palaces.firstWhere(
      (p) => p.branch == (palace.branch + d) % 12,
      orElse: () => palace,
    );
    s += majors(tri.stars, 0.3);
  }

  final sanfang = <Palace>[palace, opp];
  for (final d in [4, 8]) {
    sanfang.add(chart.palaces.firstWhere(
      (p) => p.branch == (palace.branch + d) % 12,
      orElse: () => palace,
    ));
  }
  var lucky = 0;
  var sha = 0;
  for (final p in sanfang) {
    for (final st in p.stars) {
      if (kSixLucky.contains(st.name)) lucky++;
      if (kSixSha.contains(st.name)) sha++;
    }
  }
  s += 0.25 * lucky - 0.30 * sha;

  if (palace.isEmpty) {
    // 借宫安星：对宫主星借入，但庙旺仍按原宫位算
    final borrowed = opp.stars.where((s) => s.type == 'major').toList();
    s += majors(borrowed, 0.75);
  }
  return s;
}

/// 按宫名（模糊）取宫。
Palace? palaceByName(ZiweiChart chart, String name) {
  for (final p in chart.palaces) {
    if (p.name == name) return p;
  }
  for (final p in chart.palaces) {
    if (p.name.contains(name) || name.contains(p.name)) return p;
  }
  return null;
}

/// 宫名偏移：以命宫为 0，逆数得到同盘另一宫的相对位置。
int _palaceOffset(ZiweiChart chart, String name) {
  final p = palaceByName(chart, name);
  if (p == null) return 0;
  return (p.branch - chart.mingGongBranch + 12) % 12;
}

/// 大限命宫落在哪一支后，同盘的夫妻宫/官禄宫在哪儿。
Palace _palaceAt(ZiweiChart chart, int branch) => chart.palaces.firstWhere(
      (p) => p.branch == ((branch % 12) + 12) % 12,
      orElse: () => chart.palaces.first,
    );

/// 主星名列表
List<String> majorNames(Palace p) =>
    p.stars.where((s) => s.type == 'major').map((s) => s.name).toList();

/// 该宫在整盘中的「吉星对数」与「煞星数」
({int pairs, int lucky, int sha}) starBalance(List<Palace> palaces) {
  final names = <String>{};
  var sha = 0;
  for (final p in palaces) {
    for (final s in p.stars) {
      if (kSixLucky.contains(s.name)) names.add(s.name);
      if (kSixSha.contains(s.name)) sha++;
    }
  }
  var pairs = 0;
  for (final pair in kLuckyPairs) {
    if (names.contains(pair[0]) && names.contains(pair[1])) pairs++;
  }
  return (pairs: pairs, lucky: names.length, sha: sha);
}

/// 飞化：从某宫的宫干出发，四化星落到哪些宫。
List<({String hua, String star, Palace to})> flyingHua(ZiweiChart chart, Palace from) {
  final out = <({String hua, String star, Palace to})>[];
  final mut = mutagenOfStem(from.stem);
  for (final entry in mut.entries) {
    final star = entry.key;
    for (final p in chart.palaces) {
      if (p.stars.any((s) => s.name == star)) {
        out.add((hua: entry.value.label, star: star, to: p));
        break;
      }
    }
  }
  return out;
}

/// 把强度压成 0-100（同一份报告内相对可比）
int _score(double raw) {
  final v = 52 + raw * 10.5;
  return v.clamp(3, 97).round();
}

/// 三档评级
String _grade(int score) {
  if (score >= 78) return '结构强';
  if (score >= 64) return '中上';
  if (score >= 48) return '中平';
  if (score >= 34) return '偏弱';
  return '需补';
}

/// 亮度文字
String _bright(Star s) {
  final b = s.brightnessRaw?.label;
  return b == null ? '平' : b;
}

// ===========================================================================
// 四、五问：入口
// ===========================================================================

SynthesisReport buildSynthesis({
  required SynthKind kind,
  required ZiweiChart ziwei,
  BaziChart? bazi,
}) {
  switch (kind) {
    case SynthKind.talent:
      return _talent(ziwei, bazi);
    case SynthKind.checkup:
      return _checkup(ziwei, bazi);
    case SynthKind.encounters:
      return _encounters(ziwei);
    case SynthKind.theatre:
      return _theatre(ziwei);
    case SynthKind.atlas:
      return _atlas(ziwei, bazi);
  }
}

// ===========================================================================
// 五、天赋脑图
// ===========================================================================

const Map<String, String> _clusterEn = {
  '领导统筹': 'LEADERSHIP',
  '谋略策划': 'STRATEGY',
  '表达沟通': 'COMMUNICATION',
  '执行落地': 'EXECUTION',
  '审美才艺': 'AESTHETICS',
  '服务共情': 'EMPATHY',
};

SynthesisReport _talent(ZiweiChart chart, BaziChart? bazi) {
  final ming = palaceByName(chart, '命宫')!;
  final cai = palaceByName(chart, '财帛');
  final guan = palaceByName(chart, '官禄');
  final qian = palaceByName(chart, '迁移');

  // 命宫无主星 → 借对宫（迁移）主星，不判「无命格」
  final mingMajors = majorNames(ming);
  final borrowed = mingMajors.isEmpty && qian != null;
  final baseMajors = borrowed ? majorNames(qian) : mingMajors;

  final evidenceByCluster = <String, List<String>>{};
  final scoreByCluster = <String, double>{};

  void absorb(String cluster, Star star, Palace p, double w) {
    final mul = kBrightMul[star.brightnessRaw?.label] ?? 1.0;
    scoreByCluster[cluster] = (scoreByCluster[cluster] ?? 0) + mul * w;
    final tag = '${star.name}(${_bright(star)})·${p.name}';
    final list = evidenceByCluster.putIfAbsent(cluster, () => []);
    if (!list.contains(tag)) list.add(tag);
  }

  // 只取命、财、官、迁四宫 —— 这是命宫的三方四正
  final four = <(Palace, double)>[
    (ming, 1.0),
    if (cai != null) (cai, 0.7),
    if (guan != null) (guan, 0.7),
    if (qian != null) (qian, 0.5),
  ];
  for (final (p, w) in four) {
    for (final s in p.stars) {
      final t = kStarTalent[s.name];
      if (t == null) continue;
      absorb(t.cluster, s, p, w);
    }
  }

  final ranked = scoreByCluster.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final maxRaw = ranked.isEmpty ? 1.0 : ranked.first.value;

  final facets = <SynthFacet>[];
  for (final e in ranked.take(5)) {
    final pct = (e.value / maxRaw * 100).round();
    final ev = evidenceByCluster[e.key]!.take(4).join(' · ');
    facets.add(SynthFacet(
      label: e.key,
      en: _clusterEn[e.key] ?? '',
      score: pct.clamp(10, 100),
      grade: _grade(pct),
      evidence: ev,
      note: null,
    ));
  }

  final leadLine = baseMajors.isEmpty
      ? '命宫无十四主星（命无正曜），性格受环境影响大，可塑性强——这不是「没有命格」。'
      : baseMajors.map((n) => '$n${kStarTalent[n]?.qi ?? ''}'
              '（${kStarTalent[n]?.ability ?? ''}）')
          .join('，');

  final balance = starBalance([
    ming,
    if (cai != null) cai,
    if (guan != null) guan,
    if (qian != null) qian,
  ]);

  final blocks = <SynthBlock>[
    SynthBlock(
      title: '主星定调',
      body: '$leadLine\n'
          '${borrowed ? '本盘借迁移宫主星立论（借宫安星，庙旺仍按原宫）。' : '本宫主星权重最高，对宫次之，三方再次。'}',
    ),
    SynthBlock(
      title: '结构成色',
      body: '六吉成对 ${balance.pairs} 组（左辅右弼 / 文昌文曲 / 天魁天钺），'
          '三方四正共见吉星 ${balance.lucky} 颗、煞星 ${balance.sha} 颗。'
          '${balance.sha == 0 ? '煞星不显，路走得顺，但要防惰性。' : balance.pairs >= 2 ? '吉煞并见而吉星成对，属「有冲劲也有接应」的组合。' : '煞星单见而吉星未成对，冲劲有了、接应偏少，适合先搭班子再单干。'}',
    ),
    SynthBlock(
      title: '怎么用',
      body: '把排名前二的能力簇当主航道，第三、第四当副线。'
          '能力簇是「可被反复调用的做事方式」，不是职业清单——'
          '同一簇可以落在很多行业里。',
    ),
  ];

  if (bazi != null) {
    blocks.add(SynthBlock(
      title: '四柱侧写',
      body: '日主${kHeavenlyStems[bazi.dayMaster]}（${bazi.dayMasterElement}），'
          '月令十神为${bazi.month.tenGod.name}，'
          '${bazi.strengthNote}。'
          '十神结构补的是「动力来源」：'
          '${_tenGodHint(bazi)}',
    ));
  }

  return SynthesisReport(
    kind: SynthKind.talent,
    kicker: '05 / TALENT MAP · 天赋脑图',
    title: '天赋脑图',
    headline: '把「我擅长什么」拆成可复用的结构',
    summary: '取命宫与三方四正（命、财、官、迁）的主星，按本宫 1.0、对宫 0.5、'
        '三方 0.3 加权，再乘庙旺利陷，得到六类能力簇的相对强弱。'
        '分数是同一份报告内的相对值，不是绝对量表。',
    facets: facets,
    blocks: blocks,
    flags: [
      if (balance.sha >= 3 && balance.pairs == 0) '煞星偏多而吉星未成对：把「一个人扛」改成「先找接应」。',
      if (mingMajors.isEmpty) '命无正曜：换环境往往比在原地硬撑更有效。',
      if (balance.pairs >= 2) '吉星成对：适合在有体系的地方发挥，单打独斗会浪费配置。',
    ],
    basis: const [
      '三方四正：本宫 + 三合两宫 + 对宫（命宫的三方四正 = 命、财、官、迁）',
      '影响力权重：本宫 > 对宫 > 三方',
      '庙旺利陷七级乘子；六吉成对才成气候，单见力量有限',
      '空宫借对宫主星，庙旺仍按原宫位',
    ],
    caveat: '天赋脑图是星曜结构的规则化复述，不构成职业测评、能力鉴定或录用依据。',
    aside: '同一天赋在不同行业里的用法不同，脑图给的是「怎么做事」，不是「该做什么」。',
  );
}

String _tenGodHint(BaziChart bazi) {
  final tg = bazi.month.tenGod.name;
  if (tg.contains('比') || tg.contains('劫')) return '同辈与竞争是你的发动机，适合在有对手的地方成长。';
  if (tg.contains('食') || tg.contains('伤')) return '输出欲强，靠作品与表达换资源。';
  if (tg.contains('财')) return '对资源敏感，擅长把机会换成实际收益。';
  if (tg.contains('官') || tg.contains('杀')) return '对规则与责任敏感，适合有明确标准的场域。';
  if (tg.contains('印')) return '靠学习与背书立身，慢热但耐久。';
  return '结构均衡，动力来源随环境切换。';
}

// ===========================================================================
// 六、命理体检
// ===========================================================================

SynthesisReport _checkup(ZiweiChart chart, BaziChart? bazi) {
  final ming = palaceByName(chart, '命宫')!;
  final ji = palaceByName(chart, '疾厄');
  final fu = palaceByName(chart, '福德');
  final fu2 = palaceByName(chart, '父母');
  final qi = palaceByName(chart, '夫妻');
  final zi = palaceByName(chart, '子女');
  final cai = palaceByName(chart, '财帛');
  final tian = palaceByName(chart, '田宅');
  final guan = palaceByName(chart, '官禄');

  final flags = <String>[];

  // 健康：疾厄 0.7 + 福德 0.3，煞星扣分
  var healthRaw = 0.0;
  if (ji != null) healthRaw += palaceStrength(chart, ji) * 0.7;
  if (fu != null) healthRaw += palaceStrength(chart, fu) * 0.3;
  if (fu2 != null) healthRaw += palaceStrength(chart, fu2) * 0.1;
  final jiSha = ji?.stars.where((s) => kSixSha.contains(s.name)).length ?? 0;
  healthRaw -= jiSha * 0.22;

  // 关系：夫妻 0.6 + 福德 0.2 + 子女 0.2
  var relRaw = 0.0;
  if (qi != null) relRaw += palaceStrength(chart, qi) * 0.6;
  if (fu != null) relRaw += palaceStrength(chart, fu) * 0.2;
  if (zi != null) relRaw += palaceStrength(chart, zi) * 0.2;

  // 事业：官禄 0.5 + 命 0.3 + 财帛 0.2
  var carrierRaw = 0.0;
  if (guan != null) carrierRaw += palaceStrength(chart, guan) * 0.5;
  carrierRaw += palaceStrength(chart, ming) * 0.3;
  if (cai != null) carrierRaw += palaceStrength(chart, cai) * 0.2;

  // 财务：财帛 0.45 + 福德 0.25 + 田宅 0.30
  var wealthRaw = 0.0;
  if (cai != null) wealthRaw += palaceStrength(chart, cai) * 0.45;
  if (fu != null) wealthRaw += palaceStrength(chart, fu) * 0.25;
  if (tian != null) wealthRaw += palaceStrength(chart, tian) * 0.30;

  // 关系对待线：夫妻宫化忌飞入财帛/福德 → 婚变线；飞入子女/田宅 → 分散线
  if (qi != null) {
    for (final f in flyingHua(chart, qi)) {
      if (f.hua != '忌') continue;
      final to = f.to.name;
      if (to.contains('财帛') || to.contains('福德')) {
        relRaw -= 0.45;
        flags.add('夫妻宫化忌飞入$to（婚姻对待线）：争执多集中在钱与情绪，'
            '先把账目与期待讲清，别让它积成结。');
      }
      if (to.contains('子女') || to.contains('田宅')) {
        relRaw -= 0.30;
        flags.add('夫妻宫化忌飞入$to（聚少离多线）：多为异地、各自忙，不等于关系破裂。');
      }
    }
  }

  // 弱宫失地：本命弱宫 + 当前大限同宫再遇煞
  for (final p in chart.palaces) {
    final weak = p.isEmpty || p.stars.any((s) => kSixSha.contains(s.name));
    if (!weak) continue;
    final cur = chart.daXians.isEmpty
        ? null
        : chart.daXians[chart.currentDaXianIndex.clamp(0, chart.daXians.length - 1)];
    if (cur == null) break;
    final off = _palaceOffset(chart, p.name);
    if (((cur.branch + off) % 12) == p.branch && p.isCurrentDaXian) {
      flags.add('${p.name}本命偏弱，又逢本大限同行：这十年对这一块要主动做减法。');
    }
  }

  final jiLine = ji == null
      ? '疾厄宫未取到'
      : '疾厄宫${ji.stars.isEmpty ? '无主星（按对宫借看）' : ji.stars.where((s) => s.type == 'major').map((s) => '${s.name}(${_bright(s)})').join('、')}';
  final qiLine = qi == null
      ? '夫妻宫未取到'
      : '夫妻宫${qi.stars.isEmpty ? '无主星（按对宫借看）' : qi.stars.where((s) => s.type == 'major').map((s) => '${s.name}(${_bright(s)})').join('、')}';

  final facets = [
    SynthFacet(
      label: '健康',
      en: 'HEALTH',
      score: _score(healthRaw),
      grade: _grade(_score(healthRaw)),
      evidence: '$jiLine · 煞星 $jiSha 颗',
      note: jiSha >= 2 ? '煞星偏多：作息与体检优先于进补。' : null,
    ),
    SynthFacet(
      label: '关系',
      en: 'RELATION',
      score: _score(relRaw),
      grade: _grade(_score(relRaw)),
      evidence: qiLine,
    ),
    SynthFacet(
      label: '事业',
      en: 'CAREER',
      score: _score(carrierRaw),
      grade: _grade(_score(carrierRaw)),
      evidence: guan == null
          ? ''
          : '官禄宫${guan.stars.where((s) => s.type == 'major').map((s) => s.name).join('、')}',
    ),
    SynthFacet(
      label: '财务',
      en: 'FINANCE',
      score: _score(wealthRaw),
      grade: _grade(_score(wealthRaw)),
      evidence: '财帛 × 福德 × 田宅（收入—调度—留存）',
      note: '三项任一被忌冲，整体降一档。',
    ),
  ];

  // 大限重心
  final cur = chart.daXians.isEmpty
      ? null
      : chart.daXians[chart.currentDaXianIndex.clamp(0, chart.daXians.length - 1)];
  final focus = cur == null
      ? '当前大限未取到'
      : '当前大限行至${_palaceAt(chart, cur.branch).name}'
          '（${cur.startAge}–${cur.endAge} 岁）：这十年的主课题落在这一宫。';

  final blocks = <SynthBlock>[
    SynthBlock(title: '本期重心', body: focus),
    SynthBlock(
      title: '四维怎么读',
      body: '健康看疾厄（辅福德、父母），关系看夫妻（辅财帛、福德、子女），'
          '事业看官禄（辅命、财帛），财务看财帛 × 福德 × 田宅三段式。'
          '分数是结构强弱，不是体检报告、不是收入预测。',
    ),
    if (flags.isEmpty)
      const SynthBlock(
        title: '没有触发项',
        body: '四维未见明显的煞忌冲线。这不等于「没问题」，只说明结构上没有需要特别提醒的点——'
            '该做的体检、该谈的话，仍然要做。',
      ),
  ];

  if (bazi != null) {
    blocks.add(SynthBlock(
      title: '八字侧写',
      body: '日主${kHeavenlyStems[bazi.dayMaster]}（${bazi.dayMasterElement}），${bazi.strengthNote}。'
          '五行分布：${bazi.elementCounts.entries.where((e) => e.value > 0).map((e) => '${e.key}${e.value.toStringAsFixed(1)}').join(' / ')}。'
          '用神取${_yongShen(bazi).element}，对应方位${kElementDir[_yongShen(bazi).element]}。',
    ));
  }

  return SynthesisReport(
    kind: SynthKind.checkup,
    kicker: '06 / LIFE CHECKUP · 命理体检',
    title: '命理体检',
    headline: '四个维度，一张年度体检表',
    summary: '健康、关系、事业、财务各自取主宫与辅宫做加权，'
        '再叠加煞忌冲线与「弱宫失地」触发项。'
        '它是提醒清单，不是诊断书。',
    facets: facets,
    blocks: blocks,
    flags: flags,
    basis: const [
      '健康 = 疾厄 0.7 + 福德 0.3，煞星每颗 −0.22',
      '关系 = 夫妻 0.6 + 福德 0.2 + 子女 0.2；夫妻化忌飞财帛/福德为婚变线，飞子女/田宅为分散线',
      '事业 = 官禄 0.5 + 命 0.3 + 财帛 0.2',
      '财务 = 财帛 0.45 + 福德 0.25 + 田宅 0.30',
      '弱宫失地：本命弱宫在本大限同行再遇煞',
    ],
    caveat: '命理体检是传统解盘步骤的算法化复述，不构成医疗诊断、投资建议或心理评估。'
        '身体不适请就医，财务决策请找持牌人士。',
    aside: '四维分数只做横向比较：哪一块相对更紧，就先处理哪一块。',
  );
}

// ===========================================================================
// 七、命定三人
// ===========================================================================

SynthesisReport _encounters(ZiweiChart chart) {
  final qi = palaceByName(chart, '夫妻');
  final qiOff = _palaceOffset(chart, '夫妻');

  // 大限闸门 + 大限夫妻宫吉化 + 煞星扣分
  final scored = <({DaXian dx, int score, Palace spouse, List<String> tags})>[];
  for (final dx in chart.daXians) {
    final spouse = _palaceAt(chart, dx.branch + qiOff);
    var s = palaceStrength(chart, _palaceAt(chart, dx.branch)) * 0.6 +
        palaceStrength(chart, spouse) * 0.9;

    final tags = <String>[];
    final bal = starBalance([spouse]);
    s += bal.pairs * 0.35 - bal.sha * 0.28;
    if (bal.sha > 0) tags.add('有考验');
    if (bal.pairs > 0) tags.add('有接应');

    for (final st in spouse.stars) {
      if (st.siHua?.label == '禄') {
        s += 0.5;
        tags.add('化禄入夫妻');
      }
      if (st.siHua?.label == '科') {
        s += 0.45;
        tags.add('化科入夫妻');
      }
      if (st.siHua?.label == '忌') {
        s += 0.2;
        tags.add('化忌黏连');
      }
      if (st.name == '红鸾' || st.name == '天喜') {
        s += 0.5;
        tags.add('鸾喜');
      }
    }

    scored.add((dx: dx, score: _score(s), spouse: spouse, tags: tags.toSet().toList()));
  }

  scored.sort((a, b) => b.score.compareTo(a.score));
  final top = scored.take(3).toList()..sort((a, b) => a.dx.startAge.compareTo(b.dx.startAge));

  String sceneOf(Palace p) {
    final n = p.name;
    if (n.contains('夫妻')) return '落回本命夫妻宫，最接近「正式定下来」的形状。';
    if (n.contains('子女')) return '落在子女宫，多从共同生活或新成员开始。';
    if (n.contains('疾厄')) return '落在疾厄宫，多是「先在一起再补仪式」。';
    if (n.contains('父母')) return '落在父母宫，多由长辈牵线或被家里推着往前走。';
    if (n.contains('交友')) return '落在交友宫，从熟人圈或工作伙伴转成关系。';
    if (n.contains('迁移')) return '落在迁移宫，多发生在异地、出行或换环境的阶段。';
    return '落在${p.name}，与当下的生活重心绑在一起。';
  }

  final chapters = <SynthChapter>[];
  for (var i = 0; i < top.length; i++) {
    final t = top[i];
    final mingAt = _palaceAt(chart, t.dx.branch);
    final spouseMajors = majorNames(t.spouse);
    final tags = <String>[...t.tags];
    // 北斗应前五年、南斗应后五年（用于把窗口压到半段）
    final north = {'紫微', '天机', '太阳', '武曲', '天同', '廉贞', '贪狼', '巨门'};
    final hasNorth = spouseMajors.any(north.contains);
    tags.add(hasNorth ? '偏前半段应验' : '偏后半段应验');

    chapters.add(SynthChapter(
      no: '0${i + 1}',
      range: '${t.dx.startAge}–${t.dx.endAge} 岁',
      title: spouseMajors.isEmpty
          ? '空宫之约（借对宫看）'
          : '${spouseMajors.first}坐夫妻：${kStarTalent[spouseMajors.first]?.scene ?? '关系从日常里长出来'}',
      body: '大限命宫行至${mingAt.name}，大限夫妻宫${spouseMajors.isEmpty ? '无主星' : '见${spouseMajors.join('、')}'}。'
          '${sceneOf(_palaceAt(chart, t.dx.branch + qiOff))}'
          '${tags.contains('有接应') ? '三方有吉星接应，关系容易被推着往前走。' : ''}'
          '${tags.contains('有考验') ? '同宫见煞，热度够但节奏容易乱，别在情绪最高的时候做决定。' : ''}',
      weight: t.score,
      tags: tags.toSet().toList(),
    ));
  }

  final baseLine = qi == null
      ? '夫妻宫未取到'
      : '本命夫妻宫${majorNames(qi).isEmpty ? '无主星（借对宫）' : majorNames(qi).join('、')}，'
          '宫干${kHeavenlyStems[qi.stem]}。';

  return SynthesisReport(
    kind: SynthKind.encounters,
    kicker: '07 / THREE ENCOUNTERS · 命定三人',
    title: '命定三人',
    headline: '三段关系的进入与退出',
    summary: '按大限逐个打分：大限命宫与「大限夫妻宫」的结构、吉煞成对、'
        '四化落点与鸾喜，取分数最高的三个大限作为关系窗口。'
        '窗口不是「一定会遇到谁」，而是「这十年关系议题更集中」。',
    chapters: chapters,
    blocks: [
      SynthBlock(title: '本命底座', body: baseLine),
      const SynthBlock(
        title: '窗口怎么用',
        body: '窗口期只说明「关系议题被放大」：遇到人更容易、做决定更急、'
            '分开也更痛。真正决定走向的仍是相处本身。'
            '把窗口当成「该认真谈一次」的提醒，比当成预言有用。',
      ),
      const SynthBlock(
        title: '关于「三个人」',
        body: '三是一个观察上限，不是命定数量。有人三个窗口都在同一段关系里，'
            '有人一个窗口走完一生——算法不替你数人。',
      ),
    ],
    flags: [
      if (top.isNotEmpty && top.first.score < 55)
        '三个窗口的分数都不高：关系不是这盘的强项，主动经营比等缘分有效。',
      if (qi != null && majorNames(qi).any((n) => n == '七杀' || n == '破军'))
        '夫妻宫见杀破：关系里「变」的成分高，稳定靠共同目标而不是靠黏。',
    ],
    basis: const [
      '大限闸门：本命夫妻宫与大限夫妻宫结构在先',
      '大限夫妻宫吉星成对 +0.35/组，煞星 −0.28/颗',
      '化禄 +0.5、化科 +0.45、化忌 +0.2（黏连意）、鸾喜 +0.5',
      '北斗星应前五年、南斗星应后五年',
      '流年层还需看红鸾天喜入命/夫妻、流年化忌入夫妻等（此处只到大限层）',
    ],
    caveat: '关系窗口是宫位结构的倾向，不是婚期预测。婚姻由两个人决定，不由星曜决定。',
    aside: '只到大限层：再往下压到具体年份需要流年四化，误差会明显放大。',
  );
}

// ===========================================================================
// 八、前世剧场
// ===========================================================================

SynthesisReport _theatre(ZiweiChart chart) {
  final ming = palaceByName(chart, '命宫')!;
  final fu = palaceByName(chart, '福德');
  final qian = palaceByName(chart, '迁移');

  final mingM = majorNames(ming);
  final qianMajors = qian == null ? <String>[] : majorNames(qian);
  final lead = mingM.isNotEmpty
      ? mingM.first
      : (qianMajors.isEmpty ? null : qianMajors.first);
  final meta = lead == null ? null : kPastLife[lead];
  final talent = lead == null ? null : kStarTalent[lead];

  final fuM = fu == null ? <String>[] : majorNames(fu);
  final qianM = qian == null ? <String>[] : majorNames(qian);

  final act1 = meta == null
      ? '第一幕没有主角名姓。命宫无正曜的人，开场往往不在自己家里——'
          '你是被环境推着上场的，身份由处境决定。'
      : '第一幕，你是${meta.scene}。旁人叫你${meta.figure}。'
          '你手里有一样东西始终没放下：${talent?.ability ?? '一门手艺'}。'
          '那不是天赋，是你在那一世反复练出来的习惯。';

  final act2 = fuM.isEmpty
      ? '第二幕没有激烈的冲突。空宫的福德，意味着那一世你没什么执念，'
          '也因此没什么非做不可的事——这在故事里最容易被写成「平淡」，'
          '但在真实人生里，那是难得的安稳。'
      : '第二幕的裂缝出现在${fuM.first}的位置：'
          '${kStarTalent[fuM.first]?.ability ?? '你把一件事抓得太紧'}。'
          '你用它换来了位置，也用它挡住了想靠近的人。'
          '${meta?.lesson ?? '那一世你没学会的，是松手。'}';

  final act3 = qianM.isEmpty
      ? '第三幕你离开了原来的地方，但没有明确的去处。'
          '迁移宫空，意味着那一世你走得不算远，'
          '真正的移动发生在心里——你终于承认自己想过另一种日子。'
      : '第三幕你走到了${qianM.first}的地界：'
          '${kStarTalent[qianM.first]?.scene ?? '一个没人认识你的地方'}。'
          '在那里你把第一幕的手艺用在了别处，'
          '也第一次听见有人叫你的本名，而不是那个头衔。';

  return SynthesisReport(
    kind: SynthKind.theatre,
    kicker: '08 / PAST-LIFE THEATRE · 前世剧场',
    title: '前世剧场',
    headline: '三幕，以星曜为素材的叙事',
    summary: '这不是前世记忆，也不是通灵记录。它把命宫、福德、迁移的星曜'
        '当作文学母题，写成三幕短剧——用来照见当下的执念，而不是交代你的来历。',
    chapters: [
      SynthChapter(
        no: '第一幕',
        range: lead == null ? '无正曜' : '$lead · ${_bright(ming.stars.firstWhere((s) => s.name == lead))}',
        title: '上场',
        body: act1,
        weight: 78,
        tags: [if (talent != null) talent.cluster],
      ),
      SynthChapter(
        no: '第二幕',
        range: fuM.isEmpty ? '空宫' : fuM.first,
        title: '裂缝',
        body: act2,
        weight: 62,
        tags: const ['执念'],
      ),
      SynthChapter(
        no: '第三幕',
        range: qianM.isEmpty ? '空宫' : qianM.first,
        title: '离开',
        body: act3,
        weight: 70,
        tags: const ['出走'],
      ),
    ],
    blocks: const [
      SynthBlock(
        title: '读法',
        body: '第一幕是「你被放在什么位置」，第二幕是「你在哪里卡住」，'
            '第三幕是「你怎么走出去」。三幕对应命宫、福德、迁移——'
            '这也是斗数里看「外显 / 内在 / 环境」最直接的三宫。',
      ),
      SynthBlock(
        title: '边界',
        body: '本页文字由模板与星曜属性生成，属虚构叙事。'
            '它不主张任何前世事实，也不用于解释现实中的疾病、创伤或关系破裂。'
            '若你正处在难受的阶段，请找可信任的人或专业心理支持，而不是在故事里找答案。',
      ),
    ],
    flags: const [],
    basis: const [
      '命宫主星 → 第一幕的身份与手艺',
      '福德宫主星 → 第二幕的执念与裂缝',
      '迁移宫主星 → 第三幕的环境转换',
      '文本由模板 + 星曜属性生成，非通灵、非回忆',
    ],
    caveat: '前世剧场是文学化的自我叙事工具，不构成任何事实主张、宗教论断或心理治疗。',
    aside: '把它当一面镜子，不要当一份档案。',
  );
}

// ===========================================================================
// 九、旺运地图
// ===========================================================================

({String gua, String element, bool east, String note}) _mingGua(BirthInfo b) {
  // 立春分年：2 月 4 日前算上一年
  var year = b.year;
  if (b.month < 2 || (b.month == 2 && b.day < 4)) year -= 1;
  final yy = year % 100;
  final male = b.gender == 'male';

  int n;
  if (year < 2000) {
    n = male ? (100 - yy) : (yy - 4);
  } else {
    n = male ? (99 - yy) : (yy + 6);
  }
  var r = n % 9;
  if (r < 0) r += 9;
  if (r == 0) r = 9;

  String gua;
  if (r == 5) {
    gua = male ? '坤' : '艮';
  } else {
    gua = const {1: '坎', 2: '坤', 3: '震', 4: '巽', 6: '乾', 7: '兑', 8: '艮', 9: '离'}[r]!;
  }
  final east = const {'坎', '离', '震', '巽'}.contains(gua);
  final note = r == 5
      ? '余数 5：男寄坤、女寄艮（最常被漏的一步）。'
      : '余数 $r 对应$gua。';
  return (gua: gua, element: kGuaElement[gua]!, east: east, note: note);
}

({String element, String reason}) _yongShen(BaziChart bazi) {
  final me = bazi.dayMasterElement;
  String gen(String e) => kGenerates.entries.firstWhere((x) => x.value == e).key;
  String over(String e) => kOvercomes.entries.firstWhere((x) => x.value == e).key;

  final c = bazi.elementCounts;
  double v(String e) => c[e] ?? 0;

  final support = v(me) + v(gen(me));
  final drain = v(over(me)) + v(kOvercomes[me] ?? '') + v(kGenerates[me] ?? '');

  if (support >= drain) {
    // 身强：取克我 / 我克 中较弱的一支
    final a = over(me);
    final b = kOvercomes[me] ?? a;
    final pick = v(a) <= v(b) ? a : b;
    return (
      element: pick,
      reason: '日主$me偏强（同我 ${v(me).toStringAsFixed(1)} + 生我 ${v(gen(me)).toStringAsFixed(1)}），'
          '取${pick}泄耗，忌再补$me。'
    );
  }
  final gen2 = gen(me);
  final pick = v(me) <= v(gen2) ? me : gen2;
  return (
    element: pick,
    reason: '日主$me偏弱（同我 ${v(me).toStringAsFixed(1)} + 生我 ${v(gen2).toStringAsFixed(1)}），'
        '取${pick}扶身。'
  );
}

SynthesisReport _atlas(ZiweiChart chart, BaziChart? bazi) {
  final b = chart.birthInfo;
  final gua = _mingGua(b);

  // 大游年：自本卦之后，按坎艮震巽离坤兑乾循环
  final start = (kGuaCycle.indexOf(gua.gua) + 1) % 8;
  final song = kDaYouNianSong[gua.gua] ?? '';
  // 歌诀只有 7 字（本卦自身是伏位，不入歌），所以跑 7 次再补伏位
  final byGua = <String, ({String star, bool good})>{};
  for (var i = 0; i < 7; i++) {
    final target = kGuaCycle[(start + i) % 8];
    final code = song[i];
    byGua[target] = kYunNianCode[code] ?? (star: '伏位', good: true);
  }
  byGua[gua.gua] = (star: '伏位', good: true);

  final ys = bazi == null ? null : _yongShen(bazi);

  final directions = <SynthDirection>[];
  for (final g in kGuaCycle) {
    final info = byGua[g]!;
    final el = kGuaElement[g]!;
    final matches = ys != null && ys.element == el;
    final dir = kGuaDir[g]!;

    var score = info.good ? 78 : 34;
    if (matches) score += info.good ? 14 : -4;
    if (info.star == '生气') score += 6;
    if (info.star == '延年' || info.star == '天医') score += 3;
    score = score.clamp(8, 98);

    final usage = info.good
        ? (info.star == '生气'
            ? '床头、书桌首选；动线久坐的位置都适合。'
            : info.star == '天医'
                ? '养身、备药、请医生往这个方向。'
                : info.star == '延年'
                    ? '主卧、长期关系的共同空间。'
                    : '稳守位：放常用的东西，不折腾。')
        : (info.star == '绝命'
            ? '只作厕所、储物、杂物间（以凶压凶）。'
            : info.star == '五鬼'
                ? '避开头朝向；可作厨房灶位（坐凶向吉）。'
                : info.star == '六煞'
                    ? '避床头；可放卫浴、清洁用品。'
                    : '不宜久坐久卧，放柜子最稳。');

    directions.add(SynthDirection(
      gua: g,
      dir: dir,
      star: info.star,
      auspicious: info.good,
      score: score,
      usage: matches ? '$usage 与本命用神（${ys.element}）同气，加成。' : usage,
    ));
  }

  final good = directions.where((d) => d.auspicious).toList()
    ..sort((a, b) => b.score.compareTo(a.score));

  // 节气节律：月令 + 当前大限
  final monthBranch = chart.lunarInfo.fourPillars != null &&
          chart.lunarInfo.fourPillars!.length > 1
      ? chart.lunarInfo.fourPillars![1]
      : null;
  final cur = chart.daXians.isEmpty
      ? null
      : chart.daXians[chart.currentDaXianIndex.clamp(0, chart.daXians.length - 1)];

  return SynthesisReport(
    kind: SynthKind.atlas,
    kicker: '09 / FORTUNE ATLAS · 旺运地图',
    title: '旺运地图',
    headline: '把方位、节气与阶段，整理成一张行动地图',
    summary: '方位取八宅命卦（立春分年、余 5 男寄坤女寄艮），'
        '再叠一层八字用神；节律取月令与当前大限。'
        '命卦终身不变，用神随大运改侧重——两者冲突时按场景分工，不强行统一。',
    facets: [
      SynthFacet(
        label: '命卦',
        en: 'MING GUA',
        score: 100,
        grade: '${gua.gua}命 · ${gua.east ? '东四命' : '西四命'}',
        evidence: '${gua.note}五行属${gua.element}，'
            '${gua.east ? '吉方在坎离震巽' : '吉方在乾坤艮兑'}。',
      ),
      if (ys != null)
        SynthFacet(
          label: '用神',
          en: 'YONG SHEN',
          score: 88,
          grade: '${ys.element} · ${kElementDir[ys.element]}',
          evidence: ys.reason,
        ),
      SynthFacet(
        label: '当前节律',
        en: 'CYCLE',
        score: cur == null ? 50 : 70,
        grade: cur == null ? '未取到大限' : '${cur.startAge}–${cur.endAge} 岁',
        evidence: monthBranch == null
            ? '月令未取到'
            : '月柱$monthBranch，节气月令定当令之气；大限行至'
                '${_palaceAt(chart, cur?.branch ?? 0).name}。',
      ),
    ],
    directions: directions,
    blocks: [
      SynthBlock(
        title: '方位怎么用',
        body: '床位、书桌按命卦吉方（${good.take(2).map((d) => '${d.gua}·${d.dir}').join('、')}）；'
            '出差、求职、办事优先用神方位'
            '${ys == null ? '（未取到用神）' : kElementDir[ys.element]}。'
            '厕所、储物放凶方，是「以凶压凶」，不是求吉。',
      ),
      const SynthBlock(
        title: '两条线为什么会打架',
        body: '命卦来自出生年与性别，是年层面的粗分类，终身不变；'
            '用神来自完整命盘，会随大运改侧重。'
            '两者指向不同方位很常见，它们不是对错关系，是精度不同的两种意见。',
      ),
      if (cur != null)
        SynthBlock(
          title: '这十年的行动建议',
          body: '大限行至${_palaceAt(chart, cur.branch).name}：'
              '把资源往这一宫的主题上压，比在弱项上硬补更划算。'
              '窗口期结束前半年开始收口，别把摊子铺到下一个大限。',
        ),
    ],
    flags: [
      if (ys != null && ys.element != gua.element)
        '用神（${ys.element}）与命卦（${gua.element}）不同气：'
            '睡眠按命卦，工作按用神，不必二选一。',
      if (b.month < 2 || (b.month == 2 && b.day < 4))
        '出生在立春前，命卦已按上一年计算（与八字换年同例）。',
    ],
    basis: const [
      '男命：(100 − 年后两位) ÷ 9 取余；2000 年后用 99 − 年后两位',
      '女命：(年后两位 − 4) ÷ 9 取余；2000 年后用 年后两位 + 6',
      '余 0 作 9；余 5 男寄坤、女寄艮',
      '大游年：自本卦之后按 坎→艮→震→巽→离→坤→兑→乾 循环排八星',
      '用神：日主偏强取泄耗，偏弱取扶身；五行对应方位固定',
    ],
    caveat: '旺运地图是传统方位规则的整理，不构成风水勘察、医疗或投资建议。'
        '真实住宅还需看采光、通风、结构与消防，不要为了方位牺牲安全与合规。',
    aside: '命卦管「气场配合度」，不管「吉凶祸福」——凶方不是灾，是不太合你的节奏。',
  );
}
