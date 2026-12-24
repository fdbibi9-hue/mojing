/**
 * 盲派反查时辰 —— 已知出生年月日与人生大事年份，反推未知时辰。
 *
 * 方法（经典盲派事件反推法的量化实现，参考 GitHub clavulin/bazi-skill
 * 的四柱/大运计算思路 + 盲派「以事定时」口诀）：
 *   1. 对十二时辰各排一张完整命盘（四柱、十神、藏干、大运、身强弱）；
 *   2. 对用户提供的每件大事（婚、添丁、财、灾、迁……），检查该事件年份的
 *      流年干支与每张候选命盘的作用关系：配偶星到位、婚姻宫合动、
 *      财星当值、比劫夺财、天克地冲、驿马发动、子女宫引动……
 *   3. 命中记分并给白话理由；按总分排序，得分最高的时辰即与人生轨迹
 *      最贴合的那个。
 */
import { buildBaziChart, type BaziInput, type BaziChart } from './calc';

export type EventType =
  | 'marry'       // 结婚 / 确立关系
  | 'child'       // 添丁 / 子女出生
  | 'wealthGain'  // 明显进财
  | 'promote'     // 升职 / 上岸 / 事业跃迁
  | 'wealthLoss'  // 破财 / 负债 / 大额损失
  | 'disaster'    // 病 / 手术 / 伤灾
  | 'move'        // 搬家 / 置业 / 迁居
  | 'study'       // 升学 / 考试 / 毕业
  | 'careerChange'// 转行 / 创业 / 换赛道
  | 'marryBreak'  // 分手 / 离婚 / 解除关系
  | 'bereave'     // 至亲健康事件 / 离别
  | 'custom';     // 自定义事件（自由文本 + 吉凶倾向）

export type BuiltinEventType = Exclude<EventType, 'custom'>;

export interface ReverseEvent {
  year: number;
  type: EventType;
  /** 自定义事件：事件描述（≤40字） */
  label?: string;
  /** 自定义事件：利好 / 受阻 */
  tone?: 'good' | 'bad';
}

export interface ReverseHit { year: number; type: EventType; detail: string; score: number }

export interface ReverseCandidate {
  hourBranch: string;
  hourName: string;
  clock: string;
  /** 大事应期得分（主排序依据） */
  score: number;
  /** 体征辅助分（只作同分时的参考，不参与主排序） */
  clueScore: number;
  /** 大事正向吻合数（负向反证不计入） */
  matched: number;
  /** 明确反证/冲突数 */
  contrary: number;
  totalEvents: number;
  pillars: { label: string; ganzhi: string; shiShenGan: string }[];
  dayMaster: string;
  strengthLevel: string;
  dayunStartAge: number | null;
  hits: ReverseHit[];
  missed: number[];
}

/** 校时辅助体征：只用于第一轮缩小范围，不能单独定盘 */
export type ReverseClues = {
  face?: 'round' | 'square' | 'long';
  sleep?: 'supine' | 'side' | 'prone';
  whorl?: 'center' | 'slight' | 'off' | 'double';
  pinky?: 'long' | 'even' | 'short';
  siblings?: 'many' | 'few' | 'only';
};

export const REVERSE_CLUE_OPTIONS = {
  face: [
    { value: 'round', label: '圆润 / 偏圆' },
    { value: 'square', label: '方正 / 棱角明显' },
    { value: 'long', label: '偏长 / 上宽下窄' },
  ],
  sleep: [
    { value: 'supine', label: '仰睡为主' },
    { value: 'side', label: '侧睡为主' },
    { value: 'prone', label: '趴睡为主' },
  ],
  whorl: [
    { value: 'center', label: '正中单旋' },
    { value: 'slight', label: '正中微偏' },
    { value: 'off', label: '明显偏斜' },
    { value: 'double', label: '双旋 / 多旋' },
  ],
  pinky: [
    { value: 'long', label: '长过无名指横纹' },
    { value: 'even', label: '与横纹平齐' },
    { value: 'short', label: '短于横纹' },
  ],
  siblings: [
    { value: 'many', label: '手足较多（4+）' },
    { value: 'few', label: '手足 2–3 人' },
    { value: 'only', label: '独生 / 手足很少' },
  ],
} as const;

const STEMS = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
const BRANCHES = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];

const STEM_ELEMENT: Record<string, string> = {
  甲: '木', 乙: '木', 丙: '火', 丁: '火', 戊: '土',
  己: '土', 庚: '金', 辛: '金', 壬: '水', 癸: '水',
};

const HIDE_GAN: Record<string, string[]> = {
  子: ['癸'], 丑: ['己', '癸', '辛'], 寅: ['甲', '丙', '戊'], 卯: ['乙'],
  辰: ['戊', '乙', '癸'], 巳: ['丙', '庚', '戊'], 午: ['丁', '己'],
  未: ['己', '丁', '乙'], 申: ['庚', '壬', '戊'], 酉: ['辛'],
  戌: ['戊', '辛', '丁'], 亥: ['壬', '甲'],
};

const LIUHE: string[][] = [['子', '丑'], ['寅', '亥'], ['卯', '戌'], ['辰', '酉'], ['巳', '申'], ['午', '未']];
const CHONG: string[][] = [['子', '午'], ['丑', '未'], ['寅', '申'], ['卯', '酉'], ['辰', '戌'], ['巳', '亥']];
const SANHE: string[][] = [['申', '子', '辰'], ['寅', '午', '戌'], ['巳', '酉', '丑'], ['亥', '卯', '未']];
const MA: Record<string, string> = { '申子辰': '寅', '寅午戌': '申', '巳酉丑': '亥', '亥卯未': '巳' };

const GENERATES: Record<string, string> = { 木: '火', 火: '土', 土: '金', 金: '水', 水: '木' };
const CONTROLS: Record<string, string> = { 木: '土', 土: '水', 水: '火', 火: '金', 金: '木' };

function isYang(gan: string) { return '甲丙戊庚壬'.includes(gan); }

/** 十神：以日主为我 */
function shenOf(dayGan: string, gan: string): string {
  const de = STEM_ELEMENT[dayGan];
  const ge = STEM_ELEMENT[gan];
  const samePol = isYang(dayGan) === isYang(gan);
  if (de === ge) return samePol ? '比肩' : '劫财';
  if (GENERATES[de] === ge) return samePol ? '食神' : '伤官';
  if (GENERATES[ge] === de) return samePol ? '偏印' : '正印';
  if (CONTROLS[de] === ge) return samePol ? '偏财' : '正财';
  return samePol ? '七杀' : '正官';
}

function liuhe(a: string, b: string) { return LIUHE.some((p) => (p[0] === a && p[1] === b) || (p[0] === b && p[1] === a)); }
function chong(a: string, b: string) { return CHONG.some((p) => (p[0] === a && p[1] === b) || (p[0] === b && p[1] === a)); }
function sanhe(a: string, b: string) { return SANHE.some((g) => g.includes(a) && g.includes(b)); }
function maOf(branch: string): string {
  for (const [group, horse] of Object.entries(MA)) if (group.includes(branch)) return horse;
  return '';
}

/** 公历年份 → 干支（4 公元 = 甲子） */
function yearGanZhi(year: number): { gan: string; zhi: string } {
  const i = ((year - 4) % 60 + 60) % 60;
  return { gan: STEMS[i % 10], zhi: BRANCHES[i % 12] };
}

/** 原局所有十神（天干 + 地支藏干），供盲派「有财/无财、有官杀/无官杀」判断。 */
function allShenOf(chart: BaziChart): Set<string> {
  const set = new Set<string>();
  for (const p of chart.pillars) {
    if (p.shiShenGan && p.shiShenGan !== '日主') set.add(p.shiShenGan);
    for (const h of p.hideGanShiShen || []) if (h) set.add(h);
  }
  return set;
}

/** 盲派子女星取法（段建业《盲派八字命理口诀》子女篇）：
 *  男命有财星 → 以官杀为子女星；无财星 → 以食伤为子女星；官杀、食伤俱无 → 以时柱论。
 *  女命以食伤为子女星；无食伤 → 以财星为子女星；食伤、财星俱无 → 以时柱论。
 *  星宫同参：时柱为子女宫，始终作为引动位参与判断。 */
function childStarsFor(chart: BaziChart, gender: 'male' | 'female'): { stars: string[]; basis: string } {
  const shen = allShenOf(chart);
  const has = (names: string[]) => names.some((n) => shen.has(n));
  if (gender === 'male') {
    if (has(['正财', '偏财'])) return { stars: ['正官', '七杀'], basis: '男命有财星，按盲派口诀以官杀为子女星' };
    if (has(['食神', '伤官'])) return { stars: ['食神', '伤官'], basis: '男命无财星，按盲派口诀以食伤为子女星' };
    return { stars: [], basis: '男命财、官杀、食伤均不显，以时柱子女宫为主' };
  }
  if (has(['食神', '伤官'])) return { stars: ['食神', '伤官'], basis: '女命以食伤为子女星' };
  if (has(['正财', '偏财'])) return { stars: ['正财', '偏财'], basis: '女命无食伤，按盲派口诀以财星为子女星' };
  return { stars: [], basis: '女命食伤、财星均不显，以时柱子女宫为主' };
}

const EVENT_LABEL: Record<EventType, string> = {
  marry: '结婚/确立关系', child: '添丁/子女出生', wealthGain: '明显进财',
  promote: '升职/事业跃迁', wealthLoss: '大额支出/损失', disaster: '健康事件（就医/手术）',
  move: '搬家/置业/迁居', study: '升学/考试/毕业', careerChange: '转行/创业/换赛道',
  marryBreak: '分手/离婚/解除关系', bereave: '至亲健康事件/离别',
  custom: '自定义事件',
};

/** 自定义事件关键词 → 归类（返回 null 走通用「以事定时」规则） */
function mapCustomType(label: string, tone: 'good' | 'bad'): { type: BuiltinEventType } | { special: 'marryBreak' } | null {
  if (/分手|离婚|失恋|分居|劈腿|退婚|解除|断联/.test(label)) return { special: 'marryBreak' };
  if (/婚|恋|表白|订婚|领证|在一起|对象|感情/.test(label) && tone === 'good') return { type: 'marry' };
  if (/生|添丁|孕|产|孩子|小孩|儿子|女儿/.test(label) && tone === 'good') return { type: 'child' };
  if (/破财|亏损|亏|欠债|赔|负债|破产|被盗|被偷/.test(label)) return { type: 'wealthLoss' };
  if (/财|钱|赚|生意|进账|收入|奖金|盈利|分红|开店|开业|开张/.test(label)) return tone === 'bad' ? { type: 'wealthLoss' } : { type: 'wealthGain' };
  if (/病|手术|伤|住院|车祸|事故|确诊|摔/.test(label)) return { type: 'disaster' };
  if (/搬|迁|买房|置业|乔迁|移居|装修|换房/.test(label)) return { type: 'move' };
  if (/升|晋升|上岸|考上|录取|考过|通过|毕业|转正|编制|入职/.test(label)) return tone === 'bad' ? null : { type: 'promote' };
  return null;
}

/** 通用「以事定时」：无关键词命中时按吉凶倾向核岁运关系 */
function scoreGeneric(chart: BaziChart, year: number, tone: 'good' | 'bad', label: string): ReverseHit | null {
  const dayGan = chart.dayMaster.gan;
  const dayZhi = chart.pillars[2].zhi;
  const yz = yearGanZhi(year);
  const lyGan = yz.gan, lyZhi = yz.zhi;
  const lyGanShen = shenOf(dayGan, lyGan);
  const parts: string[] = [];
  let score = 0;
  const ganKe = CONTROLS[STEM_ELEMENT[lyGan]] === STEM_ELEMENT[dayGan];
  if (tone === 'good') {
    if (liuhe(dayZhi, lyZhi)) { score += 2; parts.push(`流年支${lyZhi}六合日支${dayZhi}，岁运合动、喜事之象`); }
    else if (sanhe(dayZhi, lyZhi)) { score += 1; parts.push(`流年支${lyZhi}三合日支${dayZhi}，岁运会局`); }
    if (lyGanShen === '正官' || lyGanShen === '正印' || lyGanShen === '食神') { score += 1; parts.push(`流年天干${lyGan}为${lyGanShen}，主顺遂有名`); }
    if (chong(dayZhi, lyZhi) && ganKe) { score -= 1; parts.push(`流年${lyGan}${lyZhi}天克地冲日柱，顺中藏阻`); }
  } else {
    if (chong(dayZhi, lyZhi)) { score += 2; parts.push(`流年支${lyZhi}冲日支${dayZhi}，岁运冲动、变动之象`); }
    if (ganKe) { score += 1; parts.push(`流年天干${lyGan}克日干${dayGan}，压力临身`); }
    if (lyGanShen === '七杀' || lyGanShen === '劫财') { score += 1; parts.push(`流年天干${lyGan}为${lyGanShen}，传统口诀视为阻逆之星`); }
    if (liuhe(dayZhi, lyZhi)) { score -= 1; parts.push(`流年支${lyZhi}合日支${dayZhi}，阻中有缓`); }
  }
  if (!parts.length) return null;
  return { year, type: 'custom', detail: `自定义事件「${label}」（${year}）：${parts.join('；')}`, score };
}

/** 十二时辰按四正 / 四生 / 四库分三组，用于体征初筛 */
const BRANCH_GROUPS: string[][] = [
  ['子', '午', '卯', '酉'],
  ['寅', '申', '巳', '亥'],
  ['辰', '戌', '丑', '未'],
];

function branchGroup(branch: string): number {
  return BRANCH_GROUPS.findIndex((g) => g.includes(branch));
}

const CLUE_GROUP: Record<keyof ReverseClues, Record<string, number>> = {
  face: { round: 0, square: 1, long: 2 },
  sleep: { supine: 0, side: 1, prone: 2 },
  whorl: { center: 0, slight: 1, off: 2, double: 2 },
  pinky: { long: 0, even: 1, short: 2 },
  siblings: { many: 0, few: 1, only: 2 },
};

/** 体征辅助：命中 +0.5，封顶 1.5；不扣分。
 *  这些对应关系来自民间「反推时辰」说法，没有统一权威口径，
 *  因此只在两盘大事得分相同时作为排序参考，不参与主分。 */
function clueBonus(branch: string, clues?: ReverseClues): number {
  if (!clues) return 0;
  const group = branchGroup(branch);
  if (group < 0) return 0;
  let score = 0;
  for (const key of Object.keys(CLUE_GROUP) as (keyof ReverseClues)[]) {
    const value = clues[key];
    if (!value) continue;
    if (CLUE_GROUP[key][value] === group) score += 0.5;
  }
  return Math.round(Math.min(1.5, score) * 10) / 10;
}

function dayunFor(chart: BaziChart, year: number) {
  return chart.luck.daYun.find((d) => year >= d.startYear && year <= d.endYear) || null;
}

function scoreEvent(chart: BaziChart, gender: 'male' | 'female', event: ReverseEvent): ReverseHit | null {
  if (event.type === 'custom') {
    const label = (event.label || '').trim() || '自定义事件';
    const tone: 'good' | 'bad' = event.tone === 'bad' ? 'bad' : 'good';
    const mapped = mapCustomType(label, tone);
    if (mapped && 'special' in mapped) {
      const dayZhi2 = chart.pillars[2].zhi;
      const yz2 = yearGanZhi(event.year);
      const parts2: string[] = [];
      let sc = 0;
      if (chong(dayZhi2, yz2.zhi)) { sc += 3; parts2.push(`流年支${yz2.zhi}冲日支${dayZhi2}，婚姻宫逢冲，感情生变之象`); }
      const shen2 = shenOf(chart.dayMaster.gan, yz2.gan);
      if (shen2 === '七杀' || shen2 === '劫财') { sc += 1; parts2.push(`流年天干${yz2.gan}为${shen2}，情绪波动之星`); }
      if (liuhe(dayZhi2, yz2.zhi)) { sc -= 1; parts2.push(`流年支${yz2.zhi}合日支${dayZhi2}，旧情难断、藕断丝连`); }
      if (!parts2.length) return null;
      return { year: event.year, type: 'custom', detail: `自定义事件「${label}」（${event.year}）：${parts2.join('；')}`, score: sc };
    }
    if (mapped && 'type' in mapped) {
      const r = scoreBuiltin(chart, gender, mapped.type, event.year);
      if (!r || !r.parts.length) return null;
      return { year: event.year, type: 'custom', score: r.score,
        detail: `自定义事件「${label}」（${event.year}）· 按「${EVENT_LABEL[mapped.type]}」归类：${r.parts.join('；')}` };
    }
    return scoreGeneric(chart, event.year, tone, label);
  }
  const r0 = scoreBuiltin(chart, gender, event.type, event.year);
  if (!r0 || !r0.parts.length) return null;
  return { year: event.year, type: event.type, detail: `${EVENT_LABEL[event.type]}（${event.year}）：${r0.parts.join('；')}`, score: r0.score };
}

function scoreBuiltin(chart: BaziChart, gender: 'male' | 'female', type: BuiltinEventType, year: number): { score: number; parts: string[] } | null {
  const dayGan = chart.dayMaster.gan;
  const dayZhi = chart.pillars[2].zhi;
  const hourZhi = chart.pillars[3].zhi;
  const strength = chart.dayMaster.strengthScore;
  const yz = yearGanZhi(year);
  const lyGan = yz.gan, lyZhi = yz.zhi;
  const lyGanShen = shenOf(dayGan, lyGan);
  const lyHideShen = (HIDE_GAN[lyZhi] || []).map((h) => shenOf(dayGan, h));
  const parts: string[] = [];
  let score = 0;

  switch (type) {
    case 'marry': {
      const stars = gender === 'male' ? ['正财', '偏财'] : ['正官', '七杀'];
      if (stars.includes(lyGanShen)) { score += 3; parts.push(`流年天干${lyGan}为${lyGanShen}，配偶星透干到位`); }
      const hide = lyHideShen.filter((s) => stars.includes(s));
      if (hide.length) { score += 2; parts.push(`流年支${lyZhi}藏干见${hide.join('、')}，配偶星暗动`); }
      if (liuhe(dayZhi, lyZhi)) { score += 2; parts.push(`流年支${lyZhi}与日支${dayZhi}六合，婚姻宫合动`); }
      else if (sanhe(dayZhi, lyZhi)) { score += 1; parts.push(`流年支${lyZhi}与日支${dayZhi}三合，婚姻宫会局`); }
      if (chong(dayZhi, lyZhi)) { score -= 2; parts.push(`流年支${lyZhi}冲日支${dayZhi}，婚姻宫逢冲（传统口诀）`); }
      break;
    }
    case 'child': {
      const { stars, basis } = childStarsFor(chart, gender);
      if (stars.length) {
        if (stars.includes(lyGanShen)) { score += 3; parts.push(`${basis}；流年天干${lyGan}为${lyGanShen}，子女星透干`); }
        const hide = lyHideShen.filter((s) => stars.includes(s));
        if (hide.length) { score += 2; parts.push(`${basis}；流年支${lyZhi}藏干见${hide.join('、')}，子女星入支`); }
      } else {
        parts.push(basis);
      }
      if (liuhe(hourZhi, lyZhi) || chong(hourZhi, lyZhi)) {
        score += 2;
        parts.push(`流年支${lyZhi}与${liuhe(hourZhi, lyZhi) ? '合' : '冲'}时支${hourZhi}，子女宫发动`);
      }
      break;
    }
    case 'wealthGain': {
      const stars = ['正财', '偏财'];
      if (stars.includes(lyGanShen)) { score += 3; parts.push(`流年天干${lyGan}为${lyGanShen}，财星到位`); }
      const hide = lyHideShen.filter((s) => stars.includes(s));
      if (hide.length) { score += 2; parts.push(`流年支${lyZhi}藏干见${hide.join('、')}`); }
      if (strength >= 50) { parts.push('身强可任财，传统口诀视为利于求财的年份（娱乐参考）'); }
      else { score -= 1; parts.push('按传统口诀身弱不易任财（仅供娱乐）'); }
      break;
    }
    case 'promote': {
      const stars = ['正官', '七杀', '正印', '偏印'];
      if (stars.includes(lyGanShen)) { score += 3; parts.push(`流年天干${lyGan}为${lyGanShen}，官印主名声地位`); }
      const hide = lyHideShen.filter((s) => stars.includes(s));
      if (hide.length) { score += 2; parts.push(`流年支${lyZhi}藏干见${hide.join('、')}`); }
      if (liuhe(dayZhi, lyZhi)) { score += 1; parts.push(`流年支${lyZhi}合日支${dayZhi}，自身得力`); }
      break;
    }
    case 'wealthLoss': {
      const stars = ['比肩', '劫财'];
      if (stars.includes(lyGanShen)) { score += 3; parts.push(`流年天干${lyGan}为${lyGanShen}，比劫夺财（传统口诀）`); }
      const hide = lyHideShen.filter((s) => stars.includes(s));
      if (hide.length) { score += 2; parts.push(`流年支${lyZhi}藏干见${hide.join('、')}，劫财伏支`); }
      break;
    }
    case 'disaster': {
      const ganKe = CONTROLS[STEM_ELEMENT[lyGan]] === STEM_ELEMENT[dayGan];
      if (chong(dayZhi, lyZhi) && ganKe) { score += 3; parts.push(`流年${lyGan}${lyZhi}与日柱天克地冲，岁运交战（传统口诀视为变动信号）`); }
      else if (chong(dayZhi, lyZhi)) { score += 2; parts.push(`流年支${lyZhi}冲日支${dayZhi}，日柱逢冲（传统口诀）`); }
      if (lyGanShen === '七杀' && strength < 50) { score += 2; parts.push('七杀透干而身弱（传统口诀）'); }
      break;
    }
    case 'move': {
      const horse = maOf(dayZhi);
      if (horse && horse === lyZhi) { score += 3; parts.push(`流年支${lyZhi}正是日支${dayZhi}的驿马，迁动之星当值`); }
      if (liuhe(hourZhi, lyZhi) || chong(hourZhi, lyZhi)) {
        score += 2;
        parts.push(`流年支${lyZhi}${liuhe(hourZhi, lyZhi) ? '合' : '冲'}时支${hourZhi}，门户之位发动`);
      }
      break;
    }
    case 'study': {
      const stars = ['正印', '偏印', '正官', '七杀'];
      if (stars.includes(lyGanShen)) { score += 3; parts.push(`流年天干${lyGan}为${lyGanShen}，印星/官星主学业与资格`); }
      const hide = lyHideShen.filter((s) => stars.includes(s));
      if (hide.length) { score += 2; parts.push(`流年支${lyZhi}藏干见${hide.join('、')}，文书与考试之象`); }
      if (liuhe(chart.pillars[1].zhi, lyZhi)) { score += 1; parts.push(`流年支${lyZhi}合月支${chart.pillars[1].zhi}，学业环境有联动`); }
      break;
    }
    case 'careerChange': {
      const stars = ['正官', '七杀', '正财', '偏财'];
      if (stars.includes(lyGanShen)) { score += 3; parts.push(`流年天干${lyGan}为${lyGanShen}，事业/财星引动换赛道`); }
      const hide = lyHideShen.filter((s) => stars.includes(s));
      if (hide.length) { score += 2; parts.push(`流年支${lyZhi}藏干见${hide.join('、')}，转岗或创业之象`); }
      if (chong(chart.pillars[1].zhi, lyZhi) || liuhe(chart.pillars[1].zhi, lyZhi)) {
        score += 1;
        parts.push(`流年支${lyZhi}${chong(chart.pillars[1].zhi, lyZhi) ? '冲' : '合'}月支，工作环境起变化`);
      }
      break;
    }
    case 'marryBreak': {
      const stars = gender === 'male' ? ['正财', '偏财'] : ['正官', '七杀'];
      if (stars.includes(lyGanShen)) { score += 2; parts.push(`流年天干${lyGan}为${lyGanShen}，配偶星被引动`); }
      if (chong(dayZhi, lyZhi)) { score += 3; parts.push(`流年支${lyZhi}冲日支${dayZhi}，婚姻宫逢冲，关系易生变`); }
      if (lyGanShen === '伤官' || lyGanShen === '劫财') { score += 1; parts.push(`流年天干${lyGan}为${lyGanShen}，传统口诀视为关系波动之星`); }
      if (liuhe(dayZhi, lyZhi)) { score -= 1; parts.push(`流年支${lyZhi}合日支${dayZhi}，变动中仍有牵绊`); }
      break;
    }
    case 'bereave': {
      const stars = ['正印', '偏印', '正财', '偏财'];
      if (stars.includes(lyGanShen)) { parts.push(`流年天干${lyGan}为${lyGanShen}，亲星被引动`); score += 1; }
      if (chong(chart.pillars[0].zhi, lyZhi)) { score += 2; parts.push(`流年支${lyZhi}冲年支${chart.pillars[0].zhi}，年宫/长辈宫受动`); }
      if (chong(chart.pillars[1].zhi, lyZhi)) { score += 1; parts.push(`流年支${lyZhi}冲月支，家庭宫位有变动`); }
      break;
    }
  }

  // 大运是十年背景，流年是应期；只有大运与关键宫位发生合冲时才加分
  const keyBranch = type === 'child'
    ? hourZhi
    : type === 'study' || type === 'bereave'
      ? chart.pillars[0].zhi
      : type === 'careerChange' || type === 'move'
        ? chart.pillars[1].zhi
        : dayZhi;
  const dayun = dayunFor(chart, year);
  if (dayun) {
    const dyZhi = dayun.ganZhi[1];
    if (dyZhi && (liuhe(keyBranch, dyZhi) || sanhe(keyBranch, dyZhi))) {
      score += 0.7;
      parts.push(`事件落在大运${dayun.ganZhi}，与${keyBranch}宫会合，岁运有承接`);
    } else if (dyZhi && chong(keyBranch, dyZhi)) {
      score += 0.4;
      parts.push(`事件落在大运${dayun.ganZhi}，与${keyBranch}宫相冲，岁运推动变化`);
    }
  }

  if (!parts.length) return null;
  return { score, parts };
}

const HOUR_TABLE: { zhi: string; name: string; clock: string; hour: number }[] = [
  { zhi: '子', name: '子时', clock: '23:00–01:00', hour: 0 },
  { zhi: '丑', name: '丑时', clock: '01:00–03:00', hour: 2 },
  { zhi: '寅', name: '寅时', clock: '03:00–05:00', hour: 4 },
  { zhi: '卯', name: '卯时', clock: '05:00–07:00', hour: 6 },
  { zhi: '辰', name: '辰时', clock: '07:00–09:00', hour: 8 },
  { zhi: '巳', name: '巳时', clock: '09:00–11:00', hour: 10 },
  { zhi: '午', name: '午时', clock: '11:00–13:00', hour: 12 },
  { zhi: '未', name: '未时', clock: '13:00–15:00', hour: 14 },
  { zhi: '申', name: '申时', clock: '15:00–17:00', hour: 16 },
  { zhi: '酉', name: '酉时', clock: '17:00–19:00', hour: 18 },
  { zhi: '戌', name: '戌时', clock: '19:00–21:00', hour: 20 },
  { zhi: '亥', name: '亥时', clock: '21:00–23:00', hour: 22 },
];

export interface ReverseInput {
  year: number;
  month: number;
  day: number;
  gender: 'male' | 'female';
  city?: string;
  events: ReverseEvent[];
  /** 辅助体征：只做初筛，权重低于事件应期 */
  clues?: ReverseClues;
}

export function reverseHour(input: ReverseInput): { candidates: ReverseCandidate[] } {
  const candidates: ReverseCandidate[] = [];
  for (const hb of HOUR_TABLE) {
    const clueScore = clueBonus(hb.zhi, input.clues);
    const chart = buildBaziChart({
      calendar: 'solar',
      year: input.year,
      month: input.month,
      day: input.day,
      hour: hb.hour,
      minute: 30,
      gender: input.gender,
      city: input.city,
    } as BaziInput);

    let eventScore = 0;
    const hits: ReverseHit[] = [];
    const missed: number[] = [];
    for (const ev of input.events) {
      const hit = scoreEvent(chart, input.gender, ev);
      if (hit) { eventScore += hit.score; hits.push(hit); }
      else { eventScore -= 0.2; missed.push(ev.year); }
    }
    const matched = hits.filter((h) => h.score > 0).length;
    const contrary = hits.filter((h) => h.score < 0).length;

    candidates.push({
      hourBranch: hb.zhi,
      hourName: hb.name,
      clock: hb.clock,
      score: Math.round(eventScore * 10) / 10,
      clueScore,
      matched,
      contrary,
      totalEvents: input.events.length,
      pillars: chart.pillars.map((p) => ({ label: p.label, ganzhi: p.ganzhi, shiShenGan: p.shiShenGan })),
      dayMaster: chart.dayMaster.gan,
      strengthLevel: chart.dayMaster.level,
      dayunStartAge: chart.luck.daYun[0]?.startAge ?? null,
      hits,
      missed,
    });
  }
  candidates.sort((a, b) => (b.score - a.score) || (b.clueScore - a.clueScore));
  return { candidates };
}

export const REVERSE_EVENT_LABEL = EVENT_LABEL;
export const REVERSE_EVENT_TYPES = Object.keys(EVENT_LABEL) as EventType[];
