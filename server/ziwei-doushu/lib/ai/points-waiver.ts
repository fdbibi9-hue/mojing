/**
 * 付费模型因临时停用（冷却）被换掉时的免扣积分判定（服务端，2026-12-29）。
 *
 * 免扣条件（同时满足）：
 *  1. 本次请求明确带了具体模型（客户端「智能」会在本地按评分点名一个具体模型发给服务端，同样按指定模型处理；
 *     未带模型或 __smart__ / __vision_smart__ 的纯服务端智能队列不适用）；
 *  2. 该模型属于付费群组（不属于免费群组 deepseek、other_cn）；
 *  3. 因为该模型处于临时停用层而没有调用它、改用了其他模型；或者该模型在本次请求中调用失败并因此进入临时停用层，随后换用了其他模型。
 * 并发占用导致的切换不触发免扣。
 *
 * 通过 AsyncLocalStorage 把判定结果传回路由层的积分结算。
 */
import { AsyncLocalStorage } from 'node:async_hooks';
import { modelGroupOf } from './model-group-config';
import { isModelTemporarilyDisabled } from './runtime-health';
import { readConcurrencyConfig } from './model-concurrency';

export type WaiverState = {
  preferredId: string;
  preferredPaid: boolean;
  preferredCooledSkipped: boolean;
  preferredFailedCooled: boolean;
  switchedToOther: boolean;
  usedModels: string[];
};

const als = new AsyncLocalStorage<WaiverState>();
const FREE_GROUPS = new Set(['deepseek', 'other_cn']);
const SMART_IDS = new Set(['', '__smart__', '__vision_smart__']);

export function isExplicitPreferred(preferred: string | undefined): boolean {
  return !SMART_IDS.has((preferred || '').trim());
}

export function isPaidGroupModel(id: string): boolean {
  return !FREE_GROUPS.has(modelGroupOf(id));
}

export function newWaiverState(): WaiverState {
  return { preferredId: '', preferredPaid: false, preferredCooledSkipped: false, preferredFailedCooled: false, switchedToOther: false, usedModels: [] };
}

export function runWithWaiverState<T>(state: WaiverState, fn: () => T): T {
  return als.run(state, fn);
}

/** 在开始生成前登记本次请求指定的模型。 */
export function registerPreferred(preferred: string | undefined): void {
  const st = als.getStore();
  if (!st) return;
  const p = (preferred || '').trim();
  if (!isExplicitPreferred(p)) return;
  st.preferredId = p;
  st.preferredPaid = isPaidGroupModel(p);
}

function matchesPreferred(st: WaiverState, id: string): boolean {
  if (!st.preferredId) return false;
  if (st.preferredId === id) return true;
  if (!st.preferredId.includes('|')) {
    const cut = id.indexOf('|');
    return (cut >= 0 ? id.slice(0, cut) : id) === st.preferredId;
  }
  return false;
}

/** 候选计划发现指定模型处于冷却层并跳过它。 */
export function notePreferredCooledSkip(id: string): void {
  const st = als.getStore();
  if (!st) return;
  if (!st.preferredId) registerPreferred(id);
  if (matchesPreferred(st, id) || !st.preferredId) st.preferredCooledSkipped = true;
  if (!st.preferredPaid) st.preferredPaid = isPaidGroupModel(id);
}

/** 每次真正调用上游前登记所用模型。 */
export function noteModelUsed(id: string): void {
  const st = als.getStore();
  if (!st) return;
  st.usedModels.push(id);
  if (st.preferredId && !matchesPreferred(st, id)) st.switchedToOther = true;
  if (st.preferredCooledSkipped) st.switchedToOther = true;
}

/** 上游调用失败后登记；若失败的是指定模型且它因此进入冷却层，记下。 */
export function noteModelFailed(id: string): void {
  const st = als.getStore();
  if (!st || !st.preferredId) return;
  if (matchesPreferred(st, id) && isModelTemporarilyDisabled(id)) st.preferredFailedCooled = true;
}

/** 本次请求是否免扣积分。 */
export function shouldWaivePoints(st: WaiverState): boolean {
  if (!readConcurrencyConfig().waivePaidOnCooledFallback) return false;
  if (!st.preferredId || !st.preferredPaid) return false;
  if (st.preferredCooledSkipped) return st.switchedToOther;
  return st.preferredFailedCooled && st.switchedToOther;
}
