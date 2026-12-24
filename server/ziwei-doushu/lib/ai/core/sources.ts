/**
 * AI 解读内核 · 上游来源配置解析与通用工具（L0 层，纯内存读取，零网络请求）
 */
import { readList } from './config';
import { detectKind, enc, sse, MODEL_ID_SEP, type ChatMessage, type Upstream, type UpstreamKind } from './http';
import { allAllowedIdSet, dynamicTopPicks } from '../model-policy';

type SourceCfg = {
  id?: string; label?: string; base?: string; key?: string;
  models?: string[]; kind?: UpstreamKind;
};

/** AI_SOURCES：一行 JSON 配置全部来源（数量不限）。
 *  形如 [{"id":"cloudflare","label":"Cloudflare","base":"https://...","key":"...","models":["@cf/..."]}]
 *  与旧 AI_N_* 同时生效；AI_SOURCES 在前，决定兜底优先级。 */
function readSourcesJson(): Upstream[] {
  const raw = (process.env.AI_SOURCES || '').trim();
  if (!raw) return [];
  let arr: SourceCfg[];
  try {
    arr = JSON.parse(raw);
  } catch {
    return [];
  }
  if (!Array.isArray(arr)) return [];
  // 2026-12-02 全量合并：所有来源的全部模型都进文字链；
  // 视觉能力模型同时进 lib/ai/vision.ts 视觉池（面相手相），两边共用。
  return arr.flatMap((s, i) => {
    const baseUrl = String(s.base || '').trim();
    const apiKey = String(s.key || '').trim();
    const models = (s.models || []).map((m) => String(m).trim()).filter(Boolean);
    if (!baseUrl || !apiKey || models.length === 0) return [];
    const source = String(s.id || `src${i + 1}`).trim();
    return [{
      tag: source,
      source,
      sourceLabel: String(s.label || source).trim(),
      baseUrl,
      apiKey,
      models,
      kind: s.kind === 'google' || s.kind === 'openai' ? s.kind : detectKind(baseUrl),
      useProxy: /generativelanguage\.googleapis\.com/i.test(baseUrl),
    }];
  });
}

export function resolveUpstreams(): Upstream[] {
  const list: Upstream[] = readSourcesJson();

  const singleBase = (process.env.AI_BASE_URL || '').trim();
  const singleKey = (process.env.AI_API_KEY || '').trim();
  const singleModels = readList(process.env.AI_MODEL_ORDER).length
    ? readList(process.env.AI_MODEL_ORDER)
    : readList(process.env.AI_MODEL);
  if (singleBase && singleKey && singleModels.length) {
    list.push({
      tag: 'AI_BASE_URL', source: 'AI_BASE_URL', sourceLabel: '自定义',
      baseUrl: singleBase, apiKey: singleKey, models: singleModels, kind: detectKind(singleBase),
      useProxy: /generativelanguage\.googleapis\.com/i.test(singleBase),
    });
  }

  for (let i = 1; i <= 9; i++) {
    const baseUrl = (process.env[`AI_${i}_BASE_URL`] || '').trim();
    const apiKey = (process.env[`AI_${i}_KEY`] || '').trim();
    const models = readList(process.env[`AI_${i}_MODELS`]);
    if (!baseUrl || !apiKey || models.length === 0) continue;
    list.push({
      tag: `AI_${i}`, source: `AI_${i}`, sourceLabel: `上游${i}`,
      baseUrl, apiKey, models, kind: detectKind(baseUrl),
      useProxy: /generativelanguage\.googleapis\.com/i.test(baseUrl),
    });
  }

  // 去重：同一个 source id 只保留第一条（AI_SOURCES 优先）
  const seen = new Set<string>();
  const result = list.filter((u) => (seen.has(u.source) ? false : (seen.add(u.source), true)));

  // 定时刷新脚本写入的动态模型：只追加当轮 00 的第一名，不覆盖 env 里的人工清单。
  // 读取失败时 readDynamicPool 返回空，主链路不受影响。
  try {
    const topBySource = new Map(dynamicTopPicks().map((p) => [p.source, p.id]));
    for (const u of result) {
      const top = topBySource.get(u.source);
      if (top && !u.models.includes(top)) u.models.push(top);
    }
  } catch { /* 动态池不可用时静默降级 */ }

  // 2026-12-05 用户口径：没点名的模型全部删掉。
  // 上游对象仍保留视觉 5 个（vision.ts 要用），但文字链只走白名单。
  const allowed = allAllowedIdSet();
  for (const u of result) {
    u.models = u.models.filter((m) => allowed.has(`${m}${MODEL_ID_SEP}${u.source}`));
  }
  return result.filter((u) => u.models.length > 0);
}
export const DISABLED_MODELS = new Set(readList(process.env.AI_DISABLED_MODELS));

export function errorSseStream(text: string): Response {
  const stream = new ReadableStream<Uint8Array>({
    start(controller) {
      controller.enqueue(enc.encode(sse({ delta: { text } })));
      controller.enqueue(enc.encode('data: [DONE]\n\n'));
      controller.close();
    },
  });
  return new Response(stream, {
    status: 200,
    headers: {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-store',
      'X-Accel-Buffering': 'no',
    },
  });
}

/** 纯文本入口闸门：只留 user/assistant 的文本内容，多模态片段全部丢弃。 */

export function sanitizeMessages(raw: any[]): ChatMessage[] {
  const out: ChatMessage[] = [];
  for (const m of raw) {
    const role = m?.role;
    if (role !== 'user' && role !== 'assistant') continue;
    let text = '';
    if (typeof m.content === 'string') {
      text = m.content;
    } else if (Array.isArray(m.content)) {
      text = (m.content as any[])
        .filter((p: any) => p?.type === 'text' || p?.type === 'input_text')
        .map((p: any) => p.text)
        .join('\n');
    }
    if (text.trim()) out.push({ role, content: text });
  }
  return out;
}

/**
 * 点选模型的同一模型限流重试：每次重试都用完整 messages（全套资料）重新调用，
 * 间隔按 RETRY_DELAYS 拉开，避免一分钟内连发撞满中转限额。
 * 返回最终 Attempt 与实际重试次数；每次尝试前通过 onRetry 通知前端。
 */
