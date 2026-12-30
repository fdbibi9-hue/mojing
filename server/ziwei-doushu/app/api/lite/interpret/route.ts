/**
 * POST /api/lite/interpret — 墨荆线上简易版「快速解读」（仅快速模式，紫微斗数 / 八字）。
 *
 * - 已登录：按账号正常积分逻辑扣「快速解读」积分。
 * - 未登录：仅放行 1 次快速解读（按访客 HttpOnly Cookie + IP 在服务端计数），
 *   用完后返回 403 login_required，提示注册或登录。
 * - 任何非快速模式（完整 / 追问）一律拒绝：简易版不提供完整解读。
 */
import { chartToPromptText } from '@/lib/ai/chart-brief';
import { baziToPromptText } from '@/lib/bazi/brief';
import { resolveModelAccess } from '@/lib/ai/model-access';
import { runTextInterpretation } from '@/lib/ai/core/pipeline';
import { aiRateGuardResponse } from '@/lib/ai/core/ratelimit';
import { withDeferredAiPoints } from '@/lib/api/points-settle';
import { buildLiteBazi, buildLiteZiwei, parseLiteBirth, parseLiteSystem } from '@/lib/lite/birth';
import { liteToken, resolveLiteUser } from '@/lib/lite/auth';
import { guestCookieHeader, guestIdentity, reserveGuestUse } from '@/lib/lite/guest-quota';
import { isWebBrowserRequest, turnstileConfigured, turnstileMessage, turnstileTokenFrom, verifyTurnstileToken } from '@/lib/api/turnstile';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

export const GUEST_LIMIT_MESSAGE = '未登录仅可体验 1 次快速解读，继续使用请先注册或登录账号';

const ZIWEI_PROMPT = '你是紫微斗数（倪海厦《天纪》体系）分析师，为传统文化娱乐平台的线上简易版服务。\n'
  + '规则：\n'
  + '1. 只依据【命盘事实】推理，没有给出的星曜、宫位、四化不得假设。\n'
  + '2. 本平台定位为传统文化研究与娱乐参考：禁止对未来吉凶、姻缘成败、灾祸、伤病、收入等作确定性断言。\n'
  + '3. 用简体中文，术语首次出现给一句白话解释。\n'
  + '4. 输出依次包含：整体格局与命宫特质、性格与天赋、事业与财帛倾向、感情与人际风格、当前阶段节奏提示、可执行建议，最后一句免责声明（传统文化参考，不代表现实结果）。\n'
  + '5. 内容具体、有层次，正文不少于 1000 字。';

const BAZI_PROMPT = '你是子平八字（四柱）分析师，为传统文化娱乐平台的线上简易版服务，服务对象是中文用户。\n'
  + '规则：\n'
  + '1. 只能依据【八字事实】里的字段推理，没有给出的干支、十神、神煞、大运不得假设。\n'
  + '2. 先定日主旺衰与格局，再论十神组合，判断要能指回具体字段。\n'
  + '3. 本平台定位为传统文化研究与娱乐参考：禁止对未来吉凶、姻缘成败、灾祸、伤病、收入等作确定性断言。\n'
  + '4. 用简体中文，术语首次出现给一句白话解释。\n'
  + '5. 输出依次包含：定盘与日主旺衰、格局与喜忌方向、性格与优势、做事风格与职业倾向、人际相处风格、可执行建议，最后一句免责声明（传统文化参考，不代表现实结果）。\n'
  + '6. 内容具体、有层次，正文不少于 1000 字。';

function json(status: number, body: unknown, cookie?: string | null): Response {
  const headers = new Headers({ 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  if (cookie) headers.append('Set-Cookie', cookie);
  return new Response(JSON.stringify(body), { status, headers });
}

function collectText(sse: string): string {
  let text = '';
  for (const line of sse.split('\n')) {
    const t = line.trim();
    if (!t.startsWith('data:')) continue;
    const payload = t.slice(5).trim();
    if (!payload || payload === '[DONE]') continue;
    try {
      const obj = JSON.parse(payload) as { delta?: { text?: string } };
      if (obj.delta?.text) text += obj.delta.text;
    } catch { /* ignore */ }
  }
  return text;
}

/** 包装 SSE 响应：附带 Cookie；若整段输出是失败提示或为空，则退回访客额度。 */
function wrapStream(res: Response, cookie: string | null, release: null | (() => Promise<void>)): Response {
  const headers = new Headers(res.headers);
  if (cookie) headers.append('Set-Cookie', cookie);
  if (!release || !res.body) return new Response(res.body, { status: res.status, headers });
  const decoder = new TextDecoder();
  let collected = '';
  const transform = new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      if (collected.length < 400000) collected += decoder.decode(chunk, { stream: true });
      controller.enqueue(chunk);
    },
    async flush() {
      const text = collectText(collected);
      const failed = text.trim().length < 50 || text.includes('【解读未完成】');
      if (failed) { try { await release(); } catch { /* ignore */ } }
    },
  });
  return new Response(res.body.pipeThrough(transform), { status: res.status, headers });
}

export async function POST(req: Request): Promise<Response> {
  let body: { system?: unknown; birth?: unknown; mode?: unknown; followUp?: unknown; question?: unknown; turnstileToken?: unknown };
  try { body = await req.json(); } catch { return json(400, { error: 'invalid_json', message: '请求格式错误' }); }

  const mode = typeof body.mode === 'string' ? body.mode : 'fast';
  if (mode !== 'fast' || body.followUp === true) {
    return json(400, { error: 'lite_fast_only', message: '线上简易版仅提供快速解读，完整解读请下载墨荆客户端。' });
  }
  const system = parseLiteSystem(body.system);
  if (!system) return json(400, { error: 'bad_system', message: '简易版仅支持紫微斗数与八字' });
  const parsed = parseLiteBirth(body.birth);
  if (!parsed.birth) return json(400, { error: 'bad_birth', message: parsed.error || '出生信息无效' });

  let facts = '';
  try {
    if (system === 'ziwei') facts = chartToPromptText(buildLiteZiwei(parsed.birth).chart);
    else facts = '【八字事实】\n' + baziToPromptText(buildLiteBazi(parsed.birth).chart);
  } catch (e) {
    return json(400, { error: 'chart_failed', message: e instanceof Error ? e.message : '排盘失败' });
  }

  const rateBlock = aiRateGuardResponse();
  if (rateBlock) return rateBlock;

  const user = await resolveLiteUser(req);
  const question = typeof body.question === 'string' ? body.question.trim().slice(0, 200) : '';
  const fallbackQ = system === 'ziwei' ? '请按紫微斗数做基础要点解读' : '请按子平八字做基础要点解读';

  const run = (groups: readonly string[]) => runTextInterpretation({
    mode: 'fast',
    followUp: false,
    preferred: '',
    groups,
    systemPrompt: system === 'ziwei' ? ZIWEI_PROMPT : BAZI_PROMPT,
    factsBlocks: [facts],
    question,
    history: [{ role: 'user', content: question || fallbackQ }],
    defaultFastQuestion: fallbackQ,
    failureText: '【解读未完成】AI 服务响应超时，请稍后点“重新生成”再试。',
    loadFullContext: async () => ({ blocks: [] }),
  });

  if (user.state === 'expired') {
    return json(401, { error: 'login_expired', message: '登录已过期，请重新登录。' });
  }
  if (user.state === 'unavailable') {
    return json(503, { error: 'auth_unavailable', message: '认证服务暂时不可用，请稍后再试。' });
  }

  if (user.state === 'ok') {
    // 已登录：沿用账号积分逻辑（快速档）。guardAiPoints 只读 x-auth-token，这里补齐。
    const headers = new Headers(req.headers);
    headers.set('x-auth-token', liteToken(req));
    const proxied = new Request(req.url, { method: 'POST', headers });
    return withDeferredAiPoints(proxied, 'quick', system === 'ziwei' ? 'ziwei' : 'standard', async () => {
      const access = await resolveModelAccess(proxied);
      return run(access.groups);
    });
  }

  // 未登录访客：Web 浏览器端先过 Cloudflare Turnstile（防刷），再按服务端限 1 次。
  if (turnstileConfigured() && isWebBrowserRequest(req)) {
    const verdict = await verifyTurnstileToken(turnstileTokenFrom(req, body), req, 'guest_interpret');
    if (!verdict.ok) {
      return json(verdict.reason === 'unavailable' ? 503 : 403, {
        error: verdict.reason === 'missing' ? 'turnstile_required' : verdict.reason === 'invalid' ? 'turnstile_invalid' : 'turnstile_unavailable',
        message: turnstileMessage(verdict.reason),
      });
    }
  }

  // 未登录访客：服务端限 1 次
  const id = guestIdentity(req);
  const cookie = guestCookieHeader(id);
  const release = await reserveGuestUse(id);
  if (!release) {
    return json(403, { error: 'guest_limit', message: GUEST_LIMIT_MESSAGE, needLogin: true }, cookie);
  }
  try {
    const access = await resolveModelAccess(req);
    const res = await run(access.groups);
    if (!res.ok) { await release(); return wrapStream(res, cookie, null); }
    return wrapStream(res, cookie, release);
  } catch {
    await release();
    return json(500, { error: 'interpret_failed', message: '解读失败，请稍后再试' }, cookie);
  }
}
