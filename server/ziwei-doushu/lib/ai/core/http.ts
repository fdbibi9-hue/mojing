/**
 * AI 解读内核 · 上游 HTTP 协议与请求构造（L0 协议层，纯函数为主）
 */
import { ProxyAgent, fetch as proxyFetch } from 'undici';
import { FAST_USER_DIRECTIVE, FULL_USER_DIRECTIVE, FOLLOWUP_USER_DIRECTIVE } from './prompts';
import type { InterpretMode } from './config';

export { proxyFetch };

export type ChatMessage = { role: 'user' | 'assistant' | 'system'; content: string };
export type UpstreamKind = 'openai' | 'google' | 'anthropic';
export type Upstream = {
  tag: string;
  source: string;
  sourceLabel: string;
  baseUrl: string;
  apiKey: string;
  models: string[];
  kind: UpstreamKind;
  useProxy: boolean;
};

export type Attempt = { ok: true; textChars: number } | { ok: false; why: string };

export const AI_PROXY_URL = (process.env.AI_PROXY_URL || '').trim();
export const aiDispatcher = AI_PROXY_URL ? new ProxyAgent(AI_PROXY_URL) : undefined;

export const MODEL_ID_SEP = '|';
export function makeModelId(source: string, model: string): string {
  return `${model}${MODEL_ID_SEP}${source}`;
}
export function parseModelId(id: string): { model: string; source: string } {
  const i = id.indexOf(MODEL_ID_SEP);
  if (i < 0) return { model: id, source: '' };
  return { model: id.slice(0, i), source: id.slice(i + 1) };
}

export function sse(payload: unknown): string {
  return `data: ${JSON.stringify(payload)}\n\n`;
}
export const enc = new TextEncoder();

export function detectKind(baseUrl: string): UpstreamKind {
  return /generativelanguage\.googleapis\.com/i.test(baseUrl) ? 'google' : 'openai';
}

export function mergeSystemForCloudflare(messages: ChatMessage[]): ChatMessage[] {
  const systems = messages.filter((m) => m.role === 'system').map((m) => m.content);
  const rest = messages.filter((m) => m.role !== 'system');
  if (systems.length === 0) return rest;
  return [{ role: 'system', content: systems.join('\n\n') }, ...rest];
}

/**
 * 限流类失败（可自动重试）：429 / 限流 / 渠道忙 / 暂时不可用 / 5xx 网关错 / 空流。
 * 这类都是上游瞬时状态，隔一会儿重试往往就好；
 * 模型不存在、参数错等非限流失败重试无意义，直接报错。
 */

function toAnthropicBody(model: string, messages: ChatMessage[], maxTokens: number) {
  const systemText = messages
    .filter((m) => m.role === 'system')
    .map((m) => m.content)
    .join('\n\n');
  const msgs = messages
    .filter((m) => m.role !== 'system')
    .map((m) => ({ role: m.role === 'assistant' ? 'assistant' : 'user', content: m.content }));
  return { model, max_tokens: maxTokens, stream: true, messages: msgs, ...(systemText ? { system: systemText } : {}) };
}

function toGeminiBody(messages: ChatMessage[], maxTokens: number) {
  const systemText = messages
    .filter((m) => m.role === 'system')
    .map((m) => m.content)
    .join('\n\n');
  const contents = messages
    .filter((m) => m.role !== 'system')
    .map((m) => ({ role: m.role === 'assistant' ? 'model' : 'user', parts: [{ text: m.content }] }));
  return {
    contents,
    ...(systemText ? { systemInstruction: { parts: [{ text: systemText }] } } : {}),
    generationConfig: { maxOutputTokens: maxTokens },
  };
}

export type HttpSpec = {
  url: string;
  headers: Record<string, string>;
  payload: Record<string, unknown>;
  isGoogle: boolean;
  isAnthropic: boolean;
};

export function buildUpstreamHttpSpec(
  up: Upstream,
  model: string,
  messages: ChatMessage[],
  mode: InterpretMode,
  opts?: { withDirective?: boolean; maxTokens?: number },
): HttpSpec {
  const isGoogle = up.kind === 'google';
  const isAnthropic = up.kind === 'anthropic';
  const withDirective = opts?.withDirective !== false;

  const withDir: ChatMessage[] = messages.map((m) => ({ ...m }));
  if (withDirective) {
    const directive = mode === 'followup' ? FOLLOWUP_USER_DIRECTIVE : (mode === 'fast' ? FAST_USER_DIRECTIVE : FULL_USER_DIRECTIVE);
    let found = false;
    for (let i = withDir.length - 1; i >= 0; i--) {
      if (withDir[i].role === 'user') {
        withDir[i] = { role: 'user', content: `${withDir[i].content}${directive}` };
        found = true;
        break;
      }
    }
    if (!found) withDir.push({ role: 'user', content: directive });
  }

  const url = isGoogle
    ? `${up.baseUrl}/models/${encodeURIComponent(model)}:streamGenerateContent?alt=sse`
    : isAnthropic
      ? `${up.baseUrl}/v1/messages`
      : `${up.baseUrl}/chat/completions`;
  const headers: Record<string, string> = isGoogle
    ? { 'Content-Type': 'application/json', 'x-goog-api-key': up.apiKey }
    : isAnthropic
      ? { 'Content-Type': 'application/json', 'x-api-key': up.apiKey, 'anthropic-version': '2023-06-01' }
      : { 'Content-Type': 'application/json', Authorization: `Bearer ${up.apiKey}` };

  const isCloudflare = /api\.cloudflare\.com/i.test(up.baseUrl);
  let requestMessages: ChatMessage[];
  if (isGoogle || isAnthropic) {
    requestMessages = withDir;
  } else if (isCloudflare) {
    requestMessages = mergeSystemForCloudflare(withDir);
  } else {
    const sysAll = withDir.filter((m) => m.role === 'system').map((m) => m.content).filter(Boolean);
    const rest = withDir.filter((m) => m.role !== 'system').map((m) => ({ ...m }));
    const extra = sysAll.slice(1).join('\n\n');
    if (extra && rest.length) {
      let li = -1;
      for (let i = rest.length - 1; i >= 0; i--) if (rest[i].role === 'user') { li = i; break; }
      if (li >= 0) rest[li] = { ...rest[li], content: extra + '\n\n' + rest[li].content };
    }
    requestMessages = [...(sysAll[0] ? [{ role: 'system' as const, content: sysAll[0] }] : []), ...rest];
  }

  const maxTokens = opts?.maxTokens ?? (mode === 'fast' ? 4096 : mode === 'full' ? 8192 : 4096);
  const payload: Record<string, unknown> = isGoogle
    ? toGeminiBody(requestMessages, maxTokens)
    : isAnthropic
      ? toAnthropicBody(model, requestMessages, maxTokens)
      : { model, stream: true, max_tokens: maxTokens, messages: requestMessages };

  return { url, headers, payload, isGoogle, isAnthropic };
}
