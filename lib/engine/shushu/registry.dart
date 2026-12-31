/// 术数目录：47 个术数入口（29 门可本地排盘 + 18 门 AI 解读）+ 40 个研习体系。
///
/// 三大主盘（紫微、八字、吠陀）有专属页面，不放在本目录里；按实际条目动态计数，
/// 页面与下载页统一展示「47 门独立术数」，不再写死已过时的口径数字。
library;

/// 输入类型，决定工作台展示哪种表单
enum ShushuInput {
  /// 只需此刻（时间起卦）
  moment,

  /// 需要出生信息（年月日时 + 性别）
  birth,

  /// 需要数字（报数起卦、抽牌种子）
  number,

  /// 需要姓名与笔画
  name,

  /// 需要两人出生信息
  pair,

  /// 需要坐向（阳宅）
  house,

  /// 需要图像（相术）
  image,

  /// 需要文字描述（解梦、问事）
  text,

  /// 无需输入
  none,
}

/// 一门术数
class ShushuDef {
  const ShushuDef({
    required this.id,
    required this.name,
    required this.category,
    required this.input,
    required this.brief,
    this.aiOnly = false,
    this.needsNetwork = false,
    this.serverMethod,
  });

  final String id;
  final String name;

  /// 命 / 卜 / 相 / 星 / 择 / 杂
  final String category;
  final ShushuInput input;
  final String brief;

  /// 本地只收集输入，结论完全由服务器模型给（相术、解梦、相图）
  final bool aiOnly;

  /// 结论依赖服务器（含 aiOnly）
  final bool needsNetwork;

  /// 解读时发给服务器的术数 id（服务器只认它登记过的 method）。
  /// 独立做的门在本地有自己的 id 与资料，但解读仍走服务器已登记的方法，
  /// 本门资料通过 refsText 一起给模型。null = 用自己的 id。
  final String? serverMethod;
}

/// 31 门可排盘
const List<ShushuDef> kPlayable = [
  // ── 卜 ──
  ShushuDef(
    id: 'liuyao',
    name: '六爻',
    category: '卜',
    input: ShushuInput.number,
    brief: '京房八宫纳甲，六亲六神俱全',
  ),
  ShushuDef(
    id: 'meihua',
    name: '梅花易数',
    category: '卜',
    input: ShushuInput.moment,
    brief: '时间起卦，体用生克',
  ),
  ShushuDef(
    id: 'buqua',
    name: '卜卦',
    category: '卜',
    input: ShushuInput.text,
    brief: '就具体事问卦，随机成爻',
  ),
  ShushuDef(
    id: 'qimen',
    name: '奇门遁甲',
    category: '卜',
    input: ShushuInput.moment,
    brief: '时家转盘，九宫八门八神',
  ),
  ShushuDef(
    id: 'daliuren',
    name: '大六壬',
    category: '卜',
    input: ShushuInput.moment,
    brief: '月将加时，四课三传',
  ),
  ShushuDef(
    id: 'taiyi',
    name: '太乙神数',
    category: '卜',
    input: ShushuInput.moment,
    brief: '积年推局，主客算（占国运与大事）',
  ),
  ShushuDef(
    id: 'jinkou',
    name: '金口诀',
    category: '卜',
    input: ShushuInput.number,
    brief: '地分将神贵神人元四课',
  ),
  ShushuDef(
    id: 'xiaoliuren',
    name: '小六壬',
    category: '卜',
    input: ShushuInput.moment,
    brief: '寅上起月，月日时三宫',
  ),

  // ── 命 ──
  ShushuDef(
    id: 'bazi-reverse',
    name: '八字 · 时辰反推',
    category: '命',
    input: ShushuInput.text,
    brief: '已知年月日与人生大事，反推出生时辰',
  ),
  ShushuDef(
    id: 'heming',
    name: '合盘',
    category: '命',
    input: ShushuInput.pair,
    brief: '五行互补与日支关系',
  ),
  ShushuDef(
    id: 'heluo',
    name: '河洛理数',
    category: '命',
    input: ShushuInput.birth,
    brief: '纳甲化数，先天卦与元堂爻',
  ),
  ShushuDef(
    id: 'yizhangjing',
    name: '达摩一掌经',
    category: '命',
    input: ShushuInput.birth,
    brief: '寅上起月定命宫，十二天星',
  ),
  ShushuDef(
    id: 'chenggu',
    name: '袁天罡称骨',
    category: '命',
    input: ShushuInput.birth,
    brief: '四柱称重，骨重七段',
  ),
  ShushuDef(
    id: 'numerology',
    name: '数灵学',
    category: '星',
    input: ShushuInput.birth,
    brief: '生命灵数与个人流年',
  ),

  // ── 星 ──
  ShushuDef(
    id: 'astrology',
    name: '西洋占星',
    category: '星',
    input: ShushuInput.birth,
    brief: '回归黄道，行星落座与相位',
  ),
  ShushuDef(
    id: 'qizheng',
    name: '七政四余',
    category: '星',
    input: ShushuInput.birth,
    brief: '恒星黄道，十一曜落宿',
  ),
  ShushuDef(
    id: 'qizheng-bu',
    name: '七政补',
    category: '星',
    input: ShushuInput.birth,
    brief: '七政落宫与四余补遗',
  ),

  // ── 择 ──
  ShushuDef(
    id: 'huangli',
    name: '黄历',
    category: '择',
    input: ShushuInput.moment,
    brief: '建除十二神与二十八宿',
  ),
  ShushuDef(
    id: 'huangji',
    name: '皇极经世',
    category: '择',
    input: ShushuInput.moment,
    brief: '元会运世',
  ),
  ShushuDef(
    id: 'wuyun',
    name: '五运六气',
    category: '择',
    input: ShushuInput.moment,
    brief: '岁运太过不及，司天在泉',
  ),

  // ── 相（阳宅）──
  ShushuDef(
    id: 'xuankong',
    name: '玄空飞星',
    category: '相',
    input: ShushuInput.house,
    brief: '运星山星向星三盘',
  ),
  ShushuDef(
    id: 'bazhai',
    name: '八宅',
    category: '相',
    input: ShushuInput.house,
    brief: '命卦宅卦与九星吉凶位',
  ),

  // ── 相（人相，走 AI）──
  ShushuDef(
    id: 'xiangshu',
    name: '相术',
    category: '相',
    // 网页端 METHOD_MAP：xiangshu = 按文字描述取象；照片识别走 xiangtu
    input: ShushuInput.text,
    brief: '按文字描述取象：三停五岳、掌纹三线',
    aiOnly: true,
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'xiangtu',
    name: '相图',
    category: '相',
    input: ShushuInput.image,
    brief: '图相参看，需上传图片',
    aiOnly: true,
    needsNetwork: true,
  ),

  // ── 杂 ──
  ShushuDef(
    id: 'tarot',
    name: '塔罗',
    category: '杂',
    input: ShushuInput.text,
    brief: '七十八张，多牌阵可选',
  ),
  ShushuDef(
    id: 'lenormand',
    name: '雷诺曼',
    category: '杂',
    input: ShushuInput.text,
    brief: '三十六张，重牌组组合义',
  ),
  ShushuDef(
    id: 'rune',
    name: '如尼占卜',
    category: '杂',
    input: ShushuInput.moment,
    brief: '二十四符，三符阵含正逆位',
  ),
  ShushuDef(
    id: 'dice',
    name: '骰子占卜',
    category: '杂',
    input: ShushuInput.moment,
    brief: '行星 × 星座 × 宫位三重骰',
  ),
  ShushuDef(
    id: 'ask',
    name: '问事解读',
    category: '杂',
    input: ShushuInput.text,
    brief: '依本门要义解读你写下的问题',
    aiOnly: true,
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'lingqian',
    name: '灵签',
    category: '杂',
    input: ShushuInput.number,
    brief: '签筒抽签，签文来自服务器',
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'name',
    name: '姓名五格',
    category: '杂',
    input: ShushuInput.name,
    brief: '五格三才，笔画由你填',
  ),
  ShushuDef(
    id: 'mbti',
    name: 'MBTI',
    category: '杂',
    input: ShushuInput.text,
    brief: '四维倾向计分',
  ),
  // ── 分开做的 14 门：各自独立入口 + 独立口径资料（见 data/method_notes.dart）──
  ShushuDef(
    id: 'mianxiang',
    name: '面相',
    category: '相',
    input: ShushuInput.image,
    brief: '三停五官、五岳四渎、十二宫；气色骨相痣相',
    serverMethod: 'xiangtu',
  ),
  ShushuDef(
    id: 'shouxiang',
    name: '手相',
    category: '相',
    input: ShushuInput.image,
    brief: '三大主线、掌丘、掌型、指纹与掌色',
    serverMethod: 'xiangtu',
  ),
  ShushuDef(
    id: 'face',
    name: '面相手相',
    category: '相',
    input: ShushuInput.text,
    brief: '三停五岳 / 掌型三主线结构化盘，可另传照片',
    serverMethod: 'xiangtu',
  ),
  ShushuDef(
    id: 'cezi',
    name: '测字拆字',
    category: '卜',
    input: ShushuInput.text,
    brief: '笔画五行、梅花起卦与增减离合四法',
  ),
  ShushuDef(
    id: 'mengzhan',
    name: '梦占',
    category: '卜',
    input: ShushuInput.text,
    brief: '周公解梦、敦煌梦书与梦林玄解的意象分类',
  ),
  ShushuDef(
    id: 'jiemeng',
    name: '周公解梦',
    category: '卜',
    input: ShushuInput.text,
    brief: '梦象五行分类与时辰梅花小象',
  ),
  ShushuDef(
    id: 'kabbalah',
    name: '卡巴拉本命',
    category: '命',
    input: ShushuInput.text,
    brief: '生命之树十质点、三柱与二十二路径',
  ),
  ShushuDef(
    id: 'geomancy',
    name: '西方地占术',
    category: '卜',
    input: ShushuInput.text,
    brief: '十六卦点阵盾牌：母女侄证人裁决',
  ),
  ShushuDef(
    id: 'human_design',
    name: '人类图',
    category: '命',
    input: ShushuInput.birth,
    brief: '64 闸门、通道、九中心与五大类型',
  ),
  ShushuDef(
    id: 'ogham',
    name: '凯尔特欧甘',
    category: '卜',
    input: ShushuInput.text,
    brief: '二十枝树文，单枝或三枝抽签',
  ),
  ShushuDef(
    id: 'mayan_tzolkin',
    name: '玛雅卓尔金历',
    category: '命',
    input: ShushuInput.birth,
    brief: 'GMT 584283 经典 260 天卓尔金历',
  ),
  ShushuDef(
    id: 'angel_numbers',
    name: '天使数字',
    category: '杂',
    input: ShushuInput.number,
    brief: '重复、镜像、递增与数根归约',
  ),
  ShushuDef(
    id: 'iching_west',
    name: '易经西传',
    category: '卜',
    input: ShushuInput.text,
    brief: '三硬币起卦，荣格共时性读法',
  ),
  ShushuDef(
    id: 'pendulum',
    name: '灵摆占卜',
    category: '卜',
    input: ShushuInput.text,
    brief: '四类摆向：肯定、暂缓、观察、换问',
  ),
  ShushuDef(
    id: 'crystal_healing',
    name: '水晶与脉轮',
    category: '相',
    input: ShushuInput.text,
    brief: '七脉轮定位、水晶与呼吸建议',
  ),
  ShushuDef(
    id: 'tasseography',
    name: '茶叶咖啡渣',
    category: '卜',
    input: ShushuInput.text,
    brief: '三十六符号与杯中三区',
  ),
  ShushuDef(
    id: 'tieban',
    name: '铁板神数',
    category: '命',
    input: ShushuInput.birth,
    brief: '太玄数、先天后天八卦与考刻框架',
  ),
  ShushuDef(
    id: 'west-palm',
    name: '西方手相',
    category: '相',
    input: ShushuInput.image,
    brief: '四元素掌型、八大掌丘、主线辅助线与指形',
    aiOnly: true,
    needsNetwork: true,
    serverMethod: 'xiangtu',
  ),
  ShushuDef(
    id: 'west-face',
    name: '西方面相 · 颅相',
    category: '相',
    input: ShushuInput.image,
    brief: '五官比例、轮廓、头骨凸起与神态',
    aiOnly: true,
    needsNetwork: true,
    serverMethod: 'xiangtu',
  ),
  ShushuDef(
    id: 'symbol',
    name: '符号与徽相',
    category: '相',
    input: ShushuInput.image,
    brief: '徽记、图腾、纹章与物象固有征象',
    aiOnly: true,
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'crystal',
    name: '水晶宝石相法',
    category: '相',
    input: ShushuInput.image,
    brief: '晶体形态、内含物、颜色与纹路',
    aiOnly: true,
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'sky',
    name: '天象征象',
    category: '相',
    input: ShushuInput.image,
    brief: '恒星本性、彗星、日月食、云象与光晕',
    aiOnly: true,
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'horary-astro',
    name: '卜卦占星',
    category: '卜',
    input: ShushuInput.text,
    brief: '以问事时刻起盘，看主星、征象星、相位与应期',
    aiOnly: true,
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'cup',
    name: '杯占',
    category: '卜',
    input: ShushuInput.image,
    brief: '咖啡渣、茶渣的形状、位置与象征图案',
    aiOnly: true,
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'candle',
    name: '烛占 · 烟占 · 蜡占',
    category: '卜',
    input: ShushuInput.image,
    brief: '火焰形态、烟走向与蜡液凝固形状',
    aiOnly: true,
    needsNetwork: true,
  ),
  ShushuDef(
    id: 'electional',
    name: '择时占星',
    category: '卜',
    input: ShushuInput.text,
    brief: '启动、签约、出行与仪式的择时',
    aiOnly: true,
    needsNetwork: true,
  ),

  ShushuDef(
    id: 'dream',
    name: '解梦',
    category: '杂',
    input: ShushuInput.text,
    brief: '述梦取象，AI 解读',
    aiOnly: true,
    needsNetwork: true,
  ),
];

/// 40 个研习类体系（以古籍与专书为主，不做排盘）
///
/// 这些不是"没做完"，而是**本来就不该做排盘**：
/// 它们的价值在文献与断语体系，硬做排盘只会产出假精度。
const List<(String, String)> kStudyOnly = [
  ('周易卦爻辞', '经传原文与爻辞'),
  ('京房易', '八宫世应与纳甲之源'),
  ('焦氏易林', '四千零九十六卦变占'),
  ('太玄经', '扬雄三进制拟易'),
  ('元包经', '卫元嵩拟易'),
  ('邵子神数', '邵雍一系推命'),
  ('南极神数', '神数类'),
  ('北极神数', '神数类'),
  ('紫微斗数全书', '紫微古籍总汇'),
  ('果老星宗', '七政四余经典'),
  ('星平会海', '星命合参'),
  ('三命通会', '八字集大成'),
  ('滴天髓', '八字理法'),
  ('子平真诠', '格局法经典'),
  ('穷通宝鉴', '调候用神'),
  ('渊海子平', '子平早期体系'),
  ('神峰通考', '病药说'),
  ('命理约言', '命理条辨'),
  ('卜筮正宗', '六爻经典'),
  ('增删卜易', '六爻实战'),
  ('梅花易数全书', '梅花源流'),
  ('六壬大全', '六壬总汇'),
  ('奇门遁甲统宗', '奇门古籍'),
  ('太乙金镜式经', '太乙古籍'),
  ('协纪辨方书', '择日官方体系'),
  ('象吉通书', '择日通书'),
  ('鳌头通书', '择日通书'),
  ('玉匣记', '民间日用杂占'),
  ('阳宅三要', '门主灶'),
  ('八宅明镜', '八宅经典'),
  ('沈氏玄空学', '玄空经典'),
  ('地理五诀', '堪舆五要素'),
  ('葬书', '郭璞葬法'),
  ('撼龙经', '杨筠松龙法'),
  ('疑龙经', '龙法辨疑'),
  ('麻衣神相', '相术经典'),
  ('神相全编', '相术总汇'),
  ('柳庄相法', '相法专书'),
  ('太清神鉴', '相术古籍'),
];

/// 全部体系数量（47 术数入口 + 40 研习体系 + 3 主盘 = 90，用于目录页计数）
int get totalSystems => kPlayable.length + kStudyOnly.length + 3; // + 紫微/八字/吠陀

/// 知识库 / 热更目录里的别名 → 本地术数 id。
const Map<String, String> kShushuAliases = {
  'zeji': 'huangli',
  'xingming': 'name',
  'runes': 'rune',
  'astro_dice': 'dice',
  'jiemeng': 'jiemeng',
  'dream': 'dream',
  'face': 'face',
  'mianxiang': 'mianxiang',
  'shouxiang': 'shouxiang',
};

/// 按 id 取定义（含别名）。
ShushuDef? shushuById(String id) {
  final resolved = kShushuAliases[id] ?? id;
  for (final d in kPlayable) {
    if (d.id == resolved || d.id == id) return d;
  }
  return null;
}
