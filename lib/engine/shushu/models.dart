/// 术数通用结果模型。
///
/// 25 门术数如果各写一套 UI，会立刻分裂成 25 种版式——这正是网页版
/// 组件数量失控的原因之一。这里定一层**结构化结果**：
/// 任何一门术数排完，都产出 `ShushuResult`，页面只需一套渲染器。
///
/// 结果分四块：
/// - `headline`：一句话主结论（如"地天泰 · 三爻动"）
/// - `sections`：键值块（盘面、四课、九星…），按顺序渲染
/// - `diagram`：可选图形（卦象、九宫格）
/// - `aiContext`：给服务器解读用的结构化上下文（不进 UI）
library;

/// 图形类型：页面据此选渲染器。
enum ShushuDiagram {
  /// 无图形，纯文本键值
  none,

  /// 六爻卦象（自下而上）
  hexagram,

  /// 九宫格（奇门、玄空、八宫）
  nineGrid,

  /// 圆盘（西洋占星；**紫微禁止用**，主页也不允许大圆盘）
  wheel,

  /// 卡牌横排（塔罗、雷诺曼）
  cards,

  /// 表格（四柱、四课）
  table,
}

/// 一行键值
class ShushuRow {
  const ShushuRow(this.label, this.value, {this.accent = false});

  final String label;
  final String value;

  /// 是否强调（金色）。只给关键格用，整页都用就失去强调意义。
  final bool accent;

  Map<String, dynamic> toJson() => {'label': label, 'value': value};
}

/// 一个区块
class ShushuSection {
  const ShushuSection({
    required this.title,
    required this.rows,
    this.note,
    this.columns = 2,
  });

  final String title;
  final List<ShushuRow> rows;

  /// 区块下的补充说明（口诀、口径提示）
  final String? note;

  /// 键值排几列
  final int columns;

  Map<String, dynamic> toJson() => {
        'title': title,
        'rows': rows.map((r) => r.toJson()).toList(),
        if (note != null) 'note': note,
      };
}

/// 每张盘都应有的白话导读：怎么排出来、怎么看。
ShushuSection shushuReadingGuide({
  required String howCast,
  required String howRead,
}) {
  return ShushuSection(
    title: '怎么排出来的 · 怎么看这张盘',
    columns: 1,
    rows: [
      ShushuRow('怎么排出来的', howCast),
      ShushuRow('怎么看这张盘', howRead),
    ],
    note: '【怎么排出来的】$howCast\n\n【怎么看这张盘】$howRead',
  );
}

/// 六爻的一爻
class YaoLine {
  const YaoLine({
    required this.yang,
    required this.moving,
    required this.position,
    this.ganZhi,
    this.relation,
    this.beast,
  });

  /// true = 阳爻（—），false = 阴爻（--）
  final bool yang;

  /// 是否动爻
  final bool moving;

  /// 自下而上 1–6
  final int position;

  /// 纳甲干支，如 "甲子"
  final String? ganZhi;

  /// 六亲：父母 / 兄弟 / 子孙 / 妻财 / 官鬼
  final String? relation;

  /// 六神：青龙 / 朱雀 / 勾陈 / 腾蛇 / 白虎 / 玄武
  final String? beast;

  Map<String, dynamic> toJson() => {
        'position': position,
        'yang': yang,
        'moving': moving,
        if (ganZhi != null) 'ganZhi': ganZhi,
        if (relation != null) 'relation': relation,
        if (beast != null) 'beast': beast,
      };
}

/// 卡牌
class DrawnCard {
  const DrawnCard({
    required this.name,
    required this.position,
    required this.reversed,
    this.keywords = const [],
    this.note,
  });

  final String name;

  /// 牌位含义（过去/现在/未来、或 1–10 编号位）
  final String position;

  /// 是否逆位
  final bool reversed;
  final List<String> keywords;
  final String? note;

  Map<String, dynamic> toJson() => {
        'name': name,
        'position': position,
        'reversed': reversed,
        'keywords': keywords,
      };
}

/// 一门术数的排盘结果。
class ShushuResult {
  const ShushuResult({
    required this.kind,
    required this.title,
    required this.headline,
    required this.sections,
    this.subtitle,
    this.diagram = ShushuDiagram.none,
    this.lines = const [],
    this.cards = const [],
    this.grid = const [],
    this.disclaimer,
    this.aiContext = const {},
  });

  /// 术数 id，与 `registry.dart` 一致
  final String kind;

  /// 显示名，如 "六爻纳甲"
  final String title;

  /// 一句话主结论
  final String headline;

  final String? subtitle;
  final List<ShushuSection> sections;
  final ShushuDiagram diagram;

  /// 卦象（自下而上 6 爻）
  final List<YaoLine> lines;

  /// 卡牌
  final List<DrawnCard> cards;

  /// 九宫格 9 格文本（按洛书顺序：巽离坤 / 震中兑 / 艮坎乾）
  final List<String> grid;

  /// 口径与免责：算法说明、流派差异。**必须显示**，不能藏在二级页。
  final String? disclaimer;

  /// 给解读接口的结构化上下文
  final Map<String, dynamic> aiContext;

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'title': title,
        'headline': headline,
        if (subtitle != null) 'subtitle': subtitle,
        'sections': sections.map((s) => s.toJson()).toList(),
        if (lines.isNotEmpty) 'lines': lines.map((l) => l.toJson()).toList(),
        if (cards.isNotEmpty) 'cards': cards.map((c) => c.toJson()).toList(),
        if (grid.isNotEmpty) 'grid': grid,
        if (disclaimer != null) 'disclaimer': disclaimer,
        'aiContext': aiContext,
      };
}

/// 输入校验：术数层的统一错误。
///
/// 与紫微一样，**非法输入必须抛错**，不允许静默给出一个看起来正常的盘。
class ShushuException implements Exception {
  ShushuException(this.message);
  final String message;

  @override
  String toString() => 'ShushuException: $message';
}

/// 把布尔序列转成卦象索引（乾=7 起，按先天八卦二进制）。
///
/// 约定：`bits[0]` 为最下爻，阳=1、阴=0。
int trigramBitsToIndex(List<bool> bits) {
  var v = 0;
  for (var i = 0; i < 3; i++) {
    if (bits[i]) v |= 1 << i;
  }
  return v;
}

/// 八卦二进制 → 名称索引（先天序：乾兑离震巽坎艮坤 = 7,6,5,4,3,2,1,0）
const List<String> kTrigramNames = [
  '坤', '艮', '坎', '巽', '震', '离', '兑', '乾',
];
