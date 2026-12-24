/**
 * 动态模型池：由 scripts/refresh-dynamic-00.mjs 每 10 天写入 data/*.json。
 * 文字池（00）仅从 Cloudflare 实测选出唯一 1 个当轮最优模型；
 * 图像链固定使用 model-policy.ts 的 VISION_ORDER，动态视觉池停用。
 * 读取失败一律降级为空池，不影响主链路。
 */
import fs from 'node:fs';
import path from 'node:path';

export type DynamicPick = { id: string; label?: string; score?: number; at?: string };
export type DynamicPool = {
  text?: {
    updatedAt?: string;
    nextRefreshAt?: string;
    picks?: Record<string, DynamicPick[]>;
  };
  vision?: {
    updatedAt?: string;
    nextRefreshAt?: string;
    models?: { id: string; source: string; label?: string; vision?: boolean }[];
  };
};

const TEXT_FILE = process.env.AI_DYNAMIC_POOL_FILE || path.join(process.cwd(), 'data', 'ai-dynamic-pool.json');
const VISION_FILE = process.env.AI_VISION_POOL_FILE || path.join(process.cwd(), 'data', 'ai-vision-pool.json');

let textCache: { mtime: number; data: DynamicPool['text'] } = { mtime: 0, data: undefined };
let visionCache: { mtime: number; data: DynamicPool['vision'] } = { mtime: 0, data: undefined };

function readJson(file: string): unknown {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch {
    return null;
  }
}

function mtime(file: string): number {
  try { return fs.statSync(file).mtimeMs; } catch { return 0; }
}

export function readDynamicPool(): DynamicPool {
  const tm = mtime(TEXT_FILE);
  if (!textCache.data || tm !== textCache.mtime) {
    const raw = readJson(TEXT_FILE) as DynamicPool | null;
    textCache = { mtime: tm, data: raw?.text };
  }
  const vm = mtime(VISION_FILE);
  if (!visionCache.data || vm !== visionCache.mtime) {
    const raw = readJson(VISION_FILE) as DynamicPool | null;
    visionCache = { mtime: vm, data: raw?.vision };
  }
  return { text: textCache.data, vision: visionCache.data };
}

/** 模型展示名：优先用刷新脚本抓到的官方名，其次由 id 推一个可读名。 */
export function dynamicModelLabel(model: string): string | undefined {
  const pool = readDynamicPool();
  for (const picks of Object.values(pool.text?.picks || {})) {
    const hit = picks.find((p) => p.id === model);
    if (hit?.label) return hit.label;
  }
  for (const m of pool.vision?.models || []) {
    if (m.id === model && m.label) return m.label;
  }
  return undefined;
}

/** 文字池里被标记为具备图像理解能力的模型（供 vision.ts 合并进视觉池）。 */
export function dynamicVisionModels(): { id: string; source: string; label?: string }[] {
  return (readDynamicPool().vision?.models || []).filter((m) => m.vision !== false);
}
