/**
 * 服务端完整解读资料检索：按盘面/问题从 datasets/shushu 匹配古籍与紫微数据集。
 * 仅在完整模式由 pipeline.loadFullContext 调用；快速/追问不走这里。
 *
 * 热更新：改 JSON 数据集或本文件后重新部署即可，客户端无需发版。
 */
import fs from 'fs';
import path from 'path';

export type DatasetChunk = {
  id?: string;
  source?: string;
  page_start?: number;
  page_end?: number;
  title?: string;
  text?: string;
  chars?: number;
};

type DatasetFile = {
  core?: Array<{ id?: string; title?: string; source?: string; text?: string }>;
  chunks?: DatasetChunk[];
  cards?: Array<{ id?: string; name?: string; book_name?: string; text?: string }>;
};

export type DatasetRefsResult = {
  text: string;
  stats: { entries: number; chars: number; sources: string[]; dataset: string };
};

const cache = new Map<string, DatasetFile | null>();

function dataDir(): string {
  const fromEnv = (process.env.KNOWLEDGE_DATA_DIR || '').trim();
  if (fromEnv) return fromEnv;
  const candidates = [
    '/opt/ziwei-data/datasets/shushu',
    '/opt/shushu-data/datasets/shushu',
    path.join(process.cwd(), 'public', 'datasets', 'shushu'),
  ];
  for (const c of candidates) {
    try {
      if (fs.existsSync(c)) return c;
    } catch {
      /* ignore */
    }
  }
  return candidates[0];
}

function loadDataset(name: string): DatasetFile | null {
  if (cache.has(name)) return cache.get(name) ?? null;
  try {
    const p = path.join(dataDir(), `${name}.json`);
    const raw = fs.readFileSync(p, 'utf8');
    const json = JSON.parse(raw) as DatasetFile;
    cache.set(name, json);
    return json;
  } catch {
    cache.set(name, null);
    return null;
  }
}

const BAZI_TERMS = [
  '八字', '四柱', '日主', '月令', '年柱', '月柱', '日柱', '时柱', '天干', '地支',
  '十神', '比肩', '劫财', '食神', '伤官', '偏财', '正财', '七杀', '正官', '偏印', '正印',
  '用神', '喜神', '忌神', '格局', '身强', '身弱', '旺衰', '通根', '透干', '藏干',
  '大运', '流年', '小运', '太岁', '刑冲合害', '三合', '六合', '相冲', '相刑', '相害',
  '甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸',
  '子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥',
  '木', '火', '土', '金', '水', '调候', '从格', '化气',
  '滴天髓', '穷通宝鉴', '三命通会', '子平真诠', '渊海子平',
];

const ZIWEI_TERMS = [
  '命宫', '兄弟', '夫妻', '子女', '财帛', '疾厄', '迁移', '仆役', '官禄', '田宅', '福德', '父母', '身宫',
  '紫微', '天机', '太阳', '武曲', '天同', '廉贞', '天府', '太阴', '贪狼', '巨门', '天相', '天梁', '七杀', '破军',
  '文昌', '文曲', '左辅', '右弼', '天魁', '天钺', '禄存', '天马', '擎羊', '陀罗', '火星', '铃星', '地空', '地劫',
  '化禄', '化权', '化科', '化忌', '四化', '三方四正', '大限', '流年', '流月',
  '紫府同宫', '机月同梁', '杀破狼', '日月并明', '府相朝垣', '君臣庆会',
];

function extractTerms(text: string, dict: string[], max = 80): string[] {
  const hay = text || '';
  const out: string[] = [];
  const seen = new Set<string>();
  for (const t of dict) {
    if (!t || !hay.includes(t) || seen.has(t)) continue;
    seen.add(t);
    out.push(t);
    if (out.length >= max) return out;
  }
  return out;
}

function countOccurrences(haystack: string, needle: string): number {
  if (!needle) return 0;
  let n = 0;
  let i = 0;
  while (i < haystack.length) {
    const j = haystack.indexOf(needle, i);
    if (j < 0) break;
    n += 1;
    i = j + needle.length;
    if (n >= 6) break;
  }
  return n;
}

function score(chunk: DatasetChunk, terms: string[], phrase: string): number {
  const title = `${chunk.title || ''} ${chunk.source || ''}`;
  const body = chunk.text || '';
  let s = 0;
  for (const t of terms) {
    if (!t) continue;
    const weight = t.length >= 4 ? 1.6 : t.length === 3 ? 1.25 : 1;
    if (title.includes(t)) s += 7 * weight;
    const n = countOccurrences(body, t);
    if (n) s += Math.min(n, 5) * 1.1 * weight;
  }
  if (phrase && phrase.length >= 2 && body.includes(phrase)) s += 5;
  return s;
}

function selectChunks(
  chunks: DatasetChunk[],
  terms: string[],
  budget: number,
  phrase: string,
  maxCount = 12,
  maxPerSource = 4,
): DatasetChunk[] {
  const scored = chunks
    .map((c) => ({ c, s: score(c, terms, phrase) }))
    .filter((x) => x.s > 0)
    .sort((a, b) => b.s - a.s);
  const picked: DatasetChunk[] = [];
  const perSource = new Map<string, number>();
  let chars = 0;
  for (const { c } of scored) {
    if (picked.length >= maxCount) break;
    const len = (c.text || '').length;
    if (chars + len > budget) continue;
    const src = c.source || '';
    if ((perSource.get(src) || 0) >= maxPerSource) continue;
    picked.push(c);
    perSource.set(src, (perSource.get(src) || 0) + 1);
    chars += len;
  }
  if (picked.length === 0) {
    for (const c of chunks) {
      const len = (c.text || '').length;
      if (!len) continue;
      if (chars + len > budget || picked.length >= maxCount) break;
      picked.push(c);
      chars += len;
    }
  }
  return picked;
}

function renderChunks(title: string, chunks: DatasetChunk[], budget: number): string {
  const parts: string[] = [];
  let chars = 0;
  for (const c of chunks) {
    const page = c.page_start
      ? `第${c.page_start}${c.page_end && c.page_end !== c.page_start ? `–${c.page_end}` : ''}页`
      : '';
    const head = `──《${c.source || '未著名'}》${page}${c.title ? ` · ${c.title}` : ''} ──`;
    const body = (c.text || '').trim();
    if (!body) continue;
    const piece = `${head}\n${body}`;
    if (chars + piece.length > budget) break;
    parts.push(piece);
    chars += piece.length;
  }
  return parts.length ? `${title}\n\n${parts.join('\n\n')}` : '';
}

function header(kind: string): string {
  return `【古籍/数据集资料参考 · ${kind}（服务端按盘面检索，仅完整解读注入）】
下面段落只作传统理论对照，不是本盘既成事实；与盘面事实冲突时，以盘面事实为准。
引用规范：只能引用下列“出处 + 原文”；本块没有的原文，不得加引号冒充，可概述并注明「依古法通说」。
仅供文化研究与娱乐参考，不作确定性断言，不替代医疗、法律、投资建议。`;
}

/** 八字完整解读：匹配《三命通会》《子平真诠》《穷通宝鉴》等相关原文。 */
export function buildBaziDatasetRefs(question: string, facts: string): DatasetRefsResult {
  const data = loadDataset('bazi');
  const empty: DatasetRefsResult = { text: '', stats: { entries: 0, chars: 0, sources: [], dataset: 'bazi' } };
  if (!data) return empty;
  const core = data.core || [];
  const chunks = data.chunks || [];
  const terms = extractTerms(`${question} ${facts.slice(0, 2000)}`, BAZI_TERMS, 90);
  const picked = selectChunks(chunks, terms, 14000, question.slice(0, 24), 12, 4);
  const coreText = core
    .filter((x) => x.text)
    .map((x) => `──《${x.source || ''}》 · ${x.title || ''} ──\n${x.text}`)
    .join('\n\n');
  const body = renderChunks(header('子平八字古籍'), picked, 14000);
  let text = `${header('子平八字古籍')}\n\n`;
  if (coreText) text += `【一、总纲（必读）】\n${coreText}\n\n`;
  if (body) text += `【二、按盘面匹配的原文】\n${body.replace(header('子平八字古籍'), '').trim()}\n`;
  const max = 18000;
  if (text.length > max) text = `${text.slice(0, max)}\n…（八字资料超过预算已截断）`;
  const sources = [...new Set([...core.map((x) => x.source || ''), ...picked.map((c) => c.source || '')].filter(Boolean))];
  return { text, stats: { entries: picked.length + core.length, chars: text.length, sources, dataset: 'bazi' } };
}

/** 紫微完整解读：附加星曜/宫位/四化/格局数据集条目。 */
export function buildZiweiDatasetRefs(question: string, facts: string): DatasetRefsResult {
  const data = loadDataset('ziwei');
  const empty: DatasetRefsResult = { text: '', stats: { entries: 0, chars: 0, sources: [], dataset: 'ziwei' } };
  if (!data) return empty;
  const core = data.core || [];
  const chunks = data.chunks || [];
  const terms = extractTerms(`${question} ${facts.slice(0, 2500)}`, ZIWEI_TERMS, 100);
  const picked = selectChunks(chunks, terms, 10000, question.slice(0, 24), 10, 5);
  const coreText = core
    .filter((x) => x.text)
    .map((x) => `──${x.title || x.source || '紫微通则'} ──\n${x.text}`)
    .join('\n\n');
  const body = renderChunks(header('紫微斗数数据集'), picked, 10000);
  let text = `${header('紫微斗数数据集')}\n\n`;
  if (coreText) text += `【一、看盘总纲与四化法则】\n${coreText}\n\n`;
  if (body) text += `【二、按本盘匹配的格局/星曜条目】\n${body.replace(header('紫微斗数数据集'), '').trim()}\n`;
  const max = 14000;
  if (text.length > max) text = `${text.slice(0, max)}\n…（紫微数据集超过预算已截断）`;
  const sources = [...new Set([...core.map((x) => x.source || x.title || ''), ...picked.map((c) => c.source || c.title || '')].filter(Boolean))];
  return { text, stats: { entries: picked.length + core.length, chars: text.length, sources, dataset: 'ziwei' } };
}
