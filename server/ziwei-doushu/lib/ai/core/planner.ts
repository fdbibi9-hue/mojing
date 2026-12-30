/**
 * AI 解读内核 · 候选计划策略（L1 策略层）
 * 零测活、零网络请求：文字智能在群组内全部文字白名单模型中随机；点选置首；视觉模型严格隔离。
 */
import { makeModelId, parseModelId, type Upstream } from './http';
import { resolveUpstreams } from './sources';
import { TEXT_DISPLAY_IDS, isTextModelAllowed, smartTextIds } from '../model-policy';
import { isModelAllowedForGroups } from '../model-access';
import { isModelTemporarilyDisabled, splitModelLayers } from '../runtime-health';
import { readConcurrencyConfig } from '../model-concurrency';
import { notePreferredCooledSkip, isExplicitPreferred } from '../points-waiver';

export type Candidate = { up: Upstream; model: string; id: string };

export function shuffleGeneric<T>(ids: readonly T[]): T[] {
  const out = [...ids];
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    const t = out[i]; out[i] = out[j]; out[j] = t;
  }
  return out;
}

export function shuffleModelIds(ids: readonly string[]): string[] {
  return shuffleGeneric(ids);
}

function layerPoolIds(ids: readonly string[]): string[] {
  if (!ids.length) return [];
  const layers = splitModelLayers(ids);
  const front = shuffleModelIds(layers.enabled);
  const back = layers.enabled.length > 0 ? shuffleModelIds(layers.standby) : [];
  return [...front, ...back];
}

export function planTextCandidates(input: {
  preferred?: string;
  upstreams: Upstream[];
  groups: readonly string[];
  excludeIds?: Iterable<string>;
  allowForGroups?: (id: string, groups: readonly string[]) => boolean;
}): Candidate[] {
  const allow = input.allowForGroups || isModelAllowedForGroups;
  const exclude = new Set(input.excludeIds || []);
  const byId = new Map<string, Candidate>();

  for (const up of input.upstreams) {
    for (const model of up.models) {
      const id = makeModelId(up.source, model);
      if (byId.has(id) || exclude.has(id)) continue;
      if (!isTextModelAllowed(id)) continue;
      if (!allow(id, input.groups)) continue;
      byId.set(id, { up, model, id });
    }
  }

  const list = layerPoolIds([...byId.keys()]).map((id) => byId.get(id)!);
  const preferred = (input.preferred || '').trim();
  if (isExplicitPreferred(preferred)) {
    const p = parseModelId(preferred);
    const match = (c: Candidate) => c.model === p.model && (!p.source || c.up.source === p.source);
    // 指定的模型若处于临时停用（冷却）层：不调用它，从候选中剔除，改用其他可用模型。
    const cooledHit = readConcurrencyConfig().skipCooledManual
      ? [...byId.values()].find((c) => match(c) && isModelTemporarilyDisabled(c.id))
      : undefined;
    if (cooledHit) {
      notePreferredCooledSkip(cooledHit.id);
      const rest = list.filter((c) => c.id !== cooledHit.id);
      const live = rest.filter((c) => !isModelTemporarilyDisabled(c.id));
      // 仍有启用层模型时只用启用层；全部处于冷却时沿用旧规则使用停用层，但绝不回到被指定的冷却模型。
      return live.length ? live : rest;
    }
    const hit = list.find(match);
    if (hit) return [hit, ...list.filter((c) => c.id !== hit.id)];
  }
  return list;
}

export type SmartPlan = { ids: string[]; fixed: string[]; flow: string[]; probeTs: number };

export function buildSmartPlan(): SmartPlan {
  const ups = resolveUpstreams();
  const available = new Set(ups.flatMap((u) => u.models.map((m) => makeModelId(u.source, m))));
  const ordered = [...new Set(smartTextIds())].filter((id) => available.has(id) && isTextModelAllowed(id));
  const ids = layerPoolIds(ordered);
  return { ids, fixed: [...ids], flow: [...ids], probeTs: 0 };
}

export function buildCatalogPlan(): string[] {
  const ups = resolveUpstreams();
  const available = new Set(ups.flatMap((u) => u.models.map((m) => makeModelId(u.source, m))));
  const ordered = smartTextIds(TEXT_DISPLAY_IDS).filter((id) => available.has(id) && isTextModelAllowed(id));
  return layerPoolIds(ordered);
}

export function buildFastPlan(): string[] { return buildSmartPlan().ids; }
export function buildFullPlan(): string[] { return buildSmartPlan().ids; }
export function isImageOnlyModel(id: string): boolean { return !isTextModelAllowed(id); }
