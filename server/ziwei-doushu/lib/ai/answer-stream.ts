/** 兼容薄壳：旧调用方传入现成 messages 时复用 core/runner + core/planner。新代码请用 core/pipeline。 */
import { errorSseStream, resolveUpstreams, DISABLED_MODELS } from './core/sources';
import { executeCandidateQueue, sseStreamResponse } from './core/runner';
import { planTextCandidates } from './core/planner';
import type { ChatMessage } from './core/http';
import { registerPreferred } from './points-waiver';

export function createAnswerStream(
  preferred: string, messages: ChatMessage[], metaExtra: Record<string, unknown> = {},
  mode: 'fast' | 'full' = 'full', groups: readonly string[] = ['deepseek'],
): Response {
  const upstreams = resolveUpstreams();
  if (DISABLED_MODELS.size) {
    for (const up of upstreams) up.models = up.models.filter((m) => !DISABLED_MODELS.has(m));
  }
  if (upstreams.length === 0) return errorSseStream('');
  registerPreferred(preferred);
  const candidates = planTextCandidates({ preferred, upstreams, groups });
  if (candidates.length === 0) return errorSseStream('当前模型不在你所属的模型群组中，或群组内没有可用模型。');
  const fromPreferred = preferred && preferred !== '__smart__' ? preferred : undefined;
  return sseStreamResponse(async (sink, signal) => {
    await executeCandidateQueue({ candidates, messages, mode, sink, signal, extraMeta: metaExtra, fromPreferred });
  });
}
