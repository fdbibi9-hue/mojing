/**
 * POST /api/shushu/interpret — 术数 AI 解读（薄控制器，分层架构 L4）
 */
import { METHOD_MAP, type CalcResult, type ShushuInput } from '@/lib/shushu/core';
import { guardAiPoints } from '@/lib/api/points-guard';
import { forbiddenModelResponse, isModelAllowedForGroups, resolveModelAccess } from '@/lib/ai/model-access';
import { isTextModelAllowed, isVisionModelAllowed } from '@/lib/ai/model-policy';
import { calcShushu, METHOD_PROMPTS } from '@/lib/shushu';
import { errorSseStream, sanitizeMessages } from '@/lib/ai/upstream';
import { runTextInterpretation } from '@/lib/ai/core/pipeline';
import { aiRateGuardResponse, aiKeyOnlyGuard } from '@/lib/ai/core/ratelimit';
import { normalizeImage, visionAnswerStream, type VisionPart } from '@/lib/ai/vision';
import { VISION_METHOD_PROFILES, isVisionMethod, visionSystemPrompt } from '@/lib/shushu/vision-methods';
import { randomSchoolPerspective } from '@/lib/shushu/school-perspective';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const ASK_METHODS = new Set(['ask', 'cezi', 'mengzhan', 'kabbalah', 'horary-astro', 'electional']);
const ASK_TITLES: Record<string, string> = {
  ask: '本门问占', cezi: '测字拆字', mengzhan: '梦占', kabbalah: '卡巴拉本命', 'horary-astro': '卜卦占星', electional: '择时占星',
};

export async function POST(req: Request) {
  const guard = aiKeyOnlyGuard(req);
  if (guard) return guard;

  let body: { input?: ShushuInput; messages?: { role: string; content: string }[]; model?: string; mode?: string; refsText?: string };
  try { body = await req.json(); } catch { return errorSseStream('请求体不是合法 JSON'); }
  const fast = body.mode === 'fast';
  const refsText = typeof body.refsText === 'string' ? body.refsText.trim().slice(0, 40000) : '';
  const input = body.input;
  if (!input || typeof input !== 'object' || !input.method) return errorSseStream('缺少术数输入');
  const method = input.method;
  const photoMethod = isVisionMethod(method);
  const askMethod = ASK_METHODS.has(method);
  if (!METHOD_MAP[method] && !photoMethod && !askMethod) {
    return errorSseStream('该术数暂未开放 AI 解读，请换一门术数或稍后再试');
  }
  if (photoMethod && !normalizeImage(input.image || '')) {
    return errorSseStream('请先上传一张清晰的照片（JPG/PNG/WebP，≤4MB）');
  }

  // 全局限流（覆盖术数文字与视觉识图）：必须在扣积分之前
  const rateBlock = aiRateGuardResponse();
  if (rateBlock) return rateBlock;

  const pointsBlocked = await guardAiPoints(req, fast ? 'quick' : 'full', 'standard');
  if (pointsBlocked) return pointsBlocked;

  const access = await resolveModelAccess(req);
  const groups = access.groups;
  const preferredModel = (body.model || '').trim();
  if (preferredModel) {
    if (photoMethod) {
      if (preferredModel !== '__vision_smart__') {
        if (!isModelAllowedForGroups(preferredModel, groups)) return forbiddenModelResponse(preferredModel, groups);
        if (!isVisionModelAllowed(preferredModel)) return errorSseStream('该模型不在可用视觉模型清单中');
      }
    } else if (preferredModel !== '__smart__') {
      if (!isModelAllowedForGroups(preferredModel, groups)) return forbiddenModelResponse(preferredModel, groups);
      if (!isTextModelAllowed(preferredModel)) return errorSseStream('该模型不在可用文字模型清单中');
    }
  }

  const history = sanitizeMessages(body.messages || []);
  if (history.length === 0) return errorSseStream('缺少 messages');

  if (photoMethod) {
    const img = normalizeImage(input.image || '')!;
    const profile = VISION_METHOD_PROFILES[method];
    const isXiangtu = method === 'xiangtu';
    const kind = isXiangtu ? (input.xiangKind === 'hand' ? '手相' : '面相') : profile.title;
    const q = (input.question || '').trim();
    const textPart = [
      `【解读类型】${kind}（照片已附在下方）`,
      q ? `【所问】${q}` : '',
      isXiangtu ? '请仔细看照片，只描述可见特征；模糊处明确说明看不清。' : (profile.focus || '请仔细看照片，只描述可见特征；模糊处明确说明看不清。'),
    ].filter(Boolean).join('\n');
    const parts: VisionPart[] = [{ type: 'text', text: textPart }, { type: 'image_url', image_url: { url: img } }];
    const systemPrompt = isXiangtu ? (METHOD_PROMPTS.xiangtu || '') : visionSystemPrompt(method);
    return visionAnswerStream(systemPrompt, parts, fast ? [] : history, {
      shushu: { method, title: isXiangtu ? `${kind}识别` : profile.title },
    }, preferredModel, fast ? 'fast' : 'full', groups);
  }

  let result: CalcResult;
  if (askMethod) {
    const title = ASK_TITLES[method] || '本门问占';
    const q = (input.question || '').trim();
    result = {
      method, title, subtitle: '文字问占 · 由本门口径解读', blocks: [],
      facts: `【所问】${q || '（未填写具体问题，按综合问占看）'}\n【方式】${title}以用户所问与本门口径取象；本门不设固定本地排盘，请勿虚构卦爻、宫位或星曜。`,
    };
  } else {
    try { result = await calcShushu(input); } catch (e) {
      return errorSseStream(`排盘失败：${e instanceof Error ? e.message : String(e)}`);
    }
  }

  const systemPrompt = (METHOD_PROMPTS[input.method] || METHOD_PROMPTS.ask || METHOD_PROMPTS.liuyao) + randomSchoolPerspective(input.method, input.seed)
    + '\n\n（输出规范：传统文化娱乐定位，聚焦性格、事态风格与文化解读；禁止对未来吉凶、成败、灾祸、财额作确定性断言；全文口径为仅供参考、仅供娱乐。）';

  return runTextInterpretation({
    mode: fast ? 'fast' : 'full',
    groups,
    preferred: preferredModel,
    systemPrompt,
    factsBlocks: [`【盘面事实】\n${result.facts}`],
    question: (input.question || '').trim(),
    history,
    defaultFastQuestion: '请做基础盘面要点解读',
    defaultFullQuestion: '请做完整系统解读',
    metaExtra: { shushu: { method: input.method, title: result.title } },
    loadFullContext: async () => ({ blocks: refsText ? [refsText] : [] }),
  });
}
