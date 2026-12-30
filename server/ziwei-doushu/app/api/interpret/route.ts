import { fullInterpretBlockedResponse } from '@/lib/ai/full-interpret-gate';
/**
 * POST /api/interpret — 紫微斗数 AI 解读（薄控制器，分层架构 L4）
 */
import { chartToPromptText } from '@/lib/ai/chart-brief';
import { buildLocalReferences } from '@/lib/ai/refs';
import { buildZiweiDatasetRefs } from '@/lib/ai/dataset-refs';
import { detectPatterns } from '@/lib/ziwei/patterns';
import { buildV4Reference, lookupV4 } from '@/lib/v4/lookup';
import type { ZiweiChart } from '@/lib/ziwei/types';
import { withDeferredAiPoints } from '@/lib/api/points-settle';
import { forbiddenModelResponse, isModelAllowedForGroups, resolveModelAccess } from '@/lib/ai/model-access';
import { isTextModelAllowed } from '@/lib/ai/model-policy';
import { DISABLED_MODELS, parseModelId, resolveUpstreams, sanitizeMessages } from '@/lib/ai/upstream';
import { runTextInterpretation } from '@/lib/ai/core/pipeline';
import { FULL_MODE_NOTE } from '@/lib/ai/core/prompts';
import { aiRateGuardResponse } from '@/lib/ai/core/ratelimit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const INTERPRET_API_KEY = (process.env.INTERPRET_API_KEY || '').trim();
const SITE_HOST = (process.env.NEXT_PUBLIC_SITE_URL || '')
  .replace(/^https?:\/\//, '')
  .replace(/\/.*$/, '');
// 鉴权免密钥白名单：仅精确主机匹配。本机回环 + 配置站点主机 + 显式列出的局域网地址。
// 浏览器同源场景由调用方用 Origin===Host 判定，不依赖本名单。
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

// 解读必须有时限：快速 45 秒内出结果，完整 180 秒内出结果。
// 单次尝试只等首字；出字后沿用 upstream 的正文超时，避免长回答被误杀。
const FAST_BUDGET_MS = Math.max(20000, Number(process.env.AI_FAST_BUDGET_MS) || 45000);
const FULL_BUDGET_MS = Math.max(60000, Number(process.env.AI_FULL_BUDGET_MS) || 180000);
const FAST_FIRST_BYTE_CAP_MS = Math.max(5000, Number(process.env.AI_FAST_FIRST_BYTE_CAP_MS) || 10000);
const FULL_FIRST_BYTE_CAP_MS = Math.max(10000, Number(process.env.AI_FULL_FIRST_BYTE_CAP_MS) || 25000);

const SYSTEM_PROMPT = `你是紫微斗数（倪海厦《天纪》体系）分析师，为传统文化娱乐平台服务。

规则：
0. 本平台定位为传统文化研究与娱乐参考：可以结合盘面给出学业、考试、事业、感情等问题的阶段倾向、节奏与建议，但禁止对未来吉凶、姻缘成败、婚期、灾祸、伤病、诉讼、考试分数/录取结果、收入数额等作确定性断言或保证；「大限」「流年」「流月」只作传统文化角度的风格与节奏描述，并注明仅供参考，不预测具体事件的发生。
1. 只依据上下文中给出的【命盘事实】推理，没有给出的星曜、宫位、四化不得假设。命盘事实中已经包含【当前时间与流年 / 流月运限事实】区块（当前流年与覆盖近半年的流月命宫、星曜、煞星、辅吉、三方四正、流年/流月四化落宫），这些都属于已提供信息：
   - 用户问「最近半年」「这个学期」「接下来几个月」「备考/考试」等问题时，必须先查询【近半年流月】并逐月引用，不得回答「所给盘面未提供流年、流月等细化星曜信息」或类似拒绝话术。
   - 只有当问题超出所给范围（如具体流日/流时、多年以后的具体年份、未给出的宫位细节）时，才说明该时段或该数据未在本次盘面中；可先基于已给的当前大限、流年与近半年流月给出趋势参考，再说明限制。
2. 判断格局必须先说明依据：命宫主星、三方四正（对宫与两个三合宫）实际会到了哪些星，再下结论。不成格也要说明为什么不成立。
3. 区分「星曜本身含义」与「该星在此盘的实际状态」：亮度（庙旺/陷）、是否空宫借星、是否有宫干自化，都会改变结论，必须逐条引用。
4. 用简体中文。命理专有名词保持中文，不要翻译成英文，也不要使用任何第三方排盘软件的名称。
5. 不做医疗、投资、法律上的具体指令；涉及健康、财务、感情时只谈盘面倾向与可执行的日常建议，并提示仅供参考。
6. 回答必须完整、具体、有层次：先正面回答问题并给明确结论；再按「本命基础 → 当前大限 → 目标流年 → 相关流月」四层展开依据，逐条对应宫位、主星（含亮度/生年四化）、煞星、辅吉、流年/流月四化落宫与三方四正；最后给出时间线或行动建议。至少列出 5 个具体盘面依据，禁止只用「性格倾向 + 仅供参考」两段泛泛收尾。
7. 当问题涉及学业/考试/学习时：重点联动命宫、官禄宫、父母宫（文书）与当前大限、流年、流月命宫，关注文昌、文曲、化科、化权、化禄与化忌/煞星落宫；必须引用【近半年流月】逐月分析的阶段节奏（哪些月份适合冲刺/复盘、哪些月份压力较大宜稳节奏），并给出具体可执行的备考、作息、情绪与沟通建议。对考试结果只谈「准备状态与临场稳定性的盘面倾向」，不得断言分数、名次或录取结果。
8. 若系统消息中出现【数据参考】，回答时必须与它对照印证：结论一致时明确写「与数据参考解读一致」，可引用关键表述增强可信度；有出入时先以本盘【命盘事实】为准下结论，再简述差异及原因（如亮度口径、大限跨年口径不同）。数据参考缺席时，一律不得提及 v4。
9. 若系统消息中出现【本地资料参考】，它是站内古籍与倪师文献的原文摘录，用作印证与补充：
   引用时必须写明出处（如《骨髓赋》《紫微斗数全集》《紫微斗数全书》、倪师《天纪》、倪师《人纪》），
   且只能用资料块里给出的原句原样引用——不得补写卷次、条号、集数、时间戳等块中没有的细节，
   也不得把记忆中的其他古句当作该块内容引用；块里没有的原句改用概述并注明「依古法通说」。
   只在确实相关时引用，不要为了引用而堆砌；若资料块中含有与本盘格局名、命宫或三方主星直接对应的原文，
   至少引用一条（原句 + 出处）作为旁证；与【命盘事实】冲突时以盘面为准，并说明分歧；
   其中《人纪》医学内容只作传统理论说明，不得作为诊断、处方或用药建议。
   资料参考缺席时，一概不得声称「古书云」「倪师说」某个具体原句。
10. 输出结构建议：一、结论（直接回答用户问题）；二、本命与大限底色；三、流年重点；四、近半年流月时间线与重点月份；五、具体建议与风险提醒；六、一句免责声明（传统文化参考，不代表现实结果）。`

export async function POST(req: Request): Promise<Response> {
  const upstreams = resolveUpstreams();
  if (upstreams.length === 0) return Response.json({ error: 'interpret endpoint not configured' }, { status: 404 });

  let body: { chart?: ZiweiChart; facts?: string; messages?: { role: string; content: string }[]; model?: string; mode?: string };
  try { body = await req.json(); } catch {
    return Response.json({ error: 'invalid JSON body' }, { status: 400 });
  }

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

  const chart = body.chart;
  const bi = chart?.birthInfo;
  const biOk = !!bi && Number.isInteger(bi.year) && Number.isInteger(bi.month) && Number.isInteger(bi.day) && Number.isInteger(bi.hour);
  const clientFacts = typeof body.facts === 'string' ? body.facts.trim().slice(0, 40000) : '';
  const chartValid = !!chart && Array.isArray(chart.palaces) && chart.palaces.length > 0 && biOk;
  if (!chartValid && !clientFacts) {
    return Response.json({ error: 'chart 数据不完整：需要 birthInfo（年月日时辰性别）与 palaces 数组' }, { status: 400 });
  }
  const history = sanitizeMessages(body.messages || []);
  if (history.length === 0) return Response.json({ error: 'messages is required' }, { status: 400 });

  // 全局限流（1分钟60次，超出冷却5分钟）：必须在积分守卫之前
  const rateBlock = aiRateGuardResponse();
  if (rateBlock) return rateBlock;

  const followUp = (body as { followUp?: boolean }).followUp === true || body.mode === 'followup';
  const fast = !followUp && body.mode === 'fast';
  if (!fast && !followUp) {
    const blocked = await fullInterpretBlockedResponse('ziwei');
    if (blocked) return blocked;
  }
  return withDeferredAiPoints(req, (fast || followUp) ? 'quick' : 'full', 'ziwei', async () => {

  const access = await resolveModelAccess(req);
  const groups = access.groups;
  const preferred = typeof body.model === 'string' ? body.model.trim() : '';
  const preferredBase = preferred ? parseModelId(preferred).model : '';
  if (preferredBase && DISABLED_MODELS.has(preferredBase)) {
    return Response.json({ error: `模型 ${preferredBase} 已停用` }, { status: 400 });
  }
  if (preferred && preferred !== '__smart__') {
    if (!isModelAllowedForGroups(preferred, groups)) return forbiddenModelResponse(preferred, groups);
    if (!isTextModelAllowed(preferred)) return Response.json({ error: '该模型不在可用文字模型清单中', code: 'model_not_available' }, { status: 400 });
  }

  let chartBrief = clientFacts;
  if (chartValid) {
    try { chartBrief = chartToPromptText(chart!); } catch {
      if (!clientFacts) return Response.json({ error: 'chart 数据无法序列化，请重新排盘后再试' }, { status: 400 });
    }
  }
  const lastQuestion = followUp ? '' : ([...history].reverse().find((m) => m.role === 'user')?.content ?? '');

  return runTextInterpretation({
    mode: fast ? 'fast' : 'full',
    followUp,
    preferred: followUp ? (isTextModelAllowed(preferred) ? preferred : '') : preferred,
    groups,
    systemPrompt: SYSTEM_PROMPT,
    fullSystemSuffix: FULL_MODE_NOTE,
    factsBlocks: [chartBrief],
    question: lastQuestion,
    history,
    datasetLoadingMessage: '正在加载数据参考与本地资料…',
    failureText: '【解读未完成】AI 服务响应超时，请稍后点“重新生成”再试。',
    loadFullContext: async () => {
      const t0 = Date.now();
      let patterns: ReturnType<typeof detectPatterns> = [];
      if (chartValid) { try { patterns = detectPatterns(chart!); } catch { /* ignore */ } }
      const emptyStats = { classics: 0, tianji: 0, quotes: 0, heming: 0, renji: 0, fengshui: 0, stars: 0, patterns: 0, chars: 0 };
      const refs = chartValid
        ? buildLocalReferences(chart!, lastQuestion, patterns, { full: true })
        : { text: '', stats: emptyStats };
      let v4: Awaited<ReturnType<typeof lookupV4>> | null = null;
      try {
        if (chartValid) {
          v4 = await lookupV4({
            year: chart!.birthInfo.year, month: chart!.birthInfo.month,
            day: chart!.birthInfo.day, hour: chart!.birthInfo.hour, gender: chart!.birthInfo.gender,
          });
        }
      } catch { /* ignore */ }
      const v4Ref = v4 ? buildV4Reference(v4, { full: true }) : '';
      const ds = buildZiweiDatasetRefs(lastQuestion, chartBrief);
      return {
        blocks: [
          ...(refs.text ? [refs.text] : []),
          ...(ds.text ? [ds.text] : []),
          ...(v4Ref ? [v4Ref] : []),
        ],
        meta: {
          refs: refs.stats,
          datasetRefs: ds.stats,
          v4: { injected: !!v4, key: v4?.k, ms: v4?.ms ?? null, loading: false, prepMs: Date.now() - t0 },
        },
      };
    },
  });
  });
}
