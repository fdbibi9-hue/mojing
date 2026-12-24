/**
 * 术数总目录 — 东玄 / 西玄 · 命 / 相 / 卜
 *
 * 这是导航、首页、知识库与排盘入口共用的唯一分类来源。
 * 只描述“有什么、在哪里、是否可用”，不承载排盘算法。
 * 新体系先登记为 dev / collecting / closed，避免凭空造功能。
 */

export type Tradition = 'east' | 'west';
export type Pillar = 'ming' | 'xiang' | 'bu';
export type SystemStatus = 'live' | 'dev' | 'closed' | 'collecting';

export interface SystemEntry {
  id: string;
  name: string;
  en?: string;
  tradition: Tradition;
  pillar: Pillar;
  group: string;
  desc: string;
  route?: string;
  status: SystemStatus;
  /** 首页/知识库的重点条目 */
  featured?: boolean;
  /** 知识库已有资料的入口；没有就显示“资料收集中” */
  knowledge?: string;
}

export const TRADITIONS: { id: Tradition; name: string; en: string; note: string }[] = [
  { id: 'east', name: '东玄', en: 'EASTERN', note: '中国传统术数 · 命相卜' },
  { id: 'west', name: '西玄', en: 'WESTERN', note: '西方神秘学 · 命相卜' },
];

export const PILLARS: { id: Pillar; name: string; en: string; note: string }[] = [
  { id: 'ming', name: '命', en: 'NATAL', note: '以出生时间或命定参数推一生' },
  { id: 'xiang', name: '相', en: 'FORM', note: '观形貌、观环境断吉凶' },
  { id: 'bu', name: '卜', en: 'DIVINATION', note: '因事起占，问一时吉凶' },
];

export const STATUS_META: Record<SystemStatus, { label: string; tone: string }> = {
  live: { label: '可用', tone: 'live' },
  dev: { label: '正在开发', tone: 'dev' },
  collecting: { label: '资料收集中', tone: 'collecting' },
  closed: { label: '暂不开放', tone: 'closed' },
};

export const SYSTEMS: SystemEntry[] = [
  // ───────────────────────── 东玄 · 命 ─────────────────────────
  {
    id: 'east-ming-ziwei', name: '紫微斗数', en: 'ZI WEI DOU SHU', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '十四主星、十二宫、四化与运限；三合、飞星、钦天、中州等流派。',
    route: '/chart', status: 'live', featured: true, knowledge: '/knowledge',
  },
  {
    id: 'east-ming-hepan', name: '紫微 · 双人合盘', en: 'COMPATIBILITY', tradition: 'east', pillar: 'ming',
    group: '关系合盘', desc: '两人命盘同盘对照，看关系结构、相处方式与彼此引动；与紫微斗数同源，不另起一套星曜。',
    route: '/heming', status: 'live',
  },
  {
    id: 'east-ming-bazi', name: '四柱八字', en: 'BAZI', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '年月日时四柱、藏干十神、神煞、大运流年；子平、盲派、梁湘润等体系。',
    route: '/bazi', status: 'live', featured: true, knowledge: '/knowledge-datasets?set=bazi',
  },
  {
    id: 'east-ming-bazi-reverse', name: '八字 · 时辰反推', en: 'BAZI REVERSE', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '已知年月日与几件人生大事，反推更可能的出生时辰；是四柱八字的补充，不是另一套命理。',
    route: '/bazi-reverse', status: 'live',
  },
  {
    id: 'east-ming-qizheng', name: '七政四余 · 命盘', en: 'QI ZHENG NATAL', tradition: 'east', pillar: 'ming',
    group: '星宗', desc: '以出生时刻立命：四柱命主、日月木火土金水七政，紫气月孛罗睺计都四余；二十八宿、命度与十二宫。',
    route: '/qizheng', status: 'live', featured: true,
  },
  {
    id: 'east-bu-qizheng', name: '七政四余 · 卜卦', en: 'QI ZHENG HORARY', tradition: 'east', pillar: 'bu',
    group: '星占', desc: '月将加时、卯上安命，十二宫逆布；以当下星象占问具体事项，与命盘分开。',
    route: '/qizheng-bu', status: 'live', featured: true,
  },
  {
    id: 'east-ming-heluo', name: '河洛理数', en: 'HE LUO', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '河图洛书配先后天卦，以命卦推一生；资料与算法正在整理。',
    status: 'dev',
  },
  {
    id: 'east-ming-tieban', name: '铁板神数', en: 'TIE BAN', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '以考刻分推六亲与人生条文；本系统暂不开放。',
    status: 'closed',
  },
  {
    id: 'east-ming-shaozi', name: '邵子神数', en: 'SHAO ZI', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '邵雍一脉的命理神数，重条文与卦数；正在整理排盘口径。',
    status: 'dev',
  },
  {
    id: 'east-ming-huangji', name: '皇极经世', en: 'HUANG JI', tradition: 'east', pillar: 'ming',
    group: '易学', desc: '元会运世的宏观时间框架，兼可推人命。',
    route: '/huangji', status: 'live', knowledge: '/knowledge-datasets?set=huangji',
  },
  {
    id: 'east-ming-wuyun', name: '五运六气', en: 'WU YUN LIU QI', tradition: 'east', pillar: 'ming',
    group: '医易', desc: '以中运、司天在泉与主客之气看气候与体质倾向；只作作息调养参考，不做疾病诊断。',
    route: '/wuyun', status: 'live',
  },
  {
    id: 'east-ming-taiyi', name: '太乙命法', en: 'TAI YI MING', tradition: 'east', pillar: 'ming',
    group: '三式', desc: '由太乙式衍生的人身命法，与太乙神数国运占分开整理。',
    status: 'dev',
  },
  {
    id: 'east-ming-yizhang', name: '达摩一掌经', en: 'YI ZHANG', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '十二宫天贵、天厄、天权等，以掌诀推命中段落。',
    status: 'dev',
  },
  {
    id: 'east-ming-chenggu', name: '袁天罡称骨', en: 'CHENG GU', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '年月日时各定骨重，合计断贵贱；轻量算法可先做。',
    status: 'dev',
  },
  {
    id: 'east-ming-xingming', name: '姓名学', en: 'NAME STUDY', tradition: 'east', pillar: 'ming',
    group: '名学', desc: '五格剖象、三才配置、笔画/字形/音韵五行，兼及生肖取名与公司命名。',
    status: 'dev',
  },
  {
    id: 'east-ming-shengxiao', name: '生肖与属相', en: 'ZODIAC', tradition: 'east', pillar: 'ming',
    group: '禄命术', desc: '六十甲子纳音、生肖冲合与流年运程。',
    status: 'dev',
  },

  // ───────────────────────── 东玄 · 相 ─────────────────────────
  {
    id: 'east-xiang-mianxiang', name: '面相', en: 'FACE READING', tradition: 'east', pillar: 'xiang',
    group: '形法', desc: '三停、五官、五岳、四渎、十二宫；气色、骨相、痣相与流年。',
    route: '/xiangtu', status: 'live', featured: true, knowledge: '/knowledge-datasets?set=face',
  },
  {
    id: 'east-xiang-shouxiang', name: '手相', en: 'PALMISTRY', tradition: 'east', pillar: 'xiang',
    group: '形法', desc: '生命线、智慧线、感情线三大主线，掌丘、掌型、指纹与掌色。',
    route: '/xiangtu', status: 'live', knowledge: '/knowledge-datasets?set=face',
  },
  {
    id: 'east-xiang-tixiang', name: '体相', en: 'BODY READING', tradition: 'east', pillar: 'xiang',
    group: '形法', desc: '五行形人、身形、背腹足步、声相与摸骨。',
    status: 'dev',
  },
  {
    id: 'east-xiang-fengshui', name: '相地 · 风水', en: 'FENG SHUI', tradition: 'east', pillar: 'xiang',
    group: '堪舆', desc: '形势派峦头与理气派；八宅、玄空、三合、九星翻卦；阳宅与阴宅。',
    route: '/bazhai', status: 'live', featured: true,
  },
  {
    id: 'east-xiang-bazhai', name: '八宅 · 飞星', en: 'BA ZHAI', tradition: 'east', pillar: 'xiang',
    group: '堪舆', desc: '命卦、游年八宅与紫白飞星。',
    route: '/bazhai', status: 'live',
  },
  {
    id: 'east-xiang-xuankong', name: '玄空宅盘', en: 'XUAN KONG', tradition: 'east', pillar: 'xiang',
    group: '堪舆', desc: '坐向、运盘、山星与向星飞布。',
    route: '/xuankong', status: 'live',
  },
  {
    id: 'east-xiang-wuxiang', name: '物相', en: 'OBJECT OMENS', tradition: 'east', pillar: 'xiang',
    group: '形法', desc: '相马、相牛、相鹰、相犬、相鸡、相剑、相玉、相印与相器。',
    status: 'dev',
  },
  {
    id: 'east-xiang-wangqi', name: '望气', en: 'QI WATCHING', tradition: 'east', pillar: 'xiang',
    group: '形法', desc: '地气、国气、宅气与人身之气；常与星占、风水交叉。',
    status: 'dev',
  },

  // ───────────────────────── 东玄 · 卜 ─────────────────────────
  {
    id: 'east-bu-liuyao', name: '六爻纳甲', en: 'LIU YAO', tradition: 'east', pillar: 'bu',
    group: '易占', desc: '铜钱起卦、装卦、世应、六亲、六神、动爻变爻与应期。',
    route: '/liuyao', status: 'live', featured: true,
  },
  {
    id: 'east-bu-meihua', name: '梅花易数', en: 'MEI HUA', tradition: 'east', pillar: 'bu',
    group: '易占', desc: '时间/数字/声音起卦，体用、互卦、变卦与外应。',
    route: '/meihua', status: 'live', knowledge: '/knowledge-datasets?set=meihua',
  },
  {
    id: 'east-bu-jiaoshi', name: '焦氏易林', en: 'JIAO SHI', tradition: 'east', pillar: 'bu',
    group: '易占', desc: '六十四卦变四千零九十六卦，按卦林条目取象。',
    status: 'dev',
  },
  {
    id: 'east-bu-qimen', name: '奇门遁甲', en: 'QI MEN', tradition: 'east', pillar: 'bu',
    group: '三式', desc: '时/日/月/年/刻五家，转盘/飞盘，三奇六仪、八门九星八神。',
    route: '/qimen', status: 'live', featured: true,
  },
  {
    id: 'east-bu-taiyi', name: '太乙神数', en: 'TAI YI', tradition: 'east', pillar: 'bu',
    group: '三式', desc: '太乙、文昌、始击、计神、主客算与十六神。',
    route: '/taiyi', status: 'live',
  },
  {
    id: 'east-bu-daliuren', name: '大六壬', en: 'DA LIU REN', tradition: 'east', pillar: 'bu',
    group: '三式', desc: '月将加时、四课三传、十二天将与九宗门课体。',
    route: '/daliuren', status: 'live',
  },
  {
    id: 'east-bu-jinkou', name: '金口诀', en: 'JIN KOU', tradition: 'east', pillar: 'bu',
    group: '三式', desc: '人元、贵神、将神、地分四课取象。',
    route: '/jinkou', status: 'live',
  },
  {
    id: 'east-bu-xiaoliuren', name: '小六壬', en: 'XIAO LIU REN', tradition: 'east', pillar: 'bu',
    group: '三式', desc: '大安、留连、速喜、赤口、小吉、空亡六宫落点。',
    route: '/xiaoliuren', status: 'live',
  },
  {
    id: 'east-bu-ziwei-horary', name: '紫微卜卦', en: 'ZI WEI HORARY', tradition: 'east', pillar: 'bu',
    group: '卦占', desc: '问事当下起紫微盘，取用神宫直看，来因宫辅参。',
    route: '/buqua', status: 'live', featured: true,
  },
  {
    id: 'east-bu-cezi', name: '测字拆字', en: 'CHARACTER OMEN', tradition: 'east', pillar: 'bu',
    group: '象占', desc: '以字形体势、偏旁、笔画与当下外应取象。',
    status: 'dev',
  },
  {
    id: 'east-bu-dream', name: '梦占', en: 'DREAM OMEN', tradition: 'east', pillar: 'bu',
    group: '象占', desc: '周公解梦、敦煌梦书与梦林玄解的意象分类。',
    route: '/dream', status: 'live',
  },
  {
    id: 'east-bu-lingqian', name: '签占', en: 'LOTS', tradition: 'east', pillar: 'bu',
    group: '象占', desc: '观音、关帝、天后、黄大仙、车公、吕祖、月老等签谱。',
    route: '/lingqian', status: 'live',
  },
  {
    id: 'east-bu-fuji', name: '扶乩 · 请紫姑', en: 'PLANCHETTE', tradition: 'east', pillar: 'bu',
    group: '象占', desc: '扶鸾降笔与请紫姑的民俗占法。',
    status: 'closed',
  },
  {
    id: 'east-bu-chenwei', name: '谶纬 · 图谶', en: 'PROPHECY', tradition: 'east', pillar: 'bu',
    group: '象占', desc: '推背图、烧饼歌、梅花诗、诸葛马前课等谶纬文本。',
    status: 'dev',
  },
  {
    id: 'east-bu-minjian', name: '民间兆占', en: 'FOLK OMENS', tradition: 'east', pillar: 'bu',
    group: '象占', desc: '眼跳、耳热、耳鸣、喷嚏、灯花、镜听、灶卦、筷卜、蛋卜、米卜等。',
    status: 'dev',
  },
  {
    id: 'east-bu-dongwu', name: '动物占', en: 'ANIMAL OMENS', tradition: 'east', pillar: 'bu',
    group: '象占', desc: '鸟占、鹊噪、鸡卜、羊骨卜、牛骨卜与竹卜。',
    status: 'dev',
  },
  {
    id: 'east-bu-guibu', name: '龟卜', en: 'TURTLE ORACLE', tradition: 'east', pillar: 'bu',
    group: '龟卜', desc: '甲骨灼兆、卜辞契刻与《史记·龟策列传》。',
    status: 'dev',
  },
  {
    id: 'east-bu-zeji', name: '择吉 · 黄历', en: 'ELECTION', tradition: 'east', pillar: 'bu',
    group: '择吉', desc: '建除十二神、二十八宿值日、神煞宜忌与杨公/董公等择日法。',
    route: '/huangli', status: 'live', featured: true,
  },

  // ───────────────────────── 西玄 · 命 ─────────────────────────
  {
    id: 'west-ming-astrology', name: '西洋占星', en: 'NATAL ASTROLOGY', tradition: 'west', pillar: 'ming',
    group: '本命占星', desc: '黄道十二星座、行星、宫位、相位、接纳互容与推运。',
    route: '/astrology', status: 'live', featured: true,
  },
  {
    id: 'west-ming-vedic', name: '吠陀占星', en: 'VEDIC ASTROLOGY', tradition: 'west', pillar: 'ming',
    group: '印度占星', desc: 'Jyotish 恒星黄道：上升、月亮宿、九曜与 Vimshottari 大运，由本地星历计算。',
    route: '/vedic', status: 'live', featured: true,
  },
  {
    id: 'west-ming-mbti', name: 'MBTI 性格', en: 'MBTI', tradition: 'west', pillar: 'ming',
    group: '现代类型学', desc: '四维性格倾向测评，用来看沟通与工作方式；只讲倾向，不做命理断言或能力高低判断。',
    route: '/mbti', status: 'live',
  },
  {
    id: 'west-ming-numerology', name: '数灵学', en: 'NUMEROLOGY', tradition: 'west', pillar: 'ming',
    group: '数字神秘学', desc: '生命灵数、生日数、表达数、灵魂冲动数、成熟数与个人流年。',
    status: 'dev',
  },
  {
    id: 'west-ming-kabbalah', name: '卡巴拉本命', en: 'KABBALAH', tradition: 'west', pillar: 'ming',
    group: '犹太神秘学', desc: '生命之树源质、路径与希伯来字母对应，依生辰与名字看灵魂路径。',
    status: 'dev',
  },
  {
    id: 'west-ming-palm', name: '西方手相本命', en: 'WESTERN PALM', tradition: 'west', pillar: 'ming',
    group: '本命相法', desc: '四元素掌型、掌丘、主线与印记，判性格天赋与终身体质倾向。',
    status: 'dev',
  },
  {
    id: 'west-ming-rune', name: '本命符文', en: 'NATAL RUNES', tradition: 'west', pillar: 'ming',
    group: '符文', desc: '北欧如尼与凯尔特符号，按出生时间取本命守护符。',
    status: 'dev',
  },

  // ───────────────────────── 西玄 · 相 ─────────────────────────
  {
    id: 'west-xiang-palm', name: '西方手相', en: 'PALMISTRY', tradition: 'west', pillar: 'xiang',
    group: '形法', desc: '四元素掌型、八大掌丘、主线、辅助线、印记、指形与指纹。',
    status: 'dev',
  },
  {
    id: 'west-xiang-face', name: '西方面相 · 颅相', en: 'PHYSIOGNOMY', tradition: 'west', pillar: 'xiang',
    group: '形法', desc: '五官比例、轮廓、头骨凸起、面部线条与神态。',
    status: 'dev',
  },
  {
    id: 'west-xiang-symbol', name: '符号与徽相', en: 'SYMBOLISM', tradition: 'west', pillar: 'xiang',
    group: '象征学', desc: '徽记、图腾、纹章、动物/植物/宝石象征与物象固有征象。',
    status: 'dev',
  },
  {
    id: 'west-xiang-crystal', name: '水晶宝石相法', en: 'CRYSTAL', tradition: 'west', pillar: 'xiang',
    group: '物相', desc: '晶体形态、内含物、颜色与纹路对应的能量属性。',
    status: 'dev',
  },
  {
    id: 'west-xiang-sky', name: '天象征象', en: 'SKY OMENS', tradition: 'west', pillar: 'xiang',
    group: '天象', desc: '恒星本性、彗星、日月食、云象与光晕。',
    status: 'dev',
  },

  // ───────────────────────── 西玄 · 卜 ─────────────────────────
  {
    id: 'west-bu-horary', name: '卜卦占星', en: 'HORARY', tradition: 'west', pillar: 'bu',
    group: '占星占卜', desc: '以问事时刻起盘，看主星、征象星、相位、宫位与应期。',
    status: 'dev', featured: true,
  },
  {
    id: 'west-bu-tarot', name: '塔罗', en: 'TAROT', tradition: 'west', pillar: 'bu',
    group: '牌卡', desc: '大阿卡纳 22 张、小阿卡纳 56 张；三牌阵、凯尔特十字等。',
    route: '/tarot', status: 'live', featured: true, knowledge: '/knowledge-datasets?set=tarot',
  },
  {
    id: 'west-bu-lenormand', name: '雷诺曼', en: 'LENORMAND', tradition: 'west', pillar: 'bu',
    group: '牌卡', desc: '36 张雷诺曼牌，按牌与牌的组合、三张或九宫牌阵作生活化叙事；与塔罗分开取用。',
    route: '/lenormand', status: 'live',
  },
  {
    id: 'west-bu-rune', name: '如尼占卜', en: 'RUNES', tradition: 'west', pillar: 'bu',
    group: '符文', desc: 'Elder Futhark / 青年弗萨克，抛撒、抽取、三符文与五符文阵。',
    status: 'dev',
  },
  {
    id: 'west-bu-bone', name: '骨卜 · 石卜 · 豆卜', en: 'BONE & STONE', tradition: 'west', pillar: 'bu',
    group: '杂占', desc: '掷骨、卵石、贝壳与豆子，看落点、朝向与分组。',
    status: 'dev',
  },
  {
    id: 'west-bu-dice', name: '骰子占卜', en: 'DICE', tradition: 'west', pillar: 'bu',
    group: '杂占', desc: '行星骰、星座骰、宫位骰组合解读。',
    status: 'dev',
  },
  {
    id: 'west-bu-oracle', name: '神谕卡', en: 'ORACLE CARDS', tradition: 'west', pillar: 'bu',
    group: '牌卡', desc: '天使卡、女神卡、萨满神谕卡、动物神谕卡。',
    status: 'dev',
  },
  {
    id: 'west-bu-cup', name: '杯占', en: 'CUP READING', tradition: 'west', pillar: 'bu',
    group: '杂占', desc: '咖啡渣、茶渣的形状、位置与象征图案。',
    status: 'dev',
  },
  {
    id: 'west-bu-candle', name: '烛占 · 烟占 · 蜡占', en: 'CANDLE', tradition: 'west', pillar: 'bu',
    group: '杂占', desc: '火焰形态、烟走向与蜡液凝固形状。',
    status: 'dev',
  },
  {
    id: 'west-bu-electional', name: '择时占星', en: 'ELECTIONAL', tradition: 'west', pillar: 'bu',
    group: '占星择时', desc: '启动事务、签约、出行与仪式的择时，看行星力量、相位与上升。',
    status: 'dev',
  },
  {
    id: 'west-bu-medium', name: '通灵 · 灵视', en: 'MEDIUMSHIP', tradition: 'west', pillar: 'bu',
    group: '灵媒', desc: '自动书写、灵视、灵板等灵媒类占法。',
    status: 'closed',
  },
  {
    id: 'west-bu-classical', name: '古典神谕', en: 'ORACLES', tradition: 'west', pillar: 'bu',
    group: '神谕', desc: '德尔斐神谕、西比尔神谕、罗马鸟卜与肠卜。',
    status: 'dev',
  },
];

export const SYSTEM_MAP: Record<string, SystemEntry> = Object.fromEntries(SYSTEMS.map((s) => [s.id, s]));

export function getSystems(tradition: Tradition, pillar?: Pillar): SystemEntry[] {
  return SYSTEMS.filter((s) => s.tradition === tradition && (!pillar || s.pillar === pillar));
}

export function getPillarCount(tradition: Tradition, pillar: Pillar): number {
  return getSystems(tradition, pillar).length;
}

export function getLiveCount(tradition: Tradition, pillar?: Pillar): number {
  return getSystems(tradition, pillar).filter((s) => s.status === 'live').length;
}

export function getFeatured(tradition: Tradition): SystemEntry[] {
  return SYSTEMS.filter((s) => s.tradition === tradition && s.featured);
}
