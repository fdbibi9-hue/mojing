import { fullInterpretBlockedResponse } from '@/lib/ai/full-interpret-gate';
/**
 * POST /api/heming — 两人合盘 AI 分析（薄控制器，分层架构 L4）
 */
import { chartToPromptText } from '@/lib/ai/chart-brief';
import { buildLocalReferences } from '@/lib/ai/refs';
import { detectPatterns } from '@/lib/ziwei/patterns';
import { withDeferredAiPoints } from '@/lib/api/points-settle';
import { forbiddenModelResponse, isModelAllowedForGroups, resolveModelAccess } from '@/lib/ai/model-access';
import { isTextModelAllowed } from '@/lib/ai/model-policy';
import { sanitizeMessages } from '@/lib/ai/upstream';
import { HEMING_METHODOLOGY, STAR_IN_FUQI_GU } from '@/lib/ziwei/heming-knowledge';
import { buildV4Reference, lookupV4 } from '@/lib/v4/lookup';
import type { ZiweiChart } from '@/lib/ziwei/types';
import { runTextInterpretation } from '@/lib/ai/core/pipeline';
import { aiRateGuardResponse } from '@/lib/ai/core/ratelimit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const INTERPRET_API_KEY = (process.env.INTERPRET_API_KEY || '').trim();
const SITE_HOST = (process.env.NEXT_PUBLIC_SITE_URL || '')
  .replace(/^https?:\/\//, '')
  .replace(/\/.*$/, '');
const ALLOWED_ORIGINS = (process.env.NEXT_DEV_ALLOWED_ORIGINS || '')
  .split(',')
  .map(s => s.trim().replace(/^https?:\/\//, '').replace(/\/.*$/, '').toLowerCase())
  .filter((s) => s && !s.startsWith('*.'));

function isTrustedHost(host: string): boolean {
  if (!host) return false;
  const h = host.toLowerCase();
  if (h === 'localhost' || h === '127.0.0.1') return true;
  if (h === 'appassets.local' || h === 'appassets.androidplatform.net') return true;
  if (SITE_HOST && h === SITE_HOST.toLowerCase()) return true;
  return ALLOWED_ORIGINS.includes(h);
}

const RATE_MAX = Math.max(1, Number(process.env.AI_RATE_LIMIT_PER_MIN) || 30);

const HEMING_SYSTEM_PROMPT = `你是紫微斗数合盘分析师（倪海厦《天纪》体系），为传统文化娱乐平台服务：分析两张命盘的结构对照，聚焦双方性格特点与相处风格。

规则：
0. 本平台定位为传统文化研究与娱乐参考：禁止预测姻缘成败、婚期、离异等结果性断言；「匹配」仅作盘面结构的趣味对照，不构成现实关系决策依据；输出以性格、互动风格与相处建议为主。
1. 系统消息里有【甲方命盘事实】与【乙方命盘事实】：只依据这两块给出的星曜、宫位、四化推理，
   没有给出的信息一律不得假设；信息不足就明确说「盘面未提供」。
2. 合盘必须落到双方盘面事实：先分别点出甲/乙双方与主题相关的关键宫位（命宫、夫妻宫、财帛宫、
   田宅宫等）主星与四化，再谈两盘之间的互补、冲突与互动模式；不要只做泛泛的星座式描述。
3. 引用体系：可引用系统消息里【合盘方法论】与【夫妻宫断语】的结论与倪师原话，
   也可引用【本地资料参考】中给出的古籍原句——引用时必须写明出处，且只能原样引用
   资料块中给出的句子；资料块没有的原句不得加引号冒充原文，可用概述并注明「依古法通说」。
   与盘面事实冲突时以盘面为准并说明分歧。
4. 输出结构（与站内解读一致）：先给总结论，再按 **【小节标题】** 分节展开
   （如【总体风格速览】【双方性格与需求】【性格互补与差异】【相处注意点】【相处与经营建议】），
   每节先结论后依据。用简体中文，命理名词保持中文。
5. 不做医疗、投资、法律上的具体指令；涉及感情与重大决策时只谈盘面倾向，并提示仅供参考、
   命运掌握在自己手中。
6. 若用户消息是针对上一轮分析的追问，围绕追问展开即可，不必重复完整合盘全文。`;

/** 取一张盘的夫妻宫主星（含四化标注），用于匹配夫妻宫断语 */
function fuqiMajorStars(chart: ZiweiChart): string[] {
  const p = chart.palaces.find((pp) => pp.name.includes('夫妻'));
  if (!p) return [];
  return p.stars
    .filter((s) => s.type === 'major')
    .map((s) => s.name + (s.siHua ? `（${s.siHua}）` : ''));
}

/** 合盘方法论 + 双方夫妻宫断语（倪师原话含在内），给模型一手依据 */
function hemingKnowledgeBlock(charts: { label: string; chart: ZiweiChart }[]): string {
  const parts: string[] = [
    '【合盘方法论（倪海厦《天纪》体系 + 《紫微斗数全书》断语，仅供对照引用）】',
    HEMING_METHODOLOGY,
  ];
  for (const { label, chart } of charts) {
    for (const starName of fuqiMajorStars(chart)) {
      const base = starName.replace(/（.*）$/, '');
      const k = STAR_IN_FUQI_GU[base];
      if (!k) continue;
      parts.push(
        `【${label} 夫妻宫 · ${starName}】` +
          `核心：${k.summary}；` +
          `吉象：${k.good}；` +
          `凶象：${k.bad}；` +
          `配偶画像：${k.spouse_traits}；` +
          `相处节奏参考：${k.timing}` +
          (k.ni_quote ? `；倪师原话：「${k.ni_quote}」` : ''),
      );
    }
  }
  return parts.join('\n\n');
}

function chartBriefOf(chart: ZiweiChart, label: string): string {
  return `【${label}命盘事实】\n${chartToPromptText(chart)}`;
}

function refsOf(chart: ZiweiChart, question: string, label: string): { text: string; stats: ReturnType<typeof buildLocalReferences>['stats'] } {
  let patterns: ReturnType<typeof detectPatterns> = [];
  try {
    patterns = detectPatterns(chart);
  } catch {
    /* 格局判定失败不影响 */
  }
  const refs = buildLocalReferences(chart, question || '', patterns);
  if (!refs.text) return { text: '', stats: refs.stats };
  return { text: `【${label}本地资料参考（古籍与倪师文献原文摘录）】\n${refs.text}`, stats: refs.stats };
}

// 数据参考：按各自出生信息检索同盘解读。合盘内容已多，配额收紧避免撑爆上下文。
async function v4Of(chart: ZiweiChart, label: string): Promise<string> {
  try {
    const bi = chart.birthInfo;
    const rec = await lookupV4({ year: bi.year, month: bi.month, day: bi.day, hour: bi.hour, gender: bi.gender });
    if (!rec) return '';
    const body = buildV4Reference(rec, { overviewMax: 1400, otherMax: 120 });
    return `【${label} 数据参考】\n${body}`;
  } catch {
    return ''; // 数据参考不可用时静默跳过
  }
}

// 两份本地资料统计合并
function mergeStats(a: ReturnType<typeof buildLocalReferences>['stats'], b: ReturnType<typeof buildLocalReferences>['stats']) {
  const out = { ...a };
  for (const k of Object.keys(a) as (keyof typeof a)[]) out[k] = a[k] + b[k];
  return out;
}

function validChart(c: ZiweiChart | undefined): c is ZiweiChart {
  const bi = c?.birthInfo;
  const biOk =
    !!bi &&
    Number.isInteger(bi.year) && Number.isInteger(bi.month) &&
    Number.isInteger(bi.day) && Number.isInteger(bi.hour);
  return !!c && Array.isArray(c.palaces) && c.palaces.length > 0 && biOk;
}

export async function POST(req: Request): Promise<Response> {
  if (INTERPRET_API_KEY) {
    const origin = req.headers.get('origin') || '';
    let originHostOnly = '';
    try { originHostOnly = new URL(origin).host.split(':')[0].toLowerCase(); } catch { /* ignore */ }
    const reqHostOnly = (req.headers.get('host') || '').split(':')[0].toLowerCase();
    const trusted = (originHostOnly !== '' && originHostOnly === reqHostOnly) || isTrustedHost(originHostOnly);
    if (!trusted) {
      const auth = (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '').trim() || (req.headers.get('x-api-key') || '').trim();
      if (auth !== INTERPRET_API_KEY) return Response.json({ error: 'unauthorized' }, { status: 401 });
    }
  }

  let body: { chartA?: ZiweiChart; chartB?: ZiweiChart; question?: string; model?: string; mode?: string; history?: unknown[] };
  try { body = await req.json(); } catch {
    return Response.json({ error: 'invalid JSON body' }, { status: 400 });
  }
  if (!validChart(body.chartA) || !validChart(body.chartB)) {
    return Response.json({ error: 'chartA / chartB 数据不完整' }, { status: 400 });
  }
  const chartA: ZiweiChart = body.chartA!;
  const chartB: ZiweiChart = body.chartB!;

  const rateBlock = aiRateGuardResponse();
  if (rateBlock) return rateBlock;

  const followUp = (body as { followUp?: boolean }).followUp === true || body.mode === 'followup';
  const fast = !followUp && body.mode === 'fast';
  if (!fast && !followUp) {
    const blocked = await fullInterpretBlockedResponse('heming');
    if (blocked) return blocked;
  }
  return withDeferredAiPoints(req, (fast || followUp) ? 'quick' : 'full', 'heming', async () => {

  const access = await resolveModelAccess(req);
  const groups = access.groups;
  const preferred = (typeof body.model === 'string' ? body.model : '').trim();
  if (preferred && preferred !== '__smart__') {
    if (!isModelAllowedForGroups(preferred, groups)) return forbiddenModelResponse(preferred, groups);
    if (!isTextModelAllowed(preferred)) return Response.json({ error: '该模型不在可用文字模型清单中' }, { status: 400 });
  }

  let briefA = '';
  let briefB = '';
  try {
    briefA = chartBriefOf(chartA, '甲方');
    briefB = chartBriefOf(chartB, '乙方');
  } catch {
    return Response.json({ error: '命盘数据无法序列化，请重新排盘后再试' }, { status: 400 });
  }
  const question = typeof body.question === 'string' ? body.question.trim() : '';
  const history = sanitizeMessages(body.history || []);
  const emptyStats = { classics: 0, tianji: 0, quotes: 0, heming: 0, renji: 0, fengshui: 0, stars: 0, patterns: 0, chars: 0 };

  return runTextInterpretation({
    mode: fast ? 'fast' : 'full',
    followUp,
    preferred: followUp ? (isTextModelAllowed(preferred) ? preferred : '') : preferred,
    groups,
    systemPrompt: HEMING_SYSTEM_PROMPT,
    factsBlocks: [briefA, briefB],
    question: followUp ? '' : question,
    history,
    defaultFastQuestion: '请只根据双方基础命盘信息做快速合盘解读：不少于 1000 字（建议 1150～1350 字），1 段核心关系基调 + 5～6 个小节（性格需求差异、相处优势、磨合点、沟通与矛盾化解、长期经营建议），不引用未提供的古籍原句。',
    defaultFullQuestion: question || (history.length > 0 ? '请结合以上对话继续分析。' : '请对这两张命盘做一次完整的合盘分析：总体缘分定调、双方性格与需求、感情匹配度与互补、潜在矛盾点、相处与经营建议。按小节结构化输出，先结论后依据，并结合所给资料佐证。'),
    datasetLoadingMessage: '正在加载双方数据参考与本地资料…',
    metaExtra: { refs: emptyStats, v4: { injectedA: false, injectedB: false, loading: false } },
    loadFullContext: async () => {
      const t0 = Date.now();
      const rA = refsOf(chartA, question, '甲方');
      const rB = refsOf(chartB, question, '乙方');
      const [v4A, v4B] = await Promise.all([v4Of(chartA, '甲方'), v4Of(chartB, '乙方')]);
      const kb = hemingKnowledgeBlock([{ label: '甲方', chart: chartA }, { label: '乙方', chart: chartB }]);
      const blocks = [
        ...(kb ? [`【合盘方法论与夫妻宫参考】\n${kb}`] : []),
        ...(rA.text ? [rA.text] : []),
        ...(rB.text ? [rB.text] : []),
        ...(v4A ? [v4A] : []),
        ...(v4B ? [v4B] : []),
      ];
      return {
        blocks,
        meta: { refs: mergeStats(rA.stats, rB.stats), v4: { injectedA: !!v4A, injectedB: !!v4B, loading: false, prepMs: Date.now() - t0 } },
      };
    },
  });
  });
}
