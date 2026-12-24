import type { ZiweiChart } from '../ziwei/types';
import { buildFlowBrief } from './chart-flow';

const BRANCH = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
const STEM = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
const LUNAR_MONTH = ['正', '二', '三', '四', '五', '六', '七', '八', '九', '十', '冬', '腊'];
const LUNAR_DAY_TENS = ['初', '十', '廿', '三'];

/** 农历日名：初一…三十，与命盘展示层口径一致 */
function lunarDayName(day: number): string {
  if (day < 1 || day > 30) return `${day}`;
  if (day === 10) return '初十';
  if (day === 20) return '二十';
  if (day === 30) return '三十';
  const tens = Math.floor(day / 10);
  const ones = day % 10;
  return `${LUNAR_DAY_TENS[tens]}${ones === 0 ? '' : ['一', '二', '三', '四', '五', '六', '七', '八', '九'][ones - 1]}`;
}

/**
 * 把排盘结果序列化成给大模型的稳定文本。
 *
 * 设计约束：
 * - 只输出引擎已经算出来的事实，不做任何推断，避免模型把「没给的信息」当成已知。
 * - 大限序号统一用 1 基（第 N 限），并在括号里保留起讫虚岁，避免 0 基/1 基歧义。
 * - 空宫、借星、自化这些倪师体系的关键判定必须显式写出，否则模型会按「无主星」草率结论。
 */
export function chartToPromptText(chart: ZiweiChart, now: Date = new Date()): string {
  const b = chart.birthInfo;
  const li = chart.lunarInfo;
  const hourBranch = BRANCH[b.hour] ?? '?';

  const yearGZ = `${STEM[li.yearStem]}${BRANCH[li.yearBranch]}`;
  const monthName = `${li.isLeapMonth || li.lunarMonth < 0 ? '闰' : ''}${LUNAR_MONTH[Math.abs(li.lunarMonth) - 1] ?? '?'}月`;

  const head: string[] = [
    '【命盘事实（由本地排盘引擎生成，请勿质疑其正确性，只在其范围内推理）】',
    `公历：${b.year}-${String(b.month).padStart(2, '0')}-${String(b.day).padStart(2, '0')} ${hourBranch}时`,
    `农历：${yearGZ}年${monthName}${lunarDayName(li.lunarDay)}${hourBranch}时`,
    `性别：${b.gender === 'male' ? '男' : '女'}${chart.yinYangGender ? `（${chart.yinYangGender}）` : ''}`,
    `五行局：${chart.wuxingJuName}`,
    `命宫在${BRANCH[chart.mingGongBranch]}，身宫在${BRANCH[chart.shenGongBranch]}`,
    `命主${chart.mingZhu ?? '未定'}，身主${chart.shenZhu ?? '未定'}`,
    `生年干：${STEM[li.yearStem]}（生年四化即由此干推出，落在下文各宫的星曜上）`,
  ];

  if (li.fourPillars?.length) {
    head.push(`节气四柱：${li.fourPillars.join(' ')}（八字口径以立春换年）`);
  }

  const palaceLines = chart.palaces.map((p) => {
    const major = p.stars.filter((s) => s.type === 'major');
    const sha = p.stars.filter((s) => s.type === 'sha');
    const minor = p.stars.filter((s) => s.type === 'minor' || s.type === 'lucky');

    const fmt = (list: typeof p.stars) =>
      list
        .map((s) => {
          const bright = s.brightnessRaw ? `(${s.brightnessRaw})` : '';
          const hua = s.siHua ? `化${s.siHua}` : '';
          return `${s.name}${bright}${hua}`;
        })
        .join('、') || '无';

    const tags = [
      p.isMingGong ? '命宫' : '',
      p.isShenGong ? '身宫' : '',
      p.isEmpty ? `空宫（借${p.borrowedFromName ?? '对宫'}${(p.borrowedStars ?? []).join('、')}）` : '',
      p.isCurrentDaXian ? '当前大限所在宫' : '',
    ]
      .filter(Boolean)
      .join('/');

    const self = p.selfSihua?.length
      ? `；宫干自化：${p.selfSihua.map((m) => `${m.starName}化${m.siHua}`).join('、')}`
      : '';

    const dx = p.daXianAge ? `；本宫大限 ${p.daXianAge[0]}-${p.daXianAge[1]} 虚岁` : '';

    return [
      `${STEM[p.stem]}${BRANCH[p.branch]} ${p.name}${tags ? `【${tags}】` : ''}`,
      `主星：${fmt(major)}`,
      `煞星：${fmt(sha)}`,
      `辅星杂曜：${fmt(minor)}${self}${dx}`,
    ].join('｜');
  });

  const daXianLines = chart.daXians.map((d, i) => {
    const hua = d.siHua
      ? `（${d.siHua.stemName}干：禄→${d.siHua.lu}、权→${d.siHua.quan}、科→${d.siHua.ke}、忌→${d.siHua.ji}）`
      : '';
    return `第${i + 1}限 ${d.startAge}-${d.endAge}虚岁 行${BRANCH[d.palaceBranch]}${d.palaceName}${hua}`;
  });

  const cur = chart.daXians[chart.currentDaXianIndex];
  const curLine = cur
    ? `当前：虚岁${chart.currentAge}，处于第${chart.currentDaXianIndex + 1}限（${cur.startAge}-${cur.endAge}，行${cur.palaceName}）`
    : `当前：虚岁${chart.currentAge}（大限未定）`;

  const flow = buildFlowBrief(chart, now);

  return [
    ...head,
    '',
    '【十二宫】',
    ...palaceLines,
    '',
    '【大限】',
    ...daXianLines,
    curLine,
    ...(flow ? ['', flow] : []),
  ].join('\n');
}
