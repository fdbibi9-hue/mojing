/**
 * AI 解读内核 · 单次上游流式传输（L1 传输层）
 * 只与「一个上游模型的一次请求」打交道，通过回调 onText 输出过滤后的安全正文。
 * 不知道外层 ReadableStream / 候选队列，绝不自己记冷却账。支持全程墙钟硬截止与首字硬顶。
 */
import { aiDispatcher, buildUpstreamHttpSpec, proxyFetch, type Attempt, type ChatMessage, type Upstream } from './http';
import { budgetProfile, firstByteFor, timeoutMs } from './config';
import { createSafetyFilter, isBadUpstreamContent } from './safety';

export type TransportOptions = {
  mode: 'fast' | 'full';
  clientSig?: AbortSignal;
  firstByteCapMs?: number;
  deadlineAt?: number;
  inactivityTimeoutMs?: number;
  withDirective?: boolean;
};

export async function callUpstreamOnce(
  up: Upstream,
  model: string,
  messages: ChatMessage[],
  onText: (t: string) => void,
  opts: TransportOptions,
): Promise<Attempt> {
  const fast = opts.mode === 'fast';
  const profile = budgetProfile(opts.mode);
  const inactivityMs = opts.inactivityTimeoutMs || timeoutMs;
  const ac = new AbortController();
  const signal = opts.clientSig ? AbortSignal.any([ac.signal, opts.clientSig]) : ac.signal;
  let stage: 'first-byte' | 'streaming' = 'first-byte';
  const startAt = Date.now();
  const deadline = opts.deadlineAt && opts.deadlineAt > startAt ? opts.deadlineAt : Number.POSITIVE_INFINITY;

  const baseFirstByteMs = fast ? Math.min(firstByteFor(model), budgetProfile('fast').firstByteCapMs) : firstByteFor(model);
  const fbMs = opts.firstByteCapMs && opts.firstByteCapMs > 0
    ? Math.min(baseFirstByteMs, opts.firstByteCapMs)
    : Math.min(baseFirstByteMs, profile.firstByteCapMs);
  const fbHardDeadline = fast ? Math.min(startAt + fbMs, deadline) : Math.min(startAt + fbMs * 3, deadline);

  const timer = setTimeout(() => ac.abort(), Math.max(200, fbHardDeadline - Date.now()));
  let currentTimer: ReturnType<typeof setTimeout> = timer;
  const resetTimer = (ms: number) => {
    clearTimeout(currentTimer);
    currentTimer = setTimeout(() => ac.abort(), Math.max(50, ms));
  };
  let hitHardDeadline = false;
  const hardTimer = Number.isFinite(deadline)
    ? setTimeout(() => { hitHardDeadline = true; try { ac.abort(); } catch { /* ignore */ } }, Math.max(200, deadline - Date.now()))
    : undefined;

  const bumpActivity = () => {
    const leftToDeadline = deadline - Date.now();
    if (leftToDeadline <= 0) { ac.abort(); return; }
    if (stage === 'streaming') {
      resetTimer(Math.min(inactivityMs, leftToDeadline));
    } else {
      const left = fbHardDeadline - Date.now();
      if (left <= 0) { ac.abort(); return; }
      resetTimer(Math.min(fbMs, left));
    }
  };

  let lastSentChar = '';
  const emit = (t: string) => {
    if (!t) return;
    lastSentChar = t[t.length - 1];
    onText(t);
  };
  const safety = createSafetyFilter(emit);
  let textChars = 0;
  let rawChars = 0;
  let pending = '';
  const acceptPending = () => {
    if (!pending) return;
    if (isBadUpstreamContent(pending)) throw new Error('BAD_UPSTREAM_CONTENT');
    textChars += pending.length;
    safety.push(pending);
    pending = '';
  };

  const finishPartialIfPossible = (): Attempt | null => {
    try { acceptPending(); safety.flush(); } catch { /* ignore */ }
    if (textChars <= 0) return null;
    if (!/[。！？!?\.…~）)\]】」』\n]$/.test(lastSentChar)) {
      try { emit(fast ? '……\n\n（以上为快速要点，完整展开可切换「完整解读」。）' : '。'); } catch { /* ignore */ }
    }
    return { ok: true, textChars };
  };

  try {
    const spec = buildUpstreamHttpSpec(up, model, messages, opts.mode, {
      withDirective: opts.withDirective,
      maxTokens: fast ? profile.maxTokens : undefined,
    });
    const res = await proxyFetch(spec.url, {
      method: 'POST',
      headers: spec.headers,
      body: JSON.stringify(spec.payload),
      signal,
      ...(up.useProxy && aiDispatcher ? { dispatcher: aiDispatcher } : {}),
    });

    if (!res.ok || !res.body) {
      const detail = await res.text().catch(() => '');
      const busy = /ly_error|control unavailable|rate.?limit|503/i.test(detail) ? '（限流）' : '';
      const noChannel = /model_not_found|No available channel/i.test(detail) ? '（该 key 无可用渠道）' : '';
      return { ok: false, why: `HTTP ${res.status}${busy}${noChannel} ${detail.slice(0, 120)}` };
    }

    const decoder = new TextDecoder();
    const reader = res.body.getReader();
    let buf = '';
    let rawAcc = '';

    while (true) {
      if (Date.now() >= deadline) {
        hitHardDeadline = true;
        try { ac.abort(); } catch { /* ignore */ }
        break;
      }
      const { done, value } = await reader.read();
      if (done) break;
      const decoded = decoder.decode(value, { stream: true });
      if (rawAcc.length < 8192) rawAcc += decoded;
      buf += decoded;

      const lines = buf.split('\n');
      buf = lines.pop() || '';

      for (const raw of lines) {
        const line = raw.trim();
        if (!line.startsWith('data:')) continue;
        const data = line.slice(5).trim();
        if (!data || data === '[DONE]') continue;
        let json: any;
        try { json = JSON.parse(data); } catch { continue; }
        bumpActivity();
        let chunkText = '';
        if (spec.isGoogle) {
          const parts = json.candidates?.[0]?.content?.parts;
          if (Array.isArray(parts)) {
            for (const p of parts) {
              if (!p || p.thought) continue;
              if (typeof p.text === 'string') chunkText += p.text;
            }
          }
        } else if (spec.isAnthropic) {
          chunkText = json.type === 'content_block_delta' ? (json.delta?.text || '') : '';
        } else {
          chunkText = json.choices?.[0]?.delta?.content || '';
        }
        if (chunkText) {
          if (stage === 'first-byte') { stage = 'streaming'; bumpActivity(); }
          rawChars += chunkText.length;
          if (textChars === 0) {
            pending += chunkText;
            if (pending.length >= 160) acceptPending();
          } else {
            textChars += chunkText.length;
            safety.push(chunkText);
          }
        }
      }
    }

    try { reader.cancel().catch(() => {}); } catch { /* ignore */ }
    if (rawChars > 0 && textChars === 0) acceptPending();
    acceptPending();
    if (textChars === 0) {
      const m = /"error"\s*:\s*\{[^}]*?"message"\s*:\s*"([^"]{0,180})/.exec(rawAcc);
      if (m) return { ok: false, why: `上游错误：${m[1]}` };
      return { ok: false, why: hitHardDeadline ? '超出预算未出正文' : '返回空内容' };
    }
    safety.flush();
    if (hitHardDeadline && !/[。！？!?\.…~）)\]】」』\n]$/.test(lastSentChar)) {
      emit(fast ? '……\n\n（以上为快速要点，完整展开可切换「完整解读」。）' : '。');
    }
    return { ok: true, textChars };
  } catch (e) {
    if (opts.clientSig?.aborted) return { ok: false, why: '客户端已断开' };
    if (e instanceof Error && e.message === 'BAD_UPSTREAM_CONTENT') {
      return { ok: false, why: '上游返回额度/广告内容' };
    }
    if (hitHardDeadline || textChars > 0 || rawChars > 0) {
      const partial = finishPartialIfPossible();
      if (partial) return partial;
    }
    if (ac.signal.aborted) {
      return { ok: false, why: stage === 'first-byte' ? `${Math.round(fbMs / 1000)}s 内没有出字` : `超过 ${Math.round(inactivityMs / 1000)}s 未完成` };
    }
    return { ok: false, why: e instanceof Error ? e.message : String(e) };
  } finally {
    clearTimeout(currentTimer);
    clearTimeout(timer);
    if (hardTimer) clearTimeout(hardTimer);
  }
}
