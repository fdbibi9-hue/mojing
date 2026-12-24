/**
 * 玄空飞星（宅盘）：运盘 + 山星 + 向星
 * - 24 山定坐向；顺逆按本山三元龙阴阳（四阳干/四阳维/四阳支为阳）
 * - 起星方式：正向（以运星飞临坐向之数入中）/ 兼向替卦（按替星歌换入中之星）
 * - 到山到向、上山下水均以「当运旺星」落宫判定
 */
import type { CalcResult, ShushuInput } from './core';
import { parseDT } from './core';

/** 二十四山：宫位 + 三元龙阴阳（甲丙庚壬、乾坤艮巽、寅申巳亥为阳，其余为阴） */
export const SITTING_24: { name: string; gong: number; yang: boolean }[] = [
  { name: '壬', gong: 1, yang: true }, { name: '子', gong: 1, yang: false }, { name: '癸', gong: 1, yang: false },
  { name: '丑', gong: 8, yang: false }, { name: '艮', gong: 8, yang: true }, { name: '寅', gong: 8, yang: true },
  { name: '甲', gong: 3, yang: true }, { name: '卯', gong: 3, yang: false }, { name: '乙', gong: 3, yang: false },
  { name: '辰', gong: 4, yang: false }, { name: '巽', gong: 4, yang: true }, { name: '巳', gong: 4, yang: true },
  { name: '丙', gong: 9, yang: true }, { name: '午', gong: 9, yang: false }, { name: '丁', gong: 9, yang: false },
  { name: '未', gong: 2, yang: false }, { name: '坤', gong: 2, yang: true }, { name: '申', gong: 2, yang: true },
  { name: '庚', gong: 7, yang: true }, { name: '酉', gong: 7, yang: false }, { name: '辛', gong: 7, yang: false },
  { name: '戌', gong: 6, yang: false }, { name: '乾', gong: 6, yang: true }, { name: '亥', gong: 6, yang: true },
];

/**
 * 替星（《沈氏玄空学》替卦歌）：
 * 子癸并甲申，贪狼一路行；壬卯乙未坤，五位为巨门；
 * 乾亥辰巽巳，连戌武曲名；酉辛丑艮丙，天星说破军；寅午庚丁上，右弼四星临。
 */
const TI_STAR: Record<string, number> = {
  子: 1, 癸: 1, 甲: 1, 申: 1,
  壬: 2, 卯: 2, 乙: 2, 未: 2, 坤: 2,
  乾: 6, 亥: 6, 辰: 6, 巽: 6, 巳: 6, 戌: 6,
  酉: 7, 辛: 7, 丑: 7, 艮: 7, 丙: 7,
  寅: 9, 午: 9, 庚: 9, 丁: 9,
};

const GONG_NAME: Record<number, string> = { 1: '坎', 2: '坤', 3: '震', 4: '巽', 5: '中', 6: '乾', 7: '兑', 8: '艮', 9: '离' };
const STAR_NAME = ['一白', '二黑', '三碧', '四绿', '五黄', '六白', '七赤', '八白', '九紫'];
const DISPLAY = [4, 9, 2, 3, 5, 7, 8, 1, 6];
const DIR: Record<number, string> = { 1: '北', 2: '西南', 3: '东', 4: '东南', 5: '中', 6: '西北', 7: '西', 8: '东北', 9: '南' };

function fly(center: number, forward: boolean): Record<number, number> {
  const order = [5, 6, 7, 8, 9, 1, 2, 3, 4];
  const map: Record<number, number> = {};
  order.forEach((p, i) => {
    map[p] = forward ? ((center - 1 + i) % 9) + 1 : ((center - 1 - i + 18) % 9) + 1;
  });
  return map;
}

export function calcXuankong(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const nowY = new Date().getFullYear();
  const yun = Math.floor((nowY - 1864) / 20) % 9 + 1;

  const shanName = input.sitting || '子';
  const shanIdx = Math.max(0, SITTING_24.findIndex((s) => s.name === shanName));
  const shan = SITTING_24[shanIdx];
  const xiang = SITTING_24[(shanIdx + 12) % 24];

  const du = Number.isFinite(Number(input.xuankongDu)) ? Math.max(0, Math.min(15, Number(input.xuankongDu))) : 0;
  const jianType = du < 3 ? '正向' : du <= 7.5 ? '兼向' : '出卦';

  const yunPan = fly(yun, true);
  const useTi = input.xuankongTi === 'ti';
  const shanCenter = useTi ? TI_STAR[shan.name] : yunPan[shan.gong];
  const xiangCenter = useTi ? TI_STAR[xiang.name] : yunPan[xiang.gong];
  const shanPan = fly(shanCenter, shan.yang);
  const xiangPan = fly(xiangCenter, xiang.yang);

  const cell = (g: number) => `${yunPan[g]}/${shanPan[g]}/${xiangPan[g]}`;
  const rows = DISPLAY.map((g) => [GONG_NAME[g] + '·' + DIR[g], STAR_NAME[yunPan[g] - 1], STAR_NAME[shanPan[g] - 1], STAR_NAME[xiangPan[g] - 1]]);

  // 到山到向 / 上山下水：以「当运旺星」是否落于坐宫 / 向宫判定
  const daoShan = shanPan[shan.gong] === yun;
  const daoXiang = xiangPan[xiang.gong] === yun;
  const shangShanXiaShui = shanPan[xiang.gong] === yun && xiangPan[shan.gong] === yun;

  let ju = '格局持平，需结合形峦与流年';
  if (shangShanXiaShui) ju = '上山下水：山星到向、向星到山，旺丁旺财皆不显，宜以形峦补救';
  else if (daoShan && daoXiang) ju = '到山到向：山星归坐、向星归向，丁财两旺（仍需形峦配合）';
  else if (daoShan) ju = '山星到山：利人丁、贵人与稳定';
  else if (daoXiang) ju = '向星到向：利财运与外部机会';

  const qiXing = useTi
    ? `兼向替卦：坐山${shan.name}替${TI_STAR[shan.name]}（${STAR_NAME[TI_STAR[shan.name] - 1]}）入中、向首${xiang.name}替${TI_STAR[xiang.name]}（${STAR_NAME[TI_STAR[xiang.name] - 1]}）入中`
    : `正向起星：以运星飞临坐宫之 ${yunPan[shan.gong]}、向宫之 ${yunPan[xiang.gong]} 入中`;

  const facts = [
    `坐向：${shan.name}山${xiang.name}向（${GONG_NAME[shan.gong]}宫坐、${GONG_NAME[xiang.gong]}宫向）`,
    `元运：${nowY} 年属 ${yun} 运（${STAR_NAME[yun - 1]}入中）`,
    `坐向度数：偏 ${du}°（${jianType}${jianType === '兼向' ? '，宜用替卦' : jianType === '出卦' ? '，超出 7.5°，属出卦' : ''}）`,
    `起星：${qiXing}`,
    `山星：${STAR_NAME[shanCenter - 1]}入中，${shan.yang ? '顺飞' : '逆飞'}（坐山${shan.name}属${shan.yang ? '阳' : '阴'}）`,
    `向星：${STAR_NAME[xiangCenter - 1]}入中，${xiang.yang ? '顺飞' : '逆飞'}（向首${xiang.name}属${xiang.yang ? '阳' : '阴'}）`,
    `坐山宫（${GONG_NAME[shan.gong]}）：山星 ${shanPan[shan.gong]}、向星 ${xiangPan[shan.gong]}`,
    `向首宫（${GONG_NAME[xiang.gong]}）：山星 ${shanPan[xiang.gong]}、向星 ${xiangPan[xiang.gong]}`,
    `判定（以当运 ${yun} 星为准）：山星${daoShan ? '到山' : '未到山'}、向星${daoXiang ? '到向' : '未到向'}`,
    `格局：${ju}`,
    ...(jianType === '出卦'
      ? ['出卦提示：兼向超过 7.5° 已跨入相邻之卦，严格做法须换用交界之山重排（各家对分界有 7.5° 与「出卦用替」两说），本盘按当前坐山起星，仅作参考，务必实地罗盘复核。']
      : jianType === '兼向' && !useTi
        ? ['提示：按度数属兼向，宜在「起星方式」改用兼向替卦；当前为正向起星，可对照两盘再断。']
        : []),
    useTi
      ? '口径：替卦按《沈氏玄空学》替星歌换入中之星，顺逆仍按本山三元龙阴阳；另有「顺逆从替星」之说，断事请以师传为准。'
      : '口径：正向起星。若坐向兼左兼右（约 3°–7.5°），应改用替卦，可在「起星方式」切换。',
    '九宫（运星/山星/向星，四宫在上）：',
    ...DISPLAY.map((g) => `  ${GONG_NAME[g]}·${DIR[g]}：${cell(g)}`),
  ].join('\n');

  return {
    method: 'xuankong',
    title: `${shan.name}山${xiang.name}向 · ${yun}运${useTi ? ' · 替卦' : ''}`,
    subtitle: `${nowY} 年 ${STAR_NAME[yun - 1]}入中 · ${useTi ? '兼向替卦' : '正向起星'} · ${ju.slice(0, 10)}`,
    blocks: [
      { type: 'kv', items: [
        { k: '坐向', v: `${shan.name}山${xiang.name}向` },
        { k: '元运', v: `${yun} 运（${STAR_NAME[yun - 1]}入中）` },
        { k: '起星', v: useTi ? '兼向替卦' : '正向起星' },
        { k: '山星入中', v: `${STAR_NAME[shanCenter - 1]} · ${shan.yang ? '顺飞' : '逆飞'}` },
        { k: '向星入中', v: `${STAR_NAME[xiangCenter - 1]} · ${xiang.yang ? '顺飞' : '逆飞'}` },
        { k: '格局', v: ju.split('：')[0] },
      ] },
      { type: 'table', title: '九宫飞星（运 / 山 / 向）', head: ['宫位', '运星', '山星', '向星'], rows },
      { type: 'grid', title: '九宫布局', cols: 3, cells: DISPLAY.map((g) => ({
        head: `${GONG_NAME[g]}·${DIR[g]}`,
        main: `${yunPan[g]} / ${shanPan[g]} / ${xiangPan[g]}`,
        sub: '运/山/向',
        accent: g === 5,
      })) },
      { type: 'lines', title: '格局判断', lines: [ju, `起星：${qiXing}`] },
    ],
    facts,
  };
}
