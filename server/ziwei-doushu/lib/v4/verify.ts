/**
 * 数据参考 ⇄ 本盘排盘引擎 的交叉印证（纯函数，可在客户端运行）
 *
 * 数据参考总览里其实已经把关键事实写成了自然语言，例如：
 *   「本宫主星：紫微化科（庙旺）、天府（庙旺），土五局」
 *   「（命宫空宫，借对宫天同论事）天同（落陷）、巨门（落陷），木三局」
 *   「你的身宫落**福德**（福德空宫）」
 *   「当前大限(72-81岁)走【仆役宫】」
 * 这里把这些事实解析成结构化字段，再与本盘 chart 逐项比对，给出「一致 / 部分 / 不符 / 无数据」。
 *
 * 注意：数据参考亮度口径为旧默认「现代修正 v2」，与本仓库《斗数全书》亮度可能有细微差异，
 * 所以只比对「主星集合 / 五行局 / 身宫 / 大限」这类结构性事实，不比对亮度。
 */
import type { ZiweiChart } from '@/lib/ziwei/types';

export type V4Verdict = 'match' | 'partial' | 'mismatch' | 'unknown';

export interface V4Facts {
  /** 总览「本宫主星」解析出的主星名（已去四化标记与亮度括号） */
  stars: string[];
  /** 数据参考是否判定命宫为空宫（借对宫论事） */
  isEmptyMing: boolean;
  /** 借对宫的那颗星（仅在空宫时可能有值） */
  borrowedStar: string | null;
  /** 五行局，如「土五局」 */
  ju: string | null;
  /** 身宫落宫名（已去「宫」字）；身命同宫时为「命」 */
  shenPalace: string | null;
  shenSameMing: boolean;
  /** 总览附带的大限（只有部分盘会写） */
  daXian: { start: number; end: number; palace: string } | null;
}

export interface VerifyRow {
  key: 'stars' | 'ju' | 'shen' | 'daxian';
  label: string;
  /** 本盘排盘引擎的结论 */
  engine: string;
  /** 数据参考的结论 */
  dataset: string;
  verdict: V4Verdict;
  note?: string;
}

/** 去掉「宫」后缀，便于两边同名比较（数据参考写「福德」，引擎写「福德宫」） */
function barePalace(name: string): string {
  return name.replace(/宫$/, '').trim();
}

function stripParens(s: string): string {
  return s.replace(/（[^）]*）/g, '').replace(/\([^)]*\)/g, '');
}

/** 解析总览里的「本宫主星：…」一行 */
export function parseMainStarLine(line: string): Pick<V4Facts, 'stars' | 'isEmptyMing' | 'borrowedStar' | 'ju'> {
  const isEmptyMing = /命宫空宫/.test(line);
  const borrowed = /借对宫([\u4e00-\u9fa5]{2})论事/.exec(line);

  // 去掉亮度/说明括号，再去掉四化标记（紫微化科 → 紫微）
  const cleaned = stripParens(line).replace(/化[禄权科忌]/g, '');
  // 主星段在第一个逗号之前（后面是五行局）
  const starSeg = cleaned.split(/[，,]/)[0] ?? '';
  const stars = starSeg
    .split(/[、/／]/)
    .map(s => s.trim())
    .filter(s => /^[\u4e00-\u9fa5]{2,4}$/.test(s));

  const juMatch = /([水木金土火][二三四五六])局/.exec(cleaned);

  return {
    stars,
    isEmptyMing,
    borrowedStar: borrowed ? borrowed[1] : null,
    ju: juMatch ? `${juMatch[1]}局` : null,
  };
}

/** 从 数据参考 记录中解析出可与本盘比对的结构化事实 */
export function parseV4Facts(rec: { c?: Record<string, string> }): V4Facts {
  const ov = rec.c?.overview ?? '';

  const line = /本宫主星：([^\n]+)/.exec(ov)?.[1] ?? '';
  const parsed = line ? parseMainStarLine(line) : { stars: [], isEmptyMing: false, borrowedStar: null, ju: null };

  // 身宫：要么「身宫和命宫同宫」，要么「身宫落**福德**」
  const shenSameMing = /身宫和命宫同宫/.test(ov);
  const shenName = /身宫(?:落|坐)\*\*([^*]+)\*\*/.exec(ov)?.[1]?.trim();
  const shenPalace = shenSameMing ? '命' : shenName ? barePalace(shenName) : null;

  // 大限：仅「应期」断法被触发时才写
  const dx = /当前大限\((\d+)-(\d+)岁\)走【([^】]+)】/.exec(ov);
  const daXian = dx
    ? { start: Number(dx[1]), end: Number(dx[2]), palace: barePalace(dx[3]) }
    : null;

  return {
    stars: parsed.stars,
    isEmptyMing: parsed.isEmptyMing,
    borrowedStar: parsed.borrowedStar,
    ju: parsed.ju,
    shenPalace,
    shenSameMing,
    daXian,
  };
}

/** 本盘命宫主星（只取 major） */
export function engineMingStars(chart: ZiweiChart): string[] {
  const ming = chart.palaces.find(p => p.isMingGong);
  return (ming?.stars ?? []).filter(s => s.type === 'major').map(s => s.name);
}

function sameSet(a: string[], b: string[]): boolean {
  if (a.length !== b.length) return false;
  const setB = new Set(b);
  return a.every(x => setB.has(x));
}

/** 逐项比对，返回表格行 */
export function verifyV4(chart: ZiweiChart, facts: V4Facts): VerifyRow[] {
  const rows: VerifyRow[] = [];

  // ── 1. 命宫主星 ──
  const eStars = engineMingStars(chart);
  const engineStarText = eStars.length > 0 ? eStars.join('、') : '空宫（借对宫）';
  const datasetStarText =
    facts.stars.length > 0
      ? `${facts.isEmptyMing ? '空宫借 ' : ''}${facts.stars.join('、')}`
      : '—';

  let starVerdict: V4Verdict;
  let starNote: string | undefined;
  if (facts.stars.length === 0) {
    starVerdict = 'unknown';
    starNote = '数据参考总览未写出本宫主星';
  } else if (eStars.length === 0 && facts.isEmptyMing) {
    starVerdict = 'match';
    starNote = facts.borrowedStar ? `双方皆判空宫，皆借对宫${facts.borrowedStar}` : '双方皆判命宫空宫';
  } else if (eStars.length === 0 || facts.isEmptyMing) {
    starVerdict = 'mismatch';
    starNote = eStars.length === 0 ? '本盘判空宫，数据参考判有主星' : '本盘有主星，数据参考判空宫';
  } else if (sameSet(eStars, facts.stars)) {
    starVerdict = 'match';
  } else {
    const overlap = facts.stars.filter(s => eStars.includes(s));
    starVerdict = overlap.length > 0 ? 'partial' : 'mismatch';
    const onlyEngine = eStars.filter(s => !facts.stars.includes(s));
    const onlyDataset = facts.stars.filter(s => !eStars.includes(s));
    starNote = [
      onlyEngine.length ? `仅本盘：${onlyEngine.join('、')}` : '',
      onlyDataset.length ? `仅数据参考：${onlyDataset.join('、')}` : '',
    ].filter(Boolean).join('；');
  }
  rows.push({
    key: 'stars',
    label: '命宫主星',
    engine: engineStarText,
    dataset: datasetStarText,
    verdict: starVerdict,
    note: starNote,
  });

  // ── 2. 五行局 ──
  rows.push({
    key: 'ju',
    label: '五行局',
    engine: chart.wuxingJuName,
    dataset: facts.ju ?? '—',
    verdict: !facts.ju ? 'unknown' : facts.ju === chart.wuxingJuName ? 'match' : 'mismatch',
    note: facts.ju && facts.ju !== chart.wuxingJuName ? `数据参考为${facts.ju}，本盘为${chart.wuxingJuName}` : undefined,
  });

  // ── 3. 身宫 ──
  const engineShenPalace = chart.palaces.find(p => p.branch === chart.shenGongBranch)?.name ?? '—';
  const engineShen = `${barePalace(engineShenPalace)}${chart.mingGongBranch === chart.shenGongBranch ? '（与命宫同宫）' : ''}`;
  const datasetShen = facts.shenPalace
    ? `${facts.shenPalace}${facts.shenSameMing ? '（与命宫同宫）' : ''}`
    : '—';
  rows.push({
    key: 'shen',
    label: '身宫',
    engine: engineShen,
    dataset: datasetShen,
    verdict:
      !facts.shenPalace
        ? 'unknown'
        : barePalace(engineShenPalace) === facts.shenPalace
          ? 'match'
          : 'mismatch',
    note:
      facts.shenPalace && barePalace(engineShenPalace) !== facts.shenPalace
        ? `数据参考落${facts.shenPalace}，本盘落${barePalace(engineShenPalace)}`
        : undefined,
  });

  // ── 4. 当前大限（数据参考只有部分盘写） ──
  const cur = chart.daXians[chart.currentDaXianIndex];
  const engineDx = cur ? `${cur.startAge}-${cur.endAge} 岁 · ${barePalace(cur.palaceName)}` : '—';
  if (!facts.daXian) {
    rows.push({
      key: 'daxian',
      label: '当前大限',
      engine: engineDx,
      dataset: '—',
      verdict: 'unknown',
      note: '数据参考总览仅在触发「应期」断法时写大限',
    });
  } else {
    const ok = !!cur && cur.startAge === facts.daXian.start && cur.endAge === facts.daXian.end
      && barePalace(cur.palaceName) === facts.daXian.palace;
    rows.push({
      key: 'daxian',
      label: '当前大限',
      engine: engineDx,
      dataset: `${facts.daXian.start}-${facts.daXian.end} 岁 · ${facts.daXian.palace}`,
      verdict: ok ? 'match' : 'mismatch',
      note: ok ? undefined : '数据参考按生成日期（2026-10-15）推算，跨年后可能与本盘当前大限不同步',
    });
  }

  return rows;
}

/** 汇总：参与判定（非 unknown）的行里有多少一致 */
export function verdictSummary(rows: VerifyRow[]): {
  match: number;
  partial: number;
  mismatch: number;
  unknown: number;
  total: number;
  /** 用于一句话展示，如「3/3 项一致」 */
  text: string;
} {
  const count = (v: V4Verdict) => rows.filter(r => r.verdict === v).length;
  const match = count('match');
  const partial = count('partial');
  const mismatch = count('mismatch');
  const unknown = count('unknown');
  const total = match + partial + mismatch;
  const text =
    mismatch > 0
      ? `${match}/${total} 项一致 · ${mismatch} 项不符`
      : partial > 0
        ? `${match}/${total} 项一致 · ${partial} 项部分`
        : total > 0
          ? `${match}/${total} 项一致`
          : '暂无可比对项';
  return { match, partial, mismatch, unknown, total, text };
}
