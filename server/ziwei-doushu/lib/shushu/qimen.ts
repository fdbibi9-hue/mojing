/**
 * 奇门遁甲（时家）
 * 定局：拆补法 / 符头法（input.qimenFa）
 * 盘式：转盘（八宫旋转 · 中宫寄坤）/ 飞盘（九宫飞布 · 中宫不寄）（input.qimenPan）
 */
import { Solar } from 'lunar-javascript';
import { BRANCHES, STEMS, parseDT, type CalcResult, type ShushuInput } from './core';

const JQ = ['冬至', '小寒', '大寒', '立春', '雨水', '惊蛰', '春分', '清明', '谷雨', '立夏', '小满', '芒种',
  '夏至', '小暑', '大暑', '立秋', '处暑', '白露', '秋分', '寒露', '霜降', '立冬', '小雪', '大雪'];
const JU: Record<string, [number, number, number]> = {
  冬至: [1, 7, 4], 小寒: [2, 8, 5], 大寒: [3, 9, 6], 立春: [8, 5, 2], 雨水: [9, 6, 3], 惊蛰: [1, 7, 4],
  春分: [3, 9, 6], 清明: [4, 1, 7], 谷雨: [5, 2, 8], 立夏: [4, 1, 7], 小满: [5, 2, 8], 芒种: [6, 3, 9],
  夏至: [9, 3, 6], 小暑: [8, 2, 5], 大暑: [7, 1, 4], 立秋: [2, 5, 8], 处暑: [1, 4, 7], 白露: [9, 3, 6],
  秋分: [7, 1, 4], 寒露: [6, 9, 3], 霜降: [5, 8, 2], 立冬: [6, 9, 3], 小雪: [5, 8, 2], 大雪: [4, 7, 1],
};
const STAR: Record<number, string> = { 1: '天蓬', 2: '天芮', 3: '天冲', 4: '天辅', 5: '天禽', 6: '天心', 7: '天柱', 8: '天任', 9: '天英' };
const MEN: Record<number, string> = { 1: '休门', 2: '死门', 3: '伤门', 4: '杜门', 5: '中', 6: '开门', 7: '惊门', 8: '生门', 9: '景门' };
/** 八门固定次序：休 → 生 → 伤 → 杜 → 景 → 死 → 惊 → 开 */
const DOOR_SEQ = ['休门', '生门', '伤门', '杜门', '景门', '死门', '惊门', '开门'];
const GODS = ['值符', '螣蛇', '太阴', '六合', '白虎', '玄武', '九地', '九天'];
const POS: Record<number, string> = { 1: '坎·北', 2: '坤·西南', 3: '震·东', 4: '巽·东南', 5: '中宫', 6: '乾·西北', 7: '兑·西', 8: '艮·东北', 9: '离·南' };
const GRID = [4, 9, 2, 3, 5, 7, 8, 1, 6];
/** 后天八卦环：坎→艮→震→巽→离→坤→兑→乾（转盘的星门按此环整体旋转） */
const CIRCLE = [1, 8, 3, 4, 9, 2, 7, 6];

function gzIndex(gz: string): number {
  const gi = STEMS.indexOf(gz[0]), bi = BRANCHES.indexOf(gz[1]);
  if (gi < 0 || bi < 0) return 0;
  for (let i = 0; i < 60; i++) if (i % 10 === gi && i % 12 === bi) return i;
  return 0;
}
/** 九宫飞布（含中宫）：洛书数序 1→9 */
const numStep = (g: number, n: number, forward: boolean) => {
  const d = ((n % 9) + 9) % 9;
  return ((g - 1 + (forward ? d : -d) + 9) % 9) + 1;
};
/** 八宫环行（中宫寄坤）：坎→艮→震→巽→离→坤→兑→乾 */
const circStep = (g: number, n: number, forward: boolean) => {
  const base = g === 5 ? 2 : g;
  const i = Math.max(0, CIRCLE.indexOf(base));
  const d = ((n % 8) + 8) % 8;
  return CIRCLE[(((i + (forward ? d : -d)) % 8) + 8) % 8];
};
const circDist = (from: number, to: number) => {
  const a = CIRCLE.indexOf(from === 5 ? 2 : from);
  const b = CIRCLE.indexOf(to === 5 ? 2 : to);
  return ((b - a) + 8) % 8;
};
/** 八宫飞布（跳过中宫）：飞盘的门与神只走外八宫 */
const stepSkip5 = (g: number, dir: 1 | -1) => {
  let x = g;
  for (let i = 0; i < 9; i++) {
    x = x + dir;
    if (x > 9) x = 1;
    if (x < 1) x = 9;
    if (x !== 5) return x;
  }
  return g;
};
const fly8 = (g: number, n: number, forward: boolean) => {
  let x = g === 5 ? (forward ? 6 : 4) : g;
  const d = ((n % 8) + 8) % 8;
  for (let i = 0; i < d; i++) x = stepSkip5(x, forward ? 1 : -1);
  return x;
};

export function calcQimen(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const solar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, dt.h, dt.mi, 0);
  const lunar = solar.getLunar();
  const dayGZ = lunar.getDayInGanZhi();
  const hourGZ = lunar.getTimeInGanZhi();

  // 五家：年家 / 月家 / 日家 / 时家 / 刻家
  // 差别在「以哪个时间单位的干支取旬首、定值符」；刻家另按刻数推进值使
  const JIA_NAME: Record<string, string> = { nian: '年家', yue: '月家', ri: '日家', shi: '时家', ke: '刻家' };
  const jia = ['nian', 'yue', 'ri', 'shi', 'ke'].includes(input.qimenJia || '') ? (input.qimenJia as string) : 'shi';
  const jiaName = JIA_NAME[jia];
  const yearGZ = lunar.getYearInGanZhi();
  const monthGZ = lunar.getMonthInGanZhi();
  const useGZ = jia === 'nian' ? yearGZ : jia === 'yue' ? monthGZ : jia === 'ri' ? dayGZ : hourGZ;
  // 刻家：一时辰八刻、每刻 15 分钟；子时 23 时起，奇数小时为时辰首小时
  const firstHour = dt.h % 2 === 1 ? dt.h : (dt.h === 0 ? 23 : dt.h - 1);
  const ke = Math.floor(dt.mi / 15) + (dt.h === firstHour ? 1 : 5);
  const jq = lunar.getPrevJieQi(true).getName();
  const jqIdx = Math.max(0, JQ.indexOf(jq));
  const yang = jqIdx <= 11;

  // 定局：拆补（按节气后天数）或符头（按日干支符头）
  const fa = input.qimenFa === 'futou' ? 'futou' : 'chaibu';
  let yuan: number;
  let futouBranch = '';
  if (fa === 'chaibu') {
    const js = lunar.getPrevJieQi(true).getSolar();
    const jqMs = Date.UTC(js.getYear(), js.getMonth() - 1, js.getDay(), js.getHour(), js.getMinute());
    const nowMs = Date.UTC(dt.y, dt.mo - 1, dt.d, dt.h, dt.mi);
    const days = Math.max(0, Math.floor((nowMs - jqMs) / 86400000));
    yuan = Math.min(2, Math.floor(days / 5));
  } else {
    const di = gzIndex(dayGZ);
    futouBranch = BRANCHES[(Math.floor(di / 5) * 5) % 12];
    yuan = '子午卯酉'.includes(futouBranch) ? 0 : '寅申巳亥'.includes(futouBranch) ? 1 : 2;
  }
  const yuanName = ['上元', '中元', '下元'][yuan];
  const faName = fa === 'chaibu' ? '拆补法' : '符头法';
  const ju = (JU[jq] || [1, 7, 4])[yuan];

  // 盘式：转盘（八宫旋转·中宫寄坤）/ 飞盘（九宫飞布·中宫不寄）
  const fei = input.qimenPan === 'fei';
  const panName = fei ? '飞盘' : '转盘';
  const panNote = fei ? '九星飞布九宫（中宫有星），八门八神飞布外八宫' : '九星八门按后天八卦环整体旋转，中宫寄坤';

  // 地盘三奇六仪（阳顺阴逆，含中宫）
  const seq = ['戊', '己', '庚', '辛', '壬', '癸', '丁', '丙', '乙'];
  const diPan: Record<number, string> = {};
  seq.forEach((g, i) => {
    const gong = numStep(ju, i, yang);
    diPan[gong] = g;
  });
  const ganGong: Record<string, number> = {};
  Object.entries(diPan).forEach(([g, gan]) => { ganGong[gan] = Number(g); });

  // 旬首与值符值使
  const hi = gzIndex(useGZ);
  const xunStart = Math.floor(hi / 10) * 10;
  const xunGan = ['戊', '己', '庚', '辛', '壬', '癸'][xunStart / 10] || '戊';
  const xunJia = `甲${BRANCHES[(xunStart) % 12]}`;
  const fuGong = ganGong[xunGan] || 1;
  const fuGongC = fuGong === 5 ? 2 : fuGong;
  const zhiFuStar = STAR[fuGong];
  const zhiShiMen = MEN[fuGongC];

  // 时干落宫（甲时用旬首遁干）
  const useGan = useGZ[0] === '甲' ? xunGan : useGZ[0];
  const hourGong = ganGong[useGan] || 1;
  const hourGongC = hourGong === 5 ? 2 : hourGong;

  // ── 天盘九星 ──
  const starAt: Record<number, string> = {};
  const tianGan: Record<number, string> = {};
  if (fei) {
    // 飞盘：值符星落时干宫，其余按洛书数序阳顺阴逆飞布（中宫有星）
    const off = yang ? ((hourGong - fuGong + 9) % 9) : ((fuGong - hourGong + 9) % 9);
    for (let q = 1; q <= 9; q++) {
      const src = numStep(q, off, !yang);
      starAt[q] = STAR[src];
      tianGan[q] = diPan[src] || '';
    }
  } else {
    // 转盘：八星按后天八卦环整体旋转，值符星落时干宫；天禽随天芮（寄坤）
    const off = circDist(fuGongC, hourGongC);
    for (const q of CIRCLE) {
      const src = circStep(q, off, false);
      starAt[q] = STAR[src] === '天禽' ? '天芮·禽' : STAR[src];
      tianGan[q] = diPan[src] || '';
    }
    // 天禽在环上取坤位，需与天芮同宫显示
    const ruiGong = CIRCLE.find((q) => starAt[q] === '天芮' || starAt[q] === '天芮·禽');
    if (ruiGong) starAt[ruiGong] = '天芮·禽';
    starAt[5] = '—';
    tianGan[5] = diPan[5] || '—';
  }

  // ── 八门 ──
  const menAt: Record<number, string> = {};
  const menStep = hi % 10 + (jia === 'ke' ? ke - 1 : 0);
  let menGong: number;
  if (fei) {
    // 飞盘：值使门落值使宫，其余按八门次序阳顺阴逆飞布外八宫
    menGong = fly8(fuGong === 5 ? 2 : fuGong, menStep, yang);
    const base = DOOR_SEQ.indexOf(zhiShiMen);
    let g = menGong;
    for (let i = 0; i < 8; i++) {
      menAt[g] = DOOR_SEQ[(((base + i) % 8) + 8) % 8];
      g = stepSkip5(g, yang ? 1 : -1);
    }
  } else {
    menGong = circStep(fuGongC, menStep, yang);
    const off = circDist(fuGongC, menGong);
    for (const q of CIRCLE) menAt[q] = MEN[circStep(q, off, false)];
  }
  menAt[5] = '—';

  // ── 八神：值符随时干宫，阳顺阴逆 ──
  const godAt: Record<number, string> = {};
  for (let i = 0; i < 8; i++) {
    const g = fei ? fly8(hourGong === 5 ? 2 : hourGong, i, yang) : circStep(hourGongC, i, yang);
    godAt[g] = GODS[i];
  }

  const rows = GRID.map((g) => [
    POS[g],
    starAt[g] || '—',
    menAt[g] || '—',
    godAt[g] || '—',
    `${tianGan[g] || '—'} / ${diPan[g] || '—'}`,
  ]);

  const facts = [
    `时间：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} ${String(dt.h).padStart(2, '0')}:${String(dt.mi).padStart(2, '0')}`,
    `节气：${jq}（${yang ? '阳遁' : '阴遁'}）　定局：${faName}　三元：${yuanName}${futouBranch ? `（符头${futouBranch}）` : ''}`,
    `局数：${yang ? '阳' : '阴'}遁 ${ju} 局`,
    `盘式：${panName}（${panNote}）`,
    `干支：${lunar.getYearInGanZhi()}年 ${lunar.getMonthInGanZhi()}月 ${dayGZ}日 ${hourGZ}时`,
    `旬首：${xunJia}（遁${xunGan}，值符原宫 ${fuGong} 宫）　值符：${zhiFuStar}　值使：${zhiShiMen}`,
    `起局：${jiaName}（以 ${useGZ} 取旬首 ${xunJia}）`,
    `${jiaName}用干 ${useGZ[0]} 落 ${hourGong} 宫${jia === 'ke' ? `（第 ${ke} 刻）` : ''}；值使门落 ${menGong} 宫`,
    '九宫（四宫在上）：',
    ...GRID.map((g) => `  ${POS[g]}：天盘${starAt[g] || '—'} 门${menAt[g] || '—'} 神${godAt[g] || '—'} 干${tianGan[g] || '—'}/${diPan[g] || '—'}`),
    ...(jia === 'shi'
      ? []
      : [`口径：${jiaName}以「${useGZ}」的旬首定值符，局数仍沿用节气三元（时家定局法）；年家/月家/日家的专门定局（如年家三元九运）另有差异，断事请以师传为准。`]),
    `说明：本盘按「${jiaName} · ${faName}定局 · ${panName}」排出。换起局、定局法或盘式结果都会不同，断事时不可混用不同派别的结论。`,
  ].join('\n');

  return {
    method: 'qimen',
    title: `${yang ? '阳' : '阴'}遁 ${ju} 局 · ${panName}`,
    subtitle: `${jiaName}${jia === 'ke' ? `第${ke}刻` : ''} · ${jq} · ${faName}${yuanName} · 值符${zhiFuStar} 值使${zhiShiMen}`,
    blocks: [
      { type: 'kv', items: [
        { k: '节气 / 遁', v: `${jq} · ${yang ? '阳遁' : '阴遁'}` },
        { k: '定局 / 局数', v: `${faName}${yuanName} · ${ju} 局` },
        { k: '起局 / 盘式', v: `${jiaName}（${useGZ}）· ${panName}` },
        { k: '四柱', v: `${dayGZ}日 ${hourGZ}时` },
        { k: '值符 / 值使', v: `${zhiFuStar} / ${zhiShiMen}` },
      ] },
      { type: 'table', title: '九宫盘（四宫在上）', head: ['宫位', '九星', '八门', '八神', '天盘/地盘'], rows },
      { type: 'grid', title: '九宫布局', cols: 3, cells: GRID.map((g) => ({
        head: POS[g],
        main: `${starAt[g] || '—'} · ${menAt[g] || '—'}`,
        sub: `${godAt[g] || '—'} · ${tianGan[g] || '—'}/${diPan[g] || '—'}`,
        accent: g === hourGong,
      })) },
    ],
    facts,
  };
}
