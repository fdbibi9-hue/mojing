/**
 * AI 解读全局限流器（跨所有 AI 解读模块共享同一计数池）
 * 规则：1 分钟最多 60 次请求；超出即进入 5 分钟保护冷却；冷却期内直接拒绝且不延长冷却、不调模型、不扣分。
 * 纪律：必须在 guardAiPoints 之前调用 aiRateGuardResponse()。纯内存同步执行。
 */
import { enc, sse } from './http';

export type RateLimiterOptions = { windowMs?: number; maxPerWindow?: number; cooldownMs?: number };
export type RateDecision = {
  allowed: boolean; usedInWindow: number; remainingInWindow: number;
  maxPerWindow: number; windowSeconds: number; coolingDown: boolean;
  retryAfterSec: number; justTriggered: boolean;
};
export type RateSnapshot = {
  windowSeconds: number; maxPerWindow: number; usedInWindow: number; remainingInWindow: number;
  cooldownSeconds: number; coolingDown: boolean; cooldownRemainingSec: number; cooldownUntil: string | null;
  totalBlocked: number; totalCooldowns: number; scope: string; note: string;
};

export class AiRateLimiter {
  private hits: number[] = [];
  private cooldownUntil = 0;
  private totalBlocked = 0;
  private totalCooldowns = 0;
  readonly windowMs: number;
  readonly maxPerWindow: number;
  readonly cooldownMs: number;

  constructor(opts: RateLimiterOptions = {}) {
    this.windowMs = opts.windowMs ?? 60_000;
    this.maxPerWindow = opts.maxPerWindow ?? 60;
    this.cooldownMs = opts.cooldownMs ?? 300_000;
  }

  private prune(now: number) {
    const cutoff = now - this.windowMs;
    while (this.hits.length > 0 && this.hits[0] <= cutoff) this.hits.shift();
  }

  acquire(now = Date.now()): RateDecision {
    const base = { maxPerWindow: this.maxPerWindow, windowSeconds: this.windowMs / 1000 };
    if (this.cooldownUntil > now) {
      this.totalBlocked += 1;
      const sec = Math.max(1, Math.ceil((this.cooldownUntil - now) / 1000));
      return { allowed: false, ...base, usedInWindow: this.maxPerWindow, remainingInWindow: 0, coolingDown: true, retryAfterSec: sec, justTriggered: false };
    }
    if (this.cooldownUntil > 0 && this.cooldownUntil <= now) {
      this.cooldownUntil = 0;
      this.hits = [];
    }
    this.prune(now);
    if (this.hits.length >= this.maxPerWindow) {
      this.cooldownUntil = now + this.cooldownMs;
      this.totalCooldowns += 1;
      this.totalBlocked += 1;
      return { allowed: false, ...base, usedInWindow: this.hits.length, remainingInWindow: 0, coolingDown: true, retryAfterSec: Math.ceil(this.cooldownMs / 1000), justTriggered: true };
    }
    this.hits.push(now);
    return { allowed: true, ...base, usedInWindow: this.hits.length, remainingInWindow: Math.max(0, this.maxPerWindow - this.hits.length), coolingDown: false, retryAfterSec: 0, justTriggered: false };
  }

  snapshot(now = Date.now()): RateSnapshot {
    const cooling = this.cooldownUntil > now;
    if (this.cooldownUntil > 0 && this.cooldownUntil <= now) { this.cooldownUntil = 0; this.hits = []; }
    this.prune(now);
    const used = this.hits.length;
    return {
      windowSeconds: this.windowMs / 1000, maxPerWindow: this.maxPerWindow,
      usedInWindow: used, remainingInWindow: Math.max(0, this.maxPerWindow - used),
      cooldownSeconds: this.cooldownMs / 1000, coolingDown: cooling,
      cooldownRemainingSec: cooling ? Math.max(0, Math.ceil((this.cooldownUntil - now) / 1000)) : 0,
      cooldownUntil: cooling ? new Date(this.cooldownUntil).toISOString() : null,
      totalBlocked: this.totalBlocked, totalCooldowns: this.totalCooldowns,
      scope: 'all_ai_interpret_routes_shared',
      note: '1 分钟最多 60 次，超出冷却 5 分钟；冷却期请求直接拦截，不调用模型、不扣积分',
    };
  }

  resetAll(): void {
    this.hits = [];
    this.cooldownUntil = 0;
  }
}

const g = globalThis as typeof globalThis & { __mojingAiGlobalRateLimiter?: AiRateLimiter };
export const aiGlobalRateLimiter: AiRateLimiter = (g.__mojingAiGlobalRateLimiter ??= new AiRateLimiter({
  windowMs: Math.max(10_000, Number(process.env.AI_RATE_WINDOW_MS) || 60_000),
  maxPerWindow: Math.max(1, Number(process.env.AI_RATE_MAX_PER_WINDOW) || 60),
  cooldownMs: Math.max(60_000, Number(process.env.AI_RATE_COOLDOWN_MS) || 300_000),
}));

/** 友好提示文案：刻意避开客户端 isRetryableAnswerText 触发词，保证旧客户端直接展示而不盲目重试 */
export function rateLimitNoticeText(retryAfterSec: number, justTriggered: boolean): string {
  const sec = Math.max(1, retryAfterSec);
  const m = Math.floor(sec / 60);
  const s = sec % 60;
  const cn = m > 0 ? (s > 0 ? `${m} 分 ${s} 秒` : `${m} 分钟`) : `${s} 秒`;
  return justTriggered
    ? `【请稍候再试】1 分钟内使用请求已达 60 次上限，按规则进入 5 分钟保护冷却。\n\n请等待约 ${cn} 后再发起解读（冷却剩余约 ${cn}）。冷却期间不会调用模型，也不会扣除任何积分，无需反复点击重试。`
    : `【请稍候再试】当前仍处于 5 分钟保护冷却期。\n\n剩余等待时间约 ${cn}。冷却结束后会自动恢复，期间不会扣除任何积分，请稍候再点。`;
}

/** 路由统一闸门：null 放行（占 1 名额）；返回 Response 表示被限流（200+SSE 友好提示，附 rateLimited meta） */
export function aiRateGuardResponse(): Response | null {
  const d = aiGlobalRateLimiter.acquire();
  if (d.allowed) return null;
  const text = rateLimitNoticeText(d.retryAfterSec, d.justTriggered);
  const stream = new ReadableStream<Uint8Array>({
    start(controller) {
      controller.enqueue(enc.encode(sse({ meta: { rateLimited: true, cooldown: true, retryAfterSec: d.retryAfterSec, limitPerMinute: d.maxPerWindow, windowSeconds: d.windowSeconds, phase: 'rate-limit' } })));
      controller.enqueue(enc.encode(sse({ delta: { text } })));
      controller.enqueue(enc.encode('data: [DONE]\n\n'));
      controller.close();
    },
  });
  return new Response(stream, {
    status: 200,
    headers: { 'Content-Type': 'text/event-stream; charset=utf-8', 'Cache-Control': 'no-store', 'X-Accel-Buffering': 'no', 'Retry-After': String(d.retryAfterSec) },
  });
}

/** 仅做 API Key 同源/密钥校验（不限流） */
export function aiKeyOnlyGuard(req: Request): Response | null {
  const key = (process.env.INTERPRET_API_KEY || '').trim();
  if (!key) return null;
  const host = (req.headers.get('host') || '').toLowerCase();
  const origin = (req.headers.get('origin') || '').toLowerCase().replace(/^https?:\/\//, '').replace(/\/.*$/, '');
  if (host && origin && (origin === host || origin === 'appassets.local' || origin === 'appassets.androidplatform.net')) return null;
  const bearer = (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '').trim();
  const xKey = (req.headers.get('x-api-key') || '').trim();
  if (xKey === key || bearer === key) return null;
  return Response.json({ error: 'unauthorized' }, { status: 401 });
}
