/**
 * 本地资料检索（RAG-lite）——把站内「所有资料」按当前命盘 + 用户问题挑相关段落喂给 AI。
 *
 * 数据来源：
 *  1) 古籍原典：lib/classics（《骨髓赋》《紫微斗数全集》《紫微斗数全书》）
 *  2) 倪师《天纪》：模块章节要点 + 倪师语录（lib/nihai/tianji）
 *  3) 倪师《人纪》：针灸经验穴 / 汉唐方剂（lib/nihai/renji，仅健康类提问时纳入）
 *  4) 合盘知识：夫妻宫断语与四化（lib/ziwei/heming-knowledge，仅婚姻感情类提问时纳入）
 *  5) 星曜速览：14 主星一句话定性（lib/seo/knowledge）
 *
 * 设计约束：
 *  - 只做关键词检索与排序，不做任何命理推断；推断交给模型，事实来自排盘引擎。
 *  - 严格字数预算（默认 3400 字），避免 prompt 过长把首字时间拖垮（之前 v4 注入就踩过）。
 *  - 每段都带出处（书名 + 章节），模型引用必须能落到具体来源，不能杜撰。
 *  - 数据缺失 / 结构异常一律静默降级为空参考，绝不影响解读主流程。
 */

import type { ZiweiChart } from '@/lib/ziwei/types';
import { ALL_BOOKS } from '@/lib/classics';
import {
  TIANJI_MODULES,
  TIANJI_QUOTES,
  FENGSHUI_ENTRIES,
  HEXAGRAMS,
} from '@/lib/nihai/tianji';
import { DIJI_MODULES } from '@/lib/nihai/diji';
import {
  RENJI_MODULES,
  ACU_EXPERIENCES,
  TRANS_NEEDLING,
  HANTANG_FORMULAS,
  CLASSIC_FORMULAS,
} from '@/lib/nihai/renji';
import { STAR_IN_FUQI_GU, SIHUA_IN_FUQI_GU } from '@/lib/ziwei/heming-knowledge';
import { STAR_BRIEF_SEO } from '@/lib/seo/knowledge';

/**
 * 引擎判定出的格局（结构化传入，避免本模块直接依赖带 server-only 守卫的 patterns.ts）。
 * 与 lib/ziwei/patterns.ts 的 Pattern 保持结构兼容。
 */
export interface PatternRef {
  name: string;
  level: 'excellent' | 'good' | 'neutral' | 'caution';
  description: string;
  palaces?: string[];
  source?: string;
}

/** 本地资料参考的总字数上限（可用 AI_REF_BUDGET_CHARS 覆盖） */
const BUDGET_CHARS = Math.max(800, Number(process.env.AI_REF_BUDGET_CHARS) || 3400);

/**
 * 完整解读的全量资料预算。站内现有古籍 + 倪师三纪 + 合盘资料全量约 6–9 万字，
 * 默认 90000 字足以全部装入；可用 AI_FULL_REF_BUDGET_CHARS 调小以适配小上下文模型。
 */
const FULL_BUDGET_CHARS = Math.max(12000, Number(process.env.AI_FULL_REF_BUDGET_CHARS) || 90000);

export interface RefStats {
  classics: number;
  tianji: number;
  quotes: number;
  heming: number;
  renji: number;
  fengshui: number;
  stars: number;
  patterns: number;
  chars: number;
}

export interface LocalRefs {
  /** 可直接作为 system 消息的片段；无命中时为空串 */
  text: string;
  stats: RefStats;
}

/** 提问主题 → 关注的宫位与检索词 */
const TOPIC_RULES: { id: string; words: string[]; palaces: string[] }[] = [
  { id: 'career', words: ['事业', '工作', '职业', '升迁', '创业', '老板', '求职', '跳槽', '职场', '公司', '体制', '官运'], palaces: ['官禄'] },
  { id: 'wealth', words: ['财运', '赚钱', '收入', '投资', '理财', '破财', '积蓄', '钱', '薪资', '加薪', '负债'], palaces: ['财帛'] },
  { id: 'marriage', words: ['婚姻', '感情', '夫妻', '配偶', '结婚', '离婚', '对象', '另一半', '恋爱', '合盘', '桃花'], palaces: ['夫妻'] },
  { id: 'health', words: ['健康', '身体', '生病', '病', '疾厄', '养生', '中医', '失眠', '肝', '胃', '心脏'], palaces: ['疾厄'] },
  { id: 'children', words: ['子女', '孩子', '生育', '怀孕', '后代'], palaces: ['子女'] },
  { id: 'parents', words: ['父母', '长辈', '爸爸', '妈妈', '父亲', '母亲'], palaces: ['父母'] },
  { id: 'siblings', words: ['兄弟', '姐妹', '朋友', '同事', '合伙', '交友', '人际'], palaces: ['兄弟', '交友'] },
  { id: 'travel', words: ['迁移', '外出', '出国', '搬', '异乡', '外地', '出行'], palaces: ['迁移'] },
  { id: 'property', words: ['田宅', '房子', '房产', '置业', '买房', '租', '家运'], palaces: ['田宅'] },
  { id: 'mind', words: ['福德', '心境', '精神', '焦虑', '压力', '享受', '快乐'], palaces: ['福德'] },
  { id: 'study', words: ['学业', '考试', '读书', '升学', '考运', '论文'], palaces: ['官禄'] },
];

const MING = '命宫';

interface Ctx {
  majorStars: string[];
  minorStars: string[];
  palaceNames: string[];
  focusPalaces: string[];
  extraTerms: string[];
  patternNames: string[];
  topics: string[];
  question: string;
}

function collectContext(chart: ZiweiChart, question: string, detectedPatterns?: PatternRef[]): Ctx {
  const major = new Set<string>();
  const minor = new Set<string>();
  const palaces = new Set<string>();

  for (const p of chart.palaces ?? []) {
    if (p?.name) palaces.add(p.name);
    for (const s of p?.stars ?? []) {
      const name = (s?.name || '').trim();
      if (name.length < 2) continue;
      if (s.type === 'major') major.add(name);
      else minor.add(name);
    }
  }

  const q = question || '';
  const topics: string[] = [];
  const focus = new Set<string>([MING]);
  const extra = new Set<string>();

  for (const rule of TOPIC_RULES) {
    const hit = rule.words.find((w) => q.includes(w));
    if (!hit) continue;
    topics.push(rule.id);
    extra.add(hit);
    for (const p of rule.palaces) {
      for (const name of palaces) if (name.includes(p)) focus.add(name);
    }
  }

  // 大限 / 流年类提问：把当前大限所在宫也纳入重点
  if (/大限|流年|今年|明年|近几年|未来/.test(q)) {
    const cur = chart.daXians?.[chart.currentDaXianIndex];
    if (cur?.palaceName) for (const name of palaces) if (name.includes(cur.palaceName)) focus.add(name);
    extra.add('大限');
  }

  // 本盘已成立的格局名（含去「格」的写法）：命中即高权重，保证格局原文能排到前面
  const patternNames = (detectedPatterns ?? [])
    .map((p) => p.name.trim())
    .flatMap((n) => (n.endsWith('格') ? [n, n.slice(0, -1)] : [n]))
    .filter((n) => n.length >= 2);

  return {
    majorStars: [...major],
    minorStars: [...minor],
    palaceNames: [...palaces],
    focusPalaces: [...focus],
    extraTerms: [...extra],
    patternNames,
    topics,
    question: q,
  };
}

/**
 * 相关度打分：
 *   本盘格局名 8 分（最关键，古籍常以格局立篇）
 *   主星 3 分（最多计 3 颗，避免「总论罗列星曜」的段落虚高）
 *   其余星曜 1.2 分、重点宫位 2.5 分、普通宫位 0.6 分、主题词 2 分
 */
function score(text: string, ctx: Ctx): number {
  if (!text) return 0;
  let s = 0;
  for (const pn of ctx.patternNames) if (text.includes(pn)) s += 8;
  let majorHit = 0;
  for (const st of ctx.majorStars) {
    if (!text.includes(st)) continue;
    majorHit += 1;
    if (majorHit <= 3) s += 3;
  }
  for (const st of ctx.minorStars) if (text.includes(st)) s += 1.2;
  for (const pn of ctx.focusPalaces) if (text.includes(pn)) s += 2.5;
  for (const pn of ctx.palaceNames) {
    if (!ctx.focusPalaces.includes(pn) && text.includes(pn)) s += 0.6;
  }
  for (const t of ctx.extraTerms) if (text.includes(t)) s += 2;
  return s;
}

type Hit = { source: string; text: string; score: number };

/** 归一化后的 12 字滑窗指纹：用于识别同一段原文被多本古籍收录 */
function shingles(norm: string): Set<string> {
  const s = new Set<string>();
  for (let i = 0; i + 12 <= norm.length; i++) s.add(norm.slice(i, i + 12));
  return s;
}

const PUNCT_RE = /[，。；：、！？\s「」『』（）()“”‘’·]/g;

/** 按分数取前 N 条，受条数与字数双重预算约束（含近似去重） */
function take(hits: Hit[], maxItems: number, budget: number): Hit[] {
  const sorted = [...hits].sort((a, b) => b.score - a.score || a.source.localeCompare(b.source));
  const out: Hit[] = [];
  const seen = new Set<string>();
  const shingleSets: Set<string>[] = [];
  let used = 0;
  for (const h of sorted) {
    if (out.length >= maxItems) break;
    const norm = h.text.replace(PUNCT_RE, '');
    const sh = shingles(norm);
    // 同一段原文被多本古籍收录（措辞几乎相同）时只留分数最高的一条
    const dup = shingleSets.some((prev) => {
      for (const g of sh) if (prev.has(g)) return true;
      return false;
    });
    if (seen.has(h.text) || dup) continue;
    if (used + h.text.length > budget) continue;
    seen.add(h.text);
    shingleSets.push(sh);
    out.push(h);
    used += h.text.length;
  }
  return out;
}

/** 古籍原典：逐段打分，取最相关原文 */
function pickClassics(ctx: Ctx): Hit[] {
  const hits: Hit[] = [];
  for (const book of ALL_BOOKS) {
    for (const ch of book.chapters) {
      for (const p of ch.paragraphs) {
        const s = score(p.text, ctx);
        if (s < 3) continue;
        hits.push({ source: `《${book.title}·${ch.title}》`, text: p.text, score: s });
      }
    }
  }
  return take(hits, 6, 1500);
}

/** 倪师《天纪》：章节要点（紫微斗数模块加权）*/
function pickTianjiChapters(ctx: Ctx): Hit[] {
  const hits: Hit[] = [];
  for (const mod of TIANJI_MODULES) {
    for (const ch of mod.chapters ?? []) {
      const hay = [ch.title, ch.subtitle ?? '', ch.description, ...(ch.keyPoints ?? []), ...(ch.quotes ?? [])].join('　');
      let s = score(hay, ctx);
      if (mod.slug === 'ziwei') s *= 1.6;
      if (s < 3) continue;
      const points = (ch.keyPoints ?? []).slice(0, 4).join('；');
      const quotes = (ch.quotes ?? []).slice(0, 1).map((t) => `「${t}」`).join('');
      hits.push({
        source: `倪师《天纪》·${mod.name}/${ch.title}`,
        text: points + (quotes ? `；倪师原话：${quotes}` : ''),
        score: s,
      });
    }
  }
  return take(hits, 3, 900);
}

/** 倪师语录：按命盘关键词命中 */
function pickQuotes(ctx: Ctx): Hit[] {
  const hits: Hit[] = [];
  for (const q of TIANJI_QUOTES) {
    const s = score(q.text, ctx);
    if (s < 3) continue;
    hits.push({ source: `倪师语录（${q.topic}）`, text: q.text, score: s });
  }
  const picked = take(hits, 4, 500);
  if (picked.length >= 2) return picked;
  // 命中不足时补两条紫微斗数总纲语录，保证方法论口径在场
  const extra = TIANJI_QUOTES.filter((q) => q.topic === '紫微斗数').slice(0, 2 - picked.length);
  return [...picked, ...extra.map((q) => ({ source: '倪师语录（紫微斗数）', text: q.text, score: 1 }))];
}

/** 婚姻感情类：夫妻宫断语（星曜 + 四化） */
function pickHeming(chart: ZiweiChart, ctx: Ctx): Hit[] {
  if (!ctx.topics.includes('marriage')) return [];
  const fuqi = (chart.palaces ?? []).find((p) => p.name.includes('夫妻'));
  if (!fuqi) return [];

  const hits: Hit[] = [];
  const major = (fuqi.stars ?? []).filter((s) => s.type === 'major').map((s) => s.name);
  const star = major[0] || (fuqi.borrowedStars ?? [])[0];
  if (star && STAR_IN_FUQI_GU[star]) {
    const k = STAR_IN_FUQI_GU[star];
    hits.push({
      source: `夫妻宫断语·${star}${fuqi.isEmpty ? '（空宫借星）' : ''}`,
      text: `${k.summary}；吉象：${k.good}；凶象：${k.bad}${k.ni_quote ? `；倪师原话：「${k.ni_quote}」` : ''}`,
      score: 6,
    });
  }
  const hua = (fuqi.stars ?? []).find((s) => s.siHua)?.siHua;
  const huaText = hua ? (SIHUA_IN_FUQI_GU as Record<string, string>)[`化${hua}`] : undefined;
  if (hua && huaText) {
    hits.push({
      source: `夫妻宫四化·化${hua}`,
      text: huaText,
      score: 5,
    });
  }
  return take(hits, 2, 700);
}

/** 健康类：倪师《人纪》针灸经验（仅传统理论说明，不作诊疗依据） */
function pickRenji(ctx: Ctx): Hit[] {
  if (!ctx.topics.includes('health')) return [];
  const q = ctx.question;
  const hits: Hit[] = [];
  for (const a of ACU_EXPERIENCES) {
    if (!a.condition || a.condition.length < 2) continue;
    if (!q.includes(a.condition)) continue;
    hits.push({ source: `倪师《人纪》针灸经验·${a.category}`, text: `${a.condition} → ${a.acupoints}`, score: 5 });
  }
  if (hits.length === 0) {
    // 问题里没有具体症名时，给两条与疾厄宫联动最常用的调养穴组
    for (const a of ACU_EXPERIENCES.filter((x) => /失眠|脾胃|疲劳|头痛/.test(x.condition)).slice(0, 2)) {
      hits.push({ source: `倪师《人纪》针灸经验·${a.category}`, text: `${a.condition} → ${a.acupoints}`, score: 3 });
    }
  }
  return take(hits, 3, 400);
}

/** 堪舆类：仅问题涉及风水阳宅时纳入 */
function pickFengshui(ctx: Ctx): Hit[] {
  if (!/风水|阳宅|搬家|办公室|卧室|床位|居家/.test(ctx.question)) return [];
  const hits: Hit[] = [];
  for (const e of FENGSHUI_ENTRIES) {
    const hay = [e.title, e.description, ...(e.keyPoints ?? [])].join('　');
    const s = score(hay, ctx) + 3;
    hits.push({ source: `倪师《天纪》·堪舆/${e.title}`, text: (e.keyPoints ?? []).slice(0, 3).join('；') || e.description, score: s });
  }
  return take(hits, 2, 400);
}

/** 引擎已判定的格局（含古籍出处）：给模型一手依据，避免它自己重新判格判错 */
function pickPatterns(patterns: PatternRef[] | undefined): Hit[] {
  const weight: Record<string, number> = { excellent: 4, good: 3, caution: 2.5, neutral: 1.5 };
  const hits: Hit[] = (patterns ?? []).map((p) => ({
    source: `格局·${p.name}${p.palaces?.length ? `（${p.palaces.join('、')}）` : ''}`,
    text: `${p.description}${p.source ? `（出处：${p.source}）` : ''}`,
    score: weight[p.level] ?? 1,
  }));
  return take(hits, 4, 700);
}

/** 星曜速览：命宫与身宫主星的一句话定性 */
function pickStarBriefs(chart: ZiweiChart): Hit[] {
  const hits: Hit[] = [];
  for (const p of chart.palaces ?? []) {
    if (!p.isMingGong && !p.isShenGong) continue;
    const star = (p.stars ?? []).find((s) => s.type === 'major')?.name;
    const brief = star ? STAR_BRIEF_SEO[star] : undefined;
    if (star && brief) hits.push({ source: `${p.name}主星速览·${star}`, text: brief, score: p.isMingGong ? 5 : 4 });
  }
  return take(hits, 2, 200);
}

// ─────────────────────────────────────────────────────────────
// 完整解读：全量资料
// ─────────────────────────────────────────────────────────────

interface FullCorpus {
  text: string;
  counts: Pick<RefStats, 'classics' | 'tianji' | 'quotes' | 'heming' | 'renji' | 'fengshui' | 'stars'>;
}

let fullCorpusCache: FullCorpus | null = null;

/**
 * 把站内全部书籍与倪师资料拼成一个只读资料块。
 * 只做资料搬运，不做筛选；按「古籍 → 天纪 → 地纪 → 人纪 → 语录/堪舆 → 合盘」排序，
 * 保证预算不足时先保留最核心的原典。
 */
function getFullCorpus(): FullCorpus {
  if (fullCorpusCache) return fullCorpusCache;

  const s: string[] = [];
  let classicsCount = 0;
  let tianjiCount = 0;
  let quotesCount = 0;
  let hemingCount = 0;
  let renjiCount = 0;
  let fengshuiCount = 0;

  s.push('════════ 一、古籍原典（全量） ════════');
  for (const book of ALL_BOOKS) {
    s.push(`\n《${book.title}》 ${book.dynasty} · ${book.author}`);
    s.push(book.intro);
    for (const ch of book.chapters) {
      s.push(`\n【${ch.title}】${ch.subtitle ? `（${ch.subtitle}）` : ''}`);
      for (const p of ch.paragraphs) {
        s.push(p.text);
        classicsCount += 1;
      }
    }
  }

  const pushModules = (title: string, modules: typeof TIANJI_MODULES) => {
    s.push(`\n════════ ${title} ════════`);
    for (const mod of modules) {
      s.push(`\n【${mod.name}】${mod.subtitle}｜${mod.description}`);
      for (const d of mod.details ?? []) s.push(d);
      for (const ch of mod.chapters ?? []) {
        const points = (ch.keyPoints ?? []).map((x) => `· ${x}`).join('\n');
        const quotes = (ch.quotes ?? []).map((x) => `倪师原话：「${x}」`).join('\n');
        s.push(`\n◆ ${ch.title}${ch.subtitle ? `（${ch.subtitle}）` : ''}\n${ch.description}${points ? `\n${points}` : ''}${quotes ? `\n${quotes}` : ''}`);
        tianjiCount += 1;
      }
    }
  };

  pushModules('二、倪师《天纪》课程全量', TIANJI_MODULES);
  pushModules('三、倪师《地纪》全量', DIJI_MODULES);
  pushModules('四、倪师《人纪》课程全量', RENJI_MODULES);

  s.push('\n════════ 五、倪师语录（全量） ════════');
  for (const q of TIANJI_QUOTES) {
    s.push(`「${q.text}」（${q.topic}）`);
    quotesCount += 1;
  }

  s.push('\n════════ 六、倪师《天纪》堪舆条目（全量） ════════');
  for (const e of FENGSHUI_ENTRIES) {
    s.push(`【${e.title}】${e.description}${(e.keyPoints ?? []).length ? `\n${e.keyPoints.join('；')}` : ''}`);
    fengshuiCount += 1;
  }

  s.push('\n════════ 七、易经六十四卦（全量） ════════');
  for (const h of HEXAGRAMS) {
    s.push(`第${h.number}卦 ${h.name}（${h.composition}）：${h.meaning}\n倪师讲解：${h.niInterpretation}\n断事要诀：${h.divination}`);
  }

  s.push('\n════════ 八、夫妻宫合盘知识（全量） ════════');
  for (const [star, k] of Object.entries(STAR_IN_FUQI_GU)) {
    s.push(`【${star}入夫妻宫】${k.summary}\n吉象：${k.good}\n凶象：${k.bad}\n配偶特质：${k.spouse_traits}\n婚期：${k.timing}${k.ni_quote ? `\n倪师原话：「${k.ni_quote}」` : ''}`);
    hemingCount += 1;
  }
  for (const [hua, text] of Object.entries(SIHUA_IN_FUQI_GU)) {
    s.push(`【夫妻宫${hua}】${text}`);
    hemingCount += 1;
  }

  s.push('\n════════ 九、倪师《人纪》针灸经验（全量，仅传统理论） ════════');
  for (const a of ACU_EXPERIENCES) {
    s.push(`${a.condition} → ${a.acupoints}（${a.category}）${a.note ? `；${a.note}` : ''}`);
    renjiCount += 1;
  }

  s.push('\n════════ 十、倪师《人纪》透针、汉唐方与经典方（全量，仅传统理论） ════════');
  for (const t of TRANS_NEEDLING) {
    s.push(`透针：${t.combo}｜主治：${t.indication}${t.supporting ? `｜配穴：${t.supporting}` : ''}`);
    renjiCount += 1;
  }
  for (const f of HANTANG_FORMULAS) {
    s.push(`汉唐方：${f.name}｜主治：${f.indication}${f.theory ? `｜理论：${f.theory}` : ''}${f.ingredients ? `｜成分：${f.ingredients}` : ''}`);
    renjiCount += 1;
  }
  for (const f of CLASSIC_FORMULAS) {
    s.push(`经方：${f.name}｜出处：${f.source}｜组成：${f.composition}｜主治：${f.indication}${f.niUsage ? `｜倪师用法：${f.niUsage}` : ''}`);
    renjiCount += 1;
  }

  s.push('\n════════ 十一、十四主星速览（全量） ════════');
  for (const [star, brief] of Object.entries(STAR_BRIEF_SEO)) {
    s.push(`${star}：${brief}`);
  }

  const text = s.join('\n');
  fullCorpusCache = {
    text,
    counts: {
      classics: classicsCount,
      tianji: tianjiCount,
      quotes: quotesCount,
      heming: hemingCount,
      renji: renjiCount,
      fengshui: fengshuiCount,
      stars: Object.keys(STAR_BRIEF_SEO).length,
    },
  };
  return fullCorpusCache;
}

/** 完整解读：全量资料块 + 本盘格局。 */
function buildFullReferences(chart: ZiweiChart, detectedPatterns?: PatternRef[]): LocalRefs {
  const corpus = getFullCorpus();
  const patterns = pickPatterns(detectedPatterns);

  const header = `【本地资料参考 · 完整解读全量版（本机全部古籍与倪师文献原文，供对照引用；它不等于本盘事实，与盘面冲突时以命盘事实为准）】
引用规范：只能原样引用下列「出处 + 原句」；不得补写卷次、条号、集数、时间戳等本块未给出的细节；
本块没有的原句，不得加引号冒充原文，可改用自己的话概述并注明「依古法通说」。
《人纪》医学内容只作传统理论说明，不得作为诊断、处方或用药建议。`;

  const patternBlock = patterns.length
    ? `\n\n════════ 本盘已判定格局（引擎结果，含出处） ════════\n${patterns.map((h) => `${h.source}：${h.text}`).join('\n')}`
    : '';

  let text = `${header}\n\n${corpus.text}${patternBlock}`;
  if (text.length > FULL_BUDGET_CHARS) {
    text = `${text.slice(0, FULL_BUDGET_CHARS)}\n…（全量资料超过 ${FULL_BUDGET_CHARS} 字预算，已截断；可用 AI_FULL_REF_BUDGET_CHARS 调整）`;
  }

  return {
    text,
    stats: {
      ...corpus.counts,
      patterns: patterns.length,
      chars: text.length,
    },
  };
}

/**
 * 生成本地资料参考块。传入最近一条用户提问，用于判定主题与检索词。
 * 任何异常都返回空参考（不阻断解读）。
 */
export function buildLocalReferences(
  chart: ZiweiChart,
  question: string,
  detectedPatterns?: PatternRef[],
  options?: { full?: boolean },
): LocalRefs {
  const empty: LocalRefs = {
    text: '',
    stats: { classics: 0, tianji: 0, quotes: 0, heming: 0, renji: 0, fengshui: 0, stars: 0, patterns: 0, chars: 0 },
  };

  try {
    if (options?.full) return buildFullReferences(chart, detectedPatterns);
    const ctx = collectContext(chart, question || '', detectedPatterns);
    const classics = pickClassics(ctx);
    const tianji = pickTianjiChapters(ctx);
    const quotes = pickQuotes(ctx);
    const heming = pickHeming(chart, ctx);
    const renji = pickRenji(ctx);
    const fengshui = pickFengshui(ctx);
    const patterns = pickPatterns(detectedPatterns);
    const stars = pickStarBriefs(chart);

    const sections: string[] = [];

    if (stars.length) {
      sections.push(['— 星曜定性 —', ...stars.map((h) => `${h.source}：${h.text}`)].join('\n'));
    }
    if (patterns.length) {
      sections.push(
        ['— 引擎已判定格局（含古籍出处） —', ...patterns.map((h) => `${h.source}：${h.text}`)].join('\n'),
      );
    }
    if (classics.length) {
      sections.push(
        ['— 古籍原典 —', ...classics.map((h, i) => `${i + 1}) ${h.source}：${h.text}`)].join('\n'),
      );
    }
    if (tianji.length) {
      sections.push(
        ['— 倪师《天纪》课程要点 —', ...tianji.map((h, i) => `${i + 1}) ${h.source}：${h.text}`)].join('\n'),
      );
    }
    if (quotes.length) {
      sections.push(['— 倪师语录 —', ...quotes.map((h) => `「${h.text}」（${h.source}）`)].join('\n'));
    }
    if (heming.length) {
      sections.push(['— 夫妻宫专题 —', ...heming.map((h) => `${h.source}：${h.text}`)].join('\n'));
    }
    if (renji.length) {
      sections.push(
        [
          '— 倪师《人纪》传统医学（仅作理论参考，不得作为诊断或用药建议） —',
          ...renji.map((h) => `${h.source}：${h.text}`),
        ].join('\n'),
      );
    }
    if (fengshui.length) {
      sections.push(['— 倪师《天纪》堪舆 —', ...fengshui.map((h) => `${h.source}：${h.text}`)].join('\n'));
    }

    if (sections.length === 0) return empty;

    let text = `【本地资料参考（本机古籍与倪师文献原文摘录，供对照引用；它不等于本盘事实，与盘面冲突时以命盘事实为准）】
引用规范：只能原样引用下列「出处 + 原句」；不得补写卷次、条号、集数、时间戳等本块未给出的细节；
本块没有的原句，不得加引号冒充原文，可改用自己的话概述并注明「依古法通说」。
${sections.join('\n\n')}`;
    if (text.length > BUDGET_CHARS) text = `${text.slice(0, BUDGET_CHARS)}\n…（资料过长已截断）`;

    return {
      text,
      stats: {
        classics: classics.length,
        tianji: tianji.length,
        quotes: quotes.length,
        heming: heming.length,
        renji: renji.length,
        fengshui: fengshui.length,
        stars: stars.length,
        patterns: patterns.length,
        chars: text.length,
      },
    };
  } catch {
    return empty;
  }
}
