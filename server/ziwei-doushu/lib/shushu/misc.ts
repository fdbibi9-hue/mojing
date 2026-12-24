/**
 * 小六壬 / 黄历择日 / 五运六气 / 八宅·流年飞星
 */
import { Solar } from 'lunar-javascript';
import { BRANCHES, parseDT, type CalcResult, type ShushuInput } from './core';

// ── 小六壬 ────────────────────────────────────────────────
const XLR = [
  { name: '大安', luck: '吉', desc: '安稳守成，宜静不宜动，事情多按原样发展' },
  { name: '留连', luck: '小凶', desc: '拖延反复，事难速成，宜等待时机' },
  { name: '速喜', luck: '吉', desc: '喜讯将至，行动快则得，宜主动' },
  { name: '赤口', luck: '凶', desc: '口舌争执，宜慎言，防合同与误会' },
  { name: '小吉', luck: '吉', desc: '小有收获，合作顺遂，宜谋不宜急' },
  { name: '空亡', luck: '凶', desc: '落空无着，宜退守，防竹篮打水' },
];

export function calcXiaoliuren(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const lunar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, dt.h, dt.mi, 0).getLunar();
  const hourBranch = lunar.getTimeZhi();
  const hourNum = BRANCHES.indexOf(hourBranch) + 1;

  const mIdx = (dt.mo - 1) % 6;
  const dIdx = (mIdx + dt.d - 1) % 6;
  const hIdx = (dIdx + hourNum - 1) % 6;
  const p = XLR[hIdx];

  const facts = [
    `占测时间：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} ${String(dt.h).padStart(2, '0')}:${String(dt.mi).padStart(2, '0')}（${hourBranch}时）`,
    `掌诀：月落${XLR[mIdx].name} → 日落${XLR[dIdx].name} → 时落${p.name}`,
    `断语：${p.name}（${p.luck}）—— ${p.desc}`,
  ].join('\n');

  return {
    method: 'xiaoliuren',
    title: `${p.name}（${p.luck}）`,
    subtitle: `${dt.mo}月${dt.d}日 ${hourBranch}时`,
    blocks: [
      { type: 'grid', title: '三传落宫', cols: 3, cells: [
        { head: '月', main: XLR[mIdx].name, sub: XLR[mIdx].luck },
        { head: '日', main: XLR[dIdx].name, sub: XLR[dIdx].luck },
        { head: '时（结果）', main: p.name, sub: p.luck, accent: true },
      ] },
      { type: 'lines', title: '断语', lines: [p.desc] },
    ],
    facts,
  };
}

// ── 黄历 ──────────────────────────────────────────────────
export function calcHuangli(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const solar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, 12, 0, 0);
  const lunar = solar.getLunar();

  // ── 择日模式：按「宜」事项向后扫描 ──
  if (input.xuanriItem && (input.xuanriDays || 0) > 0) {
    const item = input.xuanriItem;
    const span = Math.min(120, Math.max(1, Math.floor(input.xuanriDays || 30)));
    const rows: string[][] = [];
    for (let i = 1; i <= span && rows.length < 12; i++) {
      const d = new Date(dt.y, dt.mo - 1, dt.d + i, 12);
      const s2 = Solar.fromDate(d);
      const l2 = s2.getLunar();
      const yi2: string[] = l2.getDayYi();
      const ji2: string[] = l2.getDayJi();
      if (!yi2.includes(item) || ji2.includes(item)) continue;
      rows.push([
        `${s2.getYear()}-${String(s2.getMonth()).padStart(2, '0')}-${String(s2.getDay()).padStart(2, '0')}`,
        `农历${l2.getMonth() < 0 ? '闰' : ''}${Math.abs(l2.getMonth())}月${l2.getDay()}`,
        `${l2.getDayInGanZhi()}`,
        `${l2.getZhiXing()}日 · ${l2.getXiu()}宿`,
        `${l2.getDayChongDesc()} · 煞${l2.getDaySha()}`,
        yi2.slice(0, 5).join('、'),
      ]);
    }
    const factX = [
      `择日：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} 起向后 ${span} 天`,
      `事项：宜「${item}」且忌不含该事项`,
      `命中：${rows.length} 天（最多列 12 天）`,
      '择日说明：同一天不同时辰吉凶有别，定下日期后请回到「当日黄历」模式查该日十二时辰；冲煞日避开当事人生肖。',
      ...(rows.length ? ['命中日期：'] : ['说明：该范围内没有「宜」含此事项的日子，可扩大天数或换事项。']),
      ...rows.map((r) => `  ${r[0]}（${r[1]}，${r[2]}，${r[3]}，${r[4]}）宜:${r[5]}`),
    ].join('\n');
    return {
      method: 'huangli',
      title: `择日 · 宜「${item}」`,
      subtitle: `${rows.length} 天命中（扫描 ${span} 天）`,
      blocks: [
        { type: 'kv', items: [
          { k: '事项', v: `宜「${item}」` },
          { k: '范围', v: `起 ${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} 后 ${span} 天` },
          { k: '命中', v: `${rows.length} 天` },
        ] },
        { type: 'table', title: '可用日期（点击日期后用当日模式查时辰）', head: ['公历', '农历', '日柱', '建除 / 28宿', '冲煞', '宜（前5）'], rows },
      ],
      facts: factX,
    };
  }

  const yi = lunar.getDayYi();
  const ji = lunar.getDayJi();
  const seen = new Set<string>();
  const times = lunar.getTimes().filter((t) => (seen.has(t.getZhi()) ? false : (seen.add(t.getZhi()), true))).slice(0, 12);
  const rows = times.map((t) => [
    `${t.getZhi()}时`,
    `${t.getMinHm()}-${t.getMaxHm()}`,
    t.getTianShen(),
    t.getTianShenLuck(),
    (t.getYi() || []).slice(0, 3).join('、') || '—',
    (t.getJi() || []).slice(0, 3).join('、') || '—',
  ]);

  const facts = [
    `公历：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')}`,
    `农历：${lunar.toString()}　生肖：${lunar.getYearShengXiao()}`,
    `干支：${lunar.getYearInGanZhi()}年 ${lunar.getMonthInGanZhi()}月 ${lunar.getDayInGanZhi()}日`,
    `建除十二神：${lunar.getZhiXing()}　二十八宿：${lunar.getXiu()}（${lunar.getXiuLuck()}）`,
    `冲煞：${lunar.getDayChongDesc()}　煞${lunar.getDaySha()}`,
    `宜：${yi.join('、')}`,
    `忌：${ji.join('、')}`,
    '十二时辰：',
    ...rows.map((r) => `  ${r[0]} ${r[1]} ${r[2]} ${r[3]} 宜:${r[4]} 忌:${r[5]}`),
  ].join('\n');

  return {
    method: 'huangli',
    title: `${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} 黄历`,
    subtitle: `${lunar.getYearInGanZhi()}年 ${lunar.getMonthInGanZhi()}月 ${lunar.getDayInGanZhi()}日 · ${lunar.getZhiXing()}日 · ${lunar.getXiu()}宿`,
    blocks: [
      { type: 'kv', items: [
        { k: '农历', v: `${lunar.toString()}（属${lunar.getYearShengXiao()}）` },
        { k: '干支', v: `${lunar.getYearInGanZhi()} ${lunar.getMonthInGanZhi()} ${lunar.getDayInGanZhi()}` },
        { k: '建除 / 28宿', v: `${lunar.getZhiXing()}日 / ${lunar.getXiu()}宿（${lunar.getXiuLuck()}）` },
        { k: '冲煞', v: `${lunar.getDayChongDesc()} · 煞${lunar.getDaySha()}` },
      ] },
      { type: 'chips', title: '宜', items: yi },
      { type: 'chips', title: '忌', items: ji },
      { type: 'table', title: '十二时辰吉凶', head: ['时辰', '时间', '天神', '吉凶', '宜', '忌'], rows },
    ],
    facts,
  };
}

// ── 五运六气 ──────────────────────────────────────────────
const YUN_OF_STEM: Record<string, string> = { 甲: '土', 己: '土', 乙: '金', 庚: '金', 丙: '水', 辛: '水', 丁: '木', 壬: '木', 戊: '火', 癸: '火' };
const SITIAN: Record<string, string> = {
  子: '少阴君火', 午: '少阴君火', 丑: '太阴湿土', 未: '太阴湿土', 寅: '少阳相火', 申: '少阳相火',
  卯: '阳明燥金', 酉: '阳明燥金', 辰: '太阳寒水', 戌: '太阳寒水', 巳: '厥阴风木', 亥: '厥阴风木',
};
const ZAIQUAN: Record<string, string> = {
  少阴君火: '阳明燥金', 太阴湿土: '太阳寒水', 少阳相火: '厥阴风木',
  阳明燥金: '少阴君火', 太阳寒水: '太阴湿土', 厥阴风木: '少阳相火',
};
const ZHUQI = [
  { name: '厥阴风木', from: [1, 20], to: [3, 20] },
  { name: '少阴君火', from: [3, 21], to: [5, 20] },
  { name: '少阳相火', from: [5, 21], to: [7, 22] },
  { name: '太阴湿土', from: [7, 23], to: [9, 22] },
  { name: '阳明燥金', from: [9, 23], to: [11, 21] },
  { name: '太阳寒水', from: [11, 22], to: [1, 19] },
];
const KEQI_ORDER = ['厥阴风木', '少阴君火', '太阴湿土', '少阳相火', '阳明燥金', '太阳寒水'];

export function calcWuyun(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const lunar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, 12, 0, 0).getLunar();
  const yearGZ = lunar.getYearInGanZhi();
  const gan = yearGZ[0], zhi = yearGZ[1];
  const yun = YUN_OF_STEM[gan];
  const taiguo = ['甲', '丙', '戊', '庚', '壬'].includes(gan) ? '太过' : '不及';
  const sitian = SITIAN[zhi];
  const zaiquan = ZAIQUAN[sitian];

  const idx = KEQI_ORDER.indexOf(sitian);
  const keqi = Array.from({ length: 6 }, (_, i) => KEQI_ORDER[(idx - 2 + i + 6) % 6]);
  const step = (() => {
    const md = dt.mo * 100 + dt.d;
    for (let i = 0; i < 6; i++) {
      const s = ZHUQI[i];
      const a = s.from[0] * 100 + s.from[1], b = s.to[0] * 100 + s.to[1];
      if (a <= b ? md >= a && md <= b : md >= a || md <= b) return i;
    }
    return 0;
  })();

  const rows = ZHUQI.map((z, i) => [`${i + 1} 之气`, z.name, keqi[i], i === step ? '←当前' : '']);

  const facts = [
    `年份：${dt.y}（${yearGZ}年）`,
    `中运：${gan}${yun}，${taiguo}`,
    `司天：${sitian}　在泉：${zaiquan}`,
    `当前时段：第 ${step + 1} 气，主气 ${ZHUQI[step].name}，客气 ${keqi[step]}`,
    '六步主客气：',
    ...rows.map((r) => `  ${r[0]} 主气:${r[1]} 客气:${r[2]} ${r[3]}`),
  ].join('\n');

  return {
    method: 'wuyun',
    title: `${yearGZ}年 · ${yun}运${taiguo}`,
    subtitle: `司天 ${sitian} · 在泉 ${zaiquan}`,
    blocks: [
      { type: 'kv', items: [
        { k: '中运', v: `${gan}${yun}，${taiguo}` },
        { k: '司天', v: sitian },
        { k: '在泉', v: zaiquan },
        { k: '当前', v: `第 ${step + 1} 气 · ${ZHUQI[step].name} / ${keqi[step]}` },
      ] },
      { type: 'table', title: '六步主客气', head: ['步', '主气', '客气', ''], rows },
    ],
    facts,
  };
}

// ── 八宅 + 流年飞星 ────────────────────────────────────────
const MING_GUA: Record<number, string> = { 1: '坎', 2: '坤', 3: '震', 4: '巽', 5: '中', 6: '乾', 7: '兑', 8: '艮', 9: '离' };
const BAZHAI: Record<string, { ji: [string, string][]; xiong: [string, string][] }> = {
  坎: { ji: [['生气', '东南'], ['天医', '东'], ['延年', '南'], ['伏位', '北']], xiong: [['祸害', '西'], ['六煞', '西北'], ['五鬼', '东北'], ['绝命', '西南']] },
  坤: { ji: [['生气', '东北'], ['天医', '西'], ['延年', '西北'], ['伏位', '西南']], xiong: [['祸害', '东'], ['六煞', '北'], ['五鬼', '东南'], ['绝命', '南']] },
  震: { ji: [['生气', '南'], ['天医', '北'], ['延年', '东南'], ['伏位', '东']], xiong: [['祸害', '西南'], ['六煞', '东北'], ['五鬼', '西北'], ['绝命', '西']] },
  巽: { ji: [['生气', '北'], ['天医', '南'], ['延年', '东'], ['伏位', '东南']], xiong: [['祸害', '西北'], ['六煞', '西'], ['五鬼', '西南'], ['绝命', '东北']] },
  乾: { ji: [['生气', '西'], ['天医', '东北'], ['延年', '西南'], ['伏位', '西北']], xiong: [['祸害', '东'], ['六煞', '北'], ['五鬼', '东南'], ['绝命', '南']] },
  兑: { ji: [['生气', '西北'], ['天医', '西南'], ['延年', '东北'], ['伏位', '西']], xiong: [['祸害', '北'], ['六煞', '东'], ['五鬼', '南'], ['绝命', '东南']] },
  艮: { ji: [['生气', '西南'], ['天医', '西北'], ['延年', '西'], ['伏位', '东北']], xiong: [['祸害', '南'], ['六煞', '东南'], ['五鬼', '东'], ['绝命', '北']] },
  离: { ji: [['生气', '东'], ['天医', '东南'], ['延年', '北'], ['伏位', '南']], xiong: [['祸害', '东北'], ['六煞', '西南'], ['五鬼', '西'], ['绝命', '西北']] },
};
const LUOSHU_POS = ['东南', '南', '西南', '东', '中', '西', '东北', '北', '西北'];

export function calcBazhai(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const lunar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, 12, 0, 0).getLunar();
  const y = lunar.getYear();
  const yy = ((y % 100) + 100) % 100;
  const male = input.gender !== 'female';
  let r = male ? (100 - yy) % 9 : (yy - 4) % 9;
  if (r === 0) r = 9;
  let gua = MING_GUA[r];
  if (gua === '中') gua = male ? '坤' : '艮';

  const east = ['坎', '离', '震', '巽'].includes(gua);
  const bz = BAZHAI[gua];

  const nowY = new Date().getFullYear();
  const yearStar = ((11 - (nowY % 9)) % 9) || 9;
  const fly = (center: number) => {
    const order = [5, 6, 7, 8, 9, 1, 2, 3, 4]; // 中→乾→兑→艮→离→坎→坤→震→巽
    const map: Record<number, number> = {};
    for (let i = 0; i < 9; i++) map[order[i]] = ((center - 1 + i) % 9) + 1;
    // 展示顺序：巽(4) 离(9) 坤(2) / 震(3) 中(5) 兑(7) / 艮(8) 坎(1) 乾(6)
    const cells = [4, 9, 2, 3, 5, 7, 8, 1, 6].map((g) => map[g]);
    return cells;
  };
  const stars = fly(yearStar);
  const starNames = ['一白', '二黑', '三碧', '四绿', '五黄', '六白', '七赤', '八白', '九紫'];

  const facts = [
    `出生：${y} 年（农历），${male ? '男' : '女'}`,
    `命卦：${gua}（${east ? '东四命' : '西四命'}）`,
    `四吉：${bz.ji.map(([k, v]) => `${k}${v}`).join('、')}`,
    `四凶：${bz.xiong.map(([k, v]) => `${k}${v}`).join('、')}`,
    `流年：${nowY} 年 ${starNames[yearStar - 1]}入中`,
    `九宫飞星：${['东南', '南', '西南', '东', '中', '西', '东北', '北', '西北'].map((p, i) => `${p}${starNames[stars[i] - 1]}`).join('，')}`,
  ].join('\n');

  return {
    method: 'bazhai',
    title: `${gua}命 · ${east ? '东四命' : '西四命'}`,
    subtitle: `${y} 年生 · 流年 ${nowY} 年 ${starNames[yearStar - 1]}入中`,
    blocks: [
      { type: 'kv', items: [
        { k: '命卦', v: `${gua}（${east ? '东四命' : '西四命'}）` },
        { k: '四吉方', v: bz.ji.map(([k, v]) => `${k}·${v}`).join('　') },
        { k: '四凶方', v: bz.xiong.map(([k, v]) => `${k}·${v}`).join('　') },
        { k: '流年', v: `${nowY} 年 ${starNames[yearStar - 1]}入中` },
      ] },
      { type: 'grid', title: `流年九宫飞星（${nowY}）`, cols: 3, cells: LUOSHU_POS.map((p, i) => ({
        head: p, main: starNames[stars[i] - 1], sub: stars[i] === 5 ? '五黄宜静' : '', accent: p === '中',
      })) },
    ],
    facts,
  };
}
