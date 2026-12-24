/**
 * 运行层「暂时停用」表（2026-12-21 口径）：
 *
 *  - 用户真实请求中模型失败（超时 / HTTP 错误 / 空流 / 上游错误）后，立即放入暂时停用层；
 *  - 暂时停用层在每天北京时间 09:00 统一清空并按评分重新排队（不测活、不主动探测）；
 *  - 智能队列优先使用启用层；启停状态只来自真实请求结果；
 *  - 进程内存保存即可：服务重启后清空，下一次请求按评分队列重新尝试。
 */
type DisabledEntry = { until: number; reason: string; at: number };

type RuntimeHealthGlobal = typeof globalThis & {
  __mojingRuntimeDisabled?: Map<string, DisabledEntry>;
  __mojingDailyResetTimer?: ReturnType<typeof setTimeout>;
};
const runtimeGlobal = globalThis as RuntimeHealthGlobal;
// Next 各路由可能各自打包一份本模块；把状态挂到 globalThis，同一 Node 进程内所有路由共享同一停用表。
const disabled: Map<string, DisabledEntry> = (runtimeGlobal.__mojingRuntimeDisabled ??= new Map());

const CST_OFFSET_MS = 8 * 60 * 60 * 1000;
const DAILY_RESET_HOUR = 9;

/** 下一次「北京时间 09:00」的时间戳（严格晚于 now）。 */
export function nextDailyResetMs(nowMs = Date.now()): number {
  const cst = new Date(nowMs + CST_OFFSET_MS);
  let reset = Date.UTC(
    cst.getUTCFullYear(),
    cst.getUTCMonth(),
    cst.getUTCDate(),
    DAILY_RESET_HOUR,
    0,
    0,
    0,
  ) - CST_OFFSET_MS;
  if (reset <= nowMs) reset += 24 * 60 * 60 * 1000;
  return reset;
}

function pruneExpired(now = Date.now()): void {
  for (const [id, entry] of disabled) {
    if (entry.until <= now) disabled.delete(id);
  }
}

/** 客户端主动断开不是模型故障，不应停用模型。 */
export function isClientAbortReason(why: string): boolean {
  return /客户端已断开/.test(why || '');
}

export function markModelFailure(id: string, why: string): void {
  const key = (id || '').trim();
  if (!key || isClientAbortReason(why)) return;
  const now = Date.now();
  pruneExpired(now);
  const until = nextDailyResetMs(now);
  disabled.set(key, { until, reason: (why || '').slice(0, 160), at: now });
  const minutes = Math.max(1, Math.round((until - now) / 60000));
  console.warn('[ai-runtime] temporary disabled until 09:00 CST', key, `${minutes}min`, (why || '').slice(0, 120));
}

export function markModelSuccess(id: string): void {
  const key = (id || '').trim();
  if (!key) return;
  disabled.delete(key);
}

export function isModelTemporarilyDisabled(id: string): boolean {
  const key = (id || '').trim();
  if (!key) return false;
  pruneExpired();
  return disabled.has(key);
}

/** 供运维/诊断读取；不包含 key 等敏感信息。 */
export function runtimeDisabledSnapshot(): { id: string; until: string; reason: string; remainSec: number }[] {
  const now = Date.now();
  pruneExpired(now);
  const out: { id: string; until: string; reason: string; remainSec: number }[] = [];
  for (const [id, hit] of disabled) {
    out.push({
      id,
      until: new Date(hit.until).toISOString(),
      reason: hit.reason,
      remainSec: Math.max(0, Math.ceil((hit.until - now) / 1000)),
    });
  }
  return out.sort((a, b) => a.remainSec - b.remainSec);
}

export function clearRuntimeDisabled(): void {
  disabled.clear();
}

/** 把模型列表拆成「启用层」与「暂时停用层」，保持原有评分顺序。 */
export function splitModelLayers(ids: readonly string[]): { enabled: string[]; standby: string[] } {
  pruneExpired();
  const enabled: string[] = [];
  const standby: string[] = [];
  for (const id of ids) {
    if (disabled.has(id)) standby.push(id);
    else enabled.push(id);
  }
  return { enabled, standby };
}

/** 兼容旧调用：新口径每天 09:00 统一重排，不再做“恢复置顶”。 */
export function orderRecoveredTop(ids: readonly string[]): string[] {
  return [...ids];
}

/** 兼容旧接口：不再记录恢复置顶列表。 */
export function recoveredTopSnapshot(): string[] {
  return [];
}

// 本地定时器：每天北京时间 09:00 清空暂时停用层并触发下一轮按评分排队（不发起任何模型请求）。
function armDailyResetTimer(): void {
  const g = runtimeGlobal;
  if (g.__mojingDailyResetTimer) clearTimeout(g.__mojingDailyResetTimer);
  const delay = Math.max(1000, nextDailyResetMs() - Date.now());
  const timer = setTimeout(() => {
    try {
      clearRuntimeDisabled();
      console.log('[ai-runtime] daily 09:00 CST reset: cleared temporary disabled layer and re-ranked by score');
    } finally {
      armDailyResetTimer();
    }
  }, Math.min(delay, 2_147_483_647));
  if (typeof timer.unref === 'function') timer.unref();
  g.__mojingDailyResetTimer = timer;
}
armDailyResetTimer();