/**
 * 六爻（纳甲筮法）
 * 起卦：三枚铜钱六次，或数字/时间作种子做可复现起卦。
 * 装卦：八宫、世应、纳甲、六亲、六神、动爻、变卦、互卦、错卦、综卦。
 */
import { Solar } from 'lunar-javascript';
import {
  BRANCHES, ELEM_OF_BRANCH, ELEM_OF_STEM, GENERATES, CONTROLS,
  parseDT, type CalcResult, type ShushuInput,
} from './core';

type Tri = { name: string; bits: number[]; elem: string; inner: string[]; outer: string[] };

const TRIGRAMS: Tri[] = [
  { name: '乾', bits: [1, 1, 1], elem: '金', inner: ['甲子', '甲寅', '甲辰'], outer: ['壬午', '壬申', '壬戌'] },
  { name: '兑', bits: [1, 1, 0], elem: '金', inner: ['丁巳', '丁卯', '丁丑'], outer: ['丁亥', '丁酉', '丁未'] },
  { name: '离', bits: [1, 0, 1], elem: '火', inner: ['己卯', '己丑', '己亥'], outer: ['己酉', '己未', '己巳'] },
  { name: '震', bits: [1, 0, 0], elem: '木', inner: ['庚子', '庚寅', '庚辰'], outer: ['庚午', '庚申', '庚戌'] },
  { name: '巽', bits: [0, 1, 1], elem: '木', inner: ['辛丑', '辛亥', '辛酉'], outer: ['辛未', '辛巳', '辛卯'] },
  { name: '坎', bits: [0, 1, 0], elem: '水', inner: ['戊寅', '戊辰', '戊午'], outer: ['戊申', '戊戌', '戊子'] },
  { name: '艮', bits: [0, 0, 1], elem: '土', inner: ['丙辰', '丙午', '丙申'], outer: ['丙戌', '丙子', '丙寅'] },
  { name: '坤', bits: [0, 0, 0], elem: '土', inner: ['乙未', '乙巳', '乙卯'], outer: ['癸丑', '癸亥', '癸酉'] },
];

const HEX: [string, string, string][] = [
  ['乾', '乾', '乾为天'], ['坤', '坤', '坤为地'], ['坎', '震', '水雷屯'], ['艮', '坎', '山水蒙'],
  ['坎', '乾', '水天需'], ['乾', '坎', '天水讼'], ['坤', '坎', '地水师'], ['坎', '坤', '水地比'],
  ['巽', '乾', '风天小畜'], ['乾', '兑', '天泽履'], ['坤', '乾', '地天泰'], ['乾', '坤', '天地否'],
  ['乾', '离', '天火同人'], ['离', '乾', '火天大有'], ['坤', '艮', '地山谦'], ['震', '坤', '雷地豫'],
  ['兑', '震', '泽雷随'], ['艮', '巽', '山风蛊'], ['坤', '兑', '地泽临'], ['巽', '坤', '风地观'],
  ['离', '震', '火雷噬嗑'], ['艮', '离', '山火贲'], ['艮', '坤', '山地剥'], ['坤', '震', '地雷复'],
  ['乾', '震', '天雷无妄'], ['艮', '乾', '山天大畜'], ['艮', '震', '山雷颐'], ['兑', '巽', '泽风大过'],
  ['坎', '坎', '坎为水'], ['离', '离', '离为火'], ['兑', '艮', '泽山咸'], ['震', '巽', '雷风恒'],
  ['乾', '艮', '天山遁'], ['震', '乾', '雷天大壮'], ['离', '坤', '火地晋'], ['坤', '离', '地火明夷'],
  ['巽', '离', '风火家人'], ['离', '兑', '火泽睽'], ['坎', '艮', '水山蹇'], ['震', '坎', '雷水解'],
  ['艮', '兑', '山泽损'], ['巽', '震', '风雷益'], ['兑', '乾', '泽天夬'], ['乾', '巽', '天风姤'],
  ['兑', '坤', '泽地萃'], ['坤', '巽', '地风升'], ['兑', '坎', '泽水困'], ['坎', '巽', '水风井'],
  ['兑', '离', '泽火革'], ['离', '巽', '火风鼎'], ['震', '震', '震为雷'], ['艮', '艮', '艮为山'],
  ['巽', '艮', '风山渐'], ['震', '兑', '雷泽归妹'], ['震', '离', '雷火丰'], ['离', '艮', '火山旅'],
  ['巽', '巽', '巽为风'], ['兑', '兑', '兑为泽'], ['巽', '坎', '风水涣'], ['坎', '兑', '水泽节'],
  ['巽', '兑', '风泽中孚'], ['震', '艮', '雷山小过'], ['坎', '离', '水火既济'], ['离', '坎', '火水未济'],
];

const NAME_MAP = new Map<string, string>(HEX.map(([u, l, n]) => [u + l, n]));
export const hexNameOf = (upper: string, lower: string) => NAME_MAP.get(upper + lower) || `${upper}${lower}`;
const triByBits = (b: number[]) => TRIGRAMS.find((t) => t.bits.every((x, i) => x === b[i]))!;
const triByName = (n: string) => TRIGRAMS.find((t) => t.name === n)!;

function hexName(bits: number[]): string {
  const lower = triByBits(bits.slice(0, 3)).name;
  const upper = triByBits(bits.slice(3, 6)).name;
  return NAME_MAP.get(upper + lower) || `${upper}${lower}卦`;
}

/** 八宫归属与世爻：由本宫卦逐爻变推出 */
const PALACE_MAP = new Map<string, { palace: string; elem: string; shi: number }>();
for (const base of TRIGRAMS) {
  const bits = [...base.bits, ...base.bits];
  const variants: [number[], number][] = [
    [bits, 6],
    [bits.map((v, i) => (i === 0 ? 1 - v : v)), 1],
    [bits.map((v, i) => (i <= 1 ? 1 - v : v)), 2],
    [bits.map((v, i) => (i <= 2 ? 1 - v : v)), 3],
    [bits.map((v, i) => (i <= 3 ? 1 - v : v)), 4],
    [bits.map((v, i) => (i <= 4 ? 1 - v : v)), 5],
    [bits.map((v, i) => (i <= 4 && i !== 3 ? 1 - v : v)), 4],
    [bits.map((v, i) => (i === 4 ? 1 - v : v)), 3],
  ];
  for (const [b, shi] of variants) {
    PALACE_MAP.set(b.join(''), { palace: base.name, elem: base.elem, shi });
  }
}

const LIU_SHEN = ['青龙', '朱雀', '勾陈', '螣蛇', '白虎', '玄武'];
const XUN_KONG: Record<string, string> = {
  甲子: '戌亥', 甲戌: '申酉', 甲申: '午未', 甲午: '辰巳', 甲辰: '寅卯', 甲寅: '子丑',
};

function liuQin(palaceElem: string, lineElem: string): string {
  if (palaceElem === lineElem) return '兄弟';
  if (GENERATES[palaceElem] === lineElem) return '子孙';
  if (GENERATES[lineElem] === palaceElem) return '父母';
  if (CONTROLS[palaceElem] === lineElem) return '妻财';
  return '官鬼';
}

function mulberry32(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function calcLiuyao(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const solar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, dt.h, dt.mi, 0);
  const lunar = solar.getLunar();
  const dayGZ = lunar.getDayInGanZhi();
  const monthGZ = lunar.getMonthInGanZhi();
  const dayGan = dayGZ[0];

  // ── 起卦法：coin 铜钱 / time 时间（梅花式） / number 数字 / manual 手动排卦 ──
  const qigua = ['coin', 'time', 'number', 'manual'].includes(input.qigua || '') ? (input.qigua as string) : 'coin';
  const seed = input.numbers && input.numbers.length
    ? Number(input.numbers[0]) * 7919 + Number(input.numbers[1] || 0)
    : (input.seed || Date.now());
  const rnd = mulberry32(seed);
  const POS_LABEL = ['初', '二', '三', '四', '五', '上'];
  let lines: number[] = [];
  const tosses: string[] = [];
  let qiguaName = '铜钱摇卦（三枚 × 六次）';

  // 先天八卦数：1乾 2兑 3离 4震 5巽 6坎 7艮 8坤（自下而上）
  const XIANTIAN: Record<number, number[]> = {
    1: [1, 1, 1], 2: [1, 1, 0], 3: [1, 0, 1], 4: [1, 0, 0],
    5: [0, 1, 1], 6: [0, 1, 0], 7: [0, 0, 1], 8: [0, 0, 0],
  };

  if (qigua === 'manual') {
    const vals = (input.numbers || []).slice(0, 6).map((n) => Number(n));
    if (vals.length !== 6 || vals.some((v) => ![6, 7, 8, 9].includes(v))) {
      throw new Error('手动排卦需按「初爻 → 上爻」填 6 个数，每个取 6/7/8/9（6 老阴 7 少阳 8 少阴 9 老阳）');
    }
    lines = vals;
    qiguaName = '手动排卦（自录六爻）';
    vals.forEach((v, i) => tosses.push(`${POS_LABEL[i]}爻 手录 ${v}`));
  } else if (qigua === 'time') {
    // 时间起卦（梅花式）：年支数 + 农历月 + 农历日 → 上卦；再加时支数 → 下卦、动爻
    const yb = BRANCHES.indexOf(lunar.getYearInGanZhi()[1]) + 1;
    const mb = Math.abs(lunar.getMonth());
    const db = lunar.getDay();
    const hb = BRANCHES.indexOf(lunar.getTimeInGanZhi()[1]) + 1;
    const sum1 = yb + mb + db;
    const sum2 = sum1 + hb;
    const upperN = ((sum1 - 1) % 8) + 1;
    const lowerN = ((sum2 - 1) % 8) + 1;
    const moveN = ((sum2 - 1) % 6) + 1;
    const bitsT = [...(XIANTIAN[lowerN] || [1, 1, 1]), ...(XIANTIAN[upperN] || [1, 1, 1])];
    lines = bitsT.map((b, i) => (i === moveN - 1 ? (b ? 9 : 6) : b ? 7 : 8));
    qiguaName = '时间起卦（梅花式：年支+月+日+时支）';
    tosses.push(`年支${yb} + 农历${mb}月 + ${db}日 = ${sum1} → 上卦（${sum1} ÷ 8 余 ${sum1 % 8 || 8}）`);
    tosses.push(`再加时支${hb} = ${sum2} → 下卦（余 ${sum2 % 8 || 8}）、动爻（${sum2} ÷ 6 余 ${sum2 % 6 || 6}）`);
  } else if (qigua === 'number') {
    const ns = (input.numbers || []).map((n) => Number(n)).filter((n) => Number.isFinite(n) && n > 0);
    if (ns.length < 2) throw new Error('数字起卦请填两个正整数（如 17 与 29），分别定上下卦');
    const n1 = ns[0], n2 = ns[1];
    const upperN = ((n1 - 1) % 8) + 1;
    const lowerN = ((n2 - 1) % 8) + 1;
    const moveN = ((n1 + n2 - 1) % 6) + 1;
    const bitsT = [...(XIANTIAN[lowerN] || [1, 1, 1]), ...(XIANTIAN[upperN] || [1, 1, 1])];
    lines = bitsT.map((b, i) => (i === moveN - 1 ? (b ? 9 : 6) : b ? 7 : 8));
    qiguaName = '数字起卦（两数定上下卦）';
    tosses.push(`数字 ${n1} ÷ 8 余 ${n1 % 8 || 8} → 上卦；数字 ${n2} ÷ 8 余 ${n2 % 8 || 8} → 下卦`);
    tosses.push(`(${n1} + ${n2}) ÷ 6 余 ${(n1 + n2) % 6 || 6} → 动爻`);
  } else {
    // 铜钱摇卦：三枚铜钱六次，6 老阴 / 7 少阳 / 8 少阴 / 9 老阳
    for (let i = 0; i < 6; i++) {
      const coins = [0, 0, 0].map(() => (rnd() < 0.5 ? 2 : 3));
      const sum = coins.reduce((a, b) => a + b, 0);
      lines.push(sum);
      tosses.push(`${POS_LABEL[i]}爻 ${coins.join('+')}=${sum}`);
    }
  }

  const bits = lines.map((v) => (v === 7 || v === 9 ? 1 : 0));
  const moving = lines.map((v) => v === 6 || v === 9);
  const changed = bits.map((v, i) => (moving[i] ? 1 - v : v));
  const key = bits.join('');
  const info = PALACE_MAP.get(key) || { palace: triByBits(bits.slice(3, 6)).name, elem: '土', shi: 6 };
  const lowerTri = triByBits(bits.slice(0, 3));
  const upperTri = triByBits(bits.slice(3, 6));

  const naJia = [...lowerTri.inner, ...upperTri.outer];
  const shiIdx = info.shi - 1;
  const yingIdx = (info.shi <= 3 ? info.shi + 3 : info.shi - 3) - 1;
  // 甲乙起青龙，丙丁起朱雀，戊起勾陈，己起螣蛇，庚辛起白虎，壬癸起玄武
  const shenBase = ['甲', '乙'].includes(dayGan) ? 0 : ['丙', '丁'].includes(dayGan) ? 1 : dayGan === '戊' ? 2 : dayGan === '己' ? 3 : ['庚', '辛'].includes(dayGan) ? 4 : 5;

  const kong = lunar.getDayXunKong();

  const rows: string[][] = [];
  for (let i = 5; i >= 0; i--) {
    const gz = naJia[i];
    const branch = gz[1];
    const lineElem = ELEM_OF_BRANCH[branch];
    const mark = moving[i] ? ' ○' : '';
    const pos = i === shiIdx ? '世' : i === yingIdx ? '应' : '';
    rows.push([
      `${i === 0 ? '初' : ['', '二', '三', '四', '五', '上'][i]}`,
      `${bits[i] ? '▅▅▅▅▅' : '▅▅　▅▅'}${mark}`,
      `${gz} ${lineElem}`,
      liuQin(info.elem, lineElem),
      LIU_SHEN[(shenBase + (i % 6)) % 6],
      pos,
      kong.includes(branch) ? '空' : '',
    ]);
  }

  const changedName = moving.some(Boolean) ? hexName(changed) : '—';
  const huLower = triByBits([bits[1], bits[2], bits[3]]).name;
  const huUpper = triByBits([bits[2], bits[3], bits[4]]).name;
  const huName = NAME_MAP.get(huUpper + huLower) || '—';
  const cuoName = hexName(bits.map((v) => 1 - v));
  const zongName = hexName([...bits].reverse());

  const dongLines = moving.map((m, i) => (m ? (i === 0 ? '初爻' : ['', '二爻', '三爻', '四爻', '五爻', '上爻'][i]) : '')).filter(Boolean);
  const dongDetail = moving.map((m, i) => (m ? `${i === 0 ? '初' : ['', '二', '三', '四', '五', '上'][i]}爻：${naJia[i]} ${liuQin(info.elem, ELEM_OF_BRANCH[naJia[i][1]])} 动` : '')).filter(Boolean);

  const facts = [
    `起卦时间：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} ${String(dt.h).padStart(2, '0')}:${String(dt.mi).padStart(2, '0')}`,
    `起卦法：${qiguaName}`,
    `月建：${monthGZ}　日辰：${dayGZ}　旬空：${kong}`,
    `本卦：${hexName(bits)}（${info.palace}宫，属${info.elem}）`,
    `变卦：${changedName}`,
    `互卦：${huName}　错卦：${cuoName}　综卦：${zongName}`,
    `动爻：${dongLines.length ? dongLines.join('、') : '无（静卦）'}`,
    '六爻（自上而下）：',
    ...rows.map((r) => `  ${r[0]}爻 ${r[1]} ${r[2]} ${r[3]} ${r[4]} ${r[5]}${r[6] ? ' ' + r[6] : ''}`),
  ].join('\n');

  return {
    method: 'liuyao',
    title: `${hexName(bits)}${moving.some(Boolean) ? ` 之 ${changedName}` : ''}`,
    subtitle: `${monthGZ}月 ${dayGZ}日 · ${info.palace}宫 · ${dongLines.length ? dongLines.join('、') + '动' : '静卦'}`,
    blocks: [
      { type: 'kv', items: [
        { k: '起卦时间', v: `${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} ${String(dt.h).padStart(2, '0')}:${String(dt.mi).padStart(2, '0')}` },
        { k: '月建 / 日辰', v: `${monthGZ} / ${dayGZ}` },
        { k: '旬空', v: kong },
        { k: '卦宫', v: `${info.palace}宫（${info.elem}）` },
      ] },
      { type: 'table', title: '六爻装卦（上 → 初）', head: ['爻位', '阴阳', '纳甲', '六亲', '六神', '世应', '空亡'], rows },
      { type: 'kv', title: '卦变', items: [
        { k: '本卦', v: hexName(bits) },
        { k: '变卦', v: changedName },
        { k: '互卦', v: huName },
        { k: '错卦', v: cuoName },
        { k: '综卦', v: zongName },
      ] },
      { type: 'lines', title: '动爻', lines: dongDetail.length ? dongDetail : ['六爻安静，以世应与用神旺衰断之。'] },
      { type: 'lines', title: `起卦记录 · ${qiguaName}`, lines: tosses },
    ],
    facts,
  };
}
