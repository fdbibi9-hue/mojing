/**
 * 吠陀占星（Jyotish）客户端本地排盘。
 *
 * 星历用 circular-natal-horoscope-js 的内置星历（与站内西洋占星同一套），
 * 再按所选岁差口径转恒星黄道；分宫用整宫制。这样 APK / Windows 离线也能起盘，
 * 不依赖服务器 pyswisseph。岁差为近似公式，和 Swiss Ephemeris 的 True Chitra
 * 在本世纪内通常只差角秒级；精确盘仍以服务端 /api/vedic 为兜底。
 */
import { Origin, Horoscope } from 'circular-natal-horoscope-js';
import type {
  VedicChart,
  VedicHouse,
  VedicInput,
  VedicPlanet,
} from './vedic';

const SIGNS = ['白羊', '金牛', '双子', '巨蟹', '狮子', '处女', '天秤', '天蝎', '射手', '摩羯', '水瓶', '双鱼'];
const SIGNS_EN = ['Aries', 'Taurus', 'Gemini', 'Cancer', 'Leo', 'Virgo', 'Libra', 'Scorpio', 'Sagittarius', 'Capricorn', 'Aquarius', 'Pisces'];
const SIGN_LORD = ['火星', '金星', '水星', '月亮', '太阳', '水星', '金星', '火星', '木星', '土星', '土星', '木星'];
const NAKSHATRAS = [
  '阿湿毗尼', '婆罗尼', '迦利底迦', '罗希尼', '密多罗', '阿哩耶摩', '布尼婆苏', '毗湿迦', '阿尼罗',
  '摩伽', '前婆罗伐', '后婆罗伐', '诃斯塔', '质多罗', '斯婆底', '毗沙迦', '阿奴罗陀', '阇耶斯陀',
  '摩罗', '前阿沙陀', '后阿沙陀', '室罗伐那', '陀尼湿陀', '舍多毗沙', '前婆罗婆底', '后婆罗婆底', '离婆底',
];
const NAK_LORDS = ['计都', '金星', '太阳', '月亮', '火星', '罗睺', '木星', '土星', '水星'];
const DASHA_ORDER = ['计都', '金星', '太阳', '月亮', '火星', '罗睺', '木星', '土星', '水星'];
const DASHA_YEARS: Record<string, number> = { 计都: 7, 金星: 20, 太阳: 6, 月亮: 10, 火星: 7, 罗睺: 18, 木星: 16, 土星: 19, 水星: 17 };
const YEAR_DAYS = 365.2425;
const EXALT: Record<string, number> = { 太阳: 0, 月亮: 1, 火星: 9, 水星: 5, 木星: 3, 金星: 11, 土星: 6, 罗睺: 2, 计都: 8 };
const OWN: Record<string, number[]> = {
  太阳: [4], 月亮: [3], 火星: [0, 7], 水星: [2, 5], 木星: [8, 11], 金星: [1, 6], 土星: [9, 10], 罗睺: [], 计都: [],
};
const COMBUST_ORB: Record<string, number> = { 月亮: 12, 火星: 17, 水星: 14, 木星: 11, 金星: 10, 土星: 15 };
const BODY_KEYS: [string, string][] = [
  ['太阳', 'sun'], ['月亮', 'moon'], ['火星', 'mars'], ['水星', 'mercury'],
  ['木星', 'jupiter'], ['金星', 'venus'], ['土星', 'saturn'],
];

const norm360 = (x: number) => ((x % 360) + 360) % 360;
const span = 360 / 27;

function dms(deg: number): string {
  let d = Math.floor(deg);
  let m = Math.floor((deg - d) * 60);
  let s = Math.round((((deg - d) * 60) - m) * 60);
  if (s === 60) { s = 0; m += 1; }
  if (m === 60) { m = 0; d += 1; }
  return `${d}°${String(m).padStart(2, '0')}′${String(s).padStart(2, '0')}″`;
}

function nakInfo(lon: number) {
  const idx = Math.floor(norm360(lon) / span) % 27;
  const within = norm360(lon) - idx * span;
  return {
    index: idx + 1,
    name: NAKSHATRAS[idx],
    lord: NAK_LORDS[idx % 9],
    pada: Math.floor(within / (span / 4)) + 1,
  };
}

function timezoneOffsetMinutes(utcMs: number, tz: string): number {
  try {
    const parts = new Intl.DateTimeFormat('en-US', {
      timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit',
      hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false,
    }).formatToParts(new Date(utcMs));
    const get = (t: string) => Number(parts.find((p) => p.type === t)?.value || 0);
    const asUTC = Date.UTC(get('year'), get('month') - 1, get('day'), get('hour'), get('minute'), get('second'));
    return (asUTC - utcMs) / 60000;
  } catch {
    return 480;
  }
}

function localToUtc(input: VedicInput): { utcMs: number; jd: number } {
  const base = Date.UTC(input.year, input.month - 1, input.day, input.hour, input.minute, 0);
  let utc = base;
  for (let i = 0; i < 2; i++) utc = base - timezoneOffsetMinutes(utc, input.tz || 'Asia/Shanghai') * 60000;
  return { utcMs: utc, jd: utc / 86400000 + 2440587.5 };
}

function ayanamsaFor(input: VedicInput): number {
  const start = Date.UTC(input.year, 0, 1);
  const dayOfYear = Math.floor((Date.UTC(input.year, input.month - 1, input.day) - start) / 86400000) + 1;
  const y = input.year + (dayOfYear - 1 + (input.hour + input.minute / 60) / 24) / YEAR_DAYS;
  const rate = 0.013972;
  switch (input.ayanamsa || 'true_citra') {
    case 'lahiri': return 23.853 + rate * (y - 2000);
    case 'raman': return 22.46 + rate * (y - 2000);
    case 'krishnamurti': return 23.65 + rate * (y - 2000);
    default: return 23.7004 + rate * (y - 1990);
  }
}

function jdToDate(jd: number): string {
  const d = new Date((jd - 2440587.5) * 86400000);
  return d.toISOString().slice(0, 10);
}

function vimshottari(moonLon: number, birthJd: number) {
  const idx = Math.floor(norm360(moonLon) / span) % 27;
  const lord = NAK_LORDS[idx % 9];
  const traversed = (norm360(moonLon) - idx * span) / span;
  const elapsed = traversed * DASHA_YEARS[lord];
  const startJd = birthJd - elapsed * YEAR_DAYS;
  const startI = DASHA_ORDER.indexOf(lord);
  type SubPeriod = { lord: string; start: string; end: string; startJd: number; endJd: number };
  type SeqPeriod = { lord: string; start: string; end: string; years: number; startJd: number; endJd: number; sub: SubPeriod[] };
  const seq: SeqPeriod[] = [];
  let cur = startJd;
  for (let k = 0; k < 9; k++) {
    const maha = DASHA_ORDER[(startI + k) % 9];
    const years = DASHA_YEARS[maha];
    const end = cur + years * YEAR_DAYS;
    const sub: Array<{ lord: string; start: string; end: string; startJd: number; endJd: number }> = [];
    let subStart = cur;
    const subI = DASHA_ORDER.indexOf(maha);
    for (let j = 0; j < 9; j++) {
      const subLord = DASHA_ORDER[(subI + j) % 9];
      const subYears = years * DASHA_YEARS[subLord] / 120;
      const subEnd = subStart + subYears * YEAR_DAYS;
      sub.push({ lord: subLord, start: jdToDate(subStart), end: jdToDate(subEnd), startJd: subStart, endJd: subEnd });
      subStart = subEnd;
    }
    seq.push({
      lord: maha, start: jdToDate(cur), end: jdToDate(end), years,
      startJd: cur, endJd: end,
      sub,
    });
    cur = end;
  }
  const nowJd = Date.now() / 86400000 + 2440587.5;
  let currentAtBirth: { maha: string; antar: string; mahaRange: string } | null = null;
  for (const md of seq) {
    if (md.startJd <= nowJd && nowJd <= md.endJd) {
      const ad = md.sub.find((x) => x.startJd <= nowJd && nowJd <= x.endJd);
      if (ad) currentAtBirth = { maha: md.lord, antar: ad.lord, mahaRange: `${md.start} → ${md.end}` };
      break;
    }
  }
  return {
    moonNakshatra: NAKSHATRAS[idx],
    moonNakshatraLord: lord,
    balanceYears: Number((DASHA_YEARS[lord] - elapsed).toFixed(3)),
    sequence: seq.map((md) => ({
      lord: md.lord, start: md.start, end: md.end, years: md.years,
      sub: md.sub.map((ad) => ({ lord: ad.lord, start: ad.start, end: ad.end })),
    })),
    currentAtBirth,
  };
}

export function calcVedicLocal(input: VedicInput): VedicChart {
  if (!Number.isFinite(input.year) || input.year < 1800 || input.year > 2399) {
    throw new Error('出生年份需在 1800–2399 之间（星历覆盖范围）');
  }
  if (!Number.isFinite(input.lat) || input.lat < -66 || input.lat > 66) {
    throw new Error('纬度需在 ±66° 之间（极区宫制不稳定）');
  }
  if (!Number.isFinite(input.lon) || input.lon < -180 || input.lon > 180) {
    throw new Error('经度需在 ±180° 之间');
  }
  const tz = input.tz || 'Asia/Shanghai';
  const { utcMs, jd } = localToUtc(input);
  const ayanamsa = ayanamsaFor(input);

  // circular-natal-horoscope-js 的 month 是 0-based
  const origin = new Origin({
    year: input.year, month: input.month - 1, date: input.day,
    hour: input.hour, minute: input.minute,
    latitude: input.lat, longitude: input.lon,
  });
  const h = new Horoscope({
    origin, houseSystem: 'placidus', zodiac: 'tropical',
    aspectPoints: ['bodies'], aspectWithPoints: ['bodies'], aspectTypes: ['major'],
  }) as unknown as {
    Ascendant: { ChartPosition: { Ecliptic: { DecimalDegrees: number } } };
    CelestialBodies: Record<string, { ChartPosition: { Ecliptic: { DecimalDegrees: number } }; isRetrograde?: boolean }>;
  };

  const ascLon = norm360(h.Ascendant.ChartPosition.Ecliptic.DecimalDegrees - ayanamsa);
  const ascSign = Math.floor(ascLon / 30) % 12;
  const ascNak = nakInfo(ascLon);

  const planets: VedicPlanet[] = [];
  let sunLon: number | null = null;
  for (const [name, key] of BODY_KEYS) {
    const body = h.CelestialBodies[key];
    const tropical = body.ChartPosition.Ecliptic.DecimalDegrees;
    const lon = norm360(tropical - ayanamsa);
    if (name === '太阳') sunLon = lon;
    const signIndex = Math.floor(lon / 30) % 12;
    planets.push({
      name,
      lon: Number(lon.toFixed(6)),
      signIndex,
      sign: SIGNS[signIndex],
      signEn: SIGNS_EN[signIndex],
      degInSign: Number((lon % 30).toFixed(4)),
      degStr: dms(lon % 30),
      house: (signIndex - ascSign + 12) % 12 + 1,
      nakshatra: nakInfo(lon).name,
      pada: nakInfo(lon).pada,
      retrograde: !!body.isRetrograde,
      speed: 0,
    });
  }

  // 罗睺取平节点，计都为对宫；与瑞士星历 MEAN_NODE 口径一致。
  const dDays = jd - 2451545.0;
  const rahuLon = norm360(125.0445479 - 0.0529538083 * dDays - ayanamsa);
  const ketuLon = norm360(rahuLon + 180);
  for (const [name, lon, speed] of [['罗睺', rahuLon, -0.0529538083], ['计都', ketuLon, -0.0529538083]] as const) {
    const signIndex = Math.floor(lon / 30) % 12;
    planets.push({
      name,
      lon: Number(lon.toFixed(6)),
      signIndex,
      sign: SIGNS[signIndex],
      signEn: SIGNS_EN[signIndex],
      degInSign: Number((lon % 30).toFixed(4)),
      degStr: dms(lon % 30),
      house: (signIndex - ascSign + 12) % 12 + 1,
      nakshatra: nakInfo(lon).name,
      pada: nakInfo(lon).pada,
      retrograde: true,
      speed,
    });
  }

  for (const p of planets) {
    const ex = EXALT[p.name];
    if (ex !== undefined && p.signIndex === ex) p.dignity = '入庙（旺）';
    else if (ex !== undefined && p.signIndex === (ex + 6) % 12) p.dignity = '落陷';
    else if ((OWN[p.name] || []).includes(p.signIndex)) p.dignity = '自宫';
    else p.dignity = '';
    if (sunLon != null && COMBUST_ORB[p.name]) {
      const diff = Math.abs(((p.lon - sunLon + 180) % 360 + 360) % 360 - 180);
      p.combust = diff <= COMBUST_ORB[p.name];
    } else {
      p.combust = false;
    }
  }

  const houses: VedicHouse[] = [];
  for (let i = 0; i < 12; i++) {
    const signIdx = (ascSign + i) % 12;
    houses.push({
      house: i + 1,
      signIndex: signIdx,
      sign: SIGNS[signIdx],
      lord: SIGN_LORD[signIdx],
      occupants: planets.filter((p) => p.signIndex === signIdx).map((p) => p.name),
    });
  }

  const dashamsha = planets.map((p) => ({ name: p.name, sign: SIGNS[Math.floor(norm360(p.lon) / 3) % 12] }));
  const byName = Object.fromEntries(planets.map((p) => [p.name, p]));
  const yogas: { name: string; detail: string }[] = [];
  const moon = byName['月亮'];
  const jup = byName['木星'];
  if ([0, 3, 6, 9].includes((jup.house - moon.house + 12) % 12)) {
    yogas.push({ name: 'Gajakesari 象狮格', detail: '木星落月亮起算的四正宫，主智慧、声望与贵人' });
  }
  if (byName['太阳'].signIndex === byName['水星'].signIndex) {
    yogas.push({ name: 'Budhaditya 水日同宫', detail: '太阳与水星同座，主聪敏、表达与文书能力' });
  }
  if (byName['月亮'].signIndex === byName['火星'].signIndex) {
    yogas.push({ name: 'Chandra-Mangala 月火同宫', detail: '月亮与火星同座，主行动力与财欲，需防情绪化' });
  }
  if ([1, 4, 7, 10].includes(jup.house) && [1, 4, 7, 10].includes(byName['土星'].house)) {
    yogas.push({ name: '双吉落四正', detail: '木星与土星同落四正宫，结构感强，成败皆显' });
  }

  const dasha = vimshottari(moon.lon, jd);
  const utcDate = new Date(utcMs);
  const local = `${input.year}-${String(input.month).padStart(2, '0')}-${String(input.day).padStart(2, '0')} ${String(input.hour).padStart(2, '0')}:${String(input.minute).padStart(2, '0')}`;

  return {
    input: {
      name: input.name || '',
      gender: input.gender || '',
      local,
      tz,
      lat: input.lat,
      lon: input.lon,
      utc: utcDate.toISOString().replace('T', ' ').slice(0, 19),
      jdUt: Number(jd.toFixed(6)),
    },
    ayanamsa: Number(ayanamsa.toFixed(6)),
    lagna: {
      lon: Number(ascLon.toFixed(6)),
      signIndex: ascSign,
      sign: SIGNS[ascSign],
      degInSign: Number((ascLon % 30).toFixed(4)),
      degStr: dms(ascLon % 30),
      nakshatra: ascNak.name,
      pada: ascNak.pada,
      lord: SIGN_LORD[ascSign],
    },
    planets,
    houses,
    dashamsha,
    yogas,
    dasha,
    meta: {
      engine: 'ziwei-doushu/vedic-local v1.0 (circular-natal-horoscope-js)',
      generatedAt: new Date().toISOString(),
      notes: '客户端本地星历；整宫制（Whole Sign）分宫；罗睺取平节点；大运按 365.2425 天/年换算。岁差为近似公式，精确盘以服务端 Swiss Ephemeris 为准。',
    },
  };
}
