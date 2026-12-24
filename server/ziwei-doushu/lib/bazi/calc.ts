/**
 * 八字（子平四柱）排盘引擎
 *
 * 设计原则（与 bazi-skill 一致）：
 *   1. 计算层只输出确定性事实（四柱、十神、藏干、纳音、旺衰量化、刑冲合害、神煞、大运流年）；
 *   2. 解读层交给 AI，禁止模型手算干支；
 *   3. 真太阳时 = 北京时间 + 经度时差 + 均时差，边界情况明确标注。
 */
import { Solar, Lunar } from 'lunar-javascript';

export type Gender = 'male' | 'female';
export type CalendarType = 'solar' | 'lunar';

export interface BaziInput {
  name?: string;
  calendar: CalendarType;
  year: number;
  month: number;
  day: number;
  /** 0-23，真太阳时按分钟校正 */
  hour: number;
  minute: number;
  gender: Gender;
  /** 出生城市名（用于取经度）；缺省按 120°E */
  city?: string;
  /** 手动经度，优先于 city */
  longitude?: number;
  /** 晚子时（23:00-24:00）日柱口径：
   *  same = 日柱算当日、时柱用次日子时（默认）；next = 日柱算次日 */
  lateZi?: 'same' | 'next';
  /** 是否做真太阳时校正，默认 true */
  trueSolar?: boolean;
  /** 农历闰月 */
  leapMonth?: boolean;
}

export interface BaziPillar {
  label: '年' | '月' | '日' | '时';
  gan: string;
  zhi: string;
  ganzhi: string;
  ganElement: string;
  zhiElement: string;
  ganYinYang: '阳' | '阴';
  shiShenGan: string;
  hideGan: string[];
  hideGanShiShen: string[];
  naYin: string;
  xunKong: string;
}

export interface BaziRelation {
  type: string;
  members: string[];
  detail: string;
}

export interface ShenShaHit {
  name: string;
  pillars: string[];
  note: string;
}

export interface DaYunItem {
  ganZhi: string;
  startYear: number;
  endYear: number;
  startAge: number;
  endAge: number;
  shiShen: string;
  current: boolean;
}

export interface LiuNianItem {
  year: number;
  age: number;
  ganZhi: string;
  shiShen: string;
}

export interface BaziChart {
  input: BaziInput & { longitude: number; cityLabel: string };
  usedTime: {
    year: number; month: number; day: number; hour: number; minute: number;
    trueSolar: boolean;
    longitudeOffsetMin: number;
    equationOfTimeMin: number;
    totalOffsetMin: number;
    clockTime: string;
    solarTime: string;
    note: string;
  };
  lunarText: string;
  shengXiao: string;
  pillars: BaziPillar[];
  dayMaster: {
    gan: string;
    element: string;
    yinYang: '阳' | '阴';
    /** 同党（比劫+印）占比，0-100，仅作量化参考 */
    strengthScore: number;
    level: string;
    reasons: string[];
  };
  wuXing: {
    weights: Record<string, number>;
    percent: Record<string, number>;
    missing: string[];
    strongest: string;
    weakest: string;
  };
  relations: BaziRelation[];
  shenSha: ShenShaHit[];
  luck: {
    forward: boolean;
    startAge: number;
    startDate: string;
    daYun: DaYunItem[];
    currentDaYun: string | null;
    liuNian: LiuNianItem[];
  };
  extra: {
    taiYuan: string;
    mingGong: string;
    shenGong: string;
  };
  meta: {
    engine: string;
    generatedAt: string;
    disclaimer: string;
  };
}

const STEMS = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
const BRANCHES = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];

const STEM_ELEMENT: Record<string, string> = {
  甲: '木', 乙: '木', 丙: '火', 丁: '火', 戊: '土',
  己: '土', 庚: '金', 辛: '金', 壬: '水', 癸: '水',
};

const BRANCH_ELEMENT: Record<string, string> = {
  子: '水', 丑: '土', 寅: '木', 卯: '木', 辰: '土', 巳: '火',
  午: '火', 未: '土', 申: '金', 酉: '金', 戌: '土', 亥: '水',
};

/** 地支藏干：本气、中气、余气 */
const HIDE_GAN: Record<string, { gan: string; weight: number }[]> = {
  子: [{ gan: '癸', weight: 1 }],
  丑: [{ gan: '己', weight: 0.6 }, { gan: '癸', weight: 0.3 }, { gan: '辛', weight: 0.1 }],
  寅: [{ gan: '甲', weight: 0.6 }, { gan: '丙', weight: 0.3 }, { gan: '戊', weight: 0.1 }],
  卯: [{ gan: '乙', weight: 1 }],
  辰: [{ gan: '戊', weight: 0.6 }, { gan: '乙', weight: 0.3 }, { gan: '癸', weight: 0.1 }],
  巳: [{ gan: '丙', weight: 0.6 }, { gan: '庚', weight: 0.3 }, { gan: '戊', weight: 0.1 }],
  午: [{ gan: '丁', weight: 0.7 }, { gan: '己', weight: 0.3 }],
  未: [{ gan: '己', weight: 0.6 }, { gan: '丁', weight: 0.3 }, { gan: '乙', weight: 0.1 }],
  申: [{ gan: '庚', weight: 0.6 }, { gan: '壬', weight: 0.3 }, { gan: '戊', weight: 0.1 }],
  酉: [{ gan: '辛', weight: 1 }],
  戌: [{ gan: '戊', weight: 0.6 }, { gan: '辛', weight: 0.3 }, { gan: '丁', weight: 0.1 }],
  亥: [{ gan: '壬', weight: 0.7 }, { gan: '甲', weight: 0.3 }],
};

const GENERATES: Record<string, string> = { 木: '火', 火: '土', 土: '金', 金: '水', 水: '木' };
const CONTROLS: Record<string, string> = { 木: '土', 土: '水', 水: '火', 火: '金', 金: '木' };

/** 常用出生城市经度（东经），用于真太阳时校正 */
export const CITY_LONGITUDE: Record<string, number> = {
  北京: 116.41, 上海: 121.47, 广州: 113.26, 深圳: 114.06, 杭州: 120.15,
  南京: 118.8, 天津: 117.2, 重庆: 106.55, 成都: 104.07, 武汉: 114.3,
  西安: 108.94, 苏州: 120.58, 郑州: 113.62, 长沙: 112.94, 沈阳: 123.43,
  青岛: 120.38, 大连: 121.62, 厦门: 118.09, 福州: 119.3, 昆明: 102.83,
  贵阳: 106.63, 南宁: 108.37, 海口: 110.2, 哈尔滨: 126.53, 长春: 125.32,
  石家庄: 114.51, 太原: 112.55, 济南: 117.0, 合肥: 117.28, 南昌: 115.89,
  兰州: 103.83, 西宁: 101.78, 银川: 106.23, 乌鲁木齐: 87.62, 呼和浩特: 111.75,
  拉萨: 91.11, 香港: 114.17, 澳门: 113.54, 台北: 121.52,
};

const clamp = (n: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, n));

function stemYinYang(gan: string): '阳' | '阴' {
  const i = STEMS.indexOf(gan);
  return i >= 0 && i % 2 === 0 ? '阳' : '阴';
}

/** 十神：以日干为我，推目标干 */
export function shiShen(dayGan: string, targetGan: string): string {
  const me = STEM_ELEMENT[dayGan];
  const it = STEM_ELEMENT[targetGan];
  if (!me || !it) return '';
  const samePolarity = stemYinYang(dayGan) === stemYinYang(targetGan);
  if (me === it) return samePolarity ? '比肩' : '劫财';
  if (GENERATES[me] === it) return samePolarity ? '食神' : '伤官';
  if (CONTROLS[me] === it) return samePolarity ? '偏财' : '正财';
  if (CONTROLS[it] === me) return samePolarity ? '七杀' : '正官';
  if (GENERATES[it] === me) return samePolarity ? '偏印' : '正印';
  return '';
}

/** 均时差（分钟），常用近似式，误差约 ±30 秒 */
function equationOfTime(utcMs: number): number {
  const d = new Date(utcMs);
  const start = Date.UTC(d.getUTCFullYear(), 0, 0);
  const n = Math.floor((utcMs - start) / 86400000);
  const b = (2 * Math.PI * (n - 81)) / 364;
  return 9.87 * Math.sin(2 * b) - 7.53 * Math.cos(b) - 1.5 * Math.sin(b);
}

function shiftClock(y: number, mo: number, d: number, h: number, mi: number, minutes: number) {
  const t = Date.UTC(y, mo - 1, d, h, mi, 0) + Math.round(minutes * 60000);
  const x = new Date(t);
  return {
    year: x.getUTCFullYear(), month: x.getUTCMonth() + 1, day: x.getUTCDate(),
    hour: x.getUTCHours(), minute: x.getUTCMinutes(),
  };
}

interface RelationDef { type: string; test: (a: string, b: string) => boolean }
const RELATION_DEFS: RelationDef[] = [
  { type: '六冲', test: (a, b) => (BRANCHES.indexOf(a) - BRANCHES.indexOf(b) + 12) % 12 === 6 },
  { type: '六合', test: (a, b) => ['子丑', '寅亥', '卯戌', '辰酉', '巳申', '午未'].some((p) => p === a + b || p === b + a) },
  { type: '相害', test: (a, b) => ['子未', '丑午', '寅巳', '卯辰', '申亥', '酉戌'].some((p) => p === a + b || p === b + a) },
  { type: '相破', test: (a, b) => ['子酉', '午卯', '巳申', '寅亥', '辰丑', '戌未'].some((p) => p === a + b || p === b + a) },
  { type: '三合', test: (a, b) => ['申子辰', '寅午戌', '巳酉丑', '亥卯未'].some((g) => g.includes(a) && g.includes(b) && a !== b) },
  { type: '三会', test: (a, b) => ['寅卯辰', '巳午未', '申酉戌', '亥子丑'].some((g) => g.includes(a) && g.includes(b) && a !== b) },
  {
    type: '相刑',
    test: (a, b) =>
      (a === b && ['辰', '午', '酉', '亥'].includes(a)) ||
      ['寅巳申', '丑戌未'].some((g) => g.includes(a) && g.includes(b) && a !== b) ||
      (['子', '卯'].includes(a) && ['子', '卯'].includes(b) && a !== b),
  },
];

const SHENSHA_NOTE: Record<string, string> = {
  天乙贵人: '逢凶化吉、得贵人助，遇事有人提携',
  文昌贵人: '利读书考试、文书表达与专业名声',
  禄神: '衣食之禄，主自立与收入根基',
  羊刃: '刚烈果决、行动力强，也需防冲动与刑伤',
  桃花: '人缘与异性缘，重情感表达与审美',
  驿马: '主变动、迁移、外出与奔波',
  华盖: '喜独处、艺术与玄学，易有孤高之气',
  将星: '统御与组织能力，适合带队担责',
  月德: '心地宽厚，逢难有解',
  红鸾: '主婚恋喜庆之事',
  天喜: '主喜事、添丁与人际和顺',
  孤辰: '性喜独立，亲密关系需要空间',
  寡宿: '情感表达含蓄，宜主动沟通',
};

function shenShaForPillars(pillars: BaziPillar[]): ShenShaHit[] {
  const dayGan = pillars[2].gan;
  const yearZhi = pillars[0].zhi;
  const dayZhi = pillars[2].zhi;
  const monthZhi = pillars[1].zhi;

  const byGan: Record<string, Record<string, string>> = {
    天乙贵人: { 甲: '丑未', 戊: '丑未', 庚: '丑未', 乙: '子申', 己: '子申', 丙: '亥酉', 丁: '亥酉', 壬: '巳卯', 癸: '巳卯', 辛: '午寅' },
    文昌贵人: { 甲: '巳', 乙: '午', 丙: '申', 戊: '申', 丁: '酉', 己: '酉', 庚: '亥', 辛: '子', 壬: '寅', 癸: '卯' },
    禄神: { 甲: '寅', 乙: '卯', 丙: '巳', 戊: '巳', 丁: '午', 己: '午', 庚: '申', 辛: '酉', 壬: '亥', 癸: '子' },
    羊刃: { 甲: '卯', 乙: '寅', 丙: '午', 戊: '午', 丁: '巳', 己: '巳', 庚: '酉', 辛: '申', 壬: '子', 癸: '亥' },
  };

  const groupKey = (zhi: string) => {
    if ('申子辰'.includes(zhi)) return '申子辰';
    if ('寅午戌'.includes(zhi)) return '寅午戌';
    if ('巳酉丑'.includes(zhi)) return '巳酉丑';
    return '亥卯未';
  };
  const byGroup: Record<string, Record<string, string>> = {
    桃花: { 申子辰: '酉', 寅午戌: '卯', 巳酉丑: '午', 亥卯未: '子' },
    驿马: { 申子辰: '寅', 寅午戌: '申', 巳酉丑: '亥', 亥卯未: '巳' },
    华盖: { 申子辰: '辰', 寅午戌: '戌', 巳酉丑: '丑', 亥卯未: '未' },
    将星: { 申子辰: '子', 寅午戌: '午', 巳酉丑: '酉', 亥卯未: '卯' },
  };
  const hongLuan: Record<string, string> = {
    子: '卯', 丑: '寅', 寅: '丑', 卯: '子', 辰: '亥', 巳: '戌',
    午: '酉', 未: '申', 申: '未', 酉: '午', 戌: '巳', 亥: '辰',
  };
  const tianXi: Record<string, string> = {
    子: '酉', 丑: '申', 寅: '未', 卯: '午', 辰: '巳', 巳: '辰',
    午: '卯', 未: '寅', 申: '丑', 酉: '子', 戌: '亥', 亥: '戌',
  };
  const guChen: Record<string, string> = { 亥: '寅', 子: '寅', 丑: '寅', 寅: '巳', 卯: '巳', 辰: '巳', 巳: '申', 午: '申', 未: '申', 申: '亥', 酉: '亥', 戌: '亥' };
  const guaSu: Record<string, string> = { 亥: '戌', 子: '戌', 丑: '戌', 寅: '丑', 卯: '丑', 辰: '丑', 巳: '辰', 午: '辰', 未: '辰', 申: '未', 酉: '未', 戌: '未' };
  const yueDe: Record<string, string> = { 寅: '丙', 午: '丙', 戌: '丙', 申: '壬', 子: '壬', 辰: '壬', 亥: '甲', 卯: '甲', 未: '甲', 巳: '庚', 酉: '庚', 丑: '庚' };

  const hits = new Map<string, string[]>();
  const push = (name: string, pillar: string) => {
    const arr = hits.get(name) || [];
    arr.push(pillar);
    hits.set(name, arr);
  };

  for (const p of pillars) {
    for (const [name, table] of Object.entries(byGan)) {
      const target = table[dayGan];
      if (target && target.includes(p.zhi)) push(name, p.label);
    }
    for (const [name, table] of Object.entries(byGroup)) {
      const target = table[groupKey(yearZhi)];
      if (target && target === p.zhi) push(name, p.label);
      if (name !== '桃花') {
        const byDay = table[groupKey(dayZhi)];
        if (byDay && byDay === p.zhi) push(name, p.label);
      }
    }
    if (hongLuan[yearZhi] === p.zhi) push('红鸾', p.label);
    if (tianXi[yearZhi] === p.zhi) push('天喜', p.label);
    if (guChen[yearZhi] === p.zhi) push('孤辰', p.label);
    if (guaSu[yearZhi] === p.zhi) push('寡宿', p.label);
    if (yueDe[monthZhi] === p.gan) push('月德', p.label);
  }

  return Array.from(hits.entries()).map(([name, ps]) => ({
    name,
    pillars: Array.from(new Set(ps)),
    note: SHENSHA_NOTE[name] || '',
  }));
}

export function buildBaziChart(input: BaziInput): BaziChart {
  const year = Math.trunc(input.year);
  const month = Math.trunc(input.month);
  const day = Math.trunc(input.day);
  const hour = clamp(Math.trunc(input.hour), 0, 23);
  const minute = clamp(Math.trunc(input.minute), 0, 59);

  if (!Number.isFinite(year) || year < 1900 || year > 2100) throw new Error('出生年份需在 1900–2100 之间');
  if (input.calendar === 'solar' && (month < 1 || month > 12 || day < 1 || day > 31)) throw new Error('公历日期不合法');
  if (input.calendar === 'lunar' && (Math.abs(month) < 1 || Math.abs(month) > 12 || day < 1 || day > 30)) throw new Error('农历日期不合法');

  let sy = year, sm = month, sd = day;
  let lunarText = '';
  let shengXiao = '';
  if (input.calendar === 'lunar') {
    const lm = input.leapMonth ? -Math.abs(month) : Math.abs(month);
    const lunar = Lunar.fromYmdHms(year, lm, day, hour, minute, 0);
    const sol = lunar.getSolar();
    sy = sol.getYear(); sm = sol.getMonth(); sd = sol.getDay();
    lunarText = `${lunar.toString()} ${lunar.getTimeZhi()}时`;
    shengXiao = lunar.getYearShengXiao();
  }

  const lonRaw = typeof input.longitude === 'number' && Number.isFinite(input.longitude)
    ? input.longitude
    : input.city && CITY_LONGITUDE[input.city] !== undefined
      ? CITY_LONGITUDE[input.city]
      : 120;
  const longitude = clamp(lonRaw, 73, 135);
  const cityLabel = input.city || (longitude === 120 ? '按东经 120°（北京时间基准）' : `东经 ${longitude.toFixed(2)}°`);

  const doTrueSolar = input.trueSolar !== false;
  const baseMs = Date.UTC(sy, sm - 1, sd, hour, minute, 0);
  const lonOffset = (longitude - 120) * 4;
  const eot = equationOfTime(baseMs);
  const total = doTrueSolar ? lonOffset + eot : 0;
  const used = shiftClock(sy, sm, sd, hour, minute, total);

  const solarObj = Solar.fromYmdHms(used.year, used.month, used.day, used.hour, used.minute, 0);
  const lunarObj = solarObj.getLunar();
  const ec = lunarObj.getEightChar();
  // 晚子时口径：sect 2 = 日柱算当日（默认）；sect 1 = 日柱算次日
  ec.setSect(input.lateZi === 'next' ? 1 : 2);

  const pillarData = [
    { label: '年' as const, gan: ec.getYearGan(), zhi: ec.getYearZhi(), hide: ec.getYearHideGan(), shiShenGan: ec.getYearShiShenGan(), shiShenZhi: ec.getYearShiShenZhi(), naYin: ec.getYearNaYin(), xunKong: ec.getYearXunKong() },
    { label: '月' as const, gan: ec.getMonthGan(), zhi: ec.getMonthZhi(), hide: ec.getMonthHideGan(), shiShenGan: ec.getMonthShiShenGan(), shiShenZhi: ec.getMonthShiShenZhi(), naYin: ec.getMonthNaYin(), xunKong: ec.getMonthXunKong() },
    { label: '日' as const, gan: ec.getDayGan(), zhi: ec.getDayZhi(), hide: ec.getDayHideGan(), shiShenGan: '日主', shiShenZhi: ec.getDayShiShenZhi(), naYin: ec.getDayNaYin(), xunKong: ec.getDayXunKong() },
    { label: '时' as const, gan: ec.getTimeGan(), zhi: ec.getTimeZhi(), hide: ec.getTimeHideGan(), shiShenGan: ec.getTimeShiShenGan(), shiShenZhi: ec.getTimeShiShenZhi(), naYin: ec.getTimeNaYin(), xunKong: ec.getTimeXunKong() },
  ];

  const pillars: BaziPillar[] = pillarData.map((p) => ({
    label: p.label,
    gan: p.gan,
    zhi: p.zhi,
    ganzhi: p.gan + p.zhi,
    ganElement: STEM_ELEMENT[p.gan] || '',
    zhiElement: BRANCH_ELEMENT[p.zhi] || '',
    ganYinYang: stemYinYang(p.gan),
    shiShenGan: p.shiShenGan,
    hideGan: p.hide,
    hideGanShiShen: p.shiShenZhi,
    naYin: p.naYin,
    xunKong: p.xunKong,
  }));

  const dayGan = pillars[2].gan;
  const dayElement = STEM_ELEMENT[dayGan];

  const weights: Record<string, number> = { 木: 0, 火: 0, 土: 0, 金: 0, 水: 0 };
  pillars.forEach((p) => {
    weights[p.ganElement] += 1;
    const hidden = HIDE_GAN[p.zhi] || [];
    hidden.forEach((h) => { weights[STEM_ELEMENT[h.gan]] += h.weight; });
  });
  pillars.forEach((p) => {
    const factor = (p.label === '月' ? 1.6 : p.label === '日' ? 1.2 : 1) - 1;
    if (factor <= 0) return;
    (HIDE_GAN[p.zhi] || []).forEach((h) => { weights[STEM_ELEMENT[h.gan]] += h.weight * factor; });
  });

  const totalWeight = Object.values(weights).reduce((a, b) => a + b, 0) || 1;
  const percent: Record<string, number> = {};
  for (const k of Object.keys(weights)) percent[k] = Math.round((weights[k] / totalWeight) * 1000) / 10;
  const missing = Object.keys(weights).filter((k) => weights[k] < 0.35);
  const sorted = Object.entries(weights).sort((a, b) => b[1] - a[1]);

  const allyElement = Object.keys(GENERATES).find((k) => GENERATES[k] === dayElement) || '';
  const ally = weights[dayElement] + weights[allyElement];
  const strengthScore = Math.round((ally / totalWeight) * 1000) / 10;
  const level = strengthScore >= 60 ? '偏强' : strengthScore >= 45 ? '中和' : '偏弱';

  const reasons: string[] = [];
  const monthElement = BRANCH_ELEMENT[pillars[1].zhi];
  if (monthElement === dayElement) reasons.push(`月令${pillars[1].zhi}本气${monthElement}，日主得令`);
  else if (GENERATES[monthElement] === dayElement) reasons.push(`月令${monthElement}生扶日主，得令`);
  else if (GENERATES[dayElement] === monthElement) reasons.push(`日主生月令${monthElement}，泄气`);
  else if (CONTROLS[monthElement] === dayElement) reasons.push(`月令${monthElement}克日主，失令`);
  else reasons.push(`月令${monthElement}为日主所克，耗力`);
  reasons.push(`同党（${dayElement}与${allyElement}）合计约占 ${strengthScore}%`);
  const rooted = pillars.filter((p) => (HIDE_GAN[p.zhi] || []).some((h) => h.gan === dayGan || (h.weight >= 0.6 && STEM_ELEMENT[h.gan] === dayElement)));
  if (rooted.length) reasons.push(`地支有根：${rooted.map((p) => p.label + p.zhi).join('、')}`);
  reasons.push('旺衰为量化参考值，成格与用神仍需结合月令、透干与调候综合判断');

  const relations: BaziRelation[] = [];
  for (let i = 0; i < pillars.length; i++) {
    for (let j = i + 1; j < pillars.length; j++) {
      for (const def of RELATION_DEFS) {
        if (def.test(pillars[i].zhi, pillars[j].zhi)) {
          const members = [`${pillars[i].label}${pillars[i].zhi}`, `${pillars[j].label}${pillars[j].zhi}`];
          const key = `${def.type}:${members.join('')}`;
          if (!relations.some((r) => `${r.type}:${r.members.join('')}` === key)) {
            relations.push({ type: def.type, members, detail: `${members.join(' 与 ')} 构成${def.type}` });
          }
        }
      }
    }
  }
  for (const group of ['申子辰', '寅午戌', '巳酉丑', '亥卯未']) {
    const hit = pillars.filter((p) => group.includes(p.zhi));
    if (hit.length >= 3) relations.push({ type: '三合成局', members: hit.map((p) => p.label + p.zhi), detail: `${group} 三合局齐全` });
  }
  for (const group of ['寅卯辰', '巳午未', '申酉戌', '亥子丑']) {
    const hit = pillars.filter((p) => group.includes(p.zhi));
    if (hit.length >= 3) relations.push({ type: '三会成方', members: hit.map((p) => p.label + p.zhi), detail: `${group} 三会方齐全` });
  }

  const yun = ec.getYun(input.gender === 'male' ? 1 : 0);
  const daYunRaw = yun.getDaYun(9) || [];
  const nowYear = new Date().getFullYear();
  const daYun: DaYunItem[] = daYunRaw
    .filter((d) => (d.getGanZhi() || '').length === 2)
    .map((d) => ({
      ganZhi: d.getGanZhi(),
      startYear: d.getStartYear(),
      endYear: d.getEndYear(),
      startAge: d.getStartAge(),
      endAge: d.getEndAge(),
      shiShen: shiShen(dayGan, d.getGanZhi()[0]),
      current: nowYear >= d.getStartYear() && nowYear <= d.getEndYear(),
    }));
  const current = daYun.find((d) => d.current) || null;

  const startAge = Math.round((yun.getStartYear() + yun.getStartMonth() / 12 + yun.getStartDay() / 30) * 10) / 10;
  const startDate = yun.getStartSolar().toYmdHms().slice(0, 10);

  const liuNian: LiuNianItem[] = [];
  for (let y = nowYear; y < nowYear + 10; y++) {
    const gz = Solar.fromYmd(y, 6, 1).getLunar().getYearInGanZhi();
    liuNian.push({ year: y, age: y - sy + 1, ganZhi: gz, shiShen: shiShen(dayGan, gz[0]) });
  }

  const offsetText = doTrueSolar
    ? `经度时差 ${lonOffset >= 0 ? '+' : ''}${lonOffset.toFixed(1)} 分，均时差 ${eot >= 0 ? '+' : ''}${eot.toFixed(1)} 分，合计 ${total >= 0 ? '+' : ''}${total.toFixed(1)} 分`
    : '未启用真太阳时校正，直接按北京时间排盘';

  return {
    input: { ...input, longitude, cityLabel },
    usedTime: {
      year: used.year, month: used.month, day: used.day, hour: used.hour, minute: used.minute,
      trueSolar: doTrueSolar,
      longitudeOffsetMin: Math.round(lonOffset * 10) / 10,
      equationOfTimeMin: Math.round(eot * 10) / 10,
      totalOffsetMin: Math.round(total * 10) / 10,
      clockTime: `${sy}-${String(sm).padStart(2, '0')}-${String(sd).padStart(2, '0')} ${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`,
      solarTime: `${used.year}-${String(used.month).padStart(2, '0')}-${String(used.day).padStart(2, '0')} ${String(used.hour).padStart(2, '0')}:${String(used.minute).padStart(2, '0')}`,
      note: offsetText,
    },
    lunarText: input.calendar === 'lunar' && lunarText
      ? lunarText
      : `${lunarObj.getYear()}年${lunarObj.getMonth() < 0 ? '闰' : ''}${Math.abs(lunarObj.getMonth())}月${lunarObj.getDay()}日 ${ec.getTimeZhi()}时`,
    shengXiao: shengXiao || lunarObj.getYearShengXiao(),
    pillars,
    dayMaster: {
      gan: dayGan, element: dayElement, yinYang: stemYinYang(dayGan),
      strengthScore, level, reasons,
    },
    wuXing: {
      weights: Object.fromEntries(Object.entries(weights).map(([k, v]) => [k, Math.round(v * 100) / 100])),
      percent, missing,
      strongest: sorted[0]?.[0] || '', weakest: sorted[sorted.length - 1]?.[0] || '',
    },
    relations,
    shenSha: shenShaForPillars(pillars),
    luck: {
      forward: !!yun.isForward(),
      startAge, startDate, daYun,
      currentDaYun: current ? current.ganZhi : null,
      liuNian,
    },
    extra: {
      taiYuan: `${ec.getTaiYuan()}（${ec.getTaiYuanNaYin()}）`,
      mingGong: `${ec.getMingGong()}（${ec.getMingGongNaYin()}）`,
      shenGong: `${ec.getShenGong()}（${ec.getShenGongNaYin()}）`,
    },
    meta: {
      engine: 'ziwei-doushu/bazi v1.0（lunar-javascript 四柱 + 表格规则）',
      generatedAt: new Date().toISOString(),
      disclaimer: '排盘为确定性计算；旺衰、神煞、用神为传统规则量化，仅供文化研究与自我观察。',
    },
  };
}
