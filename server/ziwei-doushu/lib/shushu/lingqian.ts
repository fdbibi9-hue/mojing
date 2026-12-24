/**
 * 灵签：五套签谱自由选择
 * 观音 100 / 关帝 100 / 黄大仙 99 / 三山国王 41 / 三山国王 61（潮汕）
 * 可自报签号，也可由种子随机抽取；签诗为传统民俗文本。
 */
import { GUANYIN_QIAN } from './lingqian-guanyin';
import { LIST as GUANDI_QIAN } from './lingqian-guandi';
import { LIST as HDX_QIAN } from './lingqian-hdx';
import { SSGW_QIAN } from './lingqian-data';
import { SSGW61 } from './lingqian-ssgw61';
import type { CalcResult, ShushuInput } from './core';

type Q = { no: number; level: string; gong: string; title: string; poem: string[] };

const SYSTEMS: Record<string, { label: string; total: number; list: Q[] }> = {
  guanyin: { label: '观音灵签', total: GUANYIN_QIAN.length, list: GUANYIN_QIAN as Q[] },
  guandi: { label: '关帝灵签', total: GUANDI_QIAN.length, list: GUANDI_QIAN as Q[] },
  hdx: { label: '黄大仙灵签', total: HDX_QIAN.length, list: HDX_QIAN as Q[] },
  ssgw: { label: '三山国王灵签', total: SSGW_QIAN.length, list: SSGW_QIAN as unknown as Q[] },
  ssgw61: { label: '三山国王灵签（潮汕61签）', total: SSGW61.length,
    list: SSGW61.map((x) => ({ no: x.no, level: x.grade, gong: '', title: x.title, poem: x.poem })) as unknown as Q[] },
};

export const LINGQIAN_XI = Object.keys(SYSTEMS);

export function calcLingqian(input: ShushuInput): CalcResult {
  const key = ['guanyin', 'guandi', 'hdx', 'ssgw', 'ssgw61'].includes(input.lingqianXi || '') ? (input.lingqianXi as string) : 'guanyin';
  const sys = SYSTEMS[key];
  const n = Number(input.numbers?.[0]);
  const seed = input.seed || Date.now();
  const no = Number.isFinite(n) && n >= 1 && n <= sys.total ? Math.floor(n) : (Math.abs(seed) % sys.total) + 1;
  const q = sys.list.find((x) => x.no === no) || sys.list[0];
  const hasGong = !!q.gong;

  const versionNote: Record<string, string[]> = {
    guanyin: ['民间所说的「92 签」并非独立签谱，92 只是 100 支体系中的第 92 支（本谱为「蔡卿报恩」）。'],
    guandi: ['本谱为泉州关帝灵签体系，签等含「大吉 / 上吉 / 中吉 / 中平 / 下平 / 下」等。'],
    hdx: ['本谱 99 签（数据源未收录第 100 签）；黄大仙签等含「上上 / 中吉 / 中平 / 下下」等。'],
    ssgw: ['本谱为三山国王 41 签系（陆丰一带通行）；签号在不同庙宇可能相差一位。'],
    ssgw61: ['本谱为三山国王「潮汕 61 签」系，与 41 签系签号、签诗均不通用；第 61 签为尾签「四季添油」。签诗由庙签图片经视觉辨识转文字，个别字以庙方签纸为准。'],
  };

  const facts = [
    `签系：${sys.label}（共 ${sys.total} 支）`,
    `签号：第 ${q.no} 签${q.level ? `（${q.level}）` : ''}${hasGong ? ` · ${q.gong}` : ''}`,
    `签题：${q.title}`,
    '签诗：',
    ...q.poem.map((l) => `  ${l}`),
    ...versionNote[key],
    '解读要求：以四句签诗为核心，结合签题典故与所问事项逐句取象；签等只作参考，不作决定论断言。',
  ].join('\n');

  const kv = [
    { k: '签系', v: `${sys.label} ${sys.total} 支` },
    { k: '签号', v: `第 ${q.no} 签` },
    ...(q.level ? [{ k: '签等', v: q.level }] : []),
    ...(hasGong ? [{ k: '宫位', v: q.gong }] : []),
    { k: '签题', v: q.title },
    { k: '取签', v: Number.isFinite(n) && n >= 1 && n <= sys.total ? '自报签号' : '随机抽取' },
  ];

  return {
    method: 'lingqian',
    title: `第 ${q.no} 签 · ${q.title}`,
    subtitle: `${sys.label} · ${q.level || ''}${hasGong ? ` · ${q.gong}` : ''}`.replace(/^ · /, ''),
    blocks: [
      { type: 'kv', items: kv },
      { type: 'lines', title: '签诗', lines: q.poem },
      { type: 'lines', title: '取象提示', lines: [
        `签题「${q.title}」是这支签的典故，先看典故讲的处境，再对照你所问之事。`,
        '吉签不保证必成，凶签也不等于必败；签只描述态势与着力点。',
        '想更准，可在「所问之事」里写清楚具体情境（时间、对象、你已做的选择）。',
      ] },
    ],
    facts,
  };
}
