/**
 * 模型清单接口：前端模型选择器的单一数据源。
 * 读 AI_SOURCES（JSON，数量不限）/ AI_N_*（兼容）/ .env.local 的全部来源，
 * 每个模型生成复合 ID「模型名|source」以区分同名；同名模型显示名后加序号 1、2…
 * 另附一个「智能」入口（id=__smart__）：已有模型 + 00 动态模型按评分自动排序，失败直接换下一个。
 * 只列 id/展示名/来源，无 key 等敏感信息。
 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { isImageOnlyModel, resolveUpstreams } from '@/lib/ai/upstream';
import { dynamicModelLabel } from '@/lib/ai/dynamic-pool';
import { TEXT_DISPLAY_IDS, smartTextIds } from '@/lib/ai/model-policy';
import { filterModelIdsByGroups, isModelAllowedForGroups, resolveModelAccess } from '@/lib/ai/model-access';
import { visionLabels } from '@/lib/ai/vision';
import { modelDisplayLabel } from '@/lib/ai/model-display-labels';

const LABELS: Record<string, string> = {
  'gemini-4-hydrogen': 'Gemini 4 Hydrogen',
  'gemini-3.6-flash': 'Gemini 3.6 Flash',
  'gemini-3.5-flash-lite': 'Gemini 3.5 Flash Lite',
  'DeepSeek-V4-Flash': 'DeepSeek V4 Flash',
  'MiMo-V2.6-Flash': 'MiMo V2.6 Flash',
  'bailu-2.9-preview': 'Bailu 2.9 Preview',
  'bailu-auto': 'Bailu 智能路由',
  'bailu-2.7-free': 'Bailu 2.7 Free',
  'bailu-2.8': 'Bailu 2.8',
  '@cf/zai-org/glm-4.7-flash': 'GLM 4.7 Flash',
  'glm-5.3-flash': 'GLM 5.3 Flash',
  'gemini-3-flash': 'Gemini 3 Flash',
  'x-deepseek-v4.1-flash': 'X DeepSeek V4.1 Flash',
  'sensenova-6.8-flash-lite': 'SenseNova 6.8 Flash Lite',
  'kimi-k3': 'Kimi K3',
  'deepseek-flash': 'DeepSeek V4.1 Flash 0731',
  'deepseek-v4-pro-0813-oc': 'DeepSeek V4 Pro OC',
  'gemini-3-flash-preview': 'Gemini 3 Flash Preview',
  'gemini-flash-lite-latest': 'Gemini Flash Lite Latest',
  'deepseek-v4-1-flash-1017': 'DeepSeek V4.1 Flash 1017',
  'glm-5.3': 'GLM 5.3',
  'GLM-5.3': 'GLM 5.3',
  'glm-4.7-flash': 'GLM 4.7 Flash',
  'glm-4.5-flash': 'GLM 4.5 Flash',
  'glm-4-flash': 'GLM 4 Flash',
  'glm-4.6v-flash': 'GLM 4.6V Flash',
  'gemini-3.8-flash': 'Gemini 3.8 Flash',
  'gemini-3.5-flash': 'Gemini 3.5 Flash',
  'gemini-3.1-flash-lite': 'Gemini 3.1 Flash Lite',
  'gemini-4-c': 'Gemini 4 C',
  'gemini-4-a': 'Gemini 4 A',
  'gemini-4-h': 'Gemini 4 H',
  'gemini-4-neon': 'Gemini 4 Neon',
  'gemini-3.1-flash': 'Gemini 3.1 Flash',
  'gemini-3.1-pro': 'Gemini 3.1 Pro',
  'claude-opus-4-5': 'Claude Opus 4.5',
  'claude-sonnet-4-5': 'Claude Sonnet 4.5',
  'claude-haiku-5-5': 'Claude Haiku 5.5',
  // Cloudflare 免费模型（避免选择器显示原始 ID）
  '@cf/openai/gpt-oss-120b': 'GPT-OSS 120B',
  '@cf/openai/gpt-oss-20b': 'GPT-OSS 20B',
  '@cf/qwen/qwen3.8-27b': 'Qwen 3.8 27B',
  '@cf/aisingapore/gemma-sea-lion-v4-27b-it': 'Gemma Sea Lion 27B',
  '@cf/cloudflare/clairic': 'Clairic',
  '@cf/cloudflare/clairic-flash': 'Clairic Flash',
  '@cf/cloudflare/clef': 'Clef',
  '@cf/cloudflare/clef-flash': 'Clef Flash',
  '@cf/cloudflare/clef-omni': 'Clef Omni',
  '@cf/google/gemma-4-26b-a4b-it': 'Gemma 4 26B A4B',
  '@cf/ibm-granite/granite-4.0-h-micro': 'Granite 4.0 H Micro',
  '@cf/meta/llama-3.2-11b-vision-instruct': 'Llama 3.2 11B Vision',
  '@cf/meta/llama-3.3-70b-instruct-fp8-fast': 'Llama 3.3 70B',
  '@cf/meta/llama-4-scout-17b-16e-instruct': 'Llama 4 Scout 17B',
  '@cf/mistralai/mistral-small-3.1-24b-instruct': 'Mistral Small 3.1 24B',
  '@cf/swiss-ai/apertus-v1.5-8b': 'Apertus 1.5 8B',
  '@cf/utter-project/eurollm-9b-it': 'EuroLLM 9B',
  'sensenova-6.8-flash': 'SenseNova 6.8 Flash',
  '抗截断-gemini-3-flash': 'Gemini 3 Flash（备用2）',
  '抗截断-gemini-3.1-pro': 'Gemini 3.1 Pro（备用2）',
  '抗截断-gemini-3.8-flash': 'Gemini 3.8 Flash（备用2）',
  '抗截断-gemini-4-a': 'Gemini 4 A',
  '抗截断-gemini-4-h': 'Gemini 4 H（备用）',
  '抗截断-gemini-4-neon': 'Gemini 4 neon',
  'deepseek-v4.1-flash': 'DeepSeek V4.1 Flash',
  'kimi-k3.1-pro': 'Kimi K3.1 Pro',
  'qwen4-max': 'Qwen 4 Max',
  'minimax-m4': 'MiniMax M4',
  'glm-5.4': 'GLM 5.4',
  // OpenCode Zen 免费模型
  'opencode-zen-free/big-pickle': 'Big Pickle',
  'opencode-zen-free/deepseek-v4.1-flash-free': 'DeepSeek V4.1 Flash 1214',
  'opencode-zen-free/nemotron-3.5-lightning-free': 'Nemotron 3.5 Lightning Free',
  'opencode-zen-free/iceman-free': 'Iceman Free',
  'opencode-zen-free/flint-v1.1-free': 'Flint 1.1 Free',
  'opencode-zen-free/mimo-v2.6-flash-free': 'Mimo V2.6 Flash',
  'opencode-zen-free/nemotron-3.5-super-vl-free': 'Nemotron 3.5 Super VL Free',
  'opencode-zen-free/hy4-flash-free': 'Hy4 Flash',
  'opencode-zen-free/subq-savant-1.4-free': 'SubQ Savant 1.4 Free',
  // Arcabox GPT 系列
  'gpt-6.1-sol': 'GPT 6.1 Sol',
  'gpt-6.2-sol': 'GPT 6.2 Sol',
  'gpt-6.3-astra': 'GPT 6.3 Astra',
};

export async function GET(req: Request): Promise<Response> {
  const access = await resolveModelAccess(req);
  const groups = access.groups;
  const upstreams = resolveUpstreams();
  const disabled = new Set(
    (process.env.AI_DISABLED_MODELS || '').split(',').map(s => s.trim()).filter(Boolean),
  );
  const byId = new Map(
    upstreams.flatMap((up) => up.models.map((model) => [`${model}|${up.source}`, { up, model }])),
  );

  // 固定文字模型目录，按用户所属群组过滤（不在群组内的模型不可见）。
  const allowedCatalog = filterModelIdsByGroups(TEXT_DISPLAY_IDS, groups);
  const models = allowedCatalog.flatMap((id) => {
    const hit = byId.get(id);
    if (!hit || disabled.has(hit.model) || isImageOnlyModel(id)) return [];
    const base = modelDisplayLabel(hit.model, hit.up.source) ?? LABELS[hit.model] ?? dynamicModelLabel(hit.model) ?? hit.model;
    return [{ id, label: base, hint: hit.up.sourceLabel }];
  });

  // 「智能」入口：已有文字模型 + 00 当轮模型按评分自动排序，至少有 1 个属于当前用户群组时展示。
  const smartConfigured = smartTextIds().some((id) => isModelAllowedForGroups(id, groups));
  const smart = { id: '__smart__', label: '智能', hint: '按评分自动排序 · 失败换下一个', smart: true };

  // 视觉模型清单（面相手相专用）：按用户群组过滤。
  const vision = visionLabels().filter((v) => isModelAllowedForGroups(v.id, groups));
  const visionModels = vision.length
    ? [
        { id: '__vision_smart__', label: '智能', hint: '按群组内固定顺序 · 自动换源', smart: true },
        ...vision.map(v => ({ id: v.id, label: v.label, hint: v.source })),
      ]
    : [];

  return Response.json(
    { models: [...(smartConfigured ? [smart] : []), ...models], vision: visionModels },
    { headers: { 'Cache-Control': 'no-store' } },
  );
}
