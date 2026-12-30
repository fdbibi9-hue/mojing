/**
 * 视觉模型直连：面相/手相图片识别。
 * 视觉链（2026-12-20 更新）：固定使用 VISION_ORDER 中的 4 个视觉模型。
 * OpenAI 兼容协议，图片以 data URL 传入；超时/失败立即换下一个。
 */
import { sse, enc, errorSseStream, VISION_FAST_NOTE, VISION_FULL_NOTE, buildContinueInstruction, createSafetyFilter, resolveUpstreams, type ChatMessage, proxyFetch } from './upstream';
import { dynamicModelLabel } from './dynamic-pool';
import { modelDisplayLabel } from './model-display-labels';
import { VISION_ORDER, isVisionModelAllowed, readSmartVisionOrder } from './model-policy';
import { isModelAllowedForGroups } from './model-access';
import { isModelTemporarilyDisabled, markModelFailure, markModelSuccess, orderRecoveredTop, splitModelLayers } from './runtime-health';
import { shuffleGeneric } from './core/planner';
import { FAST_BUDGET_MS, FULL_BUDGET_MS, ETA_SECONDS_FAST, ETA_SECONDS_FULL } from './core/config';
import { createModelLease, readConcurrencyConfig, type ModelLease } from './model-concurrency';
import { notePreferredCooledSkip, noteModelUsed, noteModelFailed, isExplicitPreferred, registerPreferred } from './points-waiver';

export type VisionPart =
  | { type: 'text'; text: string }
  | { type: 'image_url'; image_url: { url: string } };

// 视觉模型固定顺序（2026-12-20 更新）：OpenCode deepseek-free / mimo / hy4 + glm-4.6v-flash。
// 不再从动态视觉池追加模型，也不再随机全池。
const VISION_MODEL_LABELS: Record<string, string> = {
  'opencode-zen-free/deepseek-v4.1-flash-free': 'DeepSeek V4.1 Flash 1214',
  'opencode-zen-free/mimo-v2.6-flash-free': 'Mimo V2.6 Flash',
  'opencode-zen-free/hy4-flash-free': 'Hy4 Flash',
  'glm-4.6v-flash': 'GLM 4.6V Flash',
};
const visionBaseLabel = (model: string): string =>
  modelDisplayLabel(model) !== undefined
    ? modelDisplayLabel(model)!
    : VISION_MODEL_LABELS[model] !== undefined
    ? VISION_MODEL_LABELS[model]
    : dynamicModelLabel(model) !== undefined
      ? dynamicModelLabel(model)!
      : model.split('/').pop()!.replace(/:free$/i, ' (Free)').replace(/[-_]/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase());

type VisionCandidate = { base: string; key: string; model: string; source: string };

function splitModelId(id: string): { model: string; source: string } {
  const i = id.indexOf('|');
  return i < 0 ? { model: id, source: '' } : { model: id.slice(0, i), source: id.slice(i + 1) };
}

/** 按 VISION_ORDER 返回当前 env 里实际存在的视觉候选。 */
function listVisionCandidates(): VisionCandidate[] {
  const bySource = new Map(resolveUpstreams().map((u) => [u.source, u]));
  const out: VisionCandidate[] = [];
  const order = readSmartVisionOrder().filter((id) => isVisionModelAllowed(id));
  for (const id of order.length ? order : VISION_ORDER) {
    const p = splitModelId(id);
    const up = bySource.get(p.source);
    if (!up || !up.models.includes(p.model)) continue;
    if (out.some((c) => c.model === p.model && c.source === p.source)) continue;
    out.push({ base: up.baseUrl.replace(/\/+$/, ''), key: up.apiKey, model: p.model, source: p.source });
  }
  return out;
}
/** 视觉模型展示名：保持固定顺序，不重名编号。 */
export function visionLabels(): { id: string; label: string; source: string }[] {
  return listVisionCandidates().map((c) => ({
    id: `${c.model}|${c.source}`,
    label: visionBaseLabel(c.model),
    source: c.source,
  }));
}

/** 视觉智能队列：固定顺序，按用户所属模型群组过滤；运行层临时停用的跳过。 */
function orderedVisionCandidates(preferred = '', groups: readonly string[] = ['deepseek']): VisionCandidate[] {
  const all = listVisionCandidates().filter((c) => isModelAllowedForGroups(`${c.model}|${c.source}`, groups));
  const idOf = (c: VisionCandidate) => `${c.model}|${c.source}`;
  const allIds = all.map(idOf);
  const layers = splitModelLayers(allIds);
  const pickedIds = orderRecoveredTop(layers.enabled.length > 0 ? layers.enabled : allIds);
  const byId = new Map(all.map((c) => [idOf(c), c]));
  const pool = shuffleGeneric(pickedIds.map((id) => byId.get(id)).filter((c): c is VisionCandidate => !!c)); // 图片池随机（真实冷却过滤，零测活）
  if (preferred && preferred !== '__vision_smart__') {
    if (!isModelAllowedForGroups(preferred, groups)) return [];
    // 指定的视觉模型处于临时停用（冷却）层：不调用它，改用其他可用视觉模型。
    if (readConcurrencyConfig().skipCooledManual && isExplicitPreferred(preferred)) {
      const cooled = all.find((c) => `${c.model}|${c.source}` === preferred && isModelTemporarilyDisabled(`${c.model}|${c.source}`))
        || listVisionCandidates().find((c) => `${c.model}|${c.source}` === preferred && isModelTemporarilyDisabled(preferred)
          && isModelAllowedForGroups(preferred, groups));
      if (cooled) {
        notePreferredCooledSkip(preferred);
        const rest = pool.filter((c) => `${c.model}|${c.source}` !== preferred);
        const live = rest.filter((c) => !isModelTemporarilyDisabled(`${c.model}|${c.source}`));
        return live.length ? live : rest;
      }
    }
    const hit = pool.find((c) => `${c.model}|${c.source}` === preferred);
    if (hit) return [hit, ...pool.filter((c) => c !== hit)];
  }
  return pool;
}
/** 归一化图片：裸 base64 → data URL；校验大小（≤ 4MB base64） */
export function normalizeImage(raw: string): string | null {
  const v = (raw || '').trim();
  if (!v) return null;
  const dataUrl = v.startsWith('data:') ? v : `data:image/jpeg;base64,${v}`;
  const b64 = dataUrl.split(',')[1] || '';
  if (b64.length < 1000 || b64.length > 5_600_000) return null;
  if (!/^data:image\/(jpeg|png|webp|gif);base64,/.test(dataUrl)) return null;
  return dataUrl;
}

type VisionAttempt = { ok: boolean; why: string; text?: string };
const nonSpaceLen = (t: string) => t.replace(/\s+/g, '').length;
const VISION_TIMEOUT_MS = Math.max(20_000, Number(process.env.AI_VISION_TIMEOUT_MS) || 90_000);

/** 单个视觉候选的一次流式尝试。超时/空流/HTTP 失败都返回原因，由调用方换下一个。 */
async function tryVisionOnce(
  src: VisionCandidate,
  systemText: string,
  parts: VisionPart[],
  history: ChatMessage[],
  meta: Record<string, unknown>,
  push: (o: unknown) => void,
  outerSignal: AbortSignal,
  timeoutMsOverride?: number,
  maxTokens = 4096,
  extraTurns?: ChatMessage[],
  transformDelta?: (t: string) => string,
): Promise<VisionAttempt> {
  push({ meta: { model: `${src.model}|${src.source}`, tag: src.source, vision: true, ...meta } });

  const baseHistory = extraTurns && extraTurns.length
    ? extraTurns
    : history.filter((m) => m.role !== 'system').map((m) => ({ role: m.role, content: m.content }));
  const messages = [
    { role: 'system' as const, content: systemText },
    { role: 'user' as const, content: parts },
    ...baseHistory.map((m) => ({ role: m.role, content: m.content })),
  ];

  // 视觉链此前没有超时：上游卡死会一直占着 SSE。这里给每次尝试 90s 硬超时，
  // 超时后由调用方切下一个候选，并写入运行层临时停用。
  const ac = new AbortController();
  const limitMs = timeoutMsOverride && timeoutMsOverride > 0 ? Math.min(timeoutMsOverride, 600_000) : VISION_TIMEOUT_MS;
  const timer = setTimeout(() => ac.abort(), limitMs);
  const signal = AbortSignal.any([outerSignal, ac.signal]);
  let chars = 0;
  const emitted: string[] = [];
  const send = (t: string) => {
    const out = transformDelta ? transformDelta(t) : t;
    if (!out) return;
    emitted.push(out);
    push({ delta: { text: out } });
  };
  const safety = createSafetyFilter(send);
  try {
    const resp = await proxyFetch(`${src.base}/chat/completions`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${src.key}` },
      body: JSON.stringify({ model: src.model, messages, stream: true, max_tokens: maxTokens }),
      signal,
    });

    if (!resp.ok || !resp.body) {
      await resp.text().catch(() => '');
      return { ok: false, why: `HTTP ${resp.status}` };
    }

    const reader = resp.body.getReader();
    const dec = new TextDecoder();
    let buf = '';
    // 输出侧合规硬过滤（2026-12-02 补齐）：与文字链同款 RISK_RULES 替换，
    // 之前视觉链直推 delta 绕过了 createSafetyFilter——现在同样在 SSE 出口替换。
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      buf += dec.decode(value, { stream: true });
      const lines = buf.split('\n');
      buf = lines.pop() || '';
      for (const ln of lines) {
        const s = ln.trim();
        if (!s.startsWith('data:')) continue;
        const d = s.slice(5).trim();
        if (d === '[DONE]') continue;
        try {
          const j = JSON.parse(d);
          const t = j.choices?.[0]?.delta?.content || '';
          if (t) {
            chars += t.length;
            safety.push(t);
          }
        } catch { /* 跳过非 JSON 行 */ }
      }
    }
    safety.flush();
    if (chars === 0) return { ok: false, why: '返回空内容' };
    return { ok: true, why: '', text: emitted.join('') };
  } catch (e) {
    if (outerSignal.aborted) return { ok: false, why: '客户端已断开' };
    if (chars > 0) { safety.flush(); return { ok: true, why: '', text: emitted.join('') }; }
    if (ac.signal.aborted) return { ok: false, why: `视觉 ${Math.round(limitMs / 1000)}s 未完成` };
    return { ok: false, why: e instanceof Error ? e.message : String(e) };
  } finally {
    clearTimeout(timer);
  }
}

export function visionAnswerStream(
  systemText: string,
  parts: VisionPart[],
  history: ChatMessage[],
  meta: Record<string, unknown>,
  preferred?: string,
  mode: 'fast' | 'full' = 'full',
  groups: readonly string[] = ['deepseek'],
): Response {
  // 快速识图 ≥1000 字、完整识图 ≥5000 字（不足字数在同一条 SSE 内自动无缝续写）
  registerPreferred(preferred);
  const fast = mode === 'fast';
  const minChars = fast ? 1000 : 5000;
  const maxContinueRounds = fast ? 4 : 8;
  const visionMaxTokens = fast ? 4096 : 8192;
  const sys = fast ? `${systemText}\n\n${VISION_FAST_NOTE}` : `${systemText}\n\n${VISION_FULL_NOTE}`;
  let visionAbort: AbortController | undefined;
  const stream = new ReadableStream<Uint8Array>({
    async start(ctrl) {
      let closed = false;
      const push = (o: unknown) => {
        if (closed) return;
        try { ctrl.enqueue(enc.encode(sse(o))); } catch { closed = true; }
      };
      push({ meta: { mode, eta: fast ? ETA_SECONDS_FAST : ETA_SECONDS_FULL, targetChars: minChars, ...meta } });
      const cands = orderedVisionCandidates(preferred, groups);
      if (cands.length === 0) {
        push({ error: '未找到当前群组可用的视觉模型源' });
      } else {
        const ac = new AbortController();
        visionAbort = ac;
        // 单模型并发占用：本次识图持有的占用，覆盖整个流式输出与续写，finally 统一释放。
        const lease: ModelLease = createModelLease();
        const vid = (c: VisionCandidate) => `${c.model}|${c.source}`;
        const pending = cands.map((_, idx) => idx);
        let busyTimedOut = false;
        let handled = false;
        let announcedFallback = false;
        const explicit = !!preferred && preferred !== '__vision_smart__';
        const vStartedAt = Date.now();
        const vBudget = fast ? FAST_BUDGET_MS : FULL_BUDGET_MS;
        try {
          while (pending.length > 0) {
            const order = cands;
            if (ac.signal.aborted) break;
            if (Date.now() - vStartedAt > vBudget - 20000) break;
            // 按现有视觉候选顺序取第一个空闲视觉模型；全部被占用时排队等待（等待有上限）。
            const keyToIdx = new Map<string, number>();
            for (const idx of pending) if (!keyToIdx.has(vid(cands[idx]))) keyToIdx.set(vid(cands[idx]), idx);
            const waitCap = Math.max(0, vStartedAt + vBudget - 20000 - Date.now());
            const pickedKey = await lease.acquireFromOrder([...keyToIdx.keys()], {
              waitMs: waitCap,
              signal: ac.signal,
              onWait: () => push({ meta: { ...meta, mode, phase: 'queued', message: '可用视觉模型都在使用中，正在排队等待空闲模型…' } }),
            });
            if (ac.signal.aborted) break;
            if (!pickedKey) {
              busyTimedOut = readConcurrencyConfig().enabled;
              break;
            }
            const i = keyToIdx.get(pickedKey)!;
            pending.splice(pending.indexOf(i), 1);
            lease.releaseOthers(pickedKey);
            const c = order[i];
            const id = `${c.model}|${c.source}`;
            const remainMs = Math.max(8000, vStartedAt + vBudget - Date.now());
            noteModelUsed(id);
            const r = await tryVisionOnce(
              c, sys, parts, history,
              { ...meta, mode, eta: fast ? ETA_SECONDS_FAST : ETA_SECONDS_FULL, targetChars: minChars },
              push, ac.signal, remainMs, visionMaxTokens,
            );
            if (r.ok) {
              markModelSuccess(id);
              handled = true;
              let accumulated = r.text || '';
              let curChars = nonSpaceLen(accumulated);
              // 无缝续写至目标字数达标
              for (let round = 1; round <= maxContinueRounds && curChars < minChars; round++) {
                if (ac.signal.aborted || closed) break;
                const rLeft = vStartedAt + vBudget - Date.now();
                if (rLeft < 25000) break;
                push({
                  meta: {
                    ...meta, mode, phase: 'expanding', round, chars: curChars, targetChars: minChars,
                    model: id, label: visionBaseLabel(c.model),
                    message: `篇幅扩充中（已写约 ${curChars} 字，目标不少于 ${minChars} 字）`,
                    eta: Math.min(90, Math.max(12, Math.ceil((minChars - curChars) / 20))),
                  },
                });
                const extraTurns: ChatMessage[] = [
                  { role: 'assistant', content: accumulated },
                  { role: 'user', content: buildContinueInstruction(fast ? 'fast' : 'full', curChars, minChars, round) },
                ];
                // 先沿用当前视觉模型，失败再换后续候选一次
                const tryList = [c, ...order.slice(i + 1).filter((x) => `${x.model}|${x.source}` !== id).slice(0, 2)];
                // 续写沿用自己已持有的占用；换用其他视觉模型时先占用空闲的那个，被占用的跳过。
                const usableList: VisionCandidate[] = [];
                for (const t0 of tryList) {
                  if (lease.holds(vid(t0)) || lease.tryAcquire(vid(t0))) usableList.push(t0);
                }
                if (usableList.length === 0) {
                  const got = await lease.acquireFromOrder(tryList.map(vid), {
                    waitMs: Math.max(0, Math.min(30_000, vStartedAt + vBudget - Date.now() - 25_000)),
                    signal: ac.signal,
                  });
                  const hit = got ? tryList.find((x) => vid(x) === got) : undefined;
                  if (hit) usableList.push(hit);
                }
                let roundOkAny = false;
                for (const tc of usableList) {
                  lease.releaseOthers(vid(tc));
                  const tRemain = vStartedAt + vBudget - Date.now();
                  if (tRemain < 15000) break;
                  let firstChunk = true;
                  const beforeLen = accumulated.length;
                  noteModelUsed(`${tc.model}|${tc.source}`);
                  const r2 = await tryVisionOnce(
                    tc, sys, parts, [],
                    { ...meta, mode, phase: 'expanding', round, model: `${tc.model}|${tc.source}`, targetChars: minChars },
                    push, ac.signal, tRemain, visionMaxTokens, extraTurns,
                    (t: string) => {
                      let prefix = '';
                      if (firstChunk) {
                        firstChunk = false;
                        const lead = t.trimStart();
                        if (lead && !/[\s\n\r，。！？、；：,.!?;:)）\]】」』]/.test(lead[0]) && !accumulated.endsWith('\n')) {
                          prefix = /[。！？!?…~]$/.test(accumulated) ? '\n\n' : '';
                        }
                      }
                      return prefix + t;
                    },
                  );
                  if (r2.ok || (r2.text && r2.text.length > 0)) {
                    accumulated += r2.text || '';
                    curChars = nonSpaceLen(accumulated);
                    roundOkAny = true;
                    break;
                  }
                  if (ac.signal.aborted) break;
                  void beforeLen;
                }
                if (!roundOkAny) break;
              }
              push({ meta: { mode, phase: 'done', chars: curChars, targetChars: minChars, lengthReached: curChars >= minChars } });
              break;
            }
            markModelFailure(id, r.why);
            noteModelFailed(id);
            lease.release(id);
            if (r.why === '客户端已断开') break;
            if (explicit && i === 0 && !announcedFallback) {
              announcedFallback = true;
              push({ meta: { fallbackToSmart: true } });
            }
          }
          if (!closed && !handled) {
            push({ error: '视觉模型当前繁忙，请稍后重试或换个模型' });
          }
        } catch (e) {
          push({ error: `视觉解读失败：${e instanceof Error ? e.message : String(e)}` });
        } finally {
          lease.releaseAll();
        }
        if (busyTimedOut && !handled && !closed && !ac.signal.aborted) {
          push({ meta: { busy: true } });
        }
      }
      closed = true;
      ctrl.enqueue(enc.encode('data: [DONE]\n\n'));
      try { ctrl.close(); } catch { /* 客户端已断开 */ }
    },
    cancel() {
      // 客户端断开：中止上游请求，占用在 finally 中释放。
      try { visionAbort?.abort(); } catch { /* ignore */ }
    },
  });

  return new Response(stream, {
    headers: {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-cache, no-transform',
      Connection: 'keep-alive',
    },
  });
}

