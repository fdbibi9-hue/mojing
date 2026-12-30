/**
 * AI 解读内核 · 候选队列执行器与 SSE 流生命周期（L2 调度执行层）
 * 统一 SSE 响应、客户端断开联动、绝对预算时钟、8s 保活心跳、唯一冷却记账点（单次记账）。
 * 支持「字数下限守护」：首轮成功出字后若正文字数不足，在同一条 SSE 内无缝续写直至达标（不重复扣积分）。零测活。
 */
import { enc, sse, type ChatMessage } from './http';
import { budgetProfile, AI_ARCHITECTURE_VERSION, type InterpretMode } from './config';
import { callUpstreamOnce } from './transport';
import type { Candidate } from './planner';
import { markModelFailure, markModelSuccess } from '../runtime-health';
import { dynamicModelLabel } from '../dynamic-pool';
import { modelDisplayLabel } from '../model-display-labels';
import { etaRangeText } from '../eta-format';
import { createModelLease, readConcurrencyConfig, type ModelLease } from '../model-concurrency';
import { noteModelUsed, noteModelFailed } from '../points-waiver';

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

/** 正文有效字数：去除所有空白/换行字符后的字符数（与中文写作计字口径一致） */
export function countNonSpaceChars(s: string): number {
  return s.replace(/\s+/g, '').length;
}

/** 续写接缝：上段句末结束则另起新段，上段句中截断则紧接原字续写，不插入多余空格 */
function seamSeparator(prevText: string, nextChunk: string): string {
  if (!prevText || !nextChunk) return '';
  const first = nextChunk.trimStart();
  if (!first) return '';
  const lead = first[0];
  if (/[\s\n\r，。！？、；：,.!?;:)）\]】」』]/.test(lead)) return '';
  if (prevText.endsWith('\n')) return '';
  if (/[。！？!?…~]$/.test(prevText)) return '\n\n';
  return '';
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
  minChars?: number;
  maxContinueRounds?: number;
  buildContinuation?: (accumulatedText: string, currentChars: number, round: number) => ChatMessage[];
}): Promise<QueueRunResult> {
  const profile = budgetProfile(opts.mode);
  const minChars = opts.minChars ?? profile.minChars;
  const maxContinueRounds = opts.maxContinueRounds ?? profile.maxContinueRounds;
  const startedAt = Date.now();
  const deadlineAt = startedAt + profile.budgetMs;
  let currentModel = opts.candidates[0]?.model || '';
  let currentLabelId = opts.candidates[0]?.id || currentModel;
  let currentPhase = 'waiting';
  const currentElapsed = () => Math.round((Date.now() - startedAt) / 1000);
  const currentEta = () => {
    const elapsed = currentElapsed();
    const left = Math.max(0, Math.ceil(profile.etaSeconds - elapsed));
    return left > 0 ? left : Math.min(30, Math.max(5, Math.ceil((deadlineAt - Date.now()) / 1000)));
  };

  const beat = setInterval(() => {
    if (opts.sink.isClosed() || opts.signal.aborted) return;
    opts.sink.meta({ phase: currentPhase, model: currentModel, elapsed: currentElapsed(), eta: currentEta(), targetChars: minChars });
  }, 8000);
  if (typeof (beat as any).unref === 'function') (beat as any).unref();

  const triedLog: string[] = [];
  let triedCount = 0;
  let lastWhy = '';
  // 单模型并发占用：本次解读持有的占用，覆盖整个流式输出与续写，finally 统一释放。
  const lease: ModelLease = createModelLease();
  const pending = opts.candidates.map((_, idx) => idx);
  let busyTimedOut = false;

  try {
    while (pending.length > 0) {
      if (opts.signal.aborted || opts.sink.isClosed()) return { ok: false, triedCount, budgetExhausted: false };
      const remainMs = deadlineAt - Date.now();
      if (remainMs < profile.minAttemptRemainMs) break;

      // 按现有候选顺序取第一个空闲模型；全部被占用时排队等待其中一个释放（等待有上限）。
      const keyToIdx = new Map<string, number>();
      for (const idx of pending) if (!keyToIdx.has(opts.candidates[idx].id)) keyToIdx.set(opts.candidates[idx].id, idx);
      const waitCap = Math.max(0, remainMs - profile.minAttemptRemainMs);
      const pickedKey = await lease.acquireFromOrder([...keyToIdx.keys()], {
        waitMs: waitCap,
        signal: opts.signal,
        onWait: () => {
          if (opts.sink.isClosed() || opts.signal.aborted) return;
          opts.sink.meta({ ...(opts.extraMeta || {}), phase: 'queued', message: '可用模型都在使用中，正在排队等待空闲模型…', mode: opts.mode });
        },
      });
      if (opts.signal.aborted || opts.sink.isClosed()) return { ok: false, triedCount, budgetExhausted: false };
      if (!pickedKey) {
        busyTimedOut = readConcurrencyConfig().enabled;
        lastWhy = busyTimedOut ? '可用模型都在使用中，排队等待超时' : lastWhy;
        break;
      }
      const i = keyToIdx.get(pickedKey)!;
      pending.splice(pending.indexOf(i), 1);
      lease.releaseOthers(pickedKey);

      const cand = opts.candidates[i];
      currentModel = cand.model;
      currentLabelId = cand.id || cand.model;
      currentPhase = 'waiting';
      triedCount += 1;
      opts.sink.meta({
        ...(opts.extraMeta || {}),
        model: cand.model,
        label: modelDisplayLabel(cand.id) || dynamicModelLabel(cand.model) || cand.model,
        tag: cand.up.tag,
        rank: triedCount,
        mode: opts.mode,
        eta: currentEta(),
        etaHint: etaRangeText(opts.mode, currentElapsed()),
        targetChars: minChars,
        architecture: AI_ARCHITECTURE_VERSION,
      });

      // 捕获首轮全部已推流正文，供不足字数时无缝续写
      const firstParts: string[] = [];
      let firstNonSpaceChars = 0;
      noteModelUsed(cand.id);
      const firstRes = await callUpstreamOnce(
        cand.up,
        cand.model,
        opts.messages,
        (t) => {
          if (opts.sink.isClosed()) return;
          firstParts.push(t);
          firstNonSpaceChars += countNonSpaceChars(t);
          opts.sink.text(t);
        },
        {
          mode: opts.mode,
          clientSig: opts.signal,
          firstByteCapMs: Math.min(profile.firstByteCapMs, Math.max(5000, Math.floor(remainMs * 0.45))),
          deadlineAt,
          withDirective: opts.withDirective,
          maxTokens: profile.maxTokens,
        },
      );

      if (firstRes.ok) {
        markModelSuccess(cand.id);
        let accumulated = firstParts.join('');
        let currentChars = countNonSpaceChars(accumulated);

        // ── 字数下限守护：不足时在同一条 SSE 内无缝续写（不重发 [DONE]，客户端连续收文） ──
        if (minChars > 0 && opts.buildContinuation && currentChars < minChars) {
          for (let round = 1; round <= maxContinueRounds && currentChars < minChars; round++) {
            if (opts.signal.aborted || opts.sink.isClosed()) {
              return { ok: false, triedCount, lastWhy: '客户端已断开', budgetExhausted: false };
            }
            const remainRoundMs = deadlineAt - Date.now();
            if (remainRoundMs < 25000) break;

            currentPhase = 'expanding';
            opts.sink.meta({
              ...(opts.extraMeta || {}),
              model: currentModel,
              label: modelDisplayLabel(currentLabelId) || dynamicModelLabel(currentModel) || currentModel,
              phase: 'expanding',
              round,
              chars: currentChars,
              targetChars: minChars,
              message: `篇幅扩充中（已写约 ${currentChars} 字，目标不少于 ${minChars} 字）`,
              mode: opts.mode,
              eta: Math.min(90, Math.max(12, Math.ceil((minChars - currentChars) / 22))),
              etaHint: etaRangeText(opts.mode, currentElapsed()),
              architecture: AI_ARCHITECTURE_VERSION,
            });

            const contMessages = opts.buildContinuation(accumulated, currentChars, round);
            // 优先沿用刚出字的模型保持文风连贯；失败再在同预算内尝试后续候选最多 2 个
            const seenIds = new Set<string>([cand.id]);
            const roundCands: Candidate[] = [cand];
            // 续写候选：当前模型优先，其余按现有候选顺序（跳过本次已失败的）。
            for (let j = 0; j < opts.candidates.length && roundCands.length < 3; j++) {
              if (j <= i && j !== i) continue;
              if (j !== i && !pending.includes(j)) continue;
              const c2 = opts.candidates[j];
              if (!seenIds.has(c2.id)) { seenIds.add(c2.id); roundCands.push(c2); }
            }
            // 续写沿用自己已持有的占用；换用其他模型时需先占用空闲的那个，被占用的跳过。
            const usable: Candidate[] = [];
            for (const rc0 of roundCands) {
              if (lease.holds(rc0.id) || lease.tryAcquire(rc0.id)) usable.push(rc0);
            }
            if (usable.length === 0) {
              const got = await lease.acquireFromOrder(roundCands.map((c) => c.id), {
                waitMs: Math.max(0, Math.min(30_000, deadlineAt - Date.now() - 25_000)),
                signal: opts.signal,
              });
              if (opts.signal.aborted || opts.sink.isClosed()) {
                return { ok: false, triedCount, lastWhy: '客户端已断开', budgetExhausted: false };
              }
              const hit = got ? roundCands.find((c) => c.id === got) : undefined;
              if (hit) usable.push(hit);
            }

            let roundProduced = false;
            for (let k = 0; k < usable.length; k++) {
              const rc = usable[k];
              lease.releaseOthers(rc.id);
              const rRemain = deadlineAt - Date.now();
              if (rRemain < 15000) break;
              if (k > 0) {
                currentModel = rc.model;
                currentLabelId = rc.id || rc.model;
                opts.sink.meta({ model: rc.model, label: modelDisplayLabel(rc.id) || dynamicModelLabel(rc.model) || rc.model, phase: 'expanding', round, chars: currentChars, targetChars: minChars });
              }
              const roundParts: string[] = [];
              let roundAddedChars = 0;
              noteModelUsed(rc.id);
              const attempt = await callUpstreamOnce(
                rc.up,
                rc.model,
                contMessages,
                (t) => {
                  if (opts.sink.isClosed()) return;
                  const out = roundParts.length === 0 ? seamSeparator(accumulated, t) + t : t;
                  roundParts.push(out);
                  accumulated += out;
                  roundAddedChars += countNonSpaceChars(out);
                  opts.sink.text(out);
                },
                {
                  mode: opts.mode,
                  clientSig: opts.signal,
                  firstByteCapMs: Math.min(profile.firstByteCapMs, Math.max(8000, Math.floor(rRemain * 0.3))),
                  deadlineAt,
                  withDirective: false,
                  maxTokens: profile.maxTokens,
                },
              );

              if (roundAddedChars > 0 || roundParts.length > 0) {
                currentChars = countNonSpaceChars(accumulated);
                roundProduced = true;
              }
              if (attempt.ok) {
                if (k > 0 || rc.id !== cand.id) markModelSuccess(rc.id);
                break;
              }
              if (opts.signal.aborted || attempt.why === '客户端已断开') {
                return { ok: false, triedCount, lastWhy: '客户端已断开', budgetExhausted: false };
              }
              markModelFailure(rc.id, attempt.why);
              noteModelFailed(rc.id);
              lastWhy = attempt.why;
              triedLog.push(`续写 ${rc.id} → ${attempt.why.slice(0, 100)}`);
              console.warn('[ai-runner] continuation attempt failed:', rc.id, attempt.why.slice(0, 120));
              // 如果本轮已经输出了部分文字只是尾段中断，直接进入下一轮字数检测，不再换模型重复写
              if (roundProduced) break;
            }
            // 本轮所有候选都没写出任何新字 → 不再空耗，跳出续写
            if (!roundProduced && currentChars < minChars) break;
          }
        }

        if (!opts.sink.isClosed() && !opts.signal.aborted) {
          currentPhase = 'done';
          opts.sink.meta({
            ...(opts.extraMeta || {}),
            model: currentModel,
            phase: 'done',
            chars: currentChars,
            targetChars: minChars,
            eta: 1,
            lengthReached: minChars <= 0 || currentChars >= minChars,
          });
          opts.sink.done();
        }
        console.info(`[ai-runner] stream finished mode=${opts.mode} nonSpaceChars=${currentChars} target=${minChars}`);
        return { ok: true, triedCount, budgetExhausted: false };
      }

      if (opts.signal.aborted || firstRes.why === '客户端已断开') {
        return { ok: false, triedCount, lastWhy: '客户端已断开', budgetExhausted: false };
      }

      markModelFailure(cand.id, firstRes.why);
      noteModelFailed(cand.id);
      lease.release(cand.id);
      lastWhy = firstRes.why;
      triedLog.push(`${cand.id} → ${firstRes.why.slice(0, 100)}`);
      console.warn('[ai-runner] candidate failed:', cand.id, firstRes.why.slice(0, 140));
      if (i === 0 && opts.fromPreferred) opts.sink.meta({ fallbackToSmart: true, from: opts.fromPreferred });
    }
  } finally {
    clearInterval(beat);
    lease.releaseAll();
  }

  if (opts.sink.isClosed() || opts.signal.aborted) return { ok: false, triedCount, lastWhy, budgetExhausted: false };
  opts.sink.meta({ unavailable: true, timeout: true, ...(busyTimedOut ? { busy: true } : {}) });
  if (busyTimedOut && !opts.failureText) opts.sink.text('当前可用模型都在使用中，请稍后再试。');
  else if (opts.failureText) opts.sink.text(opts.failureText);
  opts.sink.done();
  console.warn('[ai-runner] queue exhausted:', JSON.stringify(triedLog).slice(0, 1000));
  return { ok: false, triedCount, lastWhy, budgetExhausted: true };
}
