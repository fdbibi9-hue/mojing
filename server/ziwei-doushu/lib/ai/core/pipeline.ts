/**
 * AI 解读内核 · 统一解读流水线（L3 应用编排层）
 * 所有文字解读 API 共用唯一入口：
 * - 快速模式：只带基础盘面事实 + 本次问题（绝不调用 loadFullContext、不带历史/资料）；
 * - 完整模式：基础盘面 + 惰性加载本门资料 + 完整对话；
 * - 群组内随机候选（点选置首）与统一预算执行。
 */
import { AI_ARCHITECTURE_VERSION, budgetProfile, type InterpretMode } from './config';
import { FAST_MODE_NOTE } from './prompts';
import type { ChatMessage } from './http';
import { DISABLED_MODELS, errorSseStream, resolveUpstreams } from './sources';
import { planTextCandidates } from './planner';
import { executeCandidateQueue, sseStreamResponse } from './runner';
import { etaRangeText } from '../eta-format';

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
  defaultFastQuestion?: string;
  defaultFullQuestion?: string;
  loadFullContext?: () => Promise<FullContextResult>;
  datasetLoadingMessage?: string;
  metaExtra?: Record<string, unknown>;
  failureText?: string;
  emptyText?: string;
};

export function runTextInterpretation(opts: TextInterpretationOptions): Response {
  const mode: InterpretMode = opts.mode === 'fast' ? 'fast' : 'full';
  const fast = mode === 'fast';
  const profile = budgetProfile(mode);

  const upstreams = resolveUpstreams();
  if (DISABLED_MODELS.size) {
    for (const up of upstreams) up.models = up.models.filter((m) => !DISABLED_MODELS.has(m));
  }
  const preferred = (opts.preferred || '').trim();
  const candidates = planTextCandidates({ preferred, upstreams, groups: opts.groups });
  if (candidates.length === 0) {
    return errorSseStream(opts.emptyText || '当前模型不在你所属的模型群组中，或群组内没有可用模型。');
  }

  const selectedPref = preferred && preferred !== '__smart__' ? preferred : undefined;
  const factsBlocks = (opts.factsBlocks || []).map((x) => String(x || '').trim()).filter(Boolean);
  const history = opts.history || [];

  return sseStreamResponse(async (sink, signal) => {
    sink.meta({ ...(opts.metaExtra || {}), mode, eta: profile.etaSeconds, etaHint: etaRangeText(mode, 0), architecture: AI_ARCHITECTURE_VERSION });

    let fullBlocks: string[] = [];
    let loadedMeta: Record<string, unknown> = {};

    if (!fast && opts.loadFullContext) {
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

    const sysContent = fast
      ? `${opts.systemPrompt}\n\n${FAST_MODE_NOTE}`
      : (opts.fullSystemSuffix ? `${opts.systemPrompt}\n\n${opts.fullSystemSuffix}` : opts.systemPrompt);
    const systemMessages: ChatMessage[] = [sysContent, ...factsBlocks, ...(fast ? [] : fullBlocks)]
      .filter(Boolean)
      .map((content) => ({ role: 'system' as const, content }));

    let userMessages: ChatMessage[];
    if (fast) {
      const lastUserQ = [...history].reverse().find((m) => m.role === 'user')?.content || '';
      const q = (opts.question || '').trim() || lastUserQ.trim() || opts.defaultFastQuestion || '请做基础盘面要点解读';
      userMessages = [{ role: 'user', content: q }];
    } else {
      userMessages = history.map((m) => ({ ...m }));
      const q = (opts.question || '').trim();
      const lastUser = [...userMessages].reverse().find((m) => m.role === 'user')?.content?.trim() || '';
      if (q && lastUser !== q) userMessages.push({ role: 'user', content: q });
      if (userMessages.length === 0) userMessages.push({ role: 'user', content: opts.defaultFullQuestion || '请对这份盘面做一次完整解读' });
    }

    await executeCandidateQueue({
      candidates, messages: [...systemMessages, ...userMessages], mode, sink, signal,
      extraMeta: { ...(opts.metaExtra || {}), ...loadedMeta },
      failureText: opts.failureText,
      fromPreferred: selectedPref,
    });
  });
}
