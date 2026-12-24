/**
 * 把八字命盘事实序列化成给模型的「事实层」文本。
 * 只陈述已计算出的字段，不做任何推断。
 */
import type { BaziChart } from './calc';

export function baziToPromptText(chart: BaziChart): string {
  const p = chart.pillars;
  const lines: string[] = [];

  lines.push('【出生信息】');
  lines.push(`公历钟表时间：${chart.usedTime.clockTime}（${chart.input.gender === 'male' ? '男' : '女'}，${chart.input.cityLabel}）`);
  lines.push(`排盘用真太阳时：${chart.usedTime.solarTime}（${chart.usedTime.note}）`);
  lines.push(`农历：${chart.lunarText}，生肖：${chart.shengXiao}`);
  lines.push('');

  lines.push('【四柱】');
  lines.push('       年柱      月柱      日柱      时柱');
  lines.push(`天干   ${p.map((x) => `${x.gan}(${x.ganElement}${x.ganYinYang})`).join('   ')}`);
  lines.push(`地支   ${p.map((x) => `${x.zhi}(${x.zhiElement})`).join('   ')}`);
  lines.push(`十神   ${p.map((x) => x.shiShenGan).join('   ')}`);
  lines.push(`藏干   ${p.map((x) => x.hideGan.map((g, i) => `${g}${x.hideGanShiShen[i] ? `(${x.hideGanShiShen[i]})` : ''}`).join('/')).join('   ')}`);
  lines.push(`纳音   ${p.map((x) => x.naYin).join('   ')}`);
  lines.push(`空亡   ${p.map((x) => `${x.label}:${x.xunKong}`).join('   ')}`);
  lines.push('');

  lines.push('【日主与五行】');
  lines.push(`日主：${chart.dayMaster.gan}${chart.dayMaster.element}（${chart.dayMaster.yinYang}），旺衰量化：${chart.dayMaster.strengthScore}%（${chart.dayMaster.level}）`);
  lines.push(`五行权重：${Object.entries(chart.wuXing.weights).map(([k, v]) => `${k}${v}`).join('，')}`);
  lines.push(`五行占比：${Object.entries(chart.wuXing.percent).map(([k, v]) => `${k}${v}%`).join('，')}`);
  lines.push(`缺/极弱：${chart.wuXing.missing.length ? chart.wuXing.missing.join('、') : '无'}；最旺：${chart.wuXing.strongest}，最弱：${chart.wuXing.weakest}`);
  lines.push(`旺衰依据：${chart.dayMaster.reasons.join('；')}`);
  lines.push('');

  if (chart.relations.length) {
    lines.push('【地支刑冲合害】');
    for (const r of chart.relations) lines.push(`- ${r.detail}`);
    lines.push('');
  }

  if (chart.shenSha.length) {
    lines.push('【神煞】');
    for (const s of chart.shenSha) lines.push(`- ${s.name}（${s.pillars.join('、')}）：${s.note}`);
    lines.push('');
  }

  lines.push('【大运】');
  lines.push(`起运：${chart.luck.startDate}，约 ${chart.luck.startAge} 岁起运，${chart.luck.forward ? '顺行' : '逆行'}；当前大运：${chart.luck.currentDaYun || '未进入大运'}`);
  for (const d of chart.luck.daYun) {
    lines.push(`- ${d.ganZhi}（${d.startAge}-${d.endAge} 岁，${d.startYear}-${d.endYear}）${d.shiShen}${d.current ? ' ←当前' : ''}`);
  }
  lines.push('');

  lines.push('【未来十年流年】');
  for (const l of chart.luck.liuNian) lines.push(`- ${l.year} ${l.ganZhi}（${l.shiShen}，虚岁 ${l.age}）`);
  lines.push('');

  lines.push('【其他】');
  lines.push(`胎元：${chart.extra.taiYuan}；命宫：${chart.extra.mingGong}；身宫：${chart.extra.shenGong}`);

  return lines.join('\n');
}
