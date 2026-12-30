/**
 * 四柱八字 · 本地规则解读（server）。
 * 输入 BaziInput，内部 buildBaziChart 排盘后取结构化字段出卡片；
 * v2.4.3 升级：补充格局识别与喜用神参考卡片。
 */
import { buildBaziChart, type BaziInput } from '@/lib/bazi/calc';
import type { LocalCard } from './cards';

const GAN: Record<string, string> = {
  甲: '直木型：目标感强，向上生长，认准了不太回头，性格里带点不服输的直。',
  乙: '藤木型：柔和有韧性，擅长借力与迂回，适应环境的本事一流。',
  丙: '太阳型：外放热烈，走到哪里都亮堂，节奏快、精力旺。',
  丁: '灯火型：安静细腻，专注和耐性比爆发力强，心里有光但不刺眼。',
  戊: '山土型：厚道稳重，扛得住事，节奏偏稳，不喜欢折腾。',
  己: '田园型：温和包容，擅长照顾和服务型事务，细节拿捏得好。',
  庚: '金铁型：刚毅果决，做事带刀感，直接、爱恨分明。',
  辛: '珠玉型：精致讲究，好面子也重口碑，做事偏精细。',
  壬: '江河型：豪爽奔流，喜欢自由度大的空间，讨厌被卡住。',
  癸: '雨露型：细腻聪明，渗透式思维，观察力强，偏安静。',
};

const STRONG: Record<string, string> = {
  强: '身强：精力投放型——主观能动性高，扛压能力强，凡事喜欢自己去干去试；节奏快，注意别把线拉太满。',
  弱: '身弱：迂回借力型——更依赖环境、贵人与工具，聪明用在借势上；不必硬扛，选对赛道比死磕重要。',
  中和: '中和：均衡型——弹性大，进可攻退可守，状态好坏更多取决于节奏管理。',
  平衡: '中和：均衡型——弹性大，进可攻退可守，状态好坏更多取决于节奏管理。',
};

const ELEMENT: Record<string, string> = {
  木: '木：生长与开拓的动能；偏木的人想法多、想往前拱，行动带拓荒感。',
  火: '火：表达与热度的动能；偏火的人节奏快、感染力强，容易先热后冷。',
  土: '土：承载与沉淀的动能；偏土的人稳、慢、重承诺，靠积累取胜。',
  金: '金：收敛与决断的动能；偏金的人条理分明、爱憎分明，做事有刀口感。',
  水: '水：流动与应变的动能；偏水的人灵活善变通，信息敏感度高。',
};

const SHISHEN: Record<string, string> = {
  正官: '正官：规则意识强，责任心重，偏好按章办事的秩序型做事方式',
  七杀: '七杀：压力驱动型，遇强则强，喜欢啃硬骨头',
  正印: '正印：学习吸收型，喜欢把事情搞懂再动手，有书卷气',
  偏印: '偏印：独门钻研型，思路偏门但常有巧劲，适合冷门领域',
  正财: '正财：细水长流型，对钱与资源有节律感，稳健保守',
  偏财: '偏财：机会捕捉型，进项灵活，出手也大方',
  食神: '食神：输出享受型，靠才艺与表达吃饭，生活有滋有味',
  伤官: '伤官：才华横溢型，表达欲与创新精神强，不爱被管',
  比肩: '比肩：并肩协作型，独立又能带队友，重同辈关系',
  劫财: '劫财：行动冲锋型，起跑快、敢抢，注意节奏管理',
};

const WX_GEN: Record<string, string> = { 木: '水', 火: '木', 土: '火', 金: '土', 水: '金' };
const WX_OUT: Record<string, string> = { 木: '火', 火: '土', 土: '金', 金: '水', 水: '木' };
const WX_WEALTH: Record<string, string> = { 木: '土', 火: '金', 土: '水', 金: '木', 水: '火' };
const WX_CTRL: Record<string, string> = { 木: '金', 火: '水', 土: '木', 金: '火', 水: '土' };

export function localBaziCards(input: BaziInput, topicLabel?: string): LocalCard[] {
  const chart = buildBaziChart(input);
  const cards: LocalCard[] = [];
  if (topicLabel) cards.push({ title: `本地速览 · ${topicLabel}`, lines: [`本轮用本地规则引擎解读「${topicLabel}」：以下内容全部依据盘面事实与释义库生成。`] });

  const dm = chart.dayMaster;
  const strongKey = dm.level.includes('强') ? '强' : dm.level.includes('弱') ? '弱' : '中和';
  cards.push({
    title: '日主底色',
    lines: [
      `日主 ${dm.gan}（${dm.yinYang}${dm.element}）：${GAN[dm.gan] || '风格描述待补充'}`,
      `旺衰：${dm.level}（量化 ${dm.strengthScore}%）——${STRONG[strongKey] || STRONG['中和']}`,
    ],
  });

  const wx = chart.wuXing;
  cards.push({
    title: '五行倾向',
    lines: [
      `分布：${Object.entries(wx.percent).map(([k, v]) => `${k}${v}%`).join('，')}`,
      `最旺 ${wx.strongest}——${ELEMENT[wx.strongest] || ''}盘面里这股动能最强，是你天然的默认模式。`,
      `最弱 ${wx.weakest || '无'}${(wx.missing || []).length ? `（缺 ${(wx.missing || []).join('、')}，表达为对该类节奏不那么敏感）` : '——相对短板，靠环境与伙伴补位更省力。'}`,
    ],
  });

  const shishen = (chart.pillars || []).map(p => p.shiShenGan).filter(s => s && s !== '日主');
  const uniq = [...new Set(shishen)].slice(0, 3);
  cards.push({
    title: '行为风格亮点（透干十神）',
    lines: uniq.length
      ? uniq.map(s => `${s}：${SHISHEN[s] || '风格描述待补充'}`)
      : ['天干无十神透出（比肩不显）：风格内收，行为模式更多由大运流年引动。'],
  });

  // ④ 格局与喜用参考（v2.4.3 新增）
  const ssSet = new Set(shishen);
  const el = dm.element;
  const fav = strongKey === '强'
    ? [WX_OUT[el], WX_WEALTH[el], WX_CTRL[el]].filter(Boolean)
    : strongKey === '弱'
      ? [WX_GEN[el], el].filter(Boolean)
      : [WX_OUT[el], WX_WEALTH[el]].filter(Boolean);
  const patterns: string[] = [];
  if (ssSet.has('七杀') && ssSet.has('食神')) patterns.push('食神制杀象：善于把高压挑战转化为硬核成果');
  if (ssSet.has('伤官') && (ssSet.has('正印') || ssSet.has('偏印'))) patterns.push('伤官配印象：兼具锋芒创意与学识沉淀');
  if (ssSet.has('正官') && (ssSet.has('正财') || ssSet.has('偏财'))) patterns.push('财官相生象：适合稳步经营、靠制度与信用放大回报');
  if (ssSet.has('食神') && (ssSet.has('正财') || ssSet.has('偏财'))) patterns.push('食神生财象：擅长将个人专长与审美转化为持续收益');
  cards.push({
    title: '格局与用神参考',
    lines: [
      `扶抑参考：${strongKey === '强' ? '身强宜流通泄耗' : strongKey === '弱' ? '身弱宜生扶借力' : '中和重节奏调和'}，日常环境与赛道可多亲近【${fav.join('、')}】类元素。`,
      ...(patterns.length ? patterns : ['原局以均衡为主，具体清浊与调候取用可手动发起 AI 完整解读深度拆解。']),
    ],
  });

  if ((chart.shenSha || []).length) {
    cards.push({
      title: '神煞名录',
      lines: [`盘见：${chart.shenSha.map(s => `${s.name}（${(s.pillars || []).join('、')}）`).join('；')}——都是古籍中的定位符号，释义可切 AI 模式展开。`],
    });
  }

  cards.push({
    title: '大运节奏',
    lines: [
      `${chart.luck.forward ? '顺行' : '逆行'}，约 ${chart.luck.startAge} 岁起运${chart.luck.currentDaYun ? `，当前行「${chart.luck.currentDaYun}」大运` : ''}——运的走向只是节奏的快慢，不是结果的好坏。`,
    ],
  });

  return cards;
}
