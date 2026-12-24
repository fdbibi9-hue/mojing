/**
 * AI 解读内核 · 候选队列执行器与 SSE 流生命周期（L2 调度执行层）
 * 统一 SSE 响应、客户端断开联动、绝对预算时钟、8s 保活心跳、唯一冷却记账点（单次记账）。零测活。
 */
import { enc, sse, type ChatMessage } from './http';
import { budgetProfile, AI_ARCHITECTURE_VERSION, type InterpretMode } from './config';
import { callUpstreamOnce } from './transport';
import type { Candidate } from './planner';
import { markModelFailure, markModelSuccess } from '../runtime-health';
import { dynamicModelLabel } from '../dynamic-pool';
import { etaRangeText } from '../eta-format';

export interface StreamSink {
  text(t: string): void;
  meta(m: Record<string, unknown>): void;
  done(): void;
  isClosed(): boolean;
}

export const SSE_HEADERS: Record<string, string> = {
  'Content-Type': 'text/event-stream; charset=utf-8',
  'Cache-Control': 'no-store',
  'X-Accel-Buffering': 'no',
};

export function sseStreamResponse(run: (sink: StreamSink, signal: AbortSignal) => Promise<void>): Response {
  const clientCtrl = new AbortController();
  let closed = false;

  const stream = new ReadableStream<Uint8Array>({
    async start(controller) {
      const safeEnqueue = (chunk: string) => {
        if (closed || clientCtrl.signal.aborted) return false;
        try {
          controller.enqueue(enc.encode(chunk));
          return true;
        } catch {
          closed = true;
          try { clientCtrl.abort(); } catch { /* ignore */ }
          return false;
        }
      };
      const sink: StreamSink = {
        text(t) { safeEnqueue(sse({ delta: { text: t } })); },
        meta(m) { safeEnqueue(sse({ meta: m })); },
        done() {
          if (closed) return;
          closed = true;
          try {
            controller.enqueue(enc.encode('data: [DONE]\n\n'));
            controller.close();
          } catch { /* 已关闭 */ }
        },
        isClosed() { return closed || clientCtrl.signal.aborted; },
      };
      try {
        await run(sink, clientCtrl.signal);
      } catch (e) {
        if (!sink.isClosed()) {
          console.warn('[ai-runner] unhandled pipeline error:', e instanceof Error ? e.message : String(e));
          try { sink.done(); } catch { /* ignore */ }
        }
      } finally {
        if (!sink.isClosed()) sink.done();
      }
    },
    cancel() {
      closed = true;
      try { clientCtrl.abort(); } catch { /* ignore */ }
    },
  });

  return new Response(stream, { status: 200, headers: SSE_HEADERS });
}

export type QueueRunResult = { ok: boolean; triedCount: number; lastWhy?: string; budgetExhausted: boolean };

export async function executeCandidateQueue(opts: {
  candidates: Candidate[];
  messages: ChatMessage[];
  mode: InterpretMode;
  sink: StreamSink;
  signal: AbortSignal;
  extraMeta?: Record<string, unknown>;
  failureText?: string;
  fromPreferred?: string;
  withDirective?: boolean;
}): Promise<QueueRunResult> {
  const profile = budgetProfile(opts.mode);
  const startedAt = Date.now();
  const deadlineAt = startedAt + profile.budgetMs;
  let currentModel = opts.candidates[0]?.model || '';
  const currentElapsed = () => Math.round((Date.now() - startedAt) / 1000);

  const beat = setInterval(() => {
    if (opts.sink.isClosed() || opts.signal.aborted) return;
    opts.sink.meta({ phase: 'waiting', model: currentModel, elapsed: currentElapsed() });
  }, 8000);
  if (typeof (beat as any).unref === 'function') (beat as any).unref();

  const triedLog: string[] = [];
  let triedCount = 0;
  let lastWhy = '';

  try {
    for (let i = 0; i < opts.candidates.length; i++) {
      if (opts.signal.aborted || opts.sink.isClosed()) return { ok: false, triedCount, budgetExhausted: false };
      const remainMs = deadlineAt - Date.now();
      if (remainMs < profile.minAttemptRemainMs) break;

      const cand = opts.candidates[i];
      currentModel = cand.model;
      triedCount += 1;
      opts.sink.meta({
        ...(opts.extraMeta || {}),
        model: cand.model,
        label: dynamicModelLabel(cand.model) || cand.model,
        tag: cand.up.tag,
        rank: triedCount,
        mode: opts.mode,
        eta: profile.etaSeconds,
        etaHint: etaRangeText(opts.mode, currentElapsed()),
        architecture: AI_ARCHITECTURE_VERSION,
      });

      const attempt = await callUpstreamOnce(
        cand.up,
        cand.model,
        opts.messages,
        (t) => { if (!opts.sink.isClosed()) opts.sink.text(t); },
        { mode: opts.mode, clientSig: opts.signal, firstByteCapMs: Math.min(profile.firstByteCapMs, Math.max(3000, Math.floor(remainMs * 0.45))), deadlineAt },
      );

      if (attempt.ok) {
        markModelSuccess(cand.id);
        if (!opts.sink.isClosed() && !opts.signal.aborted) opts.sink.done();
        return { ok: true, triedCount, budgetExhausted: false };
      }
      if (opts.signal.aborted || attempt.why === '客户端已断开') {
        return { ok: false, triedCount, lastWhy: '客户端已断开', budgetExhausted: false };
      }

      markModelFailure(cand.id, attempt.why);
      lastWhy = attempt.why;
      triedLog.push(`${cand.id} → ${attempt.why.slice(0, 100)}`);
      console.warn('[ai-runner] candidate failed:', cand.id, attempt.why.slice(0, 140));
      if (i === 0 && opts.fromPreferred) opts.sink.meta({ fallbackToSmart: true, from: opts.fromPreferred });
    }
  } finally {
    clearInterval(beat);
  }

  if (opts.sink.isClosed() || opts.signal.aborted) return { ok: false, triedCount, lastWhy, budgetExhausted: false };
  opts.sink.meta({ unavailable: true, timeout: true });
  if (opts.failureText) opts.sink.text(opts.failureText);
  opts.sink.done();
  console.warn('[ai-runner] queue exhausted:', JSON.stringify(triedLog).slice(0, 1000));
  return { ok: false, triedCount, lastWhy, budgetExhausted: true };
}
