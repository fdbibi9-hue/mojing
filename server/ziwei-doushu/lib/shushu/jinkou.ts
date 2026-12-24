/**
 * 金口诀（简化·四课取象）
 * 四课：人元（日干五子遁至地分）、贵神（日干起贵人后的天将）、将神（月将加时）、地分。
 * 说明：本实现取四课与五行生克，不展开格局与神煞细断。
 */
import { Solar } from 'lunar-javascript';
import { BRANCHES, STEMS, ELEM_OF_BRANCH, ELEM_OF_STEM, parseDT, type CalcResult, type ShushuInput } from './core';

const MONTH_JIANG: [number, number, string][] = [
  [1, 20, '子'], [2, 19, '亥'], [3, 21, '戌'], [4, 20, '酉'], [5, 21, '申'], [6, 21, '未'],
  [7, 23, '午'], [8, 23, '巳'], [9, 23, '辰'], [10, 23, '卯'], [11, 22, '寅'], [12, 22, '丑'],
];
const JIANG_NAME: Record<string, string> = { 子: '神后', 丑: '大吉', 寅: '功曹', 卯: '太冲', 辰: '天罡', 巳: '太乙', 午: '胜光', 未: '小吉', 申: '传送', 酉: '从魁', 戌: '河魁', 亥: '登明' };
const GAN_GUI: Record<string, [string, string]> = {
  甲: ['丑', '未'], 戊: ['丑', '未'], 庚: ['丑', '未'], 乙: ['子', '申'], 己: ['子', '申'],
  丙: ['亥', '酉'], 丁: ['亥', '酉'], 壬: ['卯', '巳'], 癸: ['卯', '巳'], 辛: ['午', '寅'],
};
const JIANG_STARS = ['贵人', '螣蛇', '朱雀', '六合', '勾陈', '青龙', '天空', '白虎', '太常', '玄武', '太阴', '天后'];
const ZI_GAN: Record<string, string> = { 甲: '甲', 己: '甲', 乙: '丙', 庚: '丙', 丙: '戊', 辛: '戊', 丁: '庚', 壬: '庚', 戊: '壬', 癸: '壬' };

function jiangOf(mo: number, d: number): string {
  let cur = '丑';
  for (const [m, day, j] of MONTH_JIANG) {
    if (mo > m || (mo === m && d >= day)) cur = j;
  }
  if (mo === 1 && d < 20) cur = '丑';
  return cur;
}

export function calcJinkou(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const lunar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, dt.h, dt.mi, 0).getLunar();
  const dayGZ = lunar.getDayInGanZhi();
  const hourGZ = lunar.getTimeInGanZhi();
  const dayGan = dayGZ[0];
  const hourZhi = hourGZ[1];

  const jiang = jiangOf(dt.mo, dt.d);
  const jIdx = BRANCHES.indexOf(jiang);
  const hIdx = BRANCHES.indexOf(hourZhi);
  const tian: Record<string, string> = {};
  BRANCHES.forEach((g, i) => { tian[g] = BRANCHES[(jIdx + i - hIdx + 24) % 12]; });

  const n = Number(input.numbers?.[0]);
  const diFen = Number.isFinite(n) && n > 0 ? BRANCHES[(Math.floor(n) - 1) % 12] : hourZhi;

  // 人元：五子遁
  const start = STEMS.indexOf(ZI_GAN[dayGan]);
  const renYuan = STEMS[(start + BRANCHES.indexOf(diFen)) % 10];

  // 贵神：日干起贵人 → 十二天将 → 地分所得
  const isDay = dt.h >= 5 && dt.h <= 16;
  const gui = GAN_GUI[dayGan][isDay ? 0 : 1];
  const guiGong = BRANCHES.find((g) => tian[g] === gui) || '子';
  const forward = '亥子丑寅卯辰'.includes(guiGong);
  const stars: Record<string, string> = {};
  for (let i = 0; i < 12; i++) {
    const g = BRANCHES[(BRANCHES.indexOf(guiGong) + (forward ? i : -i) + 24) % 12];
    stars[g] = JIANG_STARS[i];
  }
  const guiShen = stars[diFen] || '贵人';
  const jiangShen = tian[diFen];

  const rel = (a: string, b: string) => {
    if (a === b) return '比和';
    if (ELEM_OF_STEM[a] && ELEM_OF_BRANCH[b]) {
      const ea = ELEM_OF_STEM[a], eb = ELEM_OF_BRANCH[b];
      if (ea === eb) return '同气';
      if ((ea === '木' && eb === '火') || (ea === '火' && eb === '土') || (ea === '土' && eb === '金') || (ea === '金' && eb === '水') || (ea === '水' && eb === '木')) return '人元生将神';
      if ((eb === '木' && ea === '火') || (eb === '火' && ea === '土') || (eb === '土' && ea === '金') || (eb === '金' && ea === '水') || (eb === '水' && ea === '木')) return '将神生人元';
      if ((ea === '木' && eb === '土') || (ea === '土' && eb === '水') || (ea === '水' && eb === '火') || (ea === '火' && eb === '金') || (ea === '金' && eb === '木')) return '人元克将神';
      return '将神克人元';
    }
    return '—';
  };

  const rows = [
    ['人元', renYuan, ELEM_OF_STEM[renYuan] || '', '日干五子遁至地分'],
    ['贵神', guiShen, '', `日干${dayGan}起${isDay ? '昼' : '夜'}贵（${gui}）`],
    ['将神', jiangShen, ELEM_OF_BRANCH[jiangShen] || '', `月将${jiang}（${JIANG_NAME[jiang]}）加${hourZhi}时`],
    ['地分', diFen, ELEM_OF_BRANCH[diFen] || '', n > 0 ? `报数 ${n}` : '取占时'],
  ];

  const facts = [
    `时间：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} ${String(dt.h).padStart(2, '0')}:${String(dt.mi).padStart(2, '0')}`,
    `日柱：${dayGZ}　时柱：${hourGZ}`,
    `月将：${jiang}（${JIANG_NAME[jiang]}）加 ${hourZhi} 时`,
    `四课：人元 ${renYuan} / 贵神 ${guiShen} / 将神 ${jiangShen} / 地分 ${diFen}`,
    `人元与将神：${rel(renYuan, jiangShen)}`,
    `贵人：${gui}（${isDay ? '昼' : '夜'}）临 ${guiGong}，天将${forward ? '顺' : '逆'}行`,
  ].join('\n');

  return {
    method: 'jinkou',
    title: `人元${renYuan} · ${guiShen} · ${jiangShen} · ${diFen}`,
    subtitle: `${dayGZ}日 ${hourGZ}时 · ${jiang}将加${hourZhi}时`,
    blocks: [
      { type: 'table', title: '四课', head: ['课', '神', '五行', '取法'], rows },
      { type: 'kv', title: '生克', items: [{ k: '人元 / 将神', v: rel(renYuan, jiangShen) }] },
      { type: 'lines', title: '说明', lines: ['本盘为简化金口诀：取四课与生克，不展开格局、神煞与应期细断。'] },
    ],
    facts,
  };
}
