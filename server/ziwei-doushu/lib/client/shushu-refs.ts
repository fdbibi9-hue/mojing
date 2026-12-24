/**
 * 术数古籍检索（面相 / 塔罗 / 八字 / 梅花 / 皇极）。
 *
 * 数据随客户端打包，存在 public/datasets/shushu/：
 *   {face,tarot,bazi,meihua,huangji}.json
 * 完整解读时在客户端检索，只把命中的原文片段随请求上传，客户端不落长期副本。
 *
 * 设计原则：
 *  - 只做“资料检索 + 原文摘录”，不做命理推断；事实仍来自各排盘引擎。
 *  - 每次按问题 / 盘面关键词取相关段落，设字数预算，避免把整本书塞爆 prompt。
 *  - 数据缺失、结构异常一律静默降级为空参考，绝不影响解读主流程。
 *  - 完整模式才注入；快速模式保持轻量。
 */

export type ShushuRefMethod = 'xiangtu' | 'xiangshu' | 'tarot' | 'bazi' | 'meihua' | 'huangji';

type Chunk = {
  id: string;
  source: string;
  page_start?: number;
  page_end?: number;
  title?: string;
  text: string;
  chars?: number;
};

type FaceCore = { id: string; title: string; source: string; text: string };
type TarotCard = { id: string; name: string; book_name?: string; text: string };
type FaceData = { core?: FaceCore[]; chunks?: Chunk[] };
type TarotData = { cards?: TarotCard[]; chunks?: Chunk[] };
type CorpusCore = { title: string; source: string; text: string };
type CorpusData = { core?: CorpusCore[]; chunks?: Chunk[] };

export interface ShushuRefs {
  text: string;
  stats: { entries: number; chars: number; sources: string[] };
}

const DATA_BASE = '/datasets/shushu';
const cache = new Map<string, unknown>();
const loading = new Map<string, Promise<void>>();

async function ensureData(name: string): Promise<void> {
  if (cache.has(name)) return;
  const pending = loading.get(name);
  if (pending) return pending;
  const task = (async () => {
    try {
      const res = await fetch(`${DATA_BASE}/${name}.json`, { cache: 'force-cache' });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      cache.set(name, await res.json());
    } catch {
      cache.set(name, null);
    } finally {
      loading.delete(name);
    }
  })();
  loading.set(name, task);
  return task;
}

function loadJson<T>(name: string): T | null {
  return (cache.get(name) as T | null) ?? null;
}

/** 面相/手相关键词：用来在扫描书 OCR 段落中定位部位与宫位。 */
const FACE_TERMS = [
  '面相', '手相', '三停', '五岳', '五官', '十二宫', '气色', '形神', '骨相',
  '命宫', '迁移宫', '官禄宫', '财帛宫', '福德宫', '夫妻宫', '兄弟宫', '子女宫',
  '交友宫', '田宅宫', '父母宫', '疾厄宫', '印堂', '山根', '准头', '鼻梁', '鼻翼',
  '额头', '发际', '眉毛', '眼睛', '眼尾', '颧骨', '法令', '人中', '嘴唇', '下巴', '腮骨', '耳朵',
  '生命线', '智慧线', '感情线', '事业线', '掌形', '掌纹', '手指', '指甲', '手背', '掌心',
];

/** 八字关键词：古籍检索的锚点。 */
const BAZI_TERMS = [
  '八字', '四柱', '日主', '月令', '年柱', '月柱', '日柱', '时柱', '天干', '地支',
  '十神', '比肩', '劫财', '食神', '伤官', '偏财', '正财', '七杀', '正官', '偏印', '正印',
  '用神', '喜神', '忌神', '格局', '身强', '身弱', '旺衰', '通根', '透干', '藏干',
  '大运', '流年', '小运', '太岁', '刑冲合害', '三合', '六合', '相冲', '相刑', '相害',
  '纳音', '神煞', '禄', '羊刃', '空亡', '天乙贵人', '驿马', '桃花', '华盖',
  '玉照', '三命', '子平', '滴天髓', '穷通宝鉴', '渊海子平',
];

const MEIHUA_TERMS = [
  '梅花', '体卦', '用卦', '互卦', '变卦', '动爻', '体用', '生克', '比和',
  '乾', '兑', '离', '震', '巽', '坎', '艮', '坤', '八卦', '六十四卦',
  '先天', '后天', '起卦', '时间起卦', '数字起卦', '字数起卦', '外应', '观梅',
  '天风姤', '地泽临', '水火既济', '火水未济',
];

const HUANGJI_TERMS = [
  '皇极', '经世', '元会运世', '元', '会', '运', '世', '先天', '后天', '卦气',
  '太极', '两仪', '四象', '八卦', '六十四卦', '易通变', '经世衍易', '大衍',
  '值年卦', '运卦', '会卦', '世卦', '年卦', '月卦', '日卦', '时卦',
];

const STOP = new Set([
  '什么', '怎么', '如何', '可以', '是否', '这个', '那个', '现在', '最近', '看看', '一下',
  '问题', '请问', '老师', '帮忙', '分析', '解读', '先生', '女生', '男生', '我的', '我是',
  '时候', '什么', '哪些', '一个', '没有', '就是', '还是', '以及', '因为', '所以',
]);

function extractTerms(text: string, dictionary: string[], max = 64): string[] {
  const s = (text || '').replace(/\s+/g, '');
  const out = new Set<string>();
  for (const t of dictionary) if (s.includes(t)) out.add(t);

  // 从问题里补充 2-4 字词，限定数量，避免把整段盘面事实拆成噪声。
  const q = s.replace(/[，。！？、；：“”‘’（）()《》【】\[\]…—\-·,.:;!?]/g, '');
  const ngrams: string[] = [];
  for (let n = 2; n <= 4; n++) {
    for (let i = 0; i + n <= q.length; i++) {
      const g = q.slice(i, i + n);
      if (STOP.has(g)) continue;
      if (/^[0-9a-zA-Z]+$/.test(g)) continue;
      ngrams.push(g);
    }
  }
  // 长词优先，避免“事业”被“业”等碎片淹没；同时去重。
  ngrams.sort((a, b) => b.length - a.length);
  for (const g of ngrams) {
    if (out.size >= max) break;
    if (!out.has(g)) out.add(g);
  }
  return [...out];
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

function score(chunk: Chunk, terms: string[], phrase: string): number {
  const title = `${chunk.title || ''} ${chunk.source || ''}`;
  let s = 0;
  for (const t of terms) {
    if (!t) continue;
    const weight = t.length >= 4 ? 1.6 : t.length === 3 ? 1.25 : 1;
    if (title.includes(t)) s += 7 * weight;
    const n = countOccurrences(chunk.text, t);
    if (n) s += Math.min(n, 5) * 1.1 * weight;
  }
  if (phrase && phrase.length >= 2 && chunk.text.includes(phrase)) s += 5;
  return s;
}

/** 按分数选段落，并限制同一本书的占比，保证多来源互相印证。 */
function selectChunks(
  chunks: Chunk[],
  terms: string[],
  budget: number,
  phrase: string,
  maxCount = 12,
  maxPerSource = 4,
): Chunk[] {
  const scored = chunks
    .map((c) => ({ c, s: score(c, terms, phrase) }))
    .filter((x) => x.s > 0)
    .sort((a, b) => b.s - a.s);
  const picked: Chunk[] = [];
  const perSource = new Map<string, number>();
  let chars = 0;
  for (const { c } of scored) {
    if (picked.length >= maxCount) break;
    if (chars + c.text.length > budget) continue;
    const src = c.source || '';
    if ((perSource.get(src) || 0) >= maxPerSource) continue;
    picked.push(c);
    perSource.set(src, (perSource.get(src) || 0) + 1);
    chars += c.text.length;
  }
  // 分数命中太少时，补足同书的高权重条目（仍受预算约束）。
  if (picked.length === 0) {
    for (const c of chunks) {
      if (chars + c.text.length > budget || picked.length >= maxCount) break;
      picked.push(c);
      chars += c.text.length;
    }
  }
  return picked;
}

function renderChunks(title: string, chunks: Chunk[], budget: number): { text: string; chars: number } {
  const parts: string[] = [];
  let chars = 0;
  for (const c of chunks) {
    const page = c.page_start
      ? `第${c.page_start}${c.page_end && c.page_end !== c.page_start ? `–${c.page_end}` : ''}页`
      : '';
    const head = `──《${c.source}》${page}${c.title ? ` · ${c.title}` : ''} ──`;
    const body = c.text.trim();
    if (!body) continue;
    const piece = `${head}\n${body}`;
    if (chars + piece.length > budget) break;
    parts.push(piece);
    chars += piece.length;
  }
  return { text: parts.length ? `${title}\n\n${parts.join('\n\n')}` : '', chars };
}

function header(kind: string): string {
  return `【古籍资料参考 · ${kind}（本机语料库检索，仅本次请求使用）】
下面是从上传古籍中检索出的原文段落，只作传统理论对照，不是本盘/本照片的既成事实；与盘面事实冲突时，以盘面事实为准。
引用规范：只能引用下列“书名 + 页/篇”的原文；本块没有的原文，不得加引号冒充，可概述并注明「依古法通说」。
这些书成书年代早，含命定、吉凶、疾病等旧说，只作文化解释，不作确定性断言，不替代医疗、法律、投资建议。凡原文出现“死、亡、癌、绝症、横祸、克夫、克妻、破财”等断语，只能说明古人有此说，不得套用到用户本人，不得当作预测或诊断。`;
}

function makeResult(text: string, entries: number, sources: string[]): ShushuRefs {
  return { text, stats: { entries, chars: text.length, sources: [...new Set(sources)] } };
}

// ─────────────────────────────────────────────────────────────
// 面相 / 手相
// ─────────────────────────────────────────────────────────────
function buildFace(question: string, facts: string, xiangKind?: string): ShushuRefs {
  const data = loadJson<FaceData>('face');
  if (!data) return makeResult('', 0, []);
  const kind = xiangKind === 'hand' ? '手相' : '面相';
  const core = data.core || [];
  const chunks = data.chunks || [];

  const coreText = core
    .filter((x) => x.text)
    .map((x) => `──《${x.source}》 · ${x.title} ──\n${x.text}`)
    .join('\n\n');

  const terms = extractTerms(`${kind} ${question} ${facts}`, FACE_TERMS, 70);
  const picked = selectChunks(chunks, terms, 6500, question.slice(0, 24), 7, 3);
  const body = renderChunks(header(`${kind}古籍`), picked, 7000);

  // 核心十二宫必带：这是“完整解读”的固定骨架；扫描书片段作为补充。
  let text = `${header(`${kind}古籍`)}\n\n【一、十二宫与三停五官总纲（必读骨架）】\n${coreText}`;
  if (body.text) {
    text += `\n\n【二、古籍原文摘录（按所问部位检索）】\n${body.text.replace(header(`${kind}古籍`), '').trim()}`;
  }
  // 预算兜底：核心本身约 1 万字，超出时优先保留十二宫。
  const max = 18000;
  if (text.length > max) {
    text = `${text.slice(0, max)}\n…（面相资料超过 ${max} 字预算，已截断；可调整客户端资料预算）`;
  }
  return makeResult(text, core.length + picked.length, [...core.map((x) => x.source), ...picked.map((x) => x.source)]);
}

// ─────────────────────────────────────────────────────────────
// 塔罗
// ─────────────────────────────────────────────────────────────
function cardNamesFromFacts(facts: string): string[] {
  const out: string[] = [];
  const re = /^-\s*[^：:\n]+[：:]\s*([^（(\n]+)[（(]/gm;
  let m: RegExpExecArray | null;
  while ((m = re.exec(facts))) {
    const name = m[1].trim();
    if (name && !out.includes(name)) out.push(name);
  }
  return out;
}

function buildTarot(question: string, facts: string): ShushuRefs {
  const data = loadJson<TarotData>('tarot');
  if (!data) return makeResult('', 0, []);
  const cards = data.cards || [];
  const names = cardNamesFromFacts(facts);
  const byName = new Map<string, TarotCard>();
  for (const c of cards) {
    byName.set(c.name, c);
    if (c.book_name) byName.set(c.book_name, c);
  }
  const pickedCards: TarotCard[] = [];
  for (const n of names) {
    const c = byName.get(n) || byName.get(n.replace('星币', '钱币')) || byName.get(n.replace('侍从', '侍者'));
    if (c && !pickedCards.includes(c)) pickedCards.push(c);
  }

  const parts: string[] = [];
  let chars = 0;
  for (const c of pickedCards) {
    let body = c.text.trim();
    if (body.length > 2400) body = `${body.slice(0, 2400)}\n…（本节后接附录，已截取牌义正文）`;
    const piece = `──《塔罗葵花宝典》 · ${c.book_name || c.name}牌义 ──\n${body}`;
    if (chars + piece.length > 24000) break;
    parts.push(piece);
    chars += piece.length;
  }

  const terms = extractTerms(`${question} ${facts} 牌阵 正位 逆位 解牌`, ['牌阵', '正位', '逆位', '塔罗', '大牌', '小牌', '权杖', '圣杯', '宝剑', '钱币', '星币', '侍者', '侍从', '骑士', '王后', '国王'], 50);
  const general = selectChunks(data.chunks || [], terms, 4000, question.slice(0, 24), 3, 2);
  const generalText = renderChunks('【牌阵与解牌通则】', general, 4000);

  let text = header('塔罗');
  if (parts.length) text += `\n\n【一、本阵牌义（逐张）】\n${parts.join('\n\n')}`;
  if (generalText.text) text += `\n\n【二、牌阵与解牌通则】\n${generalText.text.replace('【牌阵与解牌通则】', '').trim()}`;
  if (text.length > 30000) text = `${text.slice(0, 30000)}\n…（塔罗资料超过 30000 字预算，已截断）`;
  return makeResult(text, pickedCards.length + general.length, [
    '塔罗葵花宝典',
    ...pickedCards.map((c) => c.name),
  ]);
}

// ─────────────────────────────────────────────────────────────
// 八字
// ─────────────────────────────────────────────────────────────
function buildBazi(question: string, facts: string): ShushuRefs {
  const data = loadJson<CorpusData>('bazi');
  if (!data?.chunks?.length) return makeResult('', 0, []);
  const terms = extractTerms(`${question} ${facts.slice(0, 1800)}`, BAZI_TERMS, 80);
  const picked = selectChunks(data.chunks, terms, 14000, question.slice(0, 24), 12, 4);
  const body = renderChunks(header('子平八字古籍'), picked, 14000);
  const core = (data.core || [])
    .filter((x) => x.text)
    .map((x) => `──《${x.source}》 · ${x.title} ──\n${x.text}`)
    .join('\n\n');
  const text = core ? `${body.text}\n\n【子平总纲（必读骨架）】\n${core}` : body.text;
  return makeResult(text, picked.length + (data.core?.length || 0), [...(data.core || []).map((x) => x.source), ...picked.map((c) => c.source)]);
}

// ─────────────────────────────────────────────────────────────
// 梅花易数
// ─────────────────────────────────────────────────────────────
function buildMeihua(question: string, facts: string): ShushuRefs {
  const data = loadJson<CorpusData>('meihua');
  if (!data?.chunks?.length) return makeResult('', 0, []);
  const terms = extractTerms(`${question} ${facts}`, MEIHUA_TERMS, 70);
  const picked = selectChunks(data.chunks, terms, 11000, question.slice(0, 24), 8, 4);
  const body = renderChunks(header('梅花易数古籍'), picked, 11000);
  const core = (data.core || [])
    .filter((x) => x.text)
    .map((x) => `──《${x.source}》 · ${x.title} ──\n${x.text}`)
    .join('\n\n');
  const text = core ? `${body.text}\n\n【体用总纲（必读骨架）】\n${core}` : body.text;
  return makeResult(text, picked.length + (data.core?.length || 0), [...(data.core || []).map((x) => x.source), ...picked.map((c) => c.source)]);
}

// ─────────────────────────────────────────────────────────────
// 皇极经世
// ─────────────────────────────────────────────────────────────
function buildHuangji(question: string, facts: string): ShushuRefs {
  const data = loadJson<CorpusData>('huangji');
  if (!data?.chunks?.length) return makeResult('', 0, []);
  const q = question || '元会运世 先天 卦气 经世';
  const terms = extractTerms(`${q} ${facts}`, HUANGJI_TERMS, 60);
  const picked = selectChunks(data.chunks, terms, 10000, q.slice(0, 24), 7, 4);
  const body = renderChunks(header('皇极经世 / 易通变'), picked, 11000);
  return makeResult(body.text, picked.length, picked.map((c) => c.source));
}

/**
 * 统一入口。只在完整模式调用；快速模式返回空。
 */
function buildLoadedReferences(
  method: ShushuRefMethod,
  question: string,
  facts: string,
  options?: { full?: boolean; xiangKind?: string },
): ShushuRefs {
  const empty = makeResult('', 0, []);
  if (options?.full === false) return empty;
  try {
    switch (method) {
      case 'xiangtu':
      case 'xiangshu':
        return buildFace(question, facts, options?.xiangKind);
      case 'tarot':
        return buildTarot(question, facts);
      case 'bazi':
        return buildBazi(question, facts);
      case 'meihua':
        return buildMeihua(question, facts);
      case 'huangji':
        return buildHuangji(question, facts);
      default:
        return empty;
    }
  } catch {
    return empty;
  }
}


const FILE_BY_METHOD: Partial<Record<ShushuRefMethod, string>> = {
  xiangtu: 'face',
  xiangshu: 'face',
  tarot: 'tarot',
  bazi: 'bazi',
  meihua: 'meihua',
  huangji: 'huangji',
};

/**
 * 客户端完整解读入口：先按方法加载随客户端打包的语料，再在本地检索。
 * 只返回命中的原文片段（text），由调用方放在请求体 refsText 中上传；
 * 服务端不读取任何数据集，也不落库。
 */
export async function buildClientShushuReferences(
  method: ShushuRefMethod,
  question: string,
  facts: string,
  options?: { full?: boolean; xiangKind?: string },
): Promise<ShushuRefs> {
  const empty = makeResult('', 0, []);
  if (options?.full === false) return empty;
  const file = FILE_BY_METHOD[method];
  if (!file) return empty;
  await ensureData(file);
  try {
    return buildLoadedReferences(method, question, facts, options);
  } catch {
    return empty;
  }
}
