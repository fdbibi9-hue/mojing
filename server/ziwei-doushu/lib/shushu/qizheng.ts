/**
 * 七政四余（离线纯 JS 版 · 第四主盘口径）
 *
 * 七政：日、月、水、金、火、木、土；四余：紫气、月孛、罗睺、计都（合称十一曜）。
 * - 七政用真星历（circular-natal-horoscope-js）计算黄经，转恒星黄道。
 * - 罗睺取月球平升交点；计都取降交点（罗睺 + 180°）；月孛取月球平远地点。
 * - 紫气无确定天文实体，按《革象新书》「约二十八年周天」的传统线性周期推算：
 *   周期 10195.5 日，1980-08-07 立秋为子宫 0°（黄经 300°），日行约 0.0352173°。
 * - 二十八宿按传统宿度比例划分为不等分宿，角宿起于恒星黄道 180°（Spica / 角宿一）。
 * - 十二宫为整宫制，从命宫（上升所在星座）起算。
 *
 * 说明：二十八宿本质是赤道坐标体系，本盘用黄道宿度作近似；星曜庙旺采用七政四正简表。
 * 内容仅供传统文化研究与娱乐参考。
 */
import { Origin, Horoscope } from 'circular-natal-horoscope-js';
import { Solar } from 'lunar-javascript';
import { CITY_COORDS, ELEM_OF_BRANCH, ELEM_OF_STEM, GENERATES, CONTROLS, STEMS, parseDT, type CalcResult, type ShushuInput } from './core';
import { calculateTrueSolarTime, shiftGregorianDate } from '@/lib/ziwei/true-solar-time';

const SIGNS = ['白羊', '金牛', '双子', '巨蟹', '狮子', '处女', '天秤', '天蝎', '射手', '摩羯', '水瓶', '双鱼'];
const HOUSES = ['命宫', '财帛', '兄弟', '田宅', '男女', '奴仆', '夫妻', '疾厄', '迁移', '官禄', '福德', '相貌'];
const BODY_KEYS = ['sun', 'moon', 'mercury', 'venus', 'mars', 'jupiter', 'saturn'] as const;
const BODY_NAMES: Record<string, string> = { sun: '太阳', moon: '太阴', mercury: '水星', venus: '金星', mars: '火星', jupiter: '木星', saturn: '土星' };

/** 二十八宿顺序：东方苍龙、北方玄武、西方白虎、南方朱雀 */
const XIU = ['角', '亢', '氐', '房', '心', '尾', '箕', '斗', '牛', '女', '虚', '危', '室', '壁', '奎', '娄', '胃', '昴', '毕', '觜', '参', '井', '鬼', '柳', '星', '张', '翼', '轸'];
/** 传统宿度（相对值，总和 365.75；按 360° 归一化） */
const XIU_WEIGHTS = [12, 9, 15, 5, 5, 18, 11.25, 26.25, 8, 12, 10, 17, 16, 9, 16, 12, 14, 11, 16, 2.5, 9, 32.75, 4, 15, 7, 18, 18, 17];
const XIU_TOTAL = XIU_WEIGHTS.reduce((a, b) => a + b, 0);
const XIU_WIDTHS = XIU_WEIGHTS.map((w) => (w / XIU_TOTAL) * 360);
/** 角宿起点：恒星黄道 180°（Lahiri / Chitrapaksha 下 Spica 约在天秤 0°） */
const XIU_START = 180;

const RULERS: Record<string, number[]> = {
  太阳: [4], 太阴: [3], 水星: [2, 5], 金星: [1, 6], 火星: [0, 7], 木星: [8, 11], 土星: [9, 10],
};
const EXALT: Record<string, number> = { 太阳: 0, 太阴: 1, 水星: 5, 金星: 11, 火星: 9, 木星: 3, 土星: 6 };

function norm360(x: number) {
  return ((x % 360) + 360) % 360;
}

function dms(d: number) {
  const i = Math.floor(d);
  let m = Math.floor((d - i) * 60);
  let s = Math.round((((d - i) * 60) - m) * 60);
  if (s === 60) { s = 0; m += 1; }
  if (m === 60) { m = 0; }
  return `${i}°${String(m).padStart(2, '0')}′${String(s).padStart(2, '0')}″`;
}

function ayanamsa(jd: number) {
  const t = (jd - 2451545.0) / 36525.0;
  return 23.83997 + 1.397 * t;
}

function meanLunarPoints(jd: number) {
  const t = (jd - 2451545.0) / 36525.0;
  const lp = 218.3164477 + 481267.88123421 * t - 0.0015786 * t * t + (t ** 3) / 538841 - (t ** 4) / 65194000;
  const mp = 134.9633964 + 477198.8675055 * t + 0.0087414 * t * t + (t ** 3) / 69699 - (t ** 4) / 14712000;
  const node = 125.0445479 - 1934.1362891 * t + 0.0020754 * t * t + (t ** 3) / 467441 - (t ** 4) / 60616000;
  return {
    rahu: norm360(node),
    ketu: norm360(node + 180),
    yuebei: norm360(lp - mp + 180),
  };
}

/** 紫气：1980-08-07 00:00 UT 为子宫 0°（黄经 300°），周期 10195.5 日。 */
function purpleQiLongitude(jd: number) {
  const epoch = 2444458.5; // 1980-08-07 00:00 UT
  return norm360(300 + (jd - epoch) * (360 / 10195.5));
}

function mansionAt(lon: number): { name: string; deg: number; width: number } {
  const rel = norm360(lon - XIU_START);
  let acc = 0;
  for (let i = 0; i < XIU.length; i += 1) {
    const width = XIU_WIDTHS[i];
    if (rel < acc + width || i === XIU.length - 1) {
      return { name: XIU[i], deg: rel - acc, width };
    }
    acc += width;
  }
  return { name: XIU[0], deg: 0, width: XIU_WIDTHS[0] };
}

function dignityOf(name: string, signIdx: number): string {
  const rulers = RULERS[name];
  if (!rulers) return '—';
  if (rulers.includes(signIdx)) return '庙';
  if (EXALT[name] === signIdx) return '旺';
  if (rulers.includes((signIdx + 6) % 12)) return '落';
  if (EXALT[name] !== undefined && (EXALT[name] + 6) % 12 === signIdx) return '弱';
  return '平';
}

/** 地支藏干（本气在前） */
const HIDDEN_STEMS: Record<string, string[]> = {
  子: ['癸'], 丑: ['己', '癸', '辛'], 寅: ['甲', '丙', '戊'], 卯: ['乙'],
  辰: ['戊', '乙', '癸'], 巳: ['丙', '庚', '戊'], 午: ['丁', '己'], 未: ['己', '丁', '乙'],
  申: ['庚', '壬', '戊'], 酉: ['辛'], 戌: ['戊', '辛', '丁'], 亥: ['壬', '甲'],
};

/** 以日干为我，推十神 */
function tenGod(dayStem: string, otherStem: string): string {
  if (!dayStem || !otherStem) return '—';
  const de = ELEM_OF_STEM[dayStem];
  const oe = ELEM_OF_STEM[otherStem];
  const samePolarity = STEMS.indexOf(dayStem) % 2 === STEMS.indexOf(otherStem) % 2;
  if (de === oe) return samePolarity ? '比肩' : '劫财';
  if (GENERATES[de] === oe) return samePolarity ? '食神' : '伤官';
  if (CONTROLS[de] === oe) return samePolarity ? '偏财' : '正财';
  if (CONTROLS[oe] === de) return samePolarity ? '七杀' : '正官';
  if (GENERATES[oe] === de) return samePolarity ? '偏印' : '正印';
  return '—';
}

export async function calcQizheng(input: ShushuInput): Promise<CalcResult> {
  const raw = parseDT(input.datetime);
  const city = input.city || '北京';
  const loc = CITY_COORDS[city] || CITY_COORDS['北京'];

  // 七政四余以真太阳时排盘：先按地点经度 + 均时差校正，再起星历。
  const solar = calculateTrueSolarTime({
    year: raw.y, month: raw.mo, day: raw.d,
    clockHour: raw.h, clockMinute: raw.mi,
    longitude: loc.lon,
  });
  let { y, mo, d } = raw;
  if (solar.dayOffset !== 0) ({ year: y, month: mo, day: d } = shiftGregorianDate({ year: raw.y, month: raw.mo, day: raw.d }, solar.dayOffset));

  const origin = new Origin({
    year: y, month: mo - 1, date: d, hour: solar.hour, minute: solar.minute,
    latitude: loc.lat, longitude: loc.lon,
  });
  const horoscope = new Horoscope({ origin, houseSystem: 'whole-sign', zodiac: 'tropical' });
  const h = horoscope as unknown as {
    Ascendant: { ChartPosition: { Ecliptic: { DecimalDegrees: number } } };
    CelestialBodies: Record<string, { ChartPosition: { Ecliptic: { DecimalDegrees: number } }; isRetrograde?: boolean }>;
  };
  const jd = (origin as unknown as { julianDate: number }).julianDate;
  const ayan = ayanamsa(jd);
  const ascTrop = norm360(h.Ascendant.ChartPosition.Ecliptic.DecimalDegrees);
  const asc = norm360(ascTrop - ayan);
  const ascSign = Math.floor(asc / 30);
  const ascMansion = mansionAt(asc);

  type Planet = { name: string; sign: string; signIdx: number; degStr: string; house: number; retro: boolean; lon: number; xiu: string; xiuDeg: string; dignity: string };
  const planets: Planet[] = [];
  for (const key of BODY_KEYS) {
    const b = h.CelestialBodies[key];
    const lon = norm360(b.ChartPosition.Ecliptic.DecimalDegrees - ayan);
    const signIdx = Math.floor(lon / 30);
    const xiu = mansionAt(lon);
    planets.push({
      name: BODY_NAMES[key],
      sign: SIGNS[signIdx],
      signIdx,
      degStr: dms(lon % 30),
      house: ((signIdx - ascSign + 12) % 12) + 1,
      retro: !!b.isRetrograde,
      lon,
      xiu: xiu.name,
      xiuDeg: dms(xiu.deg),
      dignity: dignityOf(BODY_NAMES[key], signIdx),
    });
  }

  const pts = meanLunarPoints(jd);
  const purple = norm360(purpleQiLongitude(jd) - ayan);
  const remainders: Array<{ name: string; lon: number; retro: boolean }> = [
    { name: '紫气', lon: purple, retro: false },
    { name: '月孛', lon: pts.yuebei, retro: false },
    { name: '罗睺', lon: pts.rahu, retro: true },
    { name: '计都', lon: pts.ketu, retro: true },
  ];
  for (const p of remainders) {
    const signIdx = Math.floor(p.lon / 30);
    const xiu = mansionAt(p.lon);
    planets.push({
      name: p.name,
      sign: SIGNS[signIdx],
      signIdx,
      degStr: dms(p.lon % 30),
      house: ((signIdx - ascSign + 12) % 12) + 1,
      retro: p.retro,
      lon: p.lon,
      xiu: xiu.name,
      xiuDeg: dms(xiu.deg),
      dignity: '—',
    });
  }

  const houses = Array.from({ length: 12 }, (_, i) => {
    const signIdx = (ascSign + i) % 12;
    const signStart = signIdx * 30;
    const xiu = mansionAt(signStart);
    const stars = planets.filter((p) => p.house === i + 1).map((p) => p.name).join(' · ');
    return {
      house: i + 1,
      name: HOUSES[i],
      sign: SIGNS[signIdx],
      xiu: xiu.name,
      stars,
    };
  });

  const local = `${y}-${String(mo).padStart(2, '0')}-${String(d).padStart(2, '0')} ${String(solar.hour).padStart(2, '0')}:${String(solar.minute).padStart(2, '0')}`;
  // 命盘先立四柱：以真太阳时校正后的出生时刻取节气四柱，日干为命主。
  const lunar = Solar.fromYmdHms(y, mo, d, solar.hour, solar.minute, 0).getLunar();
  const fourPillars = [lunar.getYearInGanZhi(), lunar.getMonthInGanZhi(), lunar.getDayInGanZhi(), lunar.getTimeInGanZhi()];
  const dayStem = fourPillars[2]?.[0] || '';
  const pillarLabels = ['年柱', '月柱', '日柱', '时柱'];
  const pillarCells = fourPillars.map((p, i) => {
    const stem = p?.[0] || '';
    const branch = p?.[1] || '';
    const hidden = HIDDEN_STEMS[branch] || [];
    const god = i === 2 ? '日主' : tenGod(dayStem, stem);
    return {
      head: pillarLabels[i],
      main: p || '—',
      sub: `${ELEM_OF_STEM[stem] || '—'}${ELEM_OF_BRANCH[branch] || '—'} · ${god}${hidden.length ? ` · 藏${hidden.join('')}` : ''}`,
      accent: i === 2,
    };
  });
  const pillarRows = fourPillars.map((p, i) => {
    const stem = p?.[0] || '';
    const branch = p?.[1] || '';
    const hidden = HIDDEN_STEMS[branch] || [];
    return [
      pillarLabels[i],
      p || '—',
      `${ELEM_OF_STEM[stem] || '—'} / ${ELEM_OF_BRANCH[branch] || '—'}`,
      i === 2 ? '日主' : tenGod(dayStem, stem),
      hidden.join(' · ') || '—',
      hidden.map((h) => tenGod(dayStem, h)).join(' · ') || '—',
    ];
  });
  const facts = [
    `起盘：${local}（${city}真太阳时）　岁差：Lahiri/Chitrapaksha（${ayan.toFixed(3)}°）`,
    `四柱：${fourPillars.join(' ')}　日主：${dayStem}（${ELEM_OF_STEM[dayStem] || '—'}）`,
    `命宫：${SIGNS[ascSign]} ${dms(asc % 30)}；命度：${ascMansion.name}宿 ${dms(ascMansion.deg)}（宿宽 ${ascMansion.width.toFixed(1)}°）`,
    '七政四余（十一曜）：',
    ...planets.map((p) => `  ${p.name} ${p.sign} ${p.degStr} ${p.xiu}宿 ${p.xiuDeg} 第${p.house}宫${p.retro ? '（逆）' : ''}${p.dignity !== '—' ? ` ${p.dignity}` : ''}`),
    '十二宫（整宫制）：',
    ...houses.map((x) => `  ${x.name}：${x.sign}（${x.xiu}宿起）${x.stars ? `｜${x.stars}` : ''}`),
    '口径：紫气按 10195.5 日周期、1980-08-07 子宫 0° 基准；罗睺为平升交点、计都为降交点；月孛为月球平远地点。',
    '二十八宿按传统宿度比例不等分，角宿起于恒星黄道 180°；十二宫为整宫制。',
  ].join('\n');

  return {
    method: 'qizheng',
    title: `命度 · ${ascMansion.name}宿 ${dms(ascMansion.deg)}`,
    subtitle: `${local} · ${city} · 日主 ${dayStem}${ELEM_OF_STEM[dayStem] || ''} · 四柱 ${fourPillars.join(' ')}`,
    blocks: [
      { type: 'grid', title: '四柱 · 命主日干', cols: 4, cells: pillarCells },
      { type: 'table', title: '四柱藏干与十神', head: ['柱', '干支', '五行', '天干十神', '藏干', '藏干十神'], rows: pillarRows },
      { type: 'kv', title: '命盘要项', items: [
        { k: '命宫', v: `${SIGNS[ascSign]} ${dms(asc % 30)}` },
        { k: '命度', v: `${ascMansion.name}宿 ${dms(ascMansion.deg)}` },
        { k: '岁差', v: `Lahiri ${ayan.toFixed(3)}°` },
        { k: '七政', v: '日 · 月 · 水 · 金 · 火 · 木 · 土' },
        { k: '四余', v: '紫气 · 月孛 · 罗睺 · 计都' },
      ] },
      { type: 'table', title: '十一曜落宫', head: ['星曜', '星座', '黄经', '宿', '宿度', '宫位', '庙旺', '顺逆'], rows: planets.map((p) => [p.name, p.sign, p.degStr, `${p.xiu}宿`, p.xiuDeg, String(p.house), p.dignity, p.retro ? '逆' : '顺']) },
      { type: 'grid', title: '十二宫 · 整宫制', cols: 4, cells: houses.map((x) => ({ head: `${x.name} · ${x.sign}`, main: x.stars || '—', sub: `${x.xiu}宿起 · 第${x.house}宫`, accent: x.name === '命宫' })) },
      { type: 'lines', title: '口径与说明', lines: [
        '本盘为「七政 + 四余」十一曜完整列示；紫气按传统 10195.5 日周期、1980-08-07 子宫 0° 基准推算。',
        '罗睺取月球平升交点，计都取降交点（罗睺 + 180°）；月孛取月球平远地点。另有以计都为月球远地点的古法，本盘采用降交点口径。',
        '二十八宿按传统宿度比例不等分，角宿起于恒星黄道 180°；宿度为黄道近似，非赤道宿度。',
        '十二宫为整宫制，从命宫起算；庙旺采用七政四正简表（庙 / 旺 / 落 / 弱 / 平）。',
        '七政四余为传统星命学，内容仅供传统文化研究与娱乐参考。',
      ] },
    ],
    facts,
  };
}
