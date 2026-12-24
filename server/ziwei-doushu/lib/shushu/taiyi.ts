/**
 * 太乙神数（离线纯 TS 版）
 * 四法：统宗 / 金镜 / 淘金歌 / 太乙局；五计：年 / 月 / 日 / 时 / 分。
 * 以《太乙统宗宝鉴》通行 72 局表为骨架，全部在本地计算，不依赖 Python。
 */
import { Solar } from 'lunar-javascript';
import { parseDT, type CalcResult, type ShushuInput } from './core';
import DATA from './taiyi-data.json';

const FA_NAME = ['太乙统宗', '太乙金镜', '太乙淘金歌', '太乙局'];
const JI_NAME = ['年计', '月计', '日计', '时计', '分计'];
const GONG: Record<string, string> = { 1: '坎', 2: '坤', 3: '震', 4: '巽', 5: '中', 6: '乾', 7: '兑', 8: '艮', 9: '离' };
const DIY = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
const JIAZI: string[] = Array.from({ length: 60 }, (_, i) => '甲乙丙丁戊己庚辛壬癸'[i % 10] + DIY[i % 12]);
const WINTER = new Set(['冬至', '小寒', '大寒', '立春', '雨水', '惊蛰', '春分', '清明', '谷雨', '立夏', '小满', '芒种']);

function an2cn(n: number): string {
  const d = '零一二三四五六七八九';
  if (n <= 10) return n === 10 ? '十' : d[n];
  if (n < 20) return '十' + d[n % 10];
  if (n < 100) return d[Math.floor(n / 10)] + '十' + (n % 10 ? d[n % 10] : '');
  return String(n);
}

function normJq(name: string): string {
  return name.replace(/穀/g, '谷').replace(/滿/g, '满').replace(/種/g, '种').replace(/驚/g, '惊').replace(/蟄/g, '蛰');
}

function newList<T>(arr: T[], start: T): T[] {
  const i = arr.indexOf(start);
  return i < 0 ? arr.slice() : arr.slice(i).concat(arr.slice(0, i));
}

function cycleAt(s: string, k: number): string {
  return s[(k - 1) % s.length];
}

function lunarOf(dt: { y: number; mo: number; d: number; h: number; mi: number }) {
  return Solar.fromYmdHms(dt.y, dt.mo, dt.d, dt.h, dt.mi, 0).getLunar();
}

function julianday(y: number, mo: number, d: number, h = 0, mi = 0) {
  return Solar.fromYmdHms(y, mo, d, h, mi, 0).getJulianDay();
}

function daysBetween(dt: { y: number; mo: number; d: number; h: number; mi: number }, ry: number, rm: number, rd: number) {
  return Math.trunc(julianday(dt.y, dt.mo, dt.d, dt.h, dt.mi) - julianday(ry, rm, rd, 0, 0));
}

function jqBefore(dt: { y: number; mo: number; d: number; h: number; mi: number }, name: string) {
  const cur = julianday(dt.y, dt.mo, dt.d, dt.h, dt.mi);
  let best: { jd: number; solar: any } | null = null;
  // 节气表只覆盖当前日期附近，且可能不含「今年未来冬至」；多取几个锚点合并
  const anchors = [
    dt,
    { ...dt, mo: 6, d: 25, h: 0, mi: 0 },
    { ...dt, mo: 12, d: 25, h: 0, mi: 0 },
    { ...dt, y: dt.y - 1, mo: 12, d: 25, h: 0, mi: 0 },
    { ...dt, y: dt.y + 1, mo: 6, d: 25, h: 0, mi: 0 },
  ];
  const seen = new Set<string>();
  for (const at of anchors) {
    const table = lunarOf(at).getJieQiTable();
    for (const [k, v] of Object.entries(table)) {
      if (k !== name) continue;
      const solar = v as any;
      const jd = solar.getJulianDay();
      const key = `${jd}`;
      if (seen.has(key)) continue;
      seen.add(key);
      if (jd <= cur + 1e-9 && (!best || jd > best.jd)) best = { jd, solar };
    }
  }
  return best;
}

function taiyiShichenGong(dt: { y: number; mo: number; d: number; h: number; mi: number }) {
  const xz = jqBefore(dt, '夏至');
  const dz = jqBefore(dt, '冬至');
  if (!xz || !dz) return null;
  const base = xz.jd > dz.jd ? xz : dz;
  const dun = xz.jd > dz.jd ? '阴' : '阳';
  const days = Math.trunc(
    julianday(dt.y, dt.mo, dt.d, 0, 0)
    - julianday(base.solar.getYear(), base.solar.getMonth(), base.solar.getDay(), 0, 0),
  );
  const hourNum = Math.floor((dt.h + 1) / 2);
  const shichen = days * 12 + hourNum;
  const rem = ((shichen % 24) + 24) % 24;
  const idx = Math.floor(rem / 3);
  const order = dun === '阳' ? [1, 2, 3, 4, 6, 7, 8, 9] : [9, 8, 7, 6, 4, 3, 2, 1];
  return order[idx % 8];
}

function pillars(dt: { y: number; mo: number; d: number; h: number; mi: number }) {
  const l = lunarOf(dt);
  const zi = Solar.fromYmdHms(dt.y, dt.mo, dt.d, 0, 0, 0).getLunar();
  const dayGan = zi.getDayInGanZhi()[0];
  const zhi = l.getTimeInGanZhi()[1];
  const hourStem = l.getTimeInGanZhi()[0];
  // 五鼠遁：时干推时支；分干支按「五狗遁」起戌，逐分钟顺行
  const dogStart: Record<string, string> = { 甲: '甲戌', 己: '甲戌', 乙: '丙戌', 庚: '丙戌', 丙: '戊戌', 辛: '戊戌', 丁: '庚戌', 壬: '庚戌', 戊: '壬戌', 癸: '壬戌' };
  const base = dogStart[hourStem] || '甲戌';
  const bi = JIAZI.indexOf(base);
  const minuteGz = JIAZI[(bi + dt.mi) % 60];
  return [l.getYearInGanZhi(), l.getMonthInGanZhi(), zi.getDayInGanZhi(), l.getTimeInGanZhi(), minuteGz];
}

function accnum(dt: { y: number; mo: number; d: number; h: number; mi: number }, ji: number, fa: number) {
  const l = lunarOf(dt);
  const ly = l.getYear(), lm = l.getMonth(), ld = l.getDay();
  const tn: Record<number, number> = { 0: 10153917, 1: 1936557, 2: 10154193, 3: 10153917 };
  const base = tn[fa] ?? 10153917;
  if (ji === 0) return base + ly + (ly < 0 ? 1 : 0);
  if (ji === 1) {
    const ay = base + ly - 1 + (ly < 0 ? 2 : 0);
    return ay * 12 + 2 + lm;
  }
  if (ji === 2) {
    const diff = daysBetween(dt, 1900, 6, 19);
    const cfg = 708011105 - fa - ({ 0: 185, 1: 185, 2: 183, 3: 182 } as Record<number, number>)[fa];
    let r = fa !== 3 ? cfg + diff : Math.round((ly - 423) * (235 / 19) * 29.5306 + ld);
    if (fa === 0) {
      const gz = pillars(dt)[2];
      const idx = JIAZI.indexOf(gz) + 1;
      r += ((idx - (r % 60)) % 60 + 60) % 60;
    }
    return r;
  }
  if (ji === 3) {
    const diff = daysBetween(dt, 1900, 12, 21);
    const cfg = 708011105 - ({ 0: 0, 1: 10153917, 2: 10153917, 3: 0 } as Record<number, number>)[fa];
    const accday = cfg + diff;
    if (fa === 3) {
      const gz = pillars(dt);
      const dgz = gz[2];
      const dnum = JIAZI.indexOf(dgz) + 1;
      const zhiNum = DIY.indexOf(gz[3][1]) + 1;
      // 太乙局时计：以日干支所在旬首为一，余按六旬推
      const xunStart = JIAZI[(JIAZI.indexOf(dgz) - (JIAZI.indexOf(dgz) % 6) + 60) % 60];
      const xunNum = JIAZI.indexOf(xunStart) + 1;
      return (dnum - xunNum) * 12 + zhiNum;
    }
    return (accday - 1) * 12 + Math.floor((dt.h + 1) / 2) + (fa !== 1 ? 1 : 13);
  }
  // 分计
  const diff = daysBetween(dt, 1900, 12, 21);
  const cfg = 708011105 - ({ 0: 0, 1: 10153917, 2: 10153917, 3: 0 } as Record<number, number>)[fa];
  const accday = cfg + diff;
  const baseResult = (accday - 1) * 23 + dt.h * 10500 + dt.mi + 1;
  const minuteGz = pillars(dt)[4];
  const idx = JIAZI.indexOf(minuteGz) + 1;
  return baseResult + ((idx - (baseResult % 60)) % 60 + 60) % 60;
}

type Table = {
  skyeyes: Record<string, string[]>;
  sfList: string[];
  officerBase: string[];
  fourGod: string;
  skyYi: string;
  earthYi: string;
  zhiFu: string;
  diZhi: string[];
  gong1: string[];
  sixteen: string[];
  su: string[];
  num: number[];
  jc: string[];
  jc1: string[];
  tyjc: number[];
  lNum: number[];
  yangCal: number[][];
  yinCal: number[][];
  num2gong: Record<string, string>;
  gong2: Record<string, number>;
  suGong: Record<string, string>;
};
const D = DATA as unknown as Table;

function kook(dt: { y: number; mo: number; d: number; h: number; mi: number }, ji: number, fa: number) {
  const jq = normJq(lunarOf(dt).getPrevJieQi(true).getName());
  let k = accnum(dt, ji, fa) % 72 || 72;
  if (ji === 3 && fa === 1) {
    k = (accnum(dt, 3, 1) % 60) - 30;
    if (k < 0) k += 60;
    if (k === 0) k = 60;
  }
  let dun = ji === 0 || ji === 1 || ji === 2
    ? '阳'
    : WINTER.has(jq) ? '阳' : '阴';
  if (ji === 4) {
    const gz = pillars(dt);
    const front = ['申', '酉', '戌', '亥', '子', '丑'];
    if (WINTER.has(jq)) {
      const yangStem = '甲丙戊庚壬'.includes(gz[3][0]);
      const isFront = front.includes(gz[3][1]);
      dun = yangStem === isFront ? '阳' : '阴';
    } else {
      const yangStem = '甲丙戊庚壬'.includes(gz[2][0]);
      const isFront = front.includes(gz[2][1]);
      dun = yangStem === isFront ? '阴' : '阳';
    }
  }
  return { k, dun, jq, text: `${dun}遁${an2cn(k)}局`, year: ['理天', '理地', '理人'][(k - 1) % 3] };
}

function taishui(gz: string[], ji: number) {
  const idx = ji === 0 ? 0 : ji === 1 ? 1 : ji === 2 ? 2 : ji === 3 ? 3 : 4;
  return gz[Math.min(idx, 4)][1];
}

function hegod(ts: string) {
  const rev = [...DIY].reverse();
  return newList(rev, '丑')[DIY.indexOf(ts)];
}

function jigod(ts: string, dun: string) {
  if (dun === '阳') return newList([...DIY].reverse(), '寅')[DIY.indexOf(ts)];
  const rev = [...DIY].reverse();
  return newList(DIY, '酉')[rev.indexOf(ts)];
}

function tyOf(k: number, dun: string) {
  const arrangement = Array.from({ length: 10 }, (_, i) => i).flatMap((x) => [x, x, x]);
  const arrR = [...arrangement].reverse();
  const seq = dun === '阳'
    ? [...arrangement.slice(3, 15), ...arrangement.slice(18)]
    : [...arrR.slice(0, 12), ...arrR.slice(15, -3)];
  const full = [...seq, ...seq, ...seq];
  return full[k - 1];
}

function eightDoor(acc: number) {
  const door = ['开', '休', '生', '伤', '杜', '景', '死', '惊'];
  let n = acc % 240;
  if (n === 0) n = 120;
  let idx = Math.floor(n / 30);
  if (idx % 30 !== 0) idx += 1;
  if (idx === 0) idx = 1;
  return door[(idx - 1) % 8];
}

function eightDoors(acc: number, ty: number, ji: number, dt: { y: number; mo: number; d: number; h: number; mi: number }) {
  const order = newList([8, 3, 4, 9, 2, 7, 6, 1], ty);
  const doors = newList(['开', '休', '生', '伤', '杜', '景', '死', '惊'], eightDoor(acc));
  if (ji !== 3) {
    return Object.fromEntries(order.map((g, i) => [String(g), doors[i]]));
  }
  const jq = normJq(lunarOf(dt).getPrevJieQi(true).getName());
  let n = acc;
  if (!WINTER.has(jq)) {
    n = n % 120 % 30;
    if (n > 8) n = n % 8;
    if (n === 0) n = 8;
  } else {
    n = n % 240 % 30;
    if (n > 8) n = n % 8;
    if (n === 0) n = 8;
  }
  const start = order[n - 1];
  const rotated = newList(order, start);
  return Object.fromEntries(rotated.map((g, i) => [String(g), doors[i]]));
}

function homeGeneral(cal: number) {
  if (cal < 10) return cal;
  if (cal % 10 === 0) return 1;
  return cal % 10;
}

function awayGeneral(cal: number, homeCal: number) {
  if (cal === 1) return 1;
  if (cal < 10) return cal;
  if (cal % 10 === 0) return homeCal === 25 ? 1 : 5;
  return cal % 10;
}

function setCal(se: string, ty: number) {
  const seNum = D.lNum[newList(D.sixteen, '亥').indexOf(se)];
  const seJc = D.jc.includes(se);
  const tyJc = D.tyjc.includes(ty);
  const seJc1 = D.jc1.includes(se);
  const order = newList(D.num, seNum);
  const idx = order.indexOf(ty);
  const sum = order.slice(0, idx).reduce((a, b) => a + b, 0);
  if (seJc && !tyJc && !seJc1) return sum === 0 ? 1 : sum + 1;
  if (!seJc && !tyJc && seJc1) return sum;
  if (!seJc && tyJc && !seJc1) return sum;
  if (seJc && tyJc && !seJc1) return sum + 1;
  if (!seJc && tyJc && seJc1) return sum === 0 ? 1 : sum;
  if (!seJc && !tyJc && !seJc1) return seNum === ty ? ty : sum;
  return sum;
}

export async function calcTaiyi(input: ShushuInput): Promise<CalcResult> {
  const dt = parseDT(input.datetime);
  const fa = Math.max(0, Math.min(3, Number(input.variant ?? '1')));
  const ji = Math.max(0, Math.min(4, Number(input.ji ?? '3')));
  const gz = pillars(dt);
  const ts = taishui(gz, ji);
  const hg = hegod(ts);
  const ko = kook(dt, ji, fa);
  const k = ko.k, dun = ko.dun;
  const acc = accnum(dt, ji, fa);
  const ty = (fa === 1 && ji === 3 ? taiyiShichenGong(dt) : null) ?? tyOf(k, dun);
  const tyName = D.num2gong[String(ty)] || '中';
  const skyArr = D.skyeyes[dun === '阳' ? '陽' : '陰'];
  const skyeyes = fa === 1 && ji === 2 ? skyArr[(acc % 72) % 18] : skyArr[k - 1];
  const sf = D.sfList[k - 1];
  const jg = jigod(ts, dun);
  const se = newList(D.gong1, skyeyes)[newList(D.gong1, hg).indexOf(ts)];
  const cal = dun === '阳' ? D.yangCal[k - 1] : D.yinCal[k - 1];
  const [hcal, acal] = cal;
  const hgGeneral = homeGeneral(hcal);
  const agGeneral = awayGeneral(acal, hcal);
  const hvg = (hgGeneral * 3) % 10 || 5;
  const avg = (agGeneral * 3) % 10 || 5;
  const dcal = setCal(se, ty);
  const king = newList(D.diZhi, '午')[(((Math.floor((acc + 250) % 360 / 30)) || 1) - 1) % 12];
  const officer = cycleAt(D.officerBase.join(''), k);
  const ppl = newList(D.diZhi, '申')[(k - 1) % 12];
  const fgd = cycleAt(D.fourGod, k);
  const skyyi = cycleAt(D.skyYi, k);
  const earthyi = cycleAt(D.earthYi, k);
  const zhifu = cycleAt(D.zhiFu, k);
  const wufuNum = [1, 3, 9, 7, 5][Math.floor((((acc + 250) % 225) + 225) % 225 / 45) % 5];
  const kingfuNumRaw = (acc % 20) || Math.floor(acc / 20) % 20;
  const kingfuNum = kingfuNumRaw > 16 ? kingfuNumRaw - 16 : kingfuNumRaw;
  const kingfu = newList(D.gong1, '戌')[(kingfuNum - 1) % 16];
  const taijunF = acc % 4;
  const taijun = taijunF === 0 ? '子' : ['子', '午', '卯', '酉'][taijunF - 1];
  const fly = acc % 8 === 0 ? '坤' : String([1, 8, 3, 4, 9, 2, 7, 6][(acc % 8) - 1]);
  const accYear = accnum(dt, 0, fa);
  let bigRaw = (accYear + 34) % 288;
  bigRaw = bigRaw < 36 ? bigRaw : Math.floor(bigRaw / 36);
  if (bigRaw < 6) bigRaw = 6;
  const bigyoNum = ({ 7: 1, 8: 2, 9: 3, 1: 4, 2: 5, 3: 6, 4: 7, 6: 8 } as Record<number, number>)[bigRaw] || 8;
  const smyoNum = [1, 2, 3, 4, 6, 7, 8, 9][(acc % 360) % 9] || 1;
  const yearIdx = ((lunarOf(dt).getYear() + 15) % 28 || 28) - 1;
  const su = D.su[(yearIdx + 28) % 28];
  // 始击值宿：以「年宿 + 始击宫序」落于始击所主宿，再反推二十八宿值日
  const sfZ = D.gong1.indexOf(sf) + 1;
  const totalSu = (D.su.indexOf(su) + 1) + sfZ;
  const sfSu = newList(D.su, D.suGong[sf] || '角')[(totalSu <= 28 ? totalSu : totalSu - 28) - 1];
  const suSf = sfSu;
  const doors = eightDoors(acc, ty, ji, dt);
  const doorGong: Record<string, string> = {};
  for (const [g, d] of Object.entries(doors)) doorGong[GONG[g] || g] = d;
  const doorText = Object.entries(doorGong).map(([g, d]) => `${g}${d}`).join('，');

  const facts = [
    `太乙计法：${JI_NAME[ji]}　古法：${FA_NAME[fa]}`,
    `公元：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} ${String(dt.h).padStart(2, '0')}:${String(dt.mi).padStart(2, '0')}　干支：${gz.join(' ')}`,
    `局式：${ko.text}（${ko.year}）　太乙落宫：${tyName}（${ty}宫）`,
    `主算 ${hcal}　主将 ${hgGeneral}　主参 ${hvg}`,
    `客算 ${acal}　客将 ${agGeneral}　客参 ${avg}`,
    `定算 ${dcal}`,
    `神煞：太乙${tyName}，天乙${skyyi}，地乙${earthyi}，四神${fgd}，直符${zhifu}，文昌${skyeyes}，始击${sf}，合神${hg}，计神${jg}，定目${se}，君基${king}，臣基${officer}，民基${ppl}，五福${wufuNum}，帝符${kingfu}，太尊${taijun}，飞鸟${fly}，大游${bigyoNum}，小游${smyoNum}`,
    `二十八宿值日：${su}；太岁值宿：${su}；始击值宿：${suSf}`,
    `八门分布：${doorText}`,
    `八门值事：${eightDoor(acc)}门`,
  ].join('\n');

  return {
    method: 'taiyi',
    title: `${tyName}宫太乙 · ${ko.text}`,
    subtitle: `${FA_NAME[fa]} · ${JI_NAME[ji]} · ${gz.join(' ')}`,
    blocks: [
      { type: 'kv', items: [
        { k: '计法 / 古法', v: `${JI_NAME[ji]} · ${FA_NAME[fa]}` },
        { k: '局式', v: ko.text },
        { k: '太乙落宫', v: `${tyName}（${ty}宫）` },
        { k: '二十八宿值日', v: su },
      ] },
      { type: 'table', title: '主客算', head: ['项目', '数值', '断语'], rows: [
        ['主算', String(hcal), hcal < 10 ? '无天，宜守' : ''],
        ['客算', String(acal), acal < 10 ? '无天，客势弱' : ''],
        ['定算', String(dcal), ''],
        ['主将 / 主参', `${hgGeneral} / ${hvg}`, ''],
        ['客将 / 客参', `${agGeneral} / ${avg}`, ''],
      ] },
      { type: 'table', title: '神煞落宫', head: ['神煞', '落宫'], rows: [
        ['太乙', tyName], ['天乙', skyyi], ['地乙', earthyi], ['四神', fgd], ['直符', zhifu],
        ['文昌', skyeyes], ['始击', sf], ['合神', hg], ['计神', jg], ['定目', se],
        ['君基', king], ['臣基', officer], ['民基', ppl], ['五福', String(wufuNum)],
        ['帝符', kingfu], ['太尊', taijun], ['飞鸟', fly], ['大游', String(bigyoNum)], ['小游', String(smyoNum)],
      ] },
      { type: 'grid', title: '八门分布', cols: 3, cells: ['4', '9', '2', '3', '5', '7', '8', '1', '6'].map((g) => ({
        head: GONG[g], main: doors[g] || '—', sub: '门', accent: g === '5',
      })) },
      { type: 'lines', title: '值宿与断事', lines: [
        `太岁值宿：${su}`,
        `始击值宿：${suSf}`,
        `八门值事：${eightDoor(acc)}门`,
        `离线口径：本盘按 72 局表在本地推算；与在线服务使用同一套统宗/金镜/淘金歌/太乙局局表。`,
      ] },
    ],
    facts,
  };
}
