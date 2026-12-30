/// 术数总目录（东玄 / 西玄 · 命 / 相 / 卜）——与网页端 lib/catalog.ts 同源同版。
///
/// 这是目录页、首页与排盘入口共用的唯一分类来源：只描述"有什么、在哪里、
/// 是否可用"，不承载排盘算法。新体系先登记为 dev / collecting / closed，
/// 避免凭空造功能。由 tools/gen_catalog.py 从 TS 源转换生成，不要手改。
library;

/// 传统：east = 东玄，west = 西玄。
enum MjTradition { east, west }

/// 命 / 相 / 卜。
enum MjPillar { ming, xiang, bu }

/// 可用状态。
enum MjSystemStatus { live, dev, collecting, closed }

class MjSystemEntry {
  const MjSystemEntry({
    required this.id,
    required this.name,
    required this.tradition,
    required this.pillar,
    required this.group,
    required this.desc,
    required this.status,
    this.route,
  });

  final String id;
  final String name;
  final MjTradition tradition;
  final MjPillar pillar;
  final String group;
  final String desc;
  final MjSystemStatus status;
  final String? route;
}

const List<MjSystemEntry> kSystems = [
  MjSystemEntry(
    id: 'east-ming-ziwei',
    name: '紫微斗数',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '禄命术',
    desc: '十四主星、十二宫、四化与运限；三合、飞星、钦天、中州等流派。',
    status: MjSystemStatus.live,
    route: '/chart',
  ),
  MjSystemEntry(
    id: 'east-ming-hepan',
    name: '紫微 · 双人合盘',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '关系合盘',
    desc: '两人命盘同盘对照，看关系结构、相处方式与彼此引动；与紫微斗数同源，不另起一套星曜。',
    status: MjSystemStatus.live,
    route: '/heming',
  ),
  MjSystemEntry(
    id: 'east-ming-bazi',
    name: '四柱八字',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '禄命术',
    desc: '年月日时四柱、藏干十神、神煞、大运流年；子平、盲派、梁湘润等体系。',
    status: MjSystemStatus.live,
    route: '/bazi',
  ),
  MjSystemEntry(
    id: 'east-ming-bazi-reverse',
    name: '八字 · 时辰反推',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '禄命术',
    desc: '已知年月日与几件人生大事，反推更可能的出生时辰；是四柱八字的补充，不是另一套命理。',
    status: MjSystemStatus.live,
    route: '/bazi-reverse',
  ),
  MjSystemEntry(
    id: 'east-ming-qizheng',
    name: '七政四余 · 命盘',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '星宗',
    desc: '以出生时刻立命：四柱命主、日月木火土金水七政，紫气月孛罗睺计都四余；二十八宿、命度与十二宫。',
    status: MjSystemStatus.live,
    route: '/qizheng',
  ),
  MjSystemEntry(
    id: 'east-bu-qizheng',
    name: '七政四余 · 卜卦',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '星占',
    desc: '月将加时、卯上安命，十二宫逆布；以当下星象占问具体事项，与命盘分开。',
    status: MjSystemStatus.live,
    route: '/qizheng-bu',
  ),
  MjSystemEntry(
    id: 'east-ming-heluo',
    name: '河洛理数',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '禄命术',
    desc: '纳甲化数诀出天数地数，定先天本命卦与元堂爻；四柱全化，本地排盘。',
    status: MjSystemStatus.live,
    route: '/heluo',
  ),
  MjSystemEntry(
    id: 'east-ming-huangji',
    name: '皇极经世',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '易学',
    desc: '元会运世的宏观时间框架，兼可推人命。',
    status: MjSystemStatus.live,
    route: '/huangji',
  ),
  MjSystemEntry(
    id: 'east-ming-wuyun',
    name: '五运六气',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '医易',
    desc: '以中运、司天在泉与主客之气看气候与体质倾向；只作作息调养参考，不做疾病诊断。',
    status: MjSystemStatus.live,
    route: '/wuyun',
  ),
  MjSystemEntry(
    id: 'east-ming-yizhang',
    name: '达摩一掌经',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '禄命术',
    desc: '寅上起月、月上起时定命宫，十二天星布十二宫，每宫十年。',
    status: MjSystemStatus.live,
    route: '/yizhangjing',
  ),
  MjSystemEntry(
    id: 'east-ming-chenggu',
    name: '袁天罡称骨',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '禄命术',
    desc: '年（六十甲子）、月、日、时四表分列重量，合计得骨重并按七段取要义。',
    status: MjSystemStatus.live,
    route: '/chenggu',
  ),
  MjSystemEntry(
    id: 'east-ming-xingming',
    name: '姓名学',
    tradition: MjTradition.east,
    pillar: MjPillar.ming,
    group: '名学',
    desc: '五格剖象与三才配置，笔画由用户自填；数理采通行 81 数表。',
    status: MjSystemStatus.live,
    route: '/name',
  ),
  MjSystemEntry(
    id: 'east-xiang-mianxiang',
    name: '面相',
    tradition: MjTradition.east,
    pillar: MjPillar.xiang,
    group: '形法',
    desc: '三停、五官、五岳、四渎、十二宫；气色、骨相、痣相与流年。',
    status: MjSystemStatus.live,
    route: '/mianxiang',
  ),
  MjSystemEntry(
    id: 'east-xiang-shouxiang',
    name: '手相',
    tradition: MjTradition.east,
    pillar: MjPillar.xiang,
    group: '形法',
    desc: '生命线、智慧线、感情线三大主线，掌丘、掌型、指纹与掌色。',
    status: MjSystemStatus.live,
    route: '/shouxiang',
  ),
  MjSystemEntry(
    id: 'east-xiang-bazhai',
    name: '八宅 · 飞星',
    tradition: MjTradition.east,
    pillar: MjPillar.xiang,
    group: '堪舆',
    desc: '命卦、游年八宅与紫白飞星。',
    status: MjSystemStatus.live,
    route: '/bazhai',
  ),
  MjSystemEntry(
    id: 'east-xiang-xuankong',
    name: '玄空宅盘',
    tradition: MjTradition.east,
    pillar: MjPillar.xiang,
    group: '堪舆',
    desc: '坐向、运盘、山星与向星飞布。',
    status: MjSystemStatus.live,
    route: '/xuankong',
  ),
  MjSystemEntry(
    id: 'east-bu-liuyao',
    name: '六爻纳甲',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '易占',
    desc: '铜钱起卦、装卦、世应、六亲、六神、动爻变爻与应期。',
    status: MjSystemStatus.live,
    route: '/liuyao',
  ),
  MjSystemEntry(
    id: 'east-bu-meihua',
    name: '梅花易数',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '易占',
    desc: '时间/数字/声音起卦，体用、互卦、变卦与外应。',
    status: MjSystemStatus.live,
    route: '/meihua',
  ),
  MjSystemEntry(
    id: 'east-bu-qimen',
    name: '奇门遁甲',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '三式',
    desc: '时/日/月/年/刻五家，转盘/飞盘，三奇六仪、八门九星八神。',
    status: MjSystemStatus.live,
    route: '/qimen',
  ),
  MjSystemEntry(
    id: 'east-bu-taiyi',
    name: '太乙神数',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '三式',
    desc: '太乙、文昌、始击、计神、主客算与十六神。',
    status: MjSystemStatus.live,
    route: '/taiyi',
  ),
  MjSystemEntry(
    id: 'east-bu-daliuren',
    name: '大六壬',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '三式',
    desc: '月将加时、四课三传、十二天将与九宗门课体。',
    status: MjSystemStatus.live,
    route: '/daliuren',
  ),
  MjSystemEntry(
    id: 'east-bu-jinkou',
    name: '金口诀',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '三式',
    desc: '人元、贵神、将神、地分四课取象。',
    status: MjSystemStatus.live,
    route: '/jinkou',
  ),
  MjSystemEntry(
    id: 'east-bu-xiaoliuren',
    name: '小六壬',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '三式',
    desc: '大安、留连、速喜、赤口、小吉、空亡六宫落点。',
    status: MjSystemStatus.live,
    route: '/xiaoliuren',
  ),
  MjSystemEntry(
    id: 'east-bu-ziwei-horary',
    name: '紫微卜卦',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '卦占',
    desc: '问事当下起紫微盘，取用神宫直看，来因宫辅参。',
    status: MjSystemStatus.live,
    route: '/buqua',
  ),
  MjSystemEntry(
    id: 'east-bu-cezi',
    name: '测字拆字',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '象占',
    desc: '以字形体势、偏旁、笔画与当下外应取象。',
    status: MjSystemStatus.dev,
    route: '/cezi',
  ),
  MjSystemEntry(
    id: 'east-bu-dream',
    name: '梦占',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '象占',
    desc: '周公解梦、敦煌梦书与梦林玄解的意象分类。',
    status: MjSystemStatus.live,
    route: '/mengzhan',
  ),
  MjSystemEntry(
    id: 'east-bu-lingqian',
    name: '签占',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '象占',
    desc: '观音、关帝、天后、黄大仙、车公、吕祖、月老等签谱。',
    status: MjSystemStatus.live,
    route: '/lingqian',
  ),
  MjSystemEntry(
    id: 'east-bu-zeji',
    name: '择吉 · 黄历',
    tradition: MjTradition.east,
    pillar: MjPillar.bu,
    group: '择吉',
    desc: '建除十二神、二十八宿值日、神煞宜忌与杨公/董公等择日法。',
    status: MjSystemStatus.live,
    route: '/huangli',
  ),
  MjSystemEntry(
    id: 'west-ming-astrology',
    name: '西洋占星',
    tradition: MjTradition.west,
    pillar: MjPillar.ming,
    group: '本命占星',
    desc: '黄道十二星座、行星、宫位、相位、接纳互容与推运。',
    status: MjSystemStatus.live,
    route: '/astrology',
  ),
  MjSystemEntry(
    id: 'west-ming-vedic',
    name: '吠陀占星',
    tradition: MjTradition.west,
    pillar: MjPillar.ming,
    group: '印度占星',
    desc: 'Jyotish 恒星黄道：上升、月亮宿、九曜与 Vimshottari 大运，由本地星历计算。',
    status: MjSystemStatus.live,
    route: '/vedic',
  ),
  MjSystemEntry(
    id: 'west-ming-mbti',
    name: 'MBTI 性格',
    tradition: MjTradition.west,
    pillar: MjPillar.ming,
    group: '现代类型学',
    desc: '四维性格倾向测评，用来看沟通与工作方式；只讲倾向，不做命理断言或能力高低判断。',
    status: MjSystemStatus.live,
    route: '/mbti',
  ),
  MjSystemEntry(
    id: 'west-ming-numerology',
    name: '数灵学',
    tradition: MjTradition.west,
    pillar: MjPillar.ming,
    group: '数字神秘学',
    desc: '生命灵数、生日数、成熟数与个人流年；姓名相关数需拉丁字母姓名，暂不给。',
    status: MjSystemStatus.live,
    route: '/numerology',
  ),
  MjSystemEntry(
    id: 'west-ming-kabbalah',
    name: '卡巴拉本命',
    tradition: MjTradition.west,
    pillar: MjPillar.ming,
    group: '犹太神秘学',
    desc: '生命之树源质、路径与希伯来字母对应，依生辰与名字看灵魂路径。',
    status: MjSystemStatus.dev,    route: '/kabbalah',

  ),
  MjSystemEntry(
    id: 'west-xiang-palm',
    name: '西方手相',
    tradition: MjTradition.west,
    pillar: MjPillar.xiang,
    group: '形法',
    desc: '四元素掌型、八大掌丘、主线、辅助线、印记、指形与指纹；需上传照片。',
    status: MjSystemStatus.dev,
    route: '/west-palm',
  ),
  MjSystemEntry(
    id: 'west-xiang-face',
    name: '西方面相 · 颅相',
    tradition: MjTradition.west,
    pillar: MjPillar.xiang,
    group: '形法',
    desc: '五官比例、轮廓、头骨凸起、面部线条与神态；需上传照片。',
    status: MjSystemStatus.dev,
    route: '/west-face',
  ),
  MjSystemEntry(
    id: 'west-xiang-symbol',
    name: '符号与徽相',
    tradition: MjTradition.west,
    pillar: MjPillar.xiang,
    group: '象征学',
    desc: '徽记、图腾、纹章、动物/植物/宝石象征与物象固有征象。',
    status: MjSystemStatus.dev,    route: '/symbol',

  ),
  MjSystemEntry(
    id: 'west-xiang-crystal',
    name: '水晶宝石相法',
    tradition: MjTradition.west,
    pillar: MjPillar.xiang,
    group: '物相',
    desc: '晶体形态、内含物、颜色与纹路对应的能量属性；需上传照片由视觉模型判读。',
    status: MjSystemStatus.dev,
    route: '/crystal',
  ),
  MjSystemEntry(
    id: 'west-xiang-sky',
    name: '天象征象',
    tradition: MjTradition.west,
    pillar: MjPillar.xiang,
    group: '天象',
    desc: '恒星本性、彗星、日月食、云象与光晕；需上传照片由视觉模型判读。',
    status: MjSystemStatus.dev,
    route: '/sky',
  ),
  MjSystemEntry(
    id: 'west-bu-horary',
    name: '卜卦占星',
    tradition: MjTradition.west,
    pillar: MjPillar.bu,
    group: '占星占卜',
    desc: '以问事时刻起盘，看主星、征象星、相位、宫位与应期。',
    status: MjSystemStatus.dev,
    route: '/horary-astro',
  ),
  MjSystemEntry(
    id: 'west-bu-tarot',
    name: '塔罗',
    tradition: MjTradition.west,
    pillar: MjPillar.bu,
    group: '牌卡',
    desc: '大阿卡纳 22 张、小阿卡纳 56 张；三牌阵、凯尔特十字等。',
    status: MjSystemStatus.live,
    route: '/tarot',
  ),
  MjSystemEntry(
    id: 'west-bu-lenormand',
    name: '雷诺曼',
    tradition: MjTradition.west,
    pillar: MjPillar.bu,
    group: '牌卡',
    desc: '36 张雷诺曼牌，按牌与牌的组合、三张或九宫牌阵作生活化叙事；与塔罗分开取用。',
    status: MjSystemStatus.live,
    route: '/lenormand',
  ),
  MjSystemEntry(
    id: 'west-bu-rune',
    name: '如尼占卜',
    tradition: MjTradition.west,
    pillar: MjPillar.bu,
    group: '符文',
    desc: 'Elder Futhark 二十四符抽取，三符阵含正逆位；同刻起课可复现。',
    status: MjSystemStatus.live,
    route: '/rune',
  ),
  MjSystemEntry(
    id: 'west-bu-dice',
    name: '骰子占卜',
    tradition: MjTradition.west,
    pillar: MjPillar.bu,
    group: '杂占',
    desc: '行星骰（七政）× 星座骰（十二宫）× 宫位骰，一千零八种组合取象。',
    status: MjSystemStatus.live,
    route: '/dice',
  ),
  MjSystemEntry(
    id: 'west-bu-cup',
    name: '杯占',
    tradition: MjTradition.west,
    pillar: MjPillar.bu,
    group: '杂占',
    desc: '咖啡渣、茶渣的形状、位置与象征图案。',
    status: MjSystemStatus.dev,    route: '/cup',

  ),
  MjSystemEntry(
    id: 'west-bu-candle',
    name: '烛占 · 烟占 · 蜡占',
    tradition: MjTradition.west,
    pillar: MjPillar.bu,
    group: '杂占',
    desc: '火焰形态、烟走向与蜡液凝固形状。',
    status: MjSystemStatus.dev,    route: '/candle',

  ),
  MjSystemEntry(
    id: 'west-bu-electional',
    name: '择时占星',
    tradition: MjTradition.west,
    pillar: MjPillar.bu,
    group: '占星择时',
    desc: '启动事务、签约、出行与仪式的择时，看行星力量、相位与上升。',
    status: MjSystemStatus.dev,    route: '/electional',

  ),
];

/// 状态文案（与网页 STATUS_META 一致）。
String statusLabel(MjSystemStatus s) => switch (s) {
      MjSystemStatus.live => '可用',
      MjSystemStatus.dev => '可排盘',
      MjSystemStatus.collecting => '资料补全',
      MjSystemStatus.closed => '仅研习',
    };

/// 传统文案。
String traditionName(MjTradition t) => t == MjTradition.east ? '东玄' : '西玄';

/// 柱文案。
String pillarName(MjPillar p) => switch (p) {
      MjPillar.ming => '命',
      MjPillar.xiang => '相',
      MjPillar.bu => '卜',
    };

/// 试运行说明：条目自身没有专属页时，交代它借用哪一门已开放的排盘。
///
/// 只有**同一法脉**才允许借用（同一 route 下已开放的那一门）；
/// 找不到同法脉的，宁可让入口失效，也不许挂到别的门上——那是假精度。
/// 目录页与知识库共用这一份，避免两处口径漂移。
String? trialNoteOf(MjSystemEntry e) {
  if (e.status == MjSystemStatus.live) return null;
  final route = e.route;
  const aiRoutes = {
    '/xiangtu', '/xiangshu', '/dream', '/ask',
    '/mianxiang', '/shouxiang', '/cezi', '/mengzhan', '/kabbalah',
    '/west-palm', '/west-face', '/symbol', '/crystal', '/sky',
    '/horary-astro', '/cup', '/candle', '/electional',
  };
  if (aiRoutes.contains(route)) {
    return '「${e.name}」需上传图片或描述，联网后由智能解读判读；'
        '本机不做图像分析，也不缓存照片。';
  }
  String? host;
  for (final other in kSystems) {
    if (other.id == e.id) continue;
    if (other.route != route) continue;
    if (other.status != MjSystemStatus.live) continue;
    host = other.name;
    break;
  }
  if (host == null) {
    return e.status == MjSystemStatus.closed
        ? '「${e.name}」依赖家传条文库，本 App 未收录，此处只作研习。'
        : '「${e.name}」的排盘口径仍在补全，暂不代拟断语。';
  }
  return '「${e.name}」与「$host」同法脉，排盘用同一引擎；'
      '断语的侧重不同，看盘时以本门的取象为准。';
}

/// 按传统 + 柱筛选（pillar 为 null = 全部）。
List<MjSystemEntry> filterSystems(MjTradition t, MjPillar? p) => kSystems
    .where((e) => e.tradition == t && (p == null || e.pillar == p))
    .toList();

/// 路由路径 → 工作台术数 id（专属页由目录页单独分派）。
const Map<String, String> kRouteToWorkbenchId = {
  '/liuyao': 'liuyao',
  '/meihua': 'meihua',
  '/qimen': 'qimen',
  '/daliuren': 'daliuren',
  '/taiyi': 'taiyi',
  '/jinkou': 'jinkou',
  '/xiaoliuren': 'xiaoliuren',
  '/bazi-reverse': 'bazi-reverse',
  '/astrology': 'astrology',
  '/qizheng': 'qizheng',
  '/qizheng-bu': 'qizheng-bu',
  '/huangli': 'huangli',
  '/huangji': 'huangji',
  '/wuyun': 'wuyun',
  '/xuankong': 'xuankong',
  '/bazhai': 'bazhai',
  '/xiangshu': 'xiangshu',
  '/xiangtu': 'xiangtu',
  '/tarot': 'tarot',
  '/lenormand': 'lenormand',
  '/lingqian': 'lingqian',
  '/mbti': 'mbti',
  '/name': 'name',
  '/heluo': 'heluo',
  '/yizhangjing': 'yizhangjing',
  '/chenggu': 'chenggu',
  '/numerology': 'numerology',
  '/rune': 'rune',
  '/dice': 'dice',
  '/ask': 'ask',
  '/dream': 'dream',
  '/mianxiang': 'mianxiang',
  '/shouxiang': 'shouxiang',
  '/cezi': 'cezi',
  '/mengzhan': 'mengzhan',
  '/kabbalah': 'kabbalah',
  '/west-palm': 'west-palm',
  '/west-face': 'west-face',
  '/symbol': 'symbol',
  '/crystal': 'crystal',
  '/sky': 'sky',
  '/horary-astro': 'horary-astro',
  '/cup': 'cup',
  '/candle': 'candle',
  '/electional': 'electional',
};
