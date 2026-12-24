/**
 * 文字模型统一评分（智能队列唯一排序依据）。
 *
 * 口径（2026-12-21）：
 *  - 不再使用旧的 ai-model-pool.json 文字分组顺序、快速/完整实测优先表；
 *  - 每次构建队列时实时读取 data/model-scores.json（mtime 热更新，无需重启）；
 *  - 按 score 降序稳定排序，同分保持目录顺序；
 *  - 不探测、不测活；未在评分表里的模型按模型名做保底启发式评分。
 */
import fs from 'node:fs';
import path from 'node:path';

export const DEFAULT_MODEL_SCORES: Record<string, number> = {
  'claude-sonnet-4-5|speed4': 120,
  'claude-opus-4-5|speed4': 119,
  'claude-haiku-5-5|xxs': 115,
  'kimi-k3.1-pro|antdigital': 116,
  'glm-5.4|antdigital': 115,
  'qwen4-max|antdigital': 114,
  'minimax-m4|antdigital': 113,
  'opencode-zen-free/deepseek-v4.1-flash-free|opencode': 111,
  'kimi-k3|sensenova': 110,
  'glm-5.3|sensenova': 109,
  'gemini-3.8-flash|gemini': 108,
  '抗截断-gemini-4-neon|77625': 107,
  'gemini-3.6-flash|gemini': 105,
  'gemini-3.5-flash-lite|gemini': 103,
  'deepseek-flash|sensenova': 102,
  'deepseek-v4-1-flash-1017|coarena': 101,
  'opencode-zen-free/hy4-flash-free|opencode': 100,
  'opencode-zen-free/mimo-v2.6-flash-free|opencode': 99,
  'gpt-6.3-astra|arcabox': 96,
  'gpt-6.2-sol|arcabox': 95,
  'gpt-6.1-sol|arcabox': 94,
  '@cf/qwen/qwen3.8-27b|cloudflare': 88,
};

const SCORES_FILE = process.env.AI_MODEL_SCORES_FILE || path.join(process.cwd(), 'data', 'model-scores.json');

type ScoreCache = { mtime: number; scores: Record<string, number> };
let cache: ScoreCache = { mtime: -1, scores: {} };

function cleanScores(raw: unknown): Record<string, number> {
  const out: Record<string, number> = {};
  if (!raw || typeof raw !== 'object') return out;
  for (const [id, val] of Object.entries(raw as Record<string, unknown>)) {
    const key = String(id || '').trim();
    const n = Number(val);
    if (key && Number.isFinite(n)) out[key] = n;
  }
  return out;
}

function readScoreFile(): Record<string, number> {
  let mtime = 0;
  try { mtime = fs.statSync(SCORES_FILE).mtimeMs; } catch { /* 文件不存在 */ }
  if (cache.mtime === mtime) return cache.scores;
  let scores: Record<string, number> = {};
  try {
    const raw = JSON.parse(fs.readFileSync(SCORES_FILE, 'utf8'));
    const body = raw && typeof raw === 'object' && (raw as Record<string, unknown>).scores;
    scores = cleanScores(body);
  } catch { /* 读取失败回退内置默认值 */ }
  cache = { mtime, scores };
  return scores;
}

/** 未在评分表里的模型（例如 00 动态池换新模型）按名称启发式给分。 */
function heuristicScore(id: string): number {
  const raw = String(id || '').trim();
  const cut = raw.lastIndexOf('|');
  const model = (cut >= 0 ? raw.slice(0, cut) : raw).toLowerCase();
  if (!model) return 70;
  let s = 70;
  const rules: [RegExp, number][] = [
    [/claude.*(opus|sonnet)/, 115],
    [/claude.*haiku/, 105],
    [/claude/, 100],
    [/gpt-6\.3/, 112],
    [/gpt-6\.2/, 110],
    [/gpt-6/, 106],
    [/gpt-5/, 100],
    [/gemini-4|gemini-3\.1-pro|gemini-3-pro/, 105],
    [/gemini-3\.8/, 101],
    [/gemini-3\.6/, 97],
    [/gemini-3\.5-flash-lite|gemini-3\.5/, 88],
    [/gemini/, 90],
    [/deepseek.*v4/, 94],
    [/deepseek/, 88],
    [/qwen.*(max|4)/, 92],
    [/qwen3\.8|qwen3/, 80],
    [/kimi.*k3/, 89],
    [/kimi/, 84],
    [/glm-5/, 90],
    [/glm/, 84],
    [/minimax/, 90],
    [/mimo/, 85],
    [/hy4/, 86],
    [/llama-3\.3-70b|gpt-oss|gemma-4/, 80],
  ];
  for (const [re, v] of rules) if (re.test(model)) { s = v; break; }
  if (/flash|lite|mini|small|nano|micro/.test(model)) s -= 4;
  if (/free$/.test(model)) s += 2;
  return s;
}

/** 单个模型评分；精确复合 ID 优先，其次裸模型名，最后启发式。 */
export function modelScore(id: string): number {
  const raw = String(id || '').trim();
  if (!raw) return 0;
  const fileScores = readScoreFile();
  if (Number.isFinite(fileScores[raw])) return fileScores[raw];
  if (Number.isFinite(DEFAULT_MODEL_SCORES[raw])) return DEFAULT_MODEL_SCORES[raw];
  const cut = raw.lastIndexOf('|');
  const bare = cut >= 0 ? raw.slice(0, cut) : raw;
  if (Number.isFinite(fileScores[bare])) return fileScores[bare];
  if (Number.isFinite(DEFAULT_MODEL_SCORES[bare])) return DEFAULT_MODEL_SCORES[bare];
  return heuristicScore(raw);
}

/** 按评分降序稳定排序（同分保持传入顺序）。 */
export function sortModelIdsByScore(ids: readonly string[]): string[] {
  return ids
    .map((id, i) => ({ id, i, score: modelScore(id) }))
    .sort((a, b) => (b.score - a.score) || (a.i - b.i))
    .map((x) => x.id);
}

/** 当前生效评分表（文件覆盖内置默认值；供运维与调试只读展示）。 */
export function readModelScores(): Record<string, number> {
  return { ...DEFAULT_MODEL_SCORES, ...readScoreFile() };
}