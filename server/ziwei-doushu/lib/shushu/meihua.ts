/**
 * 梅花易数：时间起卦 / 数字起卦，体用生克，互卦变卦。
 */
import { Solar } from 'lunar-javascript';
import { BRANCHES, GENERATES, CONTROLS, parseDT, type CalcResult, type ShushuInput } from './core';
import { hexNameOf } from './liuyao';

const XIANTIAN = ['乾', '兑', '离', '震', '巽', '坎', '艮', '坤']; // 1..8
const BITS: Record<string, number[]> = {
  乾: [1, 1, 1], 兑: [1, 1, 0], 离: [1, 0, 1], 震: [1, 0, 0],
  巽: [0, 1, 1], 坎: [0, 1, 0], 艮: [0, 0, 1], 坤: [0, 0, 0],
};
const NAME: Record<string, string> = {
  乾: '天', 兑: '泽', 离: '火', 震: '雷', 巽: '风', 坎: '水', 艮: '山', 坤: '地',
};
const ELEM: Record<string, string> = { 乾: '金', 兑: '金', 离: '火', 震: '木', 巽: '木', 坎: '水', 艮: '土', 坤: '土' };

const n2tri = (n: number) => XIANTIAN[(n - 1 + 8) % 8];
const bits2tri = (b: number[]) => Object.keys(BITS).find((k) => BITS[k].every((x, i) => x === b[i]))!;

const guaName = (upper: string, lower: string) => hexNameOf(upper, lower);

function relationText(bodyElem: string, useElem: string): { text: string; luck: string } {
  if (bodyElem === useElem) return { text: '体用比和，事多顺遂', luck: '吉' };
  if (GENERATES[useElem] === bodyElem) return { text: `用生体（${useElem}生${bodyElem}），得外力相助`, luck: '吉' };
  if (GENERATES[bodyElem] === useElem) return { text: `体生用（${bodyElem}生${useElem}），耗泄费力`, luck: '小凶' };
  if (CONTROLS[bodyElem] === useElem) return { text: `体克用（${bodyElem}克${useElem}），可成但需主动`, luck: '中吉' };
  return { text: `用克体（${useElem}克${bodyElem}），阻力较大`, luck: '凶' };
}

export function calcMeihua(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const lunar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, dt.h, dt.mi, 0).getLunar();
  const yearBranch = lunar.getYearZhi();
  const yearNum = BRANCHES.indexOf(yearBranch) + 1;
  const hourBranch = lunar.getTimeZhi();
  const hourNum = BRANCHES.indexOf(hourBranch) + 1;

  let upperN: number, lowerN: number, move: number, mode: string;
  const nums = (input.numbers || []).map(Number).filter((n) => Number.isFinite(n));
  const hasNums = nums.length >= 2 && nums[0] > 0 && nums[1] > 0;
  const qigua = ['time', 'number', 'word'].includes(input.qigua || '')
    ? (input.qigua as string)
    : hasNums ? 'number' : 'time';

  if (qigua === 'number') {
    if (!hasNums) throw new Error('数字起卦请填两个正整数（分别定上下卦）');
    upperN = nums[0] % 8 || 8;
    lowerN = nums[1] % 8 || 8;
    move = (nums[0] + nums[1]) % 6 || 6;
    mode = `数字起卦（${nums[0]} / ${nums[1]}）`;
  } else if (qigua === 'word') {
    // 字数起卦：所问语句前后两半的字数分定上下卦，总字数加时支取动爻
    const text = (input.question || '').replace(/[\s，。！？、；：""''（）《》·,.!?;:()"'\-—…]/g, '');
    const n = text.length;
    if (n < 2) throw new Error('字数起卦请在「所问之事」里写至少 2 个字');
    const a = Math.ceil(n / 2);
    const b = n - a;
    upperN = ((a - 1) % 8) + 1;
    lowerN = ((b - 1) % 8) + 1;
    move = ((n + hourNum - 1) % 6) + 1;
    mode = `字数起卦（共 ${n} 字：上卦 ${a} 字、下卦 ${b} 字，加 ${hourBranch} 时取动爻）`;
  } else {
    // 传统梅花时间起卦用农历月日（非公历）
    const lunarMonth = Math.abs(lunar.getMonth());
    const lunarDay = lunar.getDay();
    const base = yearNum + lunarMonth + lunarDay;
    upperN = base % 8 || 8;
    lowerN = (base + hourNum) % 8 || 8;
    move = (base + hourNum) % 6 || 6;
    mode = `时间起卦（${yearBranch}年 农历${lunarMonth}月${lunarDay}日 ${hourBranch}时）`;
  }

  const upper = n2tri(upperN);
  const lower = n2tri(lowerN);
  const lines = [...BITS[lower], ...BITS[upper]]; // 初→上
  const changed = lines.map((v, i) => (i === move - 1 ? 1 - v : v));

  // 动爻所在之卦为「用」，另一卦为「体」
  const bodyIsUpper = move <= 3;
  const body = bodyIsUpper ? upper : lower;
  const use = bodyIsUpper ? lower : upper;
  const rel = relationText(ELEM[body], ELEM[use]);

  const huLower = bits2tri([lines[1], lines[2], lines[3]]);
  const huUpper = bits2tri([lines[2], lines[3], lines[4]]);
  const bianLower = bits2tri(changed.slice(0, 3));
  const bianUpper = bits2tri(changed.slice(3, 6));

  const mainName = `${guaName(upper, lower)}（${upper}上${lower}下）`;
  const changedName = `${guaName(bianUpper, bianLower)}（${bianUpper}上${bianLower}下）`;
  const huName = `${guaName(huUpper, huLower)}`;

  const facts = [
    `起卦方式：${mode}`,
    `本卦：${mainName}`,
    `动爻：第 ${move} 爻（${move <= 3 ? '下卦' : '上卦'}）`,
    `体卦：${body}（${ELEM[body]}）　用卦：${use}（${ELEM[use]}）`,
    `体用关系：${rel.text}`,
    `互卦：${huName}`,
    `变卦：${changedName}`,
    `农历：${lunar.toString()} ${hourBranch}时`,
  ].join('\n');

  return {
    method: 'meihua',
    title: mainName,
    subtitle: `${mode} · ${move} 爻动 · ${rel.luck}`,
    blocks: [
      { type: 'kv', items: [
        { k: '起卦方式', v: mode },
        { k: '农历', v: `${lunar.toString()} ${hourBranch}时` },
        { k: '动爻', v: `第 ${move} 爻` },
        { k: '体用', v: `体 ${body}(${ELEM[body]}) · 用 ${use}(${ELEM[use]})` },
      ] },
      { type: 'grid', title: '卦象', cols: 3, cells: [
        { head: '本卦', main: mainName, sub: `${upper}上 ${lower}下`, accent: true },
        { head: '互卦', main: huName, sub: '中间过程' },
        { head: '变卦', main: changedName, sub: '结果走向' },
      ] },
      { type: 'lines', title: '体用生克', lines: [rel.text, `判断：${rel.luck}`] },
    ],
    facts,
  };
}
