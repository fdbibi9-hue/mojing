/**
 * 合盘 · 本地规则解读。
 * 输入两张 ZiweiChart，输出「双盘结构对照卡」：命宫主星/性格底色/结构互补观察/相处风格。
 * 文案口径：性格与相处风格描述；不做姻缘吉凶、不预测关系结果。
 */
import type { ZiweiChart } from '@/lib/ziwei/types';
import type { LocalCard } from './cards';
import { localZiweiCards } from './ziwei';

function brief(chart: ZiweiChart) {
  const ming = chart.palaces?.find(p => p.isMingGong) || chart.palaces?.[0];
  const fu = chart.palaces?.find(p => p.name.includes('夫妻'));
  const majors = (p?: typeof ming) => (p?.stars || []).filter(s => s.type === 'major').map(s => s.name);
  return {
    branch: ming ? ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'][ming.branch] : '?',
    stars: majors(ming) || [],
    borrowed: ming?.borrowedStars || [],
    fuStars: majors(fu) || [],
    ju: chart.wuxingJuName,
    mingZhu: chart.mingZhu,
    shenZhu: chart.shenZhu,
  };
}

export function localHemingCards(chartA: ZiweiChart, chartB: ZiweiChart, labelA = '甲方', labelB = '乙方'): LocalCard[] {
  const a = brief(chartA);
  const b = brief(chartB);

  // ① 结构对照表
  const rows: [string, string, string][] = [
    ['命宫', `${a.branch}宫 ${a.stars.join('、') || '空宫'}`, `${b.branch}宫 ${b.stars.join('、') || '空宫'}`],
    ['五行局', a.ju || '—', b.ju || '—'],
    ['命主/身主', `${a.mingZhu || '—'} / ${a.shenZhu || '—'}`, `${b.mingZhu || '—'} / ${b.shenZhu || '—'}`],
    ['夫妻宫', a.fuStars.join('、') || '空宫', b.fuStars.join('、') || '空宫'],
  ];

  const cards: LocalCard[] = [];
  cards.push({
    title: '双盘结构对照',
    lines: [
      ...rows.map(([k, va, vb]) => `${k}：${labelA} ${va} ｜ ${labelB} ${vb}`),
      '以上为两张盘的结构性事实——合盘分析的全部依据都在这张表里。',
    ],
  });

  // ② 性格底色对照（复用紫微引擎的性格卡）
  for (const [chart, label] of [[chartA, labelA], [chartB, labelB]] as [ZiweiChart, string][]) {
    const personal = localZiweiCards(chart);
    const persona = personal.find(c => c.title === '性格底色');
    if (persona) cards.push({ title: `${label}性格底色`, lines: persona.lines });
  }

  // ③ 结构互补观察（中性组合描述，无吉凶）
  const aType = a.stars.some(x => ['七杀', '破军', '贪狼', '廉贞'].includes(x)) ? '开创变动型'
    : a.stars.some(x => ['天府', '天相', '太阴'].includes(x)) ? '稳健守成型' : '均衡型';
  const bType = b.stars.some(x => ['七杀', '破军', '贪狼', '廉贞'].includes(x)) ? '开创变动型'
    : b.stars.some(x => ['天府', '天相', '太阴'].includes(x)) ? '稳健守成型' : '均衡型';
  const combi = aType === bType
    ? `双方都是${aType}——节奏同频，做同类型决策容易达成一致；也意味着同时想变/同时想稳时，缺一个踩刹车的人。`
    : `一方${aType}、一方${bType}——天然互补：一个出方案、一个看落地；需要在节奏上多对齐，避免一个嫌慢一个嫌快。`;
  cards.push({
    title: '结构互补观察',
    lines: [
      `${labelA}${aType}（命宫${a.stars.join('、') || '空宫借星'}）＋${labelB}${bType}（命宫${b.stars.join('、') || '空宫借星'}）`,
      combi,
      '结构组合只描述风格差异，不预示关系走向。',
    ],
  });

  // ④ 相处风格（双方夫妻宫中性释义）
  const lines: string[] = [];
  if (a.fuStars.length) lines.push(`${labelA}的夫妻宫${a.fuStars.join('、')}：这是${labelA}在亲密关系中的舒适相处方式。`);
  if (b.fuStars.length) lines.push(`${labelB}的夫妻宫${b.fuStars.join('、')}：这是${labelB}在亲密关系中的舒适相处方式。`);
  if (a.fuStars.length && b.fuStars.length) lines.push('两边夫妻宫的风格差异，就是日常相处里最常出现的「频道差」——认识它比评判它更有用。');
  if (lines.length) cards.push({ title: '相处风格对照', lines });

  return cards;
}
