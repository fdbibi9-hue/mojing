/// 紫微知识库的词条骨架：14 主星 × 13 宫位专题。
///
/// 与网页端 `lib/seo/knowledge.ts` + `lib/ziwei/db-analysis.ts` 的公开部分同源：
/// 主星名、拼音 slug、专题键、专题文案、宫位名、主星简介。
/// 线上专有论断库（STAR_DB）不在开源范围内，详情页按网页端同一策略
/// 用「主星简介 + 站内古籍原文对照」兜底，不伪造断语。
library;

/// 一个专题（宫位语境）。
class MjTopic {
  const MjTopic({
    required this.key,
    required this.label,
    required this.palace,
  });

  /// 路由键，与网页端 URL 一致（如 overview / love）。
  final String key;

  /// 中文专题名（命格总览 / 感情婚姻……）。
  final String label;

  /// 对应宫位名，不带「宫」字（命 / 夫妻 / 官禄……）。
  final String palace;

  /// 展示用「XX宫」。
  String get palaceLabel => palace.endsWith('宫') ? palace : '$palace宫';
}

/// 13 个专题，顺序与网页端 ALL_TOPICS 完全一致。
const List<MjTopic> kTopics = [
  MjTopic(key: 'overview', label: '命格总览', palace: '命宫'),
  MjTopic(key: 'personality', label: '性格特质', palace: '命宫'),
  MjTopic(key: 'love', label: '感情婚姻', palace: '夫妻'),
  MjTopic(key: 'career', label: '事业职业', palace: '官禄'),
  MjTopic(key: 'wealth', label: '财富运势', palace: '财帛'),
  MjTopic(key: 'health', label: '健康状况', palace: '疾厄'),
  MjTopic(key: 'family', label: '兄弟合伙', palace: '兄弟'),
  MjTopic(key: 'children', label: '子女缘分', palace: '子女'),
  MjTopic(key: 'move', label: '迁移外出', palace: '迁移'),
  MjTopic(key: 'friends', label: '人际贵人', palace: '仆役'),
  MjTopic(key: 'home', label: '田宅不动产', palace: '田宅'),
  MjTopic(key: 'spirit', label: '精神福德', palace: '福德'),
  MjTopic(key: 'parents', label: '父母长辈', palace: '父母'),
];

MjTopic topicOf(String key) =>
    kTopics.firstWhere((t) => t.key == key, orElse: () => kTopics.first);

/// 宫名（命宫 / 父母 / 夫妻宫…）→ 知识库专题键。
///
/// 命宫同时对应「命格总览」与「性格特质」，盘面跳转默认落到命格总览。
String topicKeyForPalaceName(String palaceName) {
  var bare = palaceName.trim();
  if (bare.endsWith('宫')) {
    bare = bare.substring(0, bare.length - 1);
  }
  if (bare == '命' || bare.isEmpty) return 'overview';
  for (final t in kTopics) {
    var p = t.palace;
    if (p.endsWith('宫')) p = p.substring(0, p.length - 1);
    if (p == bare) return t.key;
  }
  return 'overview';
}

/// 十四主星（顺序与网页端一致）。
const List<String> kAllStars = [
  '紫微', '天机', '太阳', '武曲', '天同', '廉贞', '天府',
  '太阴', '贪狼', '巨门', '天相', '天梁', '七杀', '破军',
];

/// 主星 → 拼音 slug（路由用）。
const Map<String, String> kStarSlug = {
  '紫微': 'ziwei',
  '天机': 'tianji',
  '太阳': 'taiyang',
  '武曲': 'wuqu',
  '天同': 'tiantong',
  '廉贞': 'lianzhen',
  '天府': 'tianfu',
  '太阴': 'taiyin',
  '贪狼': 'tanlang',
  '巨门': 'jumen',
  '天相': 'tianxiang',
  '天梁': 'tianliang',
  '七杀': 'qisha',
  '破军': 'pojun',
};

/// slug → 主星。
final Map<String, String> kSlugStar = {
  for (final e in kStarSlug.entries) e.value: e.key,
};

/// 主星一句话简介（网页端 STAR_BRIEF_SEO 同文）。
const Map<String, String> kStarBrief = {
  '紫微': '紫微为北斗主星，象征统筹、秩序与责任。落命主多有领导意识，适合在团队中承担组织与决策角色。',
  '天机': '天机为智慧与变通之星，象征思考、策划与应变。落命主反应灵活，适合研究、参谋与策划类工作。',
  '太阳': '太阳为光明与名誉之星，象征公开、担当与传播。落命主坦率热心，适合公共服务、教育与传媒方向。',
  '武曲': '武曲为执行与理财之星，象征务实、决断与资源管理。落命主做事果断，适合实业、金融与项目执行。',
  '天同': '天同为和缓与享受之星，象征亲和、松弛与生活感。落命主性情温和，重视生活品质与人际舒适度。',
  '廉贞': '廉贞为才艺与规范之星，象征多才、边界与自我要求。落命主多才多艺，情感表达丰富，适合需要专业规范的领域。',
  '天府': '天府为库藏与稳重之星，象征积累、保守与秩序。落命主稳重端正，善于管理资源与长期规划。',
  '太阴': '太阴为细腻与积累之星，象征内敛、审美与照顾。落命主情感细腻，重视家庭氛围与生活质感。',
  '贪狼': '贪狼为才艺与社交之星，象征好奇、表达与连接。落命主兴趣广泛，社交能力强，适合创意与传播方向。',
  '巨门': '巨门为表达与辨析之星，象征口才、研究与合作边界。落命主表达清晰，适合法律、教育、传媒与研究工作。',
  '天相': '天相为辅助与规范之星，象征协作、公正与服务。落命主忠厚稳重，适合行政、法务与协调类工作。',
  '天梁': '天梁为经验与照拂之星，象征长辈缘、专业与化解。落命主乐于助人，适合法律、医学、教育、公益等专业领域。',
  '七杀': '七杀为行动与突破之星，象征果断、执行与担当。落命主刚毅独立，适合公共安全、工程、创业等需要执行力的领域。',
  '破军': '破军为变革与开创之星，象征重组、创新与试错。落命主敢于尝试，适合技术、创意与转型项目。',
};

/// 182 = 14 × 13。
const int kTopicCount = 182;
