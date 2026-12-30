/**
 * AI 上游共享兼容门面（3.0.0 分层重构后）
 * 新代码请直接引用 lib/ai/core/* 分层模块或 pipeline 的 runTextInterpretation。
 * 本文件仅保留旧导出的兼容转发，所有实现已下沉 core/ 独立分层：零重复实现、零测活。
 */
export {
  AI_ARCHITECTURE_VERSION, ETA_SECONDS_FAST, ETA_SECONDS_FULL, FAST_BUDGET_MS, FAST_FIRST_BYTE_CAP_MS,
  FULL_BUDGET_MS, FULL_FIRST_BYTE_CAP_MS, firstByteFor, firstByteMs, readList, timeoutMs, budgetProfile,
  type BudgetProfile, type InterpretMode,
} from './core/config';
export { FAST_MODE_NOTE, FAST_USER_DIRECTIVE, FULL_MODE_NOTE, FULL_USER_DIRECTIVE, VISION_FAST_NOTE, VISION_FULL_NOTE, FOLLOWUP_MODE_NOTE, FOLLOWUP_USER_DIRECTIVE, buildContinueInstruction } from './core/prompts';
export { RISK_RULES, createSafetyFilter, isBadUpstreamContent } from './core/safety';
export {
  AI_PROXY_URL, MODEL_ID_SEP, aiDispatcher, enc, makeModelId, mergeSystemForCloudflare, parseModelId, proxyFetch, sse,
  type Attempt, type ChatMessage, type Upstream, type UpstreamKind,
} from './core/http';
export { DISABLED_MODELS, errorSseStream, resolveUpstreams, sanitizeMessages } from './core/sources';
export {
  buildCatalogPlan, buildFastPlan, buildFullPlan, buildSmartPlan, isImageOnlyModel,
  planTextCandidates, shuffleModelIds, type Candidate, type SmartPlan,
} from './core/planner';
export { callUpstreamOnce, type TransportOptions } from './core/transport';

import { enc, makeModelId, sse, type Attempt, type ChatMessage, type Upstream } from './core/http';
import { callUpstreamOnce } from './core/transport';
import { markModelFailure, markModelSuccess } from './runtime-health';

/** 兼容旧签名的单次尝试（内部走统一 transport，只记一次冷却账） */
export async function tryModel(
  up: Upstream, model: string, messages: ChatMessage[],
  controller: ReadableStreamDefaultController<Uint8Array>, clientSig?: AbortSignal,
  fastFirstByte = false, firstByteCapMs?: number, deadlineAt?: number,
): Promise<Attempt> {
  const id = makeModelId(up.source, model);
  const attempt = await callUpstreamOnce(
    up, model, messages,
    (t) => { controller.enqueue(enc.encode(sse({ delta: { text: t } }))); },
    { mode: fastFirstByte ? 'fast' : 'full', clientSig, firstByteCapMs, deadlineAt },
  );
  if (attempt.ok) markModelSuccess(id); else markModelFailure(id, attempt.why);
  return attempt;
}

export const RETRY_DELAYS = [12000, 25000];
export function isRetryableWhy(why: string): boolean {
  return /429|限流|busy|temporarily|unavailable|rate.?limit|503|502|504|No available channel|返回空内容|上游错误/i.test(why);
}
export async function retryPaced(
  up: Upstream, model: string, messages: ChatMessage[],
  controller: ReadableStreamDefaultController<Uint8Array>, clientSig: AbortSignal | undefined,
  firstWhy: string, onRetry: (info: { n: number; max: number; waitMs: number }) => void,
): Promise<{ attempt: Attempt; retried: number }> {
  let last: Attempt = { ok: false, why: firstWhy };
  let retried = 0;
  for (const wait of RETRY_DELAYS) {
    retried += 1;
    onRetry({ n: retried + 1, max: RETRY_DELAYS.length + 1, waitMs: wait });
    await new Promise((r) => setTimeout(r, wait));
    if (clientSig?.aborted) return { attempt: { ok: false, why: '客户端已断开' }, retried };
    const a = await tryModel(up, model, messages, controller, clientSig);
    if (a.ok) return { attempt: a, retried };
    last = a;
    if (!isRetryableWhy(a.why)) break;
  }
  return { attempt: last, retried };
}
