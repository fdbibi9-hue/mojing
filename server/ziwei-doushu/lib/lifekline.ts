/**
 * 人生 K 线（Life K-Line）——把三套主盘的运势量化为年度 OHLC 走势。
 *
 * 设计口径（全部为本地确定性规则，不调用 AI）：
 *  · 统一指数 15–95，50 为平；绿 = 吉（收 ≥ 开），红 = 凶（收 < 开）。
 *  · 每根年 K：open = 上一年 close；close = 十二节气月得分均值；
 *    high / low = 十二个月采样与开收的极值。月份采样用各体系自带的「流月」口径：
 *      八字 → 五虎遁流月干支；紫微 → 流月命宫顺行；吠陀 → 太阳逐月过宫（Chandra 视角）。
 *  · 仅为算法演示与文化研究，不构成任何预测。
 */
import type { BaziChart } from './bazi/calc';
import type { Palace, ZiweiChart } from './ziwei/types';
import type { VedicChart } from './vedic';

export type KLineSystem = 'bazi' | 'ziwei' | 'vedic';

export interface KLinePoint {
  year: number;
  age: number;
  open: number;
  high: number;
  low: number;
  close: number;
  /** 该年的主标签（干支 / 大限 / 大运） */
  tag: string;
  /** 明细一句话 */
  note: string;
}

export interface LifeKLineData {
  system: KLineSystem;
  title: string;
  subtitle: string;
  points: KLinePoint[];
  peak: KLinePoint | null;
  valley: KLinePoint | null;
  avg: number;
  upYears: number;
  summary: string;
  method: string;
}

const STEMS = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
const BRANCHES = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
const ELEMS = ['木', '火', '土', '金', '水'];

const STEM_ELEM: Record<string, string> = {
  甲: '木', 乙: '木', 丙: '火', 丁: '火', 戊: '土', 己: '土', 庚: '金', 辛: '金', 壬: '水', 癸: '水',
};
const BRANCH_ELEM: Record<string, string> = {
  子: '水', 丑: '土', 寅: '木', 卯: '木', 辰: '土', 巳: '火',
  午: '火', 未: '土', 申: '金', 酉: '金', 戌: '土', 亥: '水',
};
const GENERATES: Record<string, string> = { 木: '火', 火: '土', 土: '金', 金: '水', 水: '木' };
const CONTROLS: Record<string, string> = { 木: '土', 土: '水', 水: '火', 火: '金', 金: '木' };

/** 六合 */
const LIU_HE: Record<string, string> = {
  子: '丑', 丑: '子', 寅: '亥', 亥: '寅', 卯: '戌', 戌: '卯',
  辰: '酉', 酉: '辰', 巳: '申', 申: '巳', 午: '未', 未: '午',
};
/** 六冲 */
const LIU_CHONG: Record<string, string> = {
  子: '午', 午: '子', 丑: '未', 未: '丑', 寅: '申', 申: '寅',
  卯: '酉', 酉: '卯', 辰: '戌', 戌: '辰', 巳: '亥', 亥: '巳',
};
/** 相刑（简表：自刑与三刑主支） */
const XING: Record<string, string[]> = {
  子: ['卯'], 卯: ['子'], 寅: ['巳', '申'], 巳: ['寅', '申'], 申: ['寅', '巳'],
  丑: ['戌', '未'], 戌: ['丑', '未'], 未: ['丑', '戌'], 辰: ['辰'], 午: ['午'], 酉: ['酉'], 亥: ['亥'],
};
/** 六害 */
const LIU_HAI: Record<string, string> = {
  子: '未', 未: '子', 丑: '午', 午: '丑', 寅: '巳', 巳: '寅',
  卯: '辰', 辰: '卯', 申: '亥', 亥: '申', 酉: '戌', 戌: '酉',
};

const clamp = (v: number, lo = 15, hi = 95) => Math.max(lo, Math.min(hi, v));
const round1 = (v: number) => Math.round(v * 10) / 10;

/** 60 甲子序号（以公元 4 年为甲子年） */
function gzIndex(year: number): number {
  return ((year - 4) % 60 + 60) % 60;
}
function gzOf(year: number): string {
  const i = gzIndex(year);
  return STEMS[i % 10] + BRANCHES[i % 12];
}

/* ══════════════════════════ 八字 ══════════════════════════ */

interface ElemFavor {
  /** 元素 → 喜忌权重（+ 喜 / − 忌），-1..1 */
  map: Record<string, number>;
  /** 判定说明 */
  basis: string;
}

function baziFavor(chart: BaziChart): ElemFavor {
  const me = STEM_ELEM[chart.dayMaster.gan] || '土';
  const shengMe = ELEMS.find((e) => GENERATES[e] === me) || '火';
  const keMe = ELEMS.find((e) => CONTROLS[e] === me) || '木';
  const woSheng = GENERATES[me];
  const woKe = CONTROLS[me];
  const frag: Record<string, number> = {};
  const add = (e: string, v: number) => { frag[e] = (frag[e] || 0) + v; };
  const strong = chart.dayMaster.strengthScore >= 55;
  const weak = chart.dayMaster.strengthScore < 45;
  if (strong) {
    add(woSheng, 1); add(woKe, 1); add(keMe, 0.8); add(shengMe, -0.6); add(me, -1);
  } else if (weak) {
    add(shengMe, 1); add(me, 0.8); add(woSheng, -0.3); add(keMe, -0.6); add(woKe, -0.5);
  } else {
    add(woSheng, 0.7); add(woKe, 0.7); add(shengMe, 0.2); add(keMe, 0.2); add(me, -0.2);
  }
  // 五行偏枯修正：过旺再减、过弱再补
  const pct = chart.wuXing.percent || {};
  const sorted = Object.entries(pct).sort((a, b) => b[1] - a[1]);
  if (sorted.length) {
    frag[sorted[0][0]] = (frag[sorted[0][0]] || 0) - 0.5;
    frag[sorted[sorted.length - 1][0]] = (frag[sorted[sorted.length - 1][0]] || 0) + 0.5;
  }
  const map: Record<string, number> = {};
  for (const e of ELEMS) map[e] = Math.max(-1, Math.min(1, frag[e] || 0));
  const level = strong ? '身强' : weak ? '身弱' : '中和';
  return {
    map,
    basis: `${level}（同党 ${chart.dayMaster.strengthScore}%），日主${me}；喜${ELEMS.filter((e) => map[e] > 0.15).join('、') || '—'}，忌${ELEMS.filter((e) => map[e] < -0.15).join('、') || '—'}`,
  };
}

/** 十神吉凶微调（相对日主） */
function shiShenTone(s: string): number {
  if (!s) return 0;
  if (s === '正官' || s === '正印' || s === '正财' || s === '食神') return 1;
  if (s === '七杀' || s === '偏印' || s === '劫财' || s === '伤官') return -1;
  return 0;
}

/** 五虎遁：由年干推寅月干，m=0..11 → 寅..丑 */
function monthGanZhi(yearStemIdx: number, m: number): { gan: string; zhi: string } {
  const gan0 = (Math.floor(yearStemIdx % 5) * 2 + 2) % 10;
  return { gan: STEMS[(gan0 + m) % 10], zhi: BRANCHES[(2 + m) % 12] };
}

export function buildBaziLifeKLine(chart: BaziChart): LifeKLineData {
  const favor = baziFavor(chart);
  const dayZhi = chart.pillars[2]?.zhi || '子';
  const yearZhi = chart.pillars[0]?.zhi || '子';
  const birthYear = chart.usedTime?.year || chart.input.year;
  const daYun = chart.luck.daYun || [];

  const elemDelta = (e: string) => favor.map[e] ?? 0;

  const scoreOf = (year: number, monthIdx: number | null): { score: number; dy: string; ss: string } => {
    const gi = gzIndex(year);
    const yGan = STEMS[gi % 10];
    const yZhi = BRANCHES[gi % 12];
    const dy = daYun.find((d) => year >= d.startYear && year <= d.endYear);
    const dyGz = dy ? dy.ganZhi : '';
    let s = 50;
    if (dyGz) {
      s += 7 * elemDelta(STEM_ELEM[dyGz[0]] || '土');
      s += 6 * elemDelta(BRANCH_ELEM[dyGz[1]] || '土');
    }
    s += 5 * elemDelta(STEM_ELEM[yGan]);
    s += 4 * elemDelta(BRANCH_ELEM[yZhi]);
    // 流年与日支/年支的刑冲合害
    if (LIU_CHONG[yZhi] === dayZhi) s -= 6;
    else if (LIU_HE[yZhi] === dayZhi) s += 4;
    if ((XING[yZhi] || []).includes(dayZhi)) s -= 3;
    if (LIU_HAI[yZhi] === dayZhi) s -= 2;
    if (LIU_CHONG[yZhi] === yearZhi) s -= 3;
    s += 2 * shiShenTone(shiShenOf(chart.dayMaster.gan, yGan));
    if (monthIdx !== null) {
      const mg = monthGanZhi(gi % 10, monthIdx);
      s += 2.5 * elemDelta(STEM_ELEM[mg.gan]);
      s += 2 * elemDelta(BRANCH_ELEM[mg.zhi]);
    }
    return { score: clamp(s), dy: dyGz, ss: shiShenOf(chart.dayMaster.gan, yGan) };
  };

  const points: KLinePoint[] = [];
  let prevClose = 50;
  for (let i = 0; i < 100; i += 1) {
    const year = birthYear + i;
    const months: number[] = [];
    for (let m = 0; m < 12; m += 1) months.push(scoreOf(year, m).score);
    const annual = scoreOf(year, null);
    const close = round1(months.reduce((a, b) => a + b, 0) / 12);
    const open = round1(prevClose);
    const high = round1(Math.max(open, close, ...months));
    const low = round1(Math.min(open, close, ...months));
    points.push({
      year,
      age: i + 1,
      open,
      high,
      low,
      close,
      tag: gzOf(year),
      note: `${annual.ss || '—'}${annual.dy ? ` · 大运${annual.dy}` : ' · 童限'}`,
    });
    prevClose = close;
  }

  return finalize('bazi', '八字 · 人生 K 线', '流年干支 × 大运 × 喜用神', points,
    `喜忌：${favor.basis}。年 K 由流年干支（含刑冲合害与十神）、大运干支叠加计分；开/高/低/收按五虎遁流月采样。`);
}

/* ══════════════════════════ 紫微 ══════════════════════════ */

function starWeight(p: Palace): number {
  let s = 0;
  for (const st of p.stars) {
    if (st.type === 'major') {
      s += st.brightness === 'bright' ? 10 : st.brightness === 'dim' ? -3 : 5;
    } else if (st.type === 'lucky') s += 2.5;
    else if (st.type === 'sha') s -= 5;
    if (st.siHua === '禄') s += 9;
    else if (st.siHua === '权') s += 7;
    else if (st.siHua === '科') s += 5.5;
    else if (st.siHua === '忌') s -= 10;
  }
  return s;
}

/** 宫位分：本宫 60% + 三方四正 40% */
function palaceScore(palaces: Palace[], branch: number): number {
  const get = (b: number) => palaces.find((p) => p.branch === ((b % 12) + 12) % 12);
  const self = get(branch);
  const ring = [branch + 4, branch + 8, branch + 6].map((b) => get(b)).filter(Boolean) as Palace[];
  const ringAvg = ring.length ? ring.reduce((a, p) => a + starWeight(p), 0) / ring.length : 0;
  return (self ? starWeight(self) : 0) * 0.6 + ringAvg * 0.4;
}

export function buildZiweiLifeKLine(chart: ZiweiChart): LifeKLineData {
  const birthYear = chart.birthInfo.year;
  const birthBranch = chart.lunarInfo?.yearBranch ?? (gzIndex(birthYear) % 12);
  const ming = chart.mingGongBranch;
  const nameOf = (b: number) => {
    const p = chart.palaces.find((x) => x.branch === ((b % 12) + 12) % 12);
    return p?.name || '—';
  };
  const daxianAt = (age: number) => chart.daXians.find((d) => age >= d.startAge && age <= d.endAge);

  const scoreOf = (year: number, age: number, monthIdx: number | null): { score: number; dx: string; ln: number } => {
    const yBranch = gzIndex(year) % 12;
    const liunian = (ming + (yBranch - birthBranch) + 12) % 12;
    const dx = daxianAt(age);
    let s = 50;
    if (dx) s += 0.85 * palaceScore(chart.palaces, dx.palaceBranch);
    s += 0.5 * palaceScore(chart.palaces, liunian);
    if (monthIdx !== null) {
      const mBranch = (liunian + monthIdx) % 12;
      s += 0.26 * palaceScore(chart.palaces, mBranch);
    }
    return { score: clamp(s), dx: dx?.palaceName || '童限', ln: liunian };
  };

  const points: KLinePoint[] = [];
  let prevClose = 50;
  for (let i = 0; i < 100; i += 1) {
    const year = birthYear + i;
    const age = i + 1;
    const months: number[] = [];
    for (let m = 0; m < 12; m += 1) months.push(scoreOf(year, age, m).score);
    const close = round1(months.reduce((a, b) => a + b, 0) / 12);
    const open = round1(prevClose);
    const head = scoreOf(year, age, null);
    points.push({
      year, age, open,
      high: round1(Math.max(open, close, ...months)),
      low: round1(Math.min(open, close, ...months)),
      close,
      tag: head.dx === '童限' ? '童限' : `${head.dx}限`,
      note: `流年命宫在${nameOf(head.ln)} · ${gzOf(year)}年`,
    });
    prevClose = close;
  }

  return finalize('ziwei', '紫微 · 人生 K 线', '大限宫 × 流年命宫 × 三方四正',
    points,
    `以年度大限宫得分（本宫 60% + 三方四正 40%）与流年命宫得分加权；宫分由主星亮度、四化（禄权科忌）与吉煞星加减。年内节奏按流月命宫顺行采样。命宫在${nameOf(ming)}。`);
}

/* ══════════════════════════ 吠陀 ══════════════════════════ */

const BENEFIC = new Set(['木星', '金星', '水星', '月亮']);
const MALEFIC = new Set(['土星', '火星', '太阳', '罗睺', '计都']);

function houseTone(h: number): number {
  if ([1, 5, 9].includes(h)) return 5;
  if ([4, 7, 10].includes(h)) return 3;
  if ([6, 8, 12].includes(h)) return -5;
  if ([3, 11].includes(h)) return 2;
  if (h === 2) return 1;
  return 0;
}

function sunToneFromMoon(h: number): number {
  if ([3, 6, 10, 11].includes(h)) return 4;
  if ([1, 2, 5, 9].includes(h)) return 2;
  if ([4, 7, 8, 12].includes(h)) return -4;
  return 0;
}

export function buildVedicLifeKLine(chart: VedicChart): LifeKLineData {
  const birthYear = parseInt(chart.input.local.slice(0, 4), 10) || new Date().getFullYear();
  const moon = chart.planets.find((p) => p.name === '月亮');
  const sun = chart.planets.find((p) => p.name === '太阳');
  const byName = new Map(chart.planets.map((p) => [p.name, p]));
  const moonSign = moon?.signIndex ?? 0;
  const houseOf = (name: string) => {
    const p = byName.get(name);
    if (!p) return 1;
    return ((p.signIndex - moonSign + 12) % 12) + 1;
  };
  const tone = (n: string) => (BENEFIC.has(n) ? 1 : MALEFIC.has(n) ? -1 : 0);

  const seq = chart.dasha?.sequence || [];
  const mahaAt = (year: number) => seq.find((p) => {
    const a = parseInt(p.start.slice(0, 4), 10);
    const b = parseInt(p.end.slice(0, 4), 10);
    return year >= a && year <= b;
  }) || null;
  const antarAt = (p: typeof seq[number] | null, year: number) => {
    if (!p) return null;
    return p.sub.find((s2) => {
      const a = parseInt(s2.start.slice(0, 4), 10);
      const b = parseInt(s2.end.slice(0, 4), 10);
      return year >= a && year <= b;
    }) || null;
  };

  const scoreOf = (year: number, monthIdx: number | null): { score: number; maha: string; antar: string } => {
    const mp = mahaAt(year);
    const ap = antarAt(mp, year);
    const ml = mp?.lord || '木星';
    const al = ap?.lord || ml;
    let s = 50 + 9 * tone(ml) + 7 * tone(al) + 0.9 * houseTone(houseOf(ml)) + 0.7 * houseTone(houseOf(al));
    if (monthIdx !== null) {
      const sunSign = ((sun?.signIndex ?? 0) + monthIdx) % 12;
      const h = ((sunSign - moonSign + 12) % 12) + 1;
      s += 1.1 * sunToneFromMoon(h);
    }
    return { score: clamp(s), maha: ml, antar: al };
  };

  const points: KLinePoint[] = [];
  let prevClose = 50;
  for (let i = 0; i < 100; i += 1) {
    const year = birthYear + i;
    const months: number[] = [];
    for (let m = 0; m < 12; m += 1) months.push(scoreOf(year, m).score);
    const close = round1(months.reduce((a, b) => a + b, 0) / 12);
    const open = round1(prevClose);
    const head = scoreOf(year, null);
    points.push({
      year, age: i + 1, open,
      high: round1(Math.max(open, close, ...months)),
      low: round1(Math.min(open, close, ...months)),
      close,
      tag: `${head.maha}/${head.antar}`,
      note: `${head.maha}大运 · ${head.antar}小运（月亮起算第 ${houseOf(head.maha)} 宫）`,
    });
    prevClose = close;
  }

  return finalize('vedic', '吠陀 · 人生 K 线', 'Vimshottari 大运 × 小运 × 月亮宫位',
    points,
    '按 Vimshottari 大运（mahadasha）与小运（antardasha）主星的自然吉凶、以及该星从月亮起算的宫位吉凶加权；年内节奏用太阳逐月过宫（Chandra 视角）采样。');
}

/* ══════════════════════════ 公共收尾 ══════════════════════════ */

function finalize(
  system: KLineSystem, title: string, subtitle: string,
  points: KLinePoint[], method: string,
): LifeKLineData {
  let peak: KLinePoint | null = null;
  let valley: KLinePoint | null = null;
  let sum = 0;
  let up = 0;
  for (const p of points) {
    sum += p.close;
    if (p.close >= p.open) up += 1;
    if (!peak || p.high > peak.high) peak = p;
    if (!valley || p.low < valley.low) valley = p;
  }
  const avg = round1(sum / Math.max(1, points.length));
  const head = points.slice(0, 20).reduce((a, p) => a + p.close, 0) / 20;
  const tail = points.slice(-20).reduce((a, p) => a + p.close, 0) / 20;
  const trend = tail - head > 3 ? '整体先抑后扬' : head - tail > 3 ? '整体先扬后抑' : '整体起伏相间';
  const summary = `峰值在 ${peak?.year} 年（${peak?.age} 岁，最高 ${peak?.high}）；谷底在 ${valley?.year} 年（${valley?.age} 岁，最低 ${valley?.low}）；${trend}，百年均分 ${avg}，上行年份 ${up}/100。`;
  return { system, title, subtitle, points, peak, valley, avg, upYears: up, summary, method };
}

/* 十神（与 lib/bazi/calc 同口径的本地精简版，避免循环依赖） */
function shiShenOf(dayGan: string, targetGan: string): string {
  const me = STEM_ELEM[dayGan];
  const t = STEM_ELEM[targetGan];
  if (!me || !t) return '';
  const samePolarity = STEMS.indexOf(dayGan) % 2 === STEMS.indexOf(targetGan) % 2;
  if (t === me) return samePolarity ? '比肩' : '劫财';
  if (GENERATES[me] === t) return samePolarity ? '食神' : '伤官';
  if (CONTROLS[me] === t) return samePolarity ? '偏财' : '正财';
  if (CONTROLS[t] === me) return samePolarity ? '七杀' : '正官';
  if (GENERATES[t] === me) return samePolarity ? '偏印' : '正印';
  return '';
}
