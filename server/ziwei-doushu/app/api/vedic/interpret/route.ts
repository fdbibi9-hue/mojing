import { fullInterpretBlockedResponse } from '@/lib/ai/full-interpret-gate';
/**
 * AI 解读薄控制器（分层架构 L4）
 */
import { calcVedic, vedicToPromptText, type VedicInput } from '@/lib/vedic';
import { withDeferredAiPoints } from '@/lib/api/points-settle';
import { forbiddenModelResponse, isModelAllowedForGroups, resolveModelAccess } from '@/lib/ai/model-access';
import { isTextModelAllowed } from '@/lib/ai/model-policy';
import { errorSseStream, sanitizeMessages } from '@/lib/ai/upstream';
import { runTextInterpretation } from '@/lib/ai/core/pipeline';
import { aiRateGuardResponse, aiKeyOnlyGuard } from '@/lib/ai/core/ratelimit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const SYSTEM_PROMPT = `你是吠陀占星（Jyotish）分析师，为传统文化娱乐平台服务，服务对象是中文用户。

铁律0：本平台定位为传统文化研究与娱乐参考：输出以性格与风格倾向为主；禁止对未来吉凶、姻缘成败、灾祸、健康、收入作确定性断言；大运副运只作传统文化说明。你用的是印度占星体系，不是紫微斗数，也不是西洋现代占星。

铁律：
1. 只能依据【吠陀星盘事实】里的字段推理。没有给出的行星、宫位、宿主、大运，一律不得假设；但【当前运期】段已按今天算好，用户问当前大运/副运时必须直接引用，禁止回答“资料没有提供”。
2. 先看上升（Lagna）与月亮宿（Janma Nakshatra），再看九曜落宫、庙旺、逆行、燃烧，最后看 Vimshottari 大运定时。
3. 术语首次出现给白话解释，并附梵文/英文原名（如 Lagna 上升、Dasha 大运）。
4. 严格区分「本命结构」与「运期限定」。没有大运/流年支持，不预测具体事件与日期。
5. 瑜伽（Yoga）只在星盘事实明确列出时才引用，不要自行发明组合。
6. 不做宿命论断言，不预测生死，不做医疗诊断，不替代法律与投资建议。
7. 不要混用紫微斗数的星曜名（如紫微、天府）来解释吠陀盘。

输出结构（用户没有特别指定时）：
【定盘】上升、月亮宿、命主星，一句话定调
【性格与心智】上升 + 月亮 + 水星/木星
【事业与天赋】10 宫、D10、土星/木星/太阳
【资源使用风格】2/11 宫的传统含义与金钱观倾向（仅供娱乐）
【关系风格】7 宫、金星、月亮对应的相处风格（不预测姻缘）
【当前运期】当前大运/副运的传统文化含义（仅供娱乐）
【未来三年】按大运与副运给出节奏，不编具体事件
【可执行建议】3-5 条

如果用户只问一个小问题，就只回答那个问题。`;

export async function POST(req: Request): Promise<Response> {
  const guard = aiKeyOnlyGuard(req);
  if (guard) return guard;
  let body: { input?: VedicInput; facts?: string; messages?: { role: string; content: string }[]; model?: string; mode?: string };
  try { body = await req.json(); } catch { return errorSseStream('请求体不是合法 JSON'); }
  const followUp = (body as { followUp?: boolean }).followUp === true || body.mode === 'followup';
  const fast = !followUp && body.mode === 'fast';
  const clientFacts = typeof body.facts === 'string' ? body.facts.trim().slice(0, 30000) : '';
  if (!body.input && !clientFacts) return errorSseStream('缺少 input（出生信息）');

  let chart: Awaited<ReturnType<typeof calcVedic>> | null = null;
  let factsText = '';
  if (body.input) {
    try { chart = await calcVedic(body.input); factsText = vedicToPromptText(chart); } catch (e) {
      if (!clientFacts) return errorSseStream(`排盘失败：${e instanceof Error ? e.message : String(e)}`);
    }
  }
  if (!factsText) factsText = clientFacts;

  const rateBlock = aiRateGuardResponse();
  if (rateBlock) return rateBlock;

  if (!fast && !followUp) {
    const blocked = await fullInterpretBlockedResponse('vedic');
    if (blocked) return blocked;
  }
  return withDeferredAiPoints(req, (fast || followUp) ? 'quick' : 'full', 'standard', async () => {
  const access = await resolveModelAccess(req);
  const groups = access.groups;
  const preferred = (body.model || '').trim();
  if (preferred && preferred !== '__smart__') {
    if (!isModelAllowedForGroups(preferred, groups)) return forbiddenModelResponse(preferred, groups);
    if (!isTextModelAllowed(preferred)) return errorSseStream('该模型不在可用文字模型清单中');
  }
  const history = sanitizeMessages(body.messages || []);
  if (history.length === 0) return errorSseStream('缺少 messages');

  return runTextInterpretation({
    mode: fast ? 'fast' : 'full', followUp, groups, preferred: followUp ? (isTextModelAllowed(preferred) ? preferred : '') : preferred, systemPrompt: SYSTEM_PROMPT,
    factsBlocks: [`【吠陀星盘事实】\n${factsText}`], question: '', history,
    defaultFastQuestion: '请按吠陀占星做基础要点解读', defaultFullQuestion: '请按吠陀占星做完整系统解读',
    metaExtra: chart ? { vedic: { lagna: chart.lagna.sign, moonNakshatra: chart.dasha.moonNakshatra } } : {},
  });
  });
}
