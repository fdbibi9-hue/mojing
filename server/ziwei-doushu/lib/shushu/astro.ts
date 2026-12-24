/**
 * 西洋占星（离线纯 JS 版）：tropical / Placidus。
 * 星历使用 circular-natal-horoscope-js 内置星历，不依赖服务器 pyswisseph。
 */
import { Origin, Horoscope } from 'circular-natal-horoscope-js';
import { CITY_COORDS, parseDT, type CalcResult, type ShushuInput } from './core';

const SIGNS = ['白羊', '金牛', '双子', '巨蟹', '狮子', '处女', '天秤', '天蝎', '射手', '摩羯', '水瓶', '双鱼'];
const ELEM = ['火', '土', '风', '水'];
const MODE = ['基本', '固定', '变动'];
const RULERS = ['火星', '金星', '水星', '月亮', '太阳', '水星', '金星', '冥王星', '木星', '土星', '天王星', '海王星'];
const BODY_KEYS = ['sun', 'moon', 'mercury', 'venus', 'mars', 'jupiter', 'saturn', 'uranus', 'neptune', 'pluto'] as const;
const BODY_NAMES: Record<string, string> = {
  sun: '太阳', moon: '月亮', mercury: '水星', venus: '金星', mars: '火星',
  jupiter: '木星', saturn: '土星', uranus: '天王星', neptune: '海王星', pluto: '冥王星',
};
const ASPECTS: [string, number, number][] = [['合相', 0, 8], ['六分', 60, 6], ['四分', 90, 7], ['三分', 120, 8], ['对分', 180, 8]];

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

function houseOf(lon: number, cusps: number[]) {
  for (let i = 0; i < 12; i++) {
    const a = cusps[i], b = cusps[(i + 1) % 12];
    if (a <= b) {
      if (lon >= a && lon < b) return i + 1;
    } else if (lon >= a || lon < b) {
      return i + 1;
    }
  }
  return 1;
}

export async function calcAstrology(input: ShushuInput): Promise<CalcResult> {
  const dt = parseDT(input.datetime);
  const city = input.city || '北京';
  const loc = CITY_COORDS[city] || CITY_COORDS['北京'];
  // 库的 month 是 0-based
  const origin = new Origin({
    year: dt.y, month: dt.mo - 1, date: dt.d, hour: dt.h, minute: dt.mi,
    latitude: loc.lat, longitude: loc.lon,
  });
  const horoscope = new Horoscope({
    origin,
    houseSystem: 'placidus',
    zodiac: 'tropical',
    aspectPoints: ['bodies', 'angles'],
    aspectWithPoints: ['bodies', 'angles'],
    aspectTypes: ['major'],
  });
  const h = horoscope as unknown as {
    Ascendant: { ChartPosition: { Ecliptic: { DecimalDegrees: number } } };
    Midheaven: { ChartPosition: { Ecliptic: { DecimalDegrees: number } } };
    CelestialBodies: Record<string, { ChartPosition: { Ecliptic: { DecimalDegrees: number } }; isRetrograde?: boolean }>;
    Houses: { ChartPosition: { StartPosition: { Ecliptic: { DecimalDegrees: number } } } }[];
  };
  const asc = norm360(h.Ascendant.ChartPosition.Ecliptic.DecimalDegrees);
  const mc = norm360(h.Midheaven.ChartPosition.Ecliptic.DecimalDegrees);
  const cusps = h.Houses.map((x) => norm360(x.ChartPosition.StartPosition.Ecliptic.DecimalDegrees));
  const planets = BODY_KEYS.map((key) => {
    const b = h.CelestialBodies[key];
    const lon = norm360(b.ChartPosition.Ecliptic.DecimalDegrees);
    return {
      name: BODY_NAMES[key],
      lon,
      sign: SIGNS[Math.floor(lon / 30)],
      degStr: dms(lon % 30),
      house: houseOf(lon, cusps),
      retro: !!b.isRetrograde,
    };
  });

  const aspects: { a: string; b: string; type: string; orb: number }[] = [];
  for (let i = 0; i < planets.length; i++) {
    for (let j = i + 1; j < planets.length; j++) {
      const diff = Math.abs(norm360(planets[i].lon - planets[j].lon + 180) - 180);
      for (const [name, angle, orb] of ASPECTS) {
        if (Math.abs(diff - angle) <= orb) {
          aspects.push({ a: planets[i].name, b: planets[j].name, type: name, orb: Number(Math.abs(diff - angle).toFixed(2)) });
          break;
        }
      }
    }
  }

  const elements: Record<string, number> = { 火: 0, 土: 0, 风: 0, 水: 0 };
  const modes: Record<string, number> = { 基本: 0, 固定: 0, 变动: 0 };
  for (const p of planets) {
    const idx = SIGNS.indexOf(p.sign);
    elements[ELEM[idx % 4]] += 1;
    modes[MODE[idx % 3]] += 1;
  }
  const ascSign = SIGNS[Math.floor(asc / 30)];
  const ruler = RULERS[Math.floor(asc / 30)];
  const local = `${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} ${String(dt.h).padStart(2, '0')}:${String(dt.mi).padStart(2, '0')}`;

  const facts = [
    `出生：${local}（${city}，${loc.tz}）`,
    `上升：${ascSign} ${dms(asc % 30)}　天顶：${SIGNS[Math.floor(mc / 30)]} ${dms(mc % 30)}　命主星：${ruler}`,
    '行星：',
    ...planets.map((p) => `  ${p.name} ${p.sign} ${p.degStr} 第${p.house}宫${p.retro ? '（逆行）' : ''}`),
    '宫头：',
    ...cusps.map((c, i) => `  ${i + 1}宫 ${SIGNS[Math.floor(c / 30)]} ${dms(c % 30)}`),
    '主要相位：',
    ...(aspects.length ? aspects.map((a) => `  ${a.a} ${a.type} ${a.b}（容许度 ${a.orb}°）`) : ['  无紧密相位']),
    `元素：${Object.entries(elements).map(([k, v]) => `${k}${v}`).join('，')}`,
    `模式：${Object.entries(modes).map(([k, v]) => `${k}${v}`).join('，')}`,
  ].join('\n');

  return {
    method: 'astrology',
    title: `${ascSign}上升 · ${ruler}命主`,
    subtitle: `${local} · ${city} · Placidus`,
    blocks: [
      { type: 'kv', items: [
        { k: '上升', v: `${ascSign} ${dms(asc % 30)}` },
        { k: '天顶', v: `${SIGNS[Math.floor(mc / 30)]} ${dms(mc % 30)}` },
        { k: '命主星', v: ruler },
        { k: '元素', v: Object.entries(elements).map(([k, v]) => `${k}${v}`).join(' · ') },
      ] },
      { type: 'table', title: '行星落座落宫', head: ['行星', '星座', '度数', '宫位', ''], rows: planets.map((p) => [p.name, p.sign, p.degStr, String(p.house), p.retro ? '逆行' : '']) },
      { type: 'table', title: '十二宫宫头', head: ['宫', '星座', '度数'], rows: cusps.map((c, i) => [`${i + 1} 宫`, SIGNS[Math.floor(c / 30)], dms(c % 30)]) },
      { type: 'chips', title: '主要相位', items: aspects.map((a) => `${a.a}${a.type}${a.b} ${a.orb}°`) },
    ],
    facts,
  };
}
