/**
 * AI 模型群组配置（运行时读取 data/model-groups.json，运维面板可改，无需重启）。
 * 群组固定 12 类（含阶跃星辰）：ChatGPT / Gemini / Claude / DeepSeek / GLM / 千问 / 混元 / Kimi / Mimo / MiniMax / 其他模型。
 * 模型未显式配置时按模型名做启发式归类，兜底归入「其他模型」（other_cn 不自动授予新用户）。
 * 用户模型群组默认值为 DeepSeek（deepseek）：所有用户与未登录请求默认只使用 DeepSeek 群组。
 */
import fs from 'node:fs';
import path from 'node:path';

export type ModelGroupId = 'chatgpt' | 'gemini' | 'claude' | 'deepseek' | 'glm' | 'qwen' | 'hunyuan' | 'kimi' | 'mimo' | 'minimax' | 'stepfun' | 'other_cn';

export type ModelGroupDef = { id: ModelGroupId; name: string };

export const MODEL_GROUPS: readonly ModelGroupDef[] = [
  { id: 'chatgpt', name: 'ChatGPT' },
  { id: 'gemini', name: 'Gemini' },
  { id: 'claude', name: 'Claude' },
  { id: 'deepseek', name: 'DeepSeek' },
  { id: 'glm', name: 'GLM' },
  { id: 'qwen', name: '千问' },
  { id: 'hunyuan', name: '混元' },
  { id: 'kimi', name: 'Kimi' },
  { id: 'mimo', name: 'Mimo' },
  { id: 'minimax', name: 'MiniMax' },
  { id: 'stepfun', name: '阶跃星辰' },
  { id: 'other_cn', name: '其他模型' },
];

export const DEFAULT_MODEL_GROUP: ModelGroupId = 'deepseek';
export const GROUP_IDS: readonly string[] = MODEL_GROUPS.map((g) => g.id);

const FILE = process.env.AI_MODEL_GROUPS_FILE || path.join(process.cwd(), 'data', 'model-groups.json');

type GroupConfig = {
  groups?: unknown;
  modelGroups?: unknown;
};

let cache: { mtime: number; config: GroupConfig } = { mtime: -1, config: {} };

function readConfig(): GroupConfig {
  let mtime = 0;
  try { mtime = fs.statSync(FILE).mtimeMs; } catch { /* 文件不存在 */ }
  if (cache.mtime === mtime) return cache.config;
  let config: GroupConfig = {};
  try {
    const raw = JSON.parse(fs.readFileSync(FILE, 'utf8'));
    if (raw && typeof raw === 'object') config = raw as GroupConfig;
  } catch { /* 读取失败使用默认归类 */ }
  cache = { mtime, config };
  return config;
}

export function groupName(id: string): string {
  return MODEL_GROUPS.find((g) => g.id === id)?.name || id;
}

export function isValidGroup(id: string): id is ModelGroupId {
  return MODEL_GROUPS.some((g) => g.id === id);
}

export function cleanGroups(input: unknown): ModelGroupId[] {
  const arr = Array.isArray(input) ? input : [];
  const out: ModelGroupId[] = [];
  for (const raw of arr) {
    const id = String(raw || '').trim();
    if (isValidGroup(id) && !out.includes(id)) out.push(id);
  }
  return out;
}

/** 模型名启发式分组（模型 ID 可带 |source，自动去掉）。 */
export function heuristicGroup(modelOrId: string): ModelGroupId {
  const raw = String(modelOrId || '').trim();
  const cut = raw.indexOf('|');
  const model = (cut >= 0 ? raw.slice(0, cut) : raw).toLowerCase();
  if (!model) return 'other_cn';
  if (/(^|[\/_\-])(gpt|gpt-oss|chatgpt)([\/_.\-]|$)/.test(model) || model.startsWith('gpt-') || model.includes('openai/')) return 'chatgpt';
  if (model.includes('gemini') || model.includes('gemma')) return 'gemini';
  if (model.includes('claude')) return 'claude';
  if (model.includes('deepseek')) return 'deepseek';
  if (model.includes('glm') || model.includes('z-ai') || model.includes('zhipu')) return 'glm';
  if (model.includes('qwen') || model.includes('qwq')) return 'qwen';
  if (model.includes('kimi')) return 'kimi';
  if (model.includes('hunyuan') || /(^|[\/_\-])hy[34]([\/_.\-]|$)/.test(model)) return 'hunyuan';
  if (model.includes('minimax')) return 'minimax';
  if (model.includes('mimo')) return 'mimo';
  return 'other_cn';
}

/** 查模型所属群组：显式配置优先（整条复合 ID → 裸模型名），否则启发式。 */
export function modelGroupOf(id: string): ModelGroupId {
  const raw = String(id || '').trim();
  if (!raw) return DEFAULT_MODEL_GROUP;
  const { modelGroups } = readConfig();
  const map = modelGroups && typeof modelGroups === 'object' ? (modelGroups as Record<string, unknown>) : {};
  const exact = String(map[raw] || '').trim();
  if (isValidGroup(exact)) return exact;
  const cut = raw.indexOf('|');
  const bare = cut >= 0 ? raw.slice(0, cut) : raw;
  const byModel = String(map[bare] || '').trim();
  if (isValidGroup(byModel)) return byModel;
  return heuristicGroup(raw);
}

export function readModelGroupConfig(): {
  groups: ModelGroupDef[];
  modelGroups: Record<string, ModelGroupId>;
} {
  const { modelGroups } = readConfig();
  const out: Record<string, ModelGroupId> = {};
  if (modelGroups && typeof modelGroups === 'object') {
    for (const [k, v] of Object.entries(modelGroups as Record<string, unknown>)) {
      const id = String(v || '').trim();
      if (k && isValidGroup(id)) out[k] = id;
    }
  }
  return { groups: [...MODEL_GROUPS], modelGroups: out };
}
