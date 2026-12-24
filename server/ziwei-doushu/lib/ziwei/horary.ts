/**
 * 紫微斗数 · 卜卦盘（紫占）
 *
 * 口径：以「问事当下」的时间起一张紫微盘，排盘规则与本命盘一致，
 * 但不推大限、流年；再按所问之事取用神宫，直看用神宫星曜与三方四正。
 *
 * 参考：
 * - 《紫微斗数精成》第十五章「活用斗数预测生活百事」：以问测当时的年月日时起盘，
 *   不必推大小限；取用神后，可用用神落宫为新命宫重布十二宫。
 * - 现代紫占通行做法：问事当下时间起盘，使用真太阳时；直看法直接看对应宫位，
 *   来因法以来因宫为主。本页以「直看用神宫」为主，来因宫作为辅参。
 *
 * 说明：卜卦盘是传统术数的趣味取象，不构成对未来的确定性判断。
 */
import { generateChart } from './algorithm';
import { PALACE_NAMES_ORDER } from './constants';
import { calculateTrueSolarTime, resolveZiweiDayOffset, shiftGregorianDate } from './true-solar-time';
import type { BirthInfo, Palace, Star, ZiweiChart } from './types';

export type HoraryCategory =
  | 'career' | 'wealth' | 'love' | 'health' | 'travel'
  | 'study' | 'lost' | 'family' | 'people' | 'other';

export interface HoraryCategoryDef {
  id: HoraryCategory;
  label: string;
  palace: string;
  hint: string;
}

export const HORARY_CATEGORIES: HoraryCategoryDef[] = [
  { id: 'career', label: '事业 · 工作', palace: '官禄', hint: '求职、升迁、项目、合作方向' },
  { id: 'wealth', label: '财运 · 交易', palace: '财帛', hint: '收入、投资、买卖、回款' },
  { id: 'love', label: '感情 · 婚姻', palace: '夫妻', hint: '关系走向、相处、复合' },
  { id: 'health', label: '健康 · 疾病', palace: '疾厄', hint: '身心状态、调养节奏' },
  { id: 'travel', label: '出行 · 搬迁', palace: '迁移', hint: '远行、出差、搬家、异地' },
  { id: 'study', label: '考试 · 学业', palace: '官禄', hint: '考试、进修、文书、面试' },
  { id: 'lost', label: '寻物 · 失物', palace: '田宅', hint: '物品方位、遗失、找回线索' },
  { id: 'family', label: '家宅 · 房产', palace: '田宅', hint: '买房、租房、家庭事务' },
  { id: 'people', label: '人际 · 合作', palace: '仆役', hint: '朋友、同事、合伙、贵人' },
  { id: 'other', label: '其他', palace: '命宫', hint: '未归类的问题，以命宫为用神' },
];

export interface HoraryInput {
  question: string;
  category: HoraryCategory;
  /** 问事当地钟表时间 */
  year: number;
  month: number;
  day: number;
  clockHour: number;
  clockMinute: number;
  province: string;
  city: string;
  longitude: number;
  gender: 'male' | 'female';
}

export interface HoraryResult {
  chart: ZiweiChart;
  question: string;
  category: HoraryCategory;
  categoryLabel: string;
  askedAt: string;
  solarAt: string;
  city: string;
  focus: Palace;
  focusBranch: number;
  focusName: string;
  laiYin: Palace | null;
  trine: Palace[];
  facts: string;
  /** 供本地解读 / 展示的结构化摘要 */
  localResult: {
    method: 'ziwei-buqua';
    title: string;
    subtitle: string;
    facts: string;
    blocks: Array<Record<string, unknown>>;
  };
}

function fmtDate(y: number, m: number, d: number): string {
  return `${y}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
}

function palaceLabel(p: Palace): string {
  return p.name.endsWith('宫') ? p.name : `${p.name}宫`;
}

function starText(s: Star): string {
  const b = s.brightnessRaw && s.brightnessRaw !== '平' ? `(${s.brightnessRaw})` : '';
  const h = s.siHua ? `化${s.siHua}` : '';
  return `${s.name}${b}${h}`;
}

function palaceStars(p: Palace, limit = 6): string {
  const order: Record<string, number> = { major: 0, minor: 1, lucky: 2, sha: 3 };
  const list = [...p.stars]
    .sort((a, b) => (order[a.type] ?? 9) - (order[b.type] ?? 9))
    .slice(0, limit)
    .map(starText);
  return list.length ? list.join(' · ') : '空宫（借对宫）';
}

function majorStars(p: Palace): Star[] {
  return p.stars.filter((s) => s.type === 'major');
}

function shaStars(p: Palace): Star[] {
  return p.stars.filter((s) => s.type === 'sha' || ['擎羊', '陀罗', '火星', '铃星', '地空', '地劫'].includes(s.name));
}

function huaStars(p: Palace, hua: string): Star[] {
  return p.stars.filter((s) => s.siHua === hua);
}

function trinePalaces(chart: ZiweiChart, branch: number): Palace[] {
  const wanted = [(branch + 6) % 12, (branch + 4) % 12, (branch + 8) % 12];
  return wanted.map((b) => chart.palaces.find((p) => p.branch === b)).filter((p): p is Palace => !!p);
}

function buildFacts(args: {
  input: HoraryInput;
  chart: ZiweiChart;
  category: HoraryCategoryDef;
  askedAt: string;
  solarAt: string;
  focus: Palace;
  laiYin: Palace | null;
  trine: Palace[];
}): string {
  const { input, chart, category, askedAt, solarAt, focus, laiYin, trine } = args;
  const focusStars = palaceStars(focus, 8);
  const sha = shaStars(focus).map((s) => s.name);
  const lu = huaStars(focus, '禄').map((s) => s.name);
  const quan = huaStars(focus, '权').map((s) => s.name);
  const ke = huaStars(focus, '科').map((s) => s.name);
  const ji = huaStars(focus, '忌').map((s) => s.name);
  const main = majorStars(focus);
  const bright = main.filter((s) => s.brightnessRaw === '庙' || s.brightnessRaw === '旺' || s.brightnessRaw === '得').map((s) => s.name);

  const lines: string[] = [];
  lines.push(`【起盘】${askedAt}（${input.city}钟表时间）`);
  lines.push(`真太阳时 ${solarAt}；以问事当下起紫微盘，不推大限、流年。`);
  lines.push(`【所问】${input.question || '未填写具体问题，按所选用神宫取象。'}`);
  lines.push(`【用神】${category.label} → ${palaceLabel(focus)}（${'子丑寅卯辰巳午未申酉戌亥'[focus.branch]}宫）`);
  lines.push(`【用神宫星曜】${focusStars}`);
  if (main.length) {
    lines.push(`主星：${main.map(starText).join(' · ')}${bright.length ? `；其中 ${bright.join('、')} 得庙旺` : ''}`);
  } else {
    lines.push('主星：空宫，传统取象多借对宫主星参看。');
  }
  if (lu.length || quan.length || ke.length || ji.length) {
    lines.push(`四化：${[
      lu.length ? `禄 ${lu.join('、')}` : '',
      quan.length ? `权 ${quan.join('、')}` : '',
      ke.length ? `科 ${ke.join('、')}` : '',
      ji.length ? `忌 ${ji.join('、')}` : '',
    ].filter(Boolean).join('；')}`);
  } else {
    lines.push('四化：用神宫内无生年四化，需参看对宫与三方四正。');
  }
  lines.push(`【三方四正】${trine.map((p) => `${p.name}：${palaceStars(p, 3)}`).join('｜')}`);
  lines.push(`【来因宫】${laiYin ? `${palaceLabel(laiYin)}（${'子丑寅卯辰巳午未申酉戌亥'[laiYin.branch]}宫）` : '未取到'}`);
  if (sha.length) lines.push(`【煞曜提示】用神宫见 ${sha.join('、')}，传统取象主阻滞、反复或需多走一步；先处理现实中的可控项。`);
  if (ji.length) lines.push(`【化忌提示】${ji.join('、')} 化忌落在用神宫，提示执着点与消耗点；宜把问题拆小、留出回旋。`);
  if (lu.length) lines.push(`【化禄提示】${lu.join('、')} 化禄落在用神宫，传统取象主机会与资源；可主动接住，但不必把盘面当承诺。`);
  lines.push('【口径】紫微卜卦为新近流行的术数取象，各家用法不一；本页采用「时间起盘 + 直看用神宫 + 来因宫辅参」。内容仅供传统文化研究与娱乐参考，不构成任何决策建议。');
  return lines.join('\n');
}

export function buildHoraryResult(input: HoraryInput): HoraryResult {
  const category = HORARY_CATEGORIES.find((c) => c.id === input.category) || HORARY_CATEGORIES[HORARY_CATEGORIES.length - 1];
  const solar = calculateTrueSolarTime({
    year: input.year,
    month: input.month,
    day: input.day,
    clockHour: input.clockHour,
    clockMinute: input.clockMinute,
    longitude: input.longitude,
  });
  let { year, month, day } = input;
  const dayOffset = resolveZiweiDayOffset(solar);
  if (dayOffset !== 0) ({ year, month, day } = shiftGregorianDate({ year, month, day }, dayOffset));

  const birthInfo: BirthInfo = {
    year,
    month,
    day,
    hour: solar.branch,
    gender: input.gender,
    name: '问卦',
    province: input.province || undefined,
    city: input.city || undefined,
    longitude: input.longitude,
    origInput: {
      year: input.year,
      month: input.month,
      day: input.day,
      clockHour: input.clockHour,
      clockMinute: input.clockMinute,
    },
  };
  const chart = generateChart(birthInfo);

  const focus = chart.palaces.find((p) => p.name === category.palace)
    || chart.palaces.find((p) => p.branch === chart.mingGongBranch)
    || chart.palaces[0];
  const laiYin = chart.palaces.find((p) => p.stem === chart.lunarInfo.yearStem) || null;
  const trine = trinePalaces(chart, focus.branch);

  const askedAt = `${fmtDate(input.year, input.month, input.day)} ${String(input.clockHour).padStart(2, '0')}:${String(input.clockMinute).padStart(2, '0')}`;
  const solarAt = `${fmtDate(year, month, day)} ${String(solar.hour).padStart(2, '0')}:${String(solar.minute).padStart(2, '0')}`;

  const facts = buildFacts({ input, chart, category, askedAt, solarAt, focus, laiYin, trine });
  const focusStars = palaceStars(focus, 8);
  const blocks: Array<Record<string, unknown>> = [
    { type: 'kv', items: [
      { k: '起盘', v: askedAt },
      { k: '真太阳时', v: solarAt },
      { k: '用神宫', v: `${palaceLabel(focus)} · ${'子丑寅卯辰巳午未申酉戌亥'[focus.branch]}宫` },
      { k: '来因宫', v: laiYin ? `${palaceLabel(laiYin)} · ${'子丑寅卯辰巳午未申酉戌亥'[laiYin.branch]}宫` : '未取到' },
    ] },
    { type: 'lines', title: '用神宫', lines: [focusStars, `三方四正：${trine.map(palaceLabel).join(' · ')}`] },
  ];

  return {
    chart,
    question: input.question,
    category: category.id,
    categoryLabel: category.label,
    askedAt,
    solarAt,
    city: input.city,
    focus,
    focusBranch: focus.branch,
    focusName: focus.name,
    laiYin,
    trine,
    facts,
    localResult: {
      method: 'ziwei-buqua',
      title: `${category.label} · 紫微卜卦`,
      subtitle: `${solarAt} · ${input.city}`,
      facts,
      blocks,
    },
  };
}

export function horaryPalaceName(index: number): string {
  return PALACE_NAMES_ORDER[index] || '命宫';
}
