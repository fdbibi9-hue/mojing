import { fullInterpretBlockedResponse } from '@/lib/ai/full-interpret-gate';
/**
 * AI 解读薄控制器（分层架构 L4）
 */
import { CITY_COORDS, parseDT, type ShushuInput } from '@/lib/shushu/core';
import { withDeferredAiPoints } from '@/lib/api/points-settle';
import { forbiddenModelResponse, isModelAllowedForGroups, resolveModelAccess } from '@/lib/ai/model-access';
import { isTextModelAllowed } from '@/lib/ai/model-policy';
import { errorSseStream, sanitizeMessages } from '@/lib/ai/upstream';
import { buildHoraryResult, HORARY_CATEGORIES, type HoraryCategory } from '@/lib/ziwei/horary';
import { runTextInterpretation } from '@/lib/ai/core/pipeline';
import { aiRateGuardResponse, aiKeyOnlyGuard } from '@/lib/ai/core/ratelimit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const PROMPT = `你是紫微斗数卜卦盘（紫占）的传统文化解读助手。

规则：
- 本盘以问事当下的时间起紫微盘，排盘法与本命盘一致，但不推大限、流年；不要用本命盘的大限流年口吻。
- 以「用神宫」为断事核心：问事业/考试看官禄，问财看财帛，问感情看夫妻，问健康看疾厄，问出行看迁移，问家宅/寻物看田宅，问人际看交友，其他看命宫。
- 直看法为主：先看用神宫的主星、庙旺、四化、煞曜；再看对宫与两个三合宫（三方四正）的补充。
- 来因宫只作辅参，用来提示事情的起因与关注点，不要喧宾夺主。
- 不要把星曜逐颗平均罗列；先说用神宫的核心取象，再说三方四正的加减，最后给现实可执行的建议。
- 语言用现代白话，保留必要的术数名词并解释。不得对吉凶、成败、灾祸、财额、医疗、法律、投资作确定性断言；统一用「传统取象」「倾向于」「可留意」等措辞。
- 结尾注明：紫占各家用法不一，本盘采用时间起盘 + 直看用神宫 + 来因宫辅参，仅供传统文化研究与娱乐参考。

输出结构：【起盘与用神】【用神宫取象】【三方四正】【来因宫辅参】【现实建议】。`;

function normalizeCategory(value: unknown): HoraryCategory {
  return HORARY_CATEGORIES.some((c) => c.id === value) ? value as HoraryCategory : 'other';
}

export async function POST(req: Request): Promise<Response> {
  const guard = aiKeyOnlyGuard(req);
  if (guard) return guard;
  let body: { input?: ShushuInput; messages?: { role: string; content: string }[]; model?: string; mode?: string };
  try { body = await req.json(); } catch { return errorSseStream('请求体不是合法 JSON'); }
  const followUp = (body as { followUp?: boolean }).followUp === true || body.mode === 'followup';
  const fast = !followUp && body.mode === 'fast';
  const input = body.input;
  if (!input) return errorSseStream('缺少卜卦输入');

  const rateBlock = aiRateGuardResponse();
  if (rateBlock) return rateBlock;

  if (!fast && !followUp) {
    const blocked = await fullInterpretBlockedResponse('buqua');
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

  const dt = parseDT(input.datetime);
  const city = input.city || '北京';
  const loc = CITY_COORDS[city] || CITY_COORDS['北京'];
  const horaryInput = input as ShushuInput & { longitude?: number; category?: string };
  const longitude = Number.isFinite(Number(horaryInput.longitude)) ? Number(horaryInput.longitude) : loc.lon;

  let result;
  try {
    result = buildHoraryResult({
      question: String(input.question || '').slice(0, 240),
      category: normalizeCategory(horaryInput.category),
      year: dt.y, month: dt.mo, day: dt.d, clockHour: dt.h, clockMinute: dt.mi,
      province: '', city, longitude, gender: input.gender === 'female' ? 'female' : 'male',
    });
  } catch (e) {
    return errorSseStream(`起盘失败：${e instanceof Error ? e.message : String(e)}`);
  }

  return runTextInterpretation({
    mode: fast ? 'fast' : 'full', followUp, groups, preferred: followUp ? (isTextModelAllowed(preferred) ? preferred : '') : preferred, systemPrompt: PROMPT,
    factsBlocks: [`【盘面事实】\n${result.facts}`], question: followUp ? '' : String(input.question || '').trim(), history,
    defaultFastQuestion: '请解这一卦的基础要点', defaultFullQuestion: '请完整解这一卦',
    metaExtra: { shushu: { method: 'ziwei-buqua', title: result.localResult.title } },
  });
  });
}
