import { Solar } from 'lunar-javascript';
import type { Palace, Star, ZiweiChart } from '../ziwei/types';
import { BRANCHES, SI_HUA_TABLE, STEMS } from '../ziwei/constants';
import { getLiuYueStemIndex } from '../ziwei/sihua';

const LUNAR_MONTH = ['正', '二', '三', '四', '五', '六', '七', '八', '九', '十', '冬', '腊'];
const SHA_NAMES = new Set(['擎羊', '陀罗', '火星', '铃星', '地空', '地劫']);

function pad2(n: number): string {
  return String(n).padStart(2, '0');
}

function shanghaiYmd(now: Date): { year: number; month: number; day: number } {
  // 中国无夏令时，固定 UTC+8 即可得到北京时间日历日。
  const d = new Date(now.getTime() + 8 * 3600 * 1000);
  return {
    year: d.getUTCFullYear(),
    month: d.getUTCMonth() + 1,
    day: d.getUTCDate(),
  };
}

function addDays(year: number, month: number, day: number, delta: number): { year: number; month: number; day: number } {
  const t = new Date(Date.UTC(year, month - 1, day) + delta * 86400 * 1000);
  return { year: t.getUTCFullYear(), month: t.getUTCMonth() + 1, day: t.getUTCDate() };
}

function ymd(s: { year: number; month: number; day: number }): string {
  return `${s.year}-${pad2(s.month)}-${pad2(s.day)}`;
}

interface LunarPoint {
  solar: { year: number; month: number; day: number };
  lunarYear: number;
  /** 农历月：正数正常月，负数闰月 */
  lunarMonth: number;
  lunarDay: number;
}

function toLunar(s: { year: number; month: number; day: number }): LunarPoint | null {
  try {
    const lunar = Solar.fromYmd(s.year, s.month, s.day).getLunar() as unknown as {
      getYear(): number;
      getMonth(): number;
      getDay(): number;
    };
    return {
      solar: s,
      lunarYear: lunar.getYear(),
      lunarMonth: lunar.getMonth(),
      lunarDay: lunar.getDay(),
    };
  } catch {
    return null;
  }
}

function palaceAt(chart: ZiweiChart, branch: number): Palace | undefined {
  const b = ((branch % 12) + 12) % 12;
  return chart.palaces.find((p) => p.branch === b);
}

function starText(s: Star): string {
  const br = s.brightnessRaw ? `(${s.brightnessRaw})` : '';
  const hua = s.siHua ? `·生年化${s.siHua}` : '';
  return `${s.name}${br}${hua}`;
}

function splitStars(stars: Star[]) {
  const majors = stars.filter((s) => s.type === 'major');
  const sha = stars.filter((s) => s.type === 'sha' || SHA_NAMES.has(s.name));
  const lucky = stars.filter(
    (s) => s.type === 'lucky' || s.type === 'minor',
  ).filter((s) => !SHA_NAMES.has(s.name));
  return { majors, sha, lucky };
}

function fmtList(list: Star[]): string {
  return list.length ? list.map(starText).join('、') : '无';
}

/** 宫位摘要：宫名 + 地支 + 主星 + 煞星 + 吉辅，空宫写明借星。 */
function palaceSummary(p: Palace | undefined, branch: number): string {
  if (!p) return `${BRANCHES[branch]}宫（未找到）`;
  const { majors, sha, lucky } = splitStars(p.stars);
  const empty = p.isEmpty || majors.length === 0
    ? `空宫，借${p.borrowedFromName ?? '对宫'}${(p.borrowedStars ?? []).length ? `(${(p.borrowedStars ?? []).join('、')})` : ''}`
    : `主星 ${fmtList(majors)}`;
  return `${BRANCHES[branch]}宫·本命${p.name}｜${empty}｜煞 ${fmtList(sha)}｜辅吉 ${fmtList(lucky)}`;
}

/** 三方四正（本宫 + 对宫 + 两个三合宫）压缩描述。 */
function sanFangText(chart: ZiweiChart, branch: number): string {
  return [branch, (branch + 6) % 12, (branch + 4) % 12, (branch + 8) % 12]
    .map((b) => {
      const p = palaceAt(chart, b);
      if (!p) return `${BRANCHES[b]}—`;
      const { majors, sha } = splitStars(p.stars);
      const head = b === branch ? '本宫' : b === (branch + 6) % 12 ? '对宫' : '三合';
      const m = majors.length ? majors.map((s) => s.name).join('/') : '空';
      const sh = sha.length ? ` 煞:${sha.map((s) => s.name).join('/')}` : '';
      return `${head}${BRANCHES[b]}·${p.name}〔${m}${sh}〕`;
    })
    .join('；');
}

/** 某天干四化 → 落宫（从本命十二宫星曜中查找被化星所在宫）。 */
function siHuaLanding(chart: ZiweiChart, stemIndex: number): string {
  const table = SI_HUA_TABLE[stemIndex];
  if (!table) return '';
  const labels = ['禄', '权', '科', '忌'] as const;
  return labels
    .map((label, i) => {
      const starName = table[i];
      const hits: string[] = [];
      for (const p of chart.palaces) {
        if (p.stars.some((s) => s.name === starName)) {
          hits.push(`${BRANCHES[p.branch]}·${p.name}`);
        }
      }
      return `${starName}化${label}→${hits.length ? hits.join('/') : '本命盘未安此星'}`;
    })
    .join('；');
}

function daXianForLunarYear(chart: ZiweiChart, lunarYear: number): string {
  const age = lunarYear - chart.lunarInfo.lunarYear + 1;
  const idx = chart.daXians.findIndex((d) => age >= d.startAge && age <= d.endAge);
  if (idx >= 0) {
    const d = chart.daXians[idx];
    return `虚岁${age}，第${idx + 1}限（${d.startAge}-${d.endAge}虚岁，行${BRANCHES[d.palaceBranch]}·${d.palaceName}）`;
  }
  return `虚岁${age}（未落入已排大限，按童限或大限之外处理）`;
}

function flowYearBlock(chart: ZiweiChart, lunarYear: number): string {
  const yearStem = ((lunarYear - 4) % 10 + 10) % 10;
  const yearBranch = ((lunarYear - 4) % 12 + 12) % 12;
  const ming = yearBranch; // 斗数通行三合派：流年命宫安于流年地支所在宫
  const p = palaceAt(chart, ming);
  return [
    `【流年 ${lunarYear} ${STEMS[yearStem]}${BRANCHES[yearBranch]}】`,
    `所行大限：${daXianForLunarYear(chart, lunarYear)}`,
    `流年命宫：${palaceSummary(p, ming)}`,
    `流年命宫三方四正：${sanFangText(chart, ming)}`,
    `流年四化（${STEMS[yearStem]}干）：${siHuaLanding(chart, yearStem)}`,
  ].join('\n');
}

interface MonthBucket {
  key: string;
  lunarYear: number;
  lunarMonth: number;
  first: { year: number; month: number; day: number };
  last: { year: number; month: number; day: number };
}

function collectMonthBuckets(today: { year: number; month: number; day: number }): {
  buckets: MonthBucket[];
  currentKey: string;
} {
  const map = new Map<string, MonthBucket>();
  let currentKey = '';
  // 往前 115 天、往后 245 天足以覆盖 3 个过去农历月 + 当前月 + 6 个未来农历月。
  for (let delta = -115; delta <= 245; delta++) {
    const s = addDays(today.year, today.month, today.day, delta);
    const p = toLunar(s);
    if (!p) continue;
    const key = `${p.lunarYear}:${p.lunarMonth}`;
    const b = map.get(key);
    if (!b) {
      map.set(key, {
        key,
        lunarYear: p.lunarYear,
        lunarMonth: p.lunarMonth,
        first: s,
        last: s,
      });
    } else {
      b.last = s;
    }
    if (delta === 0) currentKey = key;
  }
  const buckets = [...map.values()].sort((a, b) => {
    // 按首次出现的公历日排序最稳妥，闰月也保持时间顺序。
    const ta = Date.UTC(a.first.year, a.first.month - 1, a.first.day);
    const tb = Date.UTC(b.first.year, b.first.month - 1, b.first.day);
    return ta - tb;
  });
  return { buckets, currentKey };
}

function monthLine(
  chart: ZiweiChart,
  bucket: MonthBucket,
  tag: string,
): string {
  const absMonth = Math.abs(bucket.lunarMonth);
  const isLeap = bucket.lunarMonth < 0;
  const yearStem = ((bucket.lunarYear - 4) % 10 + 10) % 10;
  const yearBranch = ((bucket.lunarYear - 4) % 12 + 12) % 12;
  const monthStem = getLiuYueStemIndex(yearStem, absMonth);
  // 五虎遁月：正月建寅，顺行至腊月建丑。
  const monthBranch = (absMonth + 1) % 12;
  const flowYearMing = yearBranch;
  // 项目统一口径：流月命宫从流年命宫起正月顺行（与人生 K 线流月采样一致）。
  const monthMing = (flowYearMing + (absMonth - 1)) % 12;
  const p = palaceAt(chart, monthMing);
  const { majors, sha, lucky } = splitStars(p?.stars ?? []);
  const empty = p && (p.isEmpty || majors.length === 0)
    ? `空宫借${p.borrowedFromName ?? '对宫'}(${(p.borrowedStars ?? []).join('、') || '—'})`
    : `主星${majors.map((s) => s.name).join('/') || '无'}`;
  const label = `${isLeap ? '闰' : ''}${LUNAR_MONTH[absMonth - 1] ?? absMonth}月`;
  const ganZhi = `${STEMS[monthStem]}${BRANCHES[monthBranch]}月`;
  const range = `${ymd(bucket.first)}～${ymd(bucket.last)}`;
  return `- ${tag}｜农历${bucket.lunarYear}年${label}（流月干支${ganZhi}）｜公历${range}｜流月命宫${BRANCHES[monthMing]}·本命${p?.name ?? '—'}｜${empty}｜煞${sha.length ? sha.map((s) => s.name).join('/') : '无'}｜辅吉${lucky.length ? lucky.map((s) => s.name).join('/') : '无'}｜三方四正：${sanFangText(chart, monthMing)}｜流月四化（${STEMS[monthStem]}干）：${siHuaLanding(chart, monthStem)}`;
}

/**
 * 生成「当前流年 + 覆盖近半年的流月」事实区块，供 AI 解读时直接引用。
 *
 * 口径说明（全站统一，避免模型跨流派混用）：
 * - 流年命宫 = 流年地支所在宫（三合派通行安法）；
 * - 流月命宫 = 从流年命宫起正月顺行；
 * - 流月天干 = 五虎遁（由该农历年的年干 + 农历月序推出）；
 * - 星曜亮度、生年四化全部取本命盘，不重排星曜；
 * - 不编造流日、流时、小限；提问超出本区块时由提示词明确说明范围。
 */
export function buildFlowBrief(chart: ZiweiChart, now: Date = new Date()): string {
  const today = shanghaiYmd(now);
  const todayLunar = toLunar(today);
  if (!todayLunar) return '';
  const { buckets, currentKey } = collectMonthBuckets(today);
  const idx = buckets.findIndex((b) => b.key === currentKey);
  if (idx < 0) return '';
  const from = Math.max(0, idx - 3);
  const to = Math.min(buckets.length - 1, idx + 6);
  const picked = buckets.slice(from, to + 1);
  const years = [...new Set(picked.map((b) => b.lunarYear))].sort((a, b) => a - b);

  const LUNAR_MONTH_NAME = LUNAR_MONTH[Math.abs(todayLunar.lunarMonth) - 1] ?? `${Math.abs(todayLunar.lunarMonth)}`;
  const curGz = `${STEMS[((todayLunar.lunarYear - 4) % 10 + 10) % 10]}${BRANCHES[((todayLunar.lunarYear - 4) % 12 + 12) % 12]}`;

  const lines: string[] = [
    `【当前时间与流年 / 流月运限事实（按北京时间生成，日期 ${ymd(today)}）】`,
    `北京时间今日：${ymd(today)}；农历${curGz}年${todayLunar.lunarMonth < 0 ? '闰' : ''}${LUNAR_MONTH_NAME}月${todayLunar.lunarDay}日。`,
    '口径：流年命宫安于流年地支宫；流月命宫从流年命宫起正月顺行；流月天干用五虎遁；星曜与亮度、生年四化均取自本命十二宫，不再重排星曜。',
    '',
  ];

  for (const y of years) {
    lines.push(flowYearBlock(chart, y), '');
  }

  lines.push(
    '【近半年流月（含过去3个农历月、当前农历月、未来6个农历月；可直接用于回答近半年学业/考试/事业/感情等问题）】',
  );
  for (let i = from; i <= to; i++) {
    const b = buckets[i];
    let tag: string;
    if (b.key === currentKey) tag = '当前月';
    else if (i < idx) tag = `过去第${idx - i}月`;
    else tag = `未来第${i - idx}月`;
    lines.push(monthLine(chart, b, tag));
  }

  lines.push(
    '',
    '说明：以上流月覆盖当前日期前后约半年；如用户问及此范围之外的具体流日/流时/多年后流年，可说明该时段未在本次盘面数据内，但不得声称「所给盘面未提供流年、流月」，因为本区块已提供当前流年与近半年流月。',
  );

  return lines.join('\n');
}