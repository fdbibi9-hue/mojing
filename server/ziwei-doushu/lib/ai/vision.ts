/**
 * 视觉模型直连：面相/手相图片识别。
 * 视觉链（2026-12-20 更新）：固定使用 VISION_ORDER 中的 4 个视觉模型。
 * OpenAI 兼容协议，图片以 data URL 传入；超时/失败立即换下一个。
 */
import { sse, enc, errorSseStream, VISION_FAST_NOTE, createSafetyFilter, resolveUpstreams, type ChatMessage, proxyFetch } from './upstream';
import { dynamicModelLabel } from './dynamic-pool';
import { VISION_ORDER, isVisionModelAllowed, readSmartVisionOrder } from './model-policy';
import { isModelAllowedForGroups } from './model-access';
import { markModelFailure, markModelSuccess, orderRecoveredTop, splitModelLayers } from './runtime-health';
import { shuffleGeneric } from './core/planner';
import { FAST_BUDGET_MS, FULL_BUDGET_MS, ETA_SECONDS_FAST, ETA_SECONDS_FULL } from './core/config';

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
  VISION_MODEL_LABELS[model] !== undefined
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
function orderedVisionCandidates(preferred = '', groups: readonly string[] = ['other_cn']): VisionCandidate[] {
  const all = listVisionCandidates().filter((c) => isModelAllowedForGroups(`${c.model}|${c.source}`, groups));
  const idOf = (c: VisionCandidate) => `${c.model}|${c.source}`;
  const allIds = all.map(idOf);
  const layers = splitModelLayers(allIds);
  const pickedIds = orderRecoveredTop(layers.enabled.length > 0 ? layers.enabled : allIds);
  const byId = new Map(all.map((c) => [idOf(c), c]));
  const pool = shuffleGeneric(pickedIds.map((id) => byId.get(id)).filter((c): c is VisionCandidate => !!c)); // 图片池随机（真实冷却过滤，零测活）
  if (preferred && preferred !== '__vision_smart__') {
    if (!isModelAllowedForGroups(preferred, groups)) return [];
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

type VisionAttempt = { ok: boolean; why: string };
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
): Promise<VisionAttempt> {
  push({ meta: { model: `${src.model}|${src.source}`, tag: src.source, vision: true, ...meta } });

  const messages = [
    { role: 'system', content: systemText },
    { role: 'user', content: parts },
    ...history.filter((m) => m.role !== 'system').map((m) => ({ role: m.role, content: m.content })),
  ];

  // 视觉链此前没有超时：上游卡死会一直占着 SSE。这里给每次尝试 90s 硬超时，
  // 超时后由调用方切下一个候选，并写入运行层临时停用。
  const ac = new AbortController();
  const limitMs = timeoutMsOverride && timeoutMsOverride > 0 ? Math.min(VISION_TIMEOUT_MS, timeoutMsOverride) : VISION_TIMEOUT_MS;
  const timer = setTimeout(() => ac.abort(), limitMs);
  const signal = AbortSignal.any([outerSignal, ac.signal]);
  let chars = 0;
  const send = (t: string) => { push({ delta: { text: t } }); };
  const safety = createSafetyFilter(send);
  try {
    const resp = await proxyFetch(`${src.base}/chat/completions`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${src.key}` },
      body: JSON.stringify({ model: src.model, messages, stream: true }),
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
    return { ok: true, why: '' };
  } catch (e) {
    if (outerSignal.aborted) return { ok: false, why: '客户端已断开' };
    if (chars > 0) { safety.flush(); return { ok: true, why: '' }; }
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
  groups: readonly string[] = ['other_cn'],
): Response {
  // 2026-12-02 双模式：fast = 快速识图（约 300 字内要点式，meta 带 mode/eta）；
  // full = 完整细读（默认，不设限）。与文字链口径一致。
  const fast = mode === 'fast';
  const sys = fast ? `${systemText}\n\n${VISION_FAST_NOTE}` : systemText;
  const stream = new ReadableStream<Uint8Array>({
    async start(ctrl) {
      let closed = false;
      const push = (o: unknown) => {
        if (!closed) ctrl.enqueue(enc.encode(sse(o)));
      };
      // 重试策略（2026-12-20 重构）：按固定 VISION_ORDER 逐个换下一个；
      // 运行层超时/失败的模型暂时停用，下一次请求先跳过。
      push({ meta: { mode, eta: fast ? ETA_SECONDS_FAST : ETA_SECONDS_FULL } });
      const cands = orderedVisionCandidates(preferred, groups);
      if (cands.length === 0) {
        push({ error: '未找到可用的视觉模型源（视觉白名单 5 个均未配置）' });
      } else {
        const order = cands;
        const ac = new AbortController();
        // handled=已有终态（任一候选成功出字 / fatal 已报具体错误），此时不再追加「繁忙」提示
        let handled = false;
        let announcedFallback = false;
        const explicit = !!preferred && preferred !== '__vision_smart__';
        const vStartedAt = Date.now();
        const vBudget = fast ? FAST_BUDGET_MS : FULL_BUDGET_MS;
        try {
          for (let i = 0; i < order.length; i++) {
            if (Date.now() - vStartedAt > vBudget - 3000) break;
            const c = order[i];
            const id = `${c.model}|${c.source}`;
            const remainMs = Math.max(4000, vStartedAt + vBudget - Date.now());
            const r = await tryVisionOnce(c, sys, parts, history, { ...meta, mode, eta: fast ? ETA_SECONDS_FAST : ETA_SECONDS_FULL }, push, ac.signal, remainMs);
            if (r.ok) {
              markModelSuccess(id);
              handled = true;
              break;
            }
            markModelFailure(id, r.why);
            if (r.why === '客户端已断开') break;
            if (explicit && i === 0 && !announcedFallback) {
              announcedFallback = true;
              push({ meta: { fallbackToSmart: true } });
            }
            // 失败 → 换下一个候选重试（此前候选已 push 过 meta，前端按最新 meta 显示）
          }
          if (!closed && !handled) {
            // 全部候选都限流/空流/超时，才是真正的「繁忙」
            push({ error: '视觉模型当前繁忙，请稍后重试或换个模型' });
          }
        } catch (e) {
          push({ error: `视觉解读失败：${e instanceof Error ? e.message : String(e)}` });
        }
      }
      closed = true;
      ctrl.enqueue(enc.encode('data: [DONE]\n\n'));
      ctrl.close();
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
