/**
 * AI 解读内核 · 统一解读流水线（L3 应用编排层）
 * 所有文字解读 API 共用唯一入口：
 * - 快速模式：基础盘面事实 + 本次问题（不加载全量资料），不少于 1000 字（不足自动续写）；
 * - 完整模式：基础盘面 + 惰性加载本门全量资料 + 对话上下文，不少于 5000 字（不足自动续写）；
 * - 追问模式（followUp）：基础盘面事实 + 多轮对话历史（含首解全文），聚焦问题自然作答，不重复拉全量资料；
 * - 群组内随机候选（点选置首）与统一预算执行。
 */
import { AI_ARCHITECTURE_VERSION, budgetProfile, type InterpretMode } from './config';
import { FAST_MODE_NOTE, FULL_MODE_NOTE, FOLLOWUP_MODE_NOTE, buildContinueInstruction } from './prompts';
import type { ChatMessage } from './http';
import { DISABLED_MODELS, errorSseStream, resolveUpstreams } from './sources';
import { planTextCandidates } from './planner';
import { executeCandidateQueue, sseStreamResponse } from './runner';
import { etaRangeText } from '../eta-format';
import { registerPreferred } from '../points-waiver';

export type FullContextResult = { blocks?: string[]; meta?: Record<string, unknown> };

export type TextInterpretationOptions = {
  mode: InterpretMode;
  groups: readonly string[];
  preferred?: string;
  systemPrompt: string;
  fullSystemSuffix?: string;
  factsBlocks: string[];
  question?: string;
  history?: ChatMessage[];
  followUp?: boolean;
  defaultFastQuestion?: string;
  defaultFullQuestion?: string;
  loadFullContext?: () => Promise<FullContextResult>;
  datasetLoadingMessage?: string;
  metaExtra?: Record<string, unknown>;
  failureText?: string;
  emptyText?: string;
};

/** 合并相邻同角色消息，确保 user/assistant 严格交替（兼容 Anthropic 及严格对话端点） */
function coalesceRoles(list: ChatMessage[]): ChatMessage[] {
  const out: ChatMessage[] = [];
  for (const m of list) {
    if (m.role !== 'user' && m.role !== 'assistant') continue;
    const content = String(m.content || '').trim();
    if (!content) continue;
    const last = out[out.length - 1];
    if (last && last.role === m.role) {
      out[out.length - 1] = { role: last.role, content: `${last.content}\n\n${content}` };
    } else {
      out.push({ role: m.role, content });
    }
  }
  return out;
}

/** 追问上下文裁剪：保留最近对话，超长单条首尾保留，整体上下文有上限防爆 token */
function trimFollowUpHistory(history: ChatMessage[]): ChatMessage[] {
  const cleaned = coalesceRoles(history.map((m) => ({
    role: m.role,
    content: m.content.length > 30000 ? `${m.content.slice(0, 21000)}\n……（中段已省略）……\n${m.content.slice(-8000)}` : m.content,
  })));
  let list = cleaned.slice(-24);
  while (list.length > 4 && list.reduce((acc, m) => acc + m.content.length, 0) > 120000) {
    list = list.slice(2);
  }
  return coalesceRoles(list);
}

export function runTextInterpretation(opts: TextInterpretationOptions): Response {
  const isFollowUp = opts.followUp === true;
  const mode: InterpretMode = isFollowUp ? 'followup' : (opts.mode === 'fast' ? 'fast' : 'full');
  const fast = mode === 'fast';
  const profile = budgetProfile(mode);

  const upstreams = resolveUpstreams();
  if (DISABLED_MODELS.size) {
    for (const up of upstreams) up.models = up.models.filter((m) => !DISABLED_MODELS.has(m));
  }
  registerPreferred(opts.preferred);
  const preferred = (opts.preferred || '').trim();
  const candidates = planTextCandidates({ preferred, upstreams, groups: opts.groups });
  if (candidates.length === 0) {
    return errorSseStream(opts.emptyText || '当前模型不在你所属的模型群组中，或群组内没有可用模型。');
  }

  const selectedPref = preferred && preferred !== '__smart__' ? preferred : undefined;
  const factsBlocks = (opts.factsBlocks || []).map((x) => String(x || '').trim()).filter(Boolean);
  const history = (opts.history || []).filter((m) => m.role === 'user' || m.role === 'assistant');

  return sseStreamResponse(async (sink, signal) => {
    sink.meta({
      ...(opts.metaExtra || {}),
      mode,
      eta: profile.etaSeconds,
      etaHint: etaRangeText(mode, 0),
      targetChars: profile.minChars,
      architecture: AI_ARCHITECTURE_VERSION,
    });

    let fullBlocks: string[] = [];
    let loadedMeta: Record<string, unknown> = {};

    if (!fast && !isFollowUp && opts.loadFullContext) {
      sink.meta({ phase: 'dataset', loading: true, message: opts.datasetLoadingMessage || '正在加载数据参考与本地资料…' });
      try {
        const r = await opts.loadFullContext();
        if (signal.aborted || sink.isClosed()) return;
        fullBlocks = (r.blocks || []).map((b) => String(b || '').trim()).filter(Boolean);
        loadedMeta = r.meta || {};
      } catch (e) {
        console.warn('[ai-pipeline] full context load failed, continue with facts only:', e instanceof Error ? e.message : String(e));
        fullBlocks = [];
      }
      if (signal.aborted || sink.isClosed()) return;
      sink.meta({ phase: 'dataset', loading: false });
    }

    const sysContent = isFollowUp
      ? `${opts.systemPrompt}\n\n${FOLLOWUP_MODE_NOTE}`
      : (fast
        ? `${opts.systemPrompt}\n\n${FAST_MODE_NOTE}`
        : `${opts.systemPrompt}\n\n${opts.fullSystemSuffix || FULL_MODE_NOTE}`);

    const systemMessages: ChatMessage[] = [sysContent, ...factsBlocks, ...((fast || isFollowUp) ? [] : fullBlocks)]
      .filter(Boolean)
      .map((content) => ({ role: 'system' as const, content }));

    let userMessages: ChatMessage[];
    if (isFollowUp) {
      userMessages = trimFollowUpHistory(history);
      const last = userMessages[userMessages.length - 1];
      if (!last || last.role !== 'user') {
        const lastUserQ = [...userMessages].reverse().find((m) => m.role === 'user')?.content || '';
        const q = (opts.question || '').trim() || '请结合上文继续回答我的问题';
        // 若历史末尾是 assistant，补一条追问 user；避免重复追加相同问题
        if (!lastUserQ || q !== lastUserQ || !last) userMessages.push({ role: 'user', content: q });
      }
      if (userMessages.length === 0) {
        userMessages = [{ role: 'user', content: (opts.question || '').trim() || '请结合这份盘面继续补充分析' }];
      }
      userMessages = coalesceRoles(userMessages);
      if (userMessages[0].role === 'assistant') userMessages = userMessages.slice(1);
    } else if (fast) {
      const lastUserQ = [...history].reverse().find((m) => m.role === 'user')?.content || '';
      const q = (opts.question || '').trim() || lastUserQ.trim() || opts.defaultFastQuestion || '请做基础盘面要点解读';
      userMessages = [{ role: 'user', content: q }];
    } else {
      userMessages = coalesceRoles(history.map((m) => ({ ...m })));
      const q = (opts.question || '').trim();
      const lastUser = [...userMessages].reverse().find((m) => m.role === 'user')?.content?.trim() || '';
      if (q && lastUser !== q) userMessages.push({ role: 'user', content: q });
      if (userMessages.length === 0) userMessages.push({ role: 'user', content: opts.defaultFullQuestion || '请对这份盘面做一次完整解读' });
      userMessages = coalesceRoles(userMessages);
      if (userMessages.length && userMessages[0].role === 'assistant') userMessages = userMessages.slice(1);
    }

    const continueKind: 'fast' | 'full' = fast ? 'fast' : 'full';
    await executeCandidateQueue({
      candidates,
      messages: [...systemMessages, ...userMessages],
      mode,
      sink,
      signal,
      extraMeta: { ...(opts.metaExtra || {}), ...loadedMeta, targetChars: profile.minChars },
      failureText: opts.failureText,
      fromPreferred: selectedPref,
      minChars: profile.minChars,
      maxContinueRounds: profile.maxContinueRounds,
      buildContinuation: (isFollowUp || profile.minChars <= 0)
        ? undefined
        : (accumulated, currentChars, round) => [
            ...systemMessages,
            ...coalesceRoles([
              ...userMessages,
              { role: 'assistant' as const, content: accumulated },
              { role: 'user' as const, content: buildContinueInstruction(continueKind, currentChars, profile.minChars, round) },
            ]),
          ],
    });
  });
}
