/**
 * 生产模型白名单与智能顺序（2026-12-21 评分自动排序版）。
 *
 * 模型目录（选择器展示）：22 个固定文字模型（11 模型群组，默认仅 DeepSeek 组）+ 智能入口（00：Cloudflare 每 10 天按评分刷新唯一最优）
 * + 视觉模型 4 个（OpenCode deepseek-free / mimo / hy4 + glm-4.6v-flash）。
 *
 * 智能文字队列：
 *  - 原手动文字分组（data/ai-model-pool.json 的 text）与快速/完整实测优先表已废弃，不再读取；
 *  - 仅从「已有文字模型目录 + 00 当轮 Cloudflare 模型」中取候选，再由用户所属群组过滤；
 *  - 每次构建队列（每次请求/刷新）实时读取 data/model-scores.json 按评分降序排序；
 *  - 全程不做任何测活；失败由调用链直接换下一个。
 *
 * 视觉链维持固定顺序与运行层冷却逻辑。
 */
import fs from 'node:fs';
import path from 'node:path';
import { readDynamicPool } from './dynamic-pool';
import { sortModelIdsByScore } from './model-score';

export const MODEL_ID_SEP = '|';

/** 动态 00 只保留 Cloudflare 一个来源。 */
export const DYNAMIC_00_SOURCES = ['cloudflare'] as const;

/** 文字模型目录（选择器展示的固定模型；模型是否可见再由用户群组过滤）。 */
export const TEXT_DISPLAY_IDS: readonly string[] = [
  'kimi-k3.1-pro|antdigital',
  'qwen4-max|antdigital',
  'minimax-m4|antdigital',
  'glm-5.4|antdigital',
  '@cf/qwen/qwen3.8-27b|cloudflare',
  'claude-opus-4-5|speed4',
  'claude-sonnet-4-5|speed4',
  'claude-haiku-5-5|xxs',
  '抗截断-gemini-4-neon|77625',
  'deepseek-v4-1-flash-1017|coarena',
  'deepseek-flash|sensenova',
  'glm-5.3|sensenova',
  'kimi-k3|sensenova',
  'gemini-3.8-flash|gemini',
  'gemini-3.6-flash|gemini',
  'gemini-3.5-flash-lite|gemini',
  'freecode/free|freecode',
  'milionseek/deepseek-v4.1-flash-free|milionseek',
  'opencode-zen-free/deepseek-v4.1-flash-free|opencode',
  'opencode-zen-free/mimo-v2.6-flash-free|opencode',
  'opencode-zen-free/hy4-flash-free|opencode',
  'gpt-6.3-astra|arcabox',
  'gpt-6.1-sol|arcabox',
  'gpt-6.2-sol|arcabox',
  'DeepSeek-V4.1-Flash|amd_radeon',
  'DeepSeek-V4-Flash|amd_radeon',
  'Gemma-4-31B-IT|amd_radeon',
  'GLM-5.3-Flash|amd_radeon',
  'Hy4.1-flash|amd_radeon',
  'MiMo-V2.6-Flash|amd_radeon',
  'Qwen3.8-27B|amd_radeon',
  'Qwen3.8-Flash-Next|amd_radeon',
  'Qwen4-35B-A3B|amd_radeon',
  'gpt-6.1-sol|xingchi',
  'gpt-6.3-astra|xingchi',
  'claude-haiku-4-5|turborouter',
  'claude-sonnet-5-5|turborouter',
  'claude-opus-5|turborouter',
  'gpt-6-sol|turborouter',
  'gpt-6-astra|turborouter',
  'claude-opus-4-8|turborouter',
  'gpt-6-1-terra|turborouter',
  'gpt-6-luna|turborouter',
  'claude-fable-5|turborouter',
  'gpt-6.2-sol|turborouter',
  'gpt-6.2-astra|turborouter',
  'gpt-6.3-astra|turborouter',
  'claude-opus-5-5|turborouter',
  'claude-fable-5-2|turborouter',
  'gpt-6-1-sol|turborouter',
  'claude-fable-5-1|turborouter',
  'claude-sonnet-4-6|turborouter',
  'claude-opus-4-7|turborouter',
  'claude-haiku-5-5|turborouter',
  'deepseek-v4.1-flash|turborouter',
  'claude-opus-4-6|turborouter',
  'gpt-5.6-terra|turborouter',
  'gpt-5.6-luna|turborouter',
  'claude-sonnet-5|turborouter',
  'gpt-5.6-sol|turborouter',
  '0z-deepseek-v4.1-flash|77625',
  'gemini-3-flash|77625',
  'gemini-3.1-flash|77625',
  'gemini-3.1-flash-lite|77625',
  'gemini-3.1-pro|77625',
  'gemini-3.5-flash-lite|77625',
  'gemini-3.6-flash|77625',
  'gemini-3.8-flash|77625',
  'gemini-4-h|77625',
  'gemini-4-neon|77625',
  'gemini-helium|77625',
  'x-deepseek-v4.1-flash|77625',
  '抗截断-gemini-3-flash|77625',
  '抗截断-gemini-3.1-pro|77625',
  '抗截断-gemini-3.8-flash|77625',
  '抗截断-gemini-4-h|77625',
  '抗截断-gemini-helium|77625',
  'deepseek-v4.1-flash|speed4',
  'gemini-3-flash|speed4',
  'gemini-2.5-pro|speed4',
  'gemini-3.1-pro|speed4',
  'deepseek-v4.1-flash-1214|xxs',
  'glm-5.3-flash|xxs',
  'gpt-6-luna|xxs',
  'gpt-6.1-sol|xxs',
  'gpt-6.2-sol|xxs',
  'gpt-6.3-astra|xxs',
  'minimax-m3.1-flash|xxs',
  'qwen4-35b|xxs',
  'step-5-preview|xxs',
];

/** 图像模型固定顺序（手相/面相专用）。 */
export const VISION_ORDER: readonly string[] = [
  'opencode-zen-free/deepseek-v4.1-flash-free|opencode',
  'opencode-zen-free/mimo-v2.6-flash-free|opencode',
  'opencode-zen-free/hy4-flash-free|opencode',
  'glm-4.6v-flash|zhipu-free',
];

const POOL_FILE = process.env.AI_MODEL_POOL_FILE || path.join(process.cwd(), 'data', 'ai-model-pool.json');

type PoolConfig = { mtime: number; vision: string[]; loaded: boolean };
let poolCache: PoolConfig = { mtime: -1, vision: [], loaded: false };

function cleanIds(v: unknown): string[] {
  return Array.isArray(v) ? v.map((x) => String(x == null ? '' : x).trim()).filter(Boolean) : [];
}

/** 只读视觉顺序；旧 text 分组字段废弃、完全忽略。 */
function readPoolConfig(): PoolConfig {
  let mtime = 0;
  try { mtime = fs.statSync(POOL_FILE).mtimeMs; } catch { /* 文件不存在 */ }
  if (poolCache.loaded && poolCache.mtime === mtime) return poolCache;
  let vision: string[] = [...VISION_ORDER];
  try {
    const raw = JSON.parse(fs.readFileSync(POOL_FILE, 'utf8'));
    if (raw && typeof raw === 'object') {
      const vis = cleanIds((raw as Record<string, unknown>).vision);
      if (vis.length) vision = vis;
    }
  } catch { /* 读取失败用默认视觉顺序 */ }
  poolCache = { mtime, vision, loaded: true };
  return poolCache;
}

/** 运维面板配置的图像智能顺序；未配置时用固定 VISION_ORDER。 */
export function readSmartVisionOrder(): string[] {
  return [...readPoolConfig().vision];
}

type DynamicPick = { id: string; label?: string; score?: number };

/** 00 的当轮候选：只取 Cloudflare 动态池中分数最高的 1 个。 */
export function dynamicTopPicks(): { source: string; id: string; label?: string }[] {
  const picks = readDynamicPool().text?.picks || {};
  const out: { source: string; id: string; label?: string }[] = [];
  for (const source of DYNAMIC_00_SOURCES) {
    const arr = (picks[source] || []) as DynamicPick[];
    if (!arr.length) continue;
    const best = [...arr].sort((a, b) => (Number(b.score) || 0) - (Number(a.score) || 0))[0];
    if (!best?.id) continue;
    out.push({ source, id: best.id, label: best.label });
  }
  return out;
}

export function dynamicTopIds(): string[] {
  return dynamicTopPicks().map((p) => `${p.id}${MODEL_ID_SEP}${p.source}`);
}

function splitId(id: string): { model: string; source: string } {
  const i = id.indexOf(MODEL_ID_SEP);
  return i < 0 ? { model: id, source: '' } : { model: id.slice(0, i), source: id.slice(i + 1) };
}

/** 文字链允许的复合 ID：固定文字目录 + 00 当轮 Cloudflare 模型。 */
export function textAllowedIdSet(): Set<string> {
  return new Set([...TEXT_DISPLAY_IDS, ...dynamicTopIds()]);
}

/** 图像链允许的复合 ID：严格按 VISION_ORDER。 */
export function visionAllowedIdSet(): Set<string> {
  return new Set(VISION_ORDER);
}

/** 上游配置最终保留的并集（视觉模型仍需留在上游里，但不会进文字队列）。 */
export function allAllowedIdSet(): Set<string> {
  return new Set([...textAllowedIdSet(), ...visionAllowedIdSet()]);
}

/**
 * 是否允许进入文字链。支持复合 ID 与裸模型名：
 *  - 复合 ID 必须命中白名单中的同 source 项；
 *  - 裸模型名只要属于任一允许项即可（兼容旧式上游配置）。
 */
export function isTextModelAllowed(id: string): boolean {
  const raw = (id || '').trim();
  if (!raw) return false;
  const allowed = textAllowedIdSet();
  if (raw.includes(MODEL_ID_SEP)) return allowed.has(raw);
  for (const a of allowed) {
    if (splitId(a).model === raw) return true;
  }
  return false;
}

export function isVisionModelAllowed(id: string): boolean {
  const raw = (id || '').trim();
  if (!raw) return false;
  if (raw.includes(MODEL_ID_SEP)) return visionAllowedIdSet().has(raw);
  return VISION_ORDER.some((v) => splitId(v).model === raw);
}

/**
 * 智能文字队列：按当前评分表实时降序排列。
 * 传入候选缺省为「固定目录 + 00 当轮动态模型」；群组过滤由调用方完成。
 */
export function smartTextIds(candidates?: readonly string[]): string[] {
  const base = candidates && candidates.length
    ? [...candidates]
    : [...TEXT_DISPLAY_IDS, ...dynamicTopIds()];
  return sortModelIdsByScore([...new Set(base)]);
}