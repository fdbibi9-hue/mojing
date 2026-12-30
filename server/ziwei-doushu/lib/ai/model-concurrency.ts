/**
 * 单模型并发占用锁（服务端）。
 *
 * 口径（2026-12-29）：
 *  - 以服务端实际调用上游的「模型|来源」为单位，同一模型同时最多 maxConcurrentPerModel 个进行中的请求（默认 1）；
 *  - 占用覆盖整个流式输出（含同一解读内的续写），结束、出错或客户端断开时释放；每个占用带超时兜底，防止锁泄漏；
 *  - 同一解读持有的占用可重入：续写沿用同一模型时沿用自己的占用，不会自己卡住自己；
 *  - 模型被占用时由调用方按现有候选顺序换用下一个空闲模型；全部占用时排队等待其中一个释放，等待有上限；
 *  - 配置 data/model-concurrency.json 按 mtime 热读取，改文件即生效，无需重启；
 *  - 主站为单进程 next-server；状态挂在 globalThis 上，同一进程内各路由打包副本共享。若将来改为多进程，
 *    需要改为跨进程锁（当前部署已确认只有一个 next-server 进程）。
 *  - 全程不测活、不向上游发任何请求。
 */
import fs from 'node:fs';
import path from 'node:path';

export type ConcurrencyConfig = {
  enabled: boolean;
  maxConcurrentPerModel: number;
  waitTimeoutMs: number;
  leaseTtlMs: number;
  /** 指定模型处于临时停用（冷却）层时也不调用它，改用其他模型 */
  skipCooledManual: boolean;
  /** 付费群组的指定模型因冷却被换掉时，本次不扣积分 */
  waivePaidOnCooledFallback: boolean;
};

export const DEFAULT_CONCURRENCY_CONFIG: ConcurrencyConfig = {
  enabled: true,
  maxConcurrentPerModel: 1,
  waitTimeoutMs: 90_000,
  leaseTtlMs: 720_000,
  skipCooledManual: true,
  waivePaidOnCooledFallback: true,
};

const CONFIG_FILE = process.env.AI_MODEL_CONCURRENCY_FILE || path.join(process.cwd(), 'data', 'model-concurrency.json');

type CfgCache = { mtime: number; cfg: ConcurrencyConfig; at: number };
type Holder = { owner: string; expiresAt: number };
type Waiter = { keys: Set<string>; wake: () => void };
type LockState = {
  holders: Map<string, Holder[]>;
  waiters: Set<Waiter>;
  seq: number;
  cfgCache: CfgCache;
};

const g = globalThis as unknown as { __mojingModelConcurrency?: LockState };
function state(): LockState {
  if (!g.__mojingModelConcurrency) {
    g.__mojingModelConcurrency = {
      holders: new Map(),
      waiters: new Set(),
      seq: 0,
      cfgCache: { mtime: -1, cfg: { ...DEFAULT_CONCURRENCY_CONFIG }, at: 0 },
    };
  }
  return g.__mojingModelConcurrency;
}

function clampInt(v: unknown, def: number, min: number, max: number): number {
  const n = Number(v);
  if (!Number.isFinite(n)) return def;
  return Math.min(max, Math.max(min, Math.floor(n)));
}

/** 热读取配置：文件缺失或损坏时使用默认值（开启、并发 1）。 */
export function readConcurrencyConfig(): ConcurrencyConfig {
  const st = state();
  let mtime = 0;
  try { mtime = fs.statSync(CONFIG_FILE).mtimeMs; } catch { /* 文件不存在 */ }
  if (st.cfgCache.mtime === mtime) return st.cfgCache.cfg;
  let cfg: ConcurrencyConfig = { ...DEFAULT_CONCURRENCY_CONFIG };
  try {
    const raw = JSON.parse(fs.readFileSync(CONFIG_FILE, 'utf8')) as Record<string, unknown>;
    if (raw && typeof raw === 'object') {
      if (typeof raw.enabled === 'boolean') cfg.enabled = raw.enabled;
      cfg.maxConcurrentPerModel = clampInt(raw.maxConcurrentPerModel, cfg.maxConcurrentPerModel, 1, 64);
      cfg.waitTimeoutMs = clampInt(raw.waitTimeoutMs, cfg.waitTimeoutMs, 0, 600_000);
      cfg.leaseTtlMs = clampInt(raw.leaseTtlMs, cfg.leaseTtlMs, 60_000, 3_600_000);
      if (typeof raw.skipCooledManual === 'boolean') cfg.skipCooledManual = raw.skipCooledManual;
      if (typeof raw.waivePaidOnCooledFallback === 'boolean') cfg.waivePaidOnCooledFallback = raw.waivePaidOnCooledFallback;
    }
  } catch { /* 损坏时用默认 */ }
  st.cfgCache = { mtime, cfg, at: Date.now() };
  return cfg;
}

function prune(key: string): Holder[] {
  const st = state();
  const list = st.holders.get(key) || [];
  const now = Date.now();
  const live = list.filter((h) => h.expiresAt > now);
  if (live.length !== list.length) {
    if (live.length) st.holders.set(key, live); else st.holders.delete(key);
  }
  return live;
}

function notify(): void {
  const st = state();
  for (const w of [...st.waiters]) w.wake();
}

export class ModelLease {
  readonly owner: string;
  private held = new Set<string>();
  private released = false;

  constructor() {
    const st = state();
    st.seq += 1;
    this.owner = `lease-${process.pid}-${st.seq}-${Math.random().toString(36).slice(2, 8)}`;
  }

  holds(key: string): boolean {
    if (!this.held.has(key)) return false;
    return prune(key).some((h) => h.owner === this.owner);
  }

  /** 立即尝试占用；成功（或已由自己持有、或开关关闭）返回 true，被别人占满返回 false。 */
  tryAcquire(key: string): boolean {
    if (this.released) return false;
    const cfg = readConcurrencyConfig();
    if (!cfg.enabled) return true;
    const st = state();
    const live = prune(key);
    const mine = live.find((h) => h.owner === this.owner);
    if (mine) {
      mine.expiresAt = Date.now() + cfg.leaseTtlMs;
      this.held.add(key);
      return true;
    }
    if (live.length >= cfg.maxConcurrentPerModel) return false;
    live.push({ owner: this.owner, expiresAt: Date.now() + cfg.leaseTtlMs });
    st.holders.set(key, live);
    this.held.add(key);
    return true;
  }

  /** 当前是否被占满（自己持有的不算占用）。 */
  isBusy(key: string): boolean {
    const cfg = readConcurrencyConfig();
    if (!cfg.enabled) return false;
    const live = prune(key);
    if (live.some((h) => h.owner === this.owner)) return false;
    return live.length >= cfg.maxConcurrentPerModel;
  }

  release(key: string): void {
    if (!this.held.has(key)) return;
    this.held.delete(key);
    const st = state();
    const live = prune(key).filter((h) => h.owner !== this.owner);
    if (live.length) st.holders.set(key, live); else st.holders.delete(key);
    notify();
  }

  /** 释放除 keep 以外自己持有的全部占用（换模型续写时释放旧模型）。 */
  releaseOthers(keep: string): void {
    for (const k of [...this.held]) if (k !== keep) this.release(k);
  }

  releaseAll(): void {
    for (const k of [...this.held]) this.release(k);
    this.released = true;
  }

  /**
   * 按顺序取第一个能立即占用的 key；都占满时排队等待，直到其中一个释放或超时/断开。
   * 返回占用到的 key；等待超时或客户端断开返回 null。
   */
  async acquireFromOrder(
    keys: readonly string[],
    opts: { waitMs: number; signal?: AbortSignal; onWait?: () => void },
  ): Promise<string | null> {
    const order = [...new Set(keys.filter(Boolean))];
    if (!order.length) return null;
    const tryNow = (): string | null => {
      for (const k of order) if (this.tryAcquire(k)) return k;
      return null;
    };
    const first = tryNow();
    if (first) return first;
    const cfg = readConcurrencyConfig();
    const waitMs = Math.max(0, Math.min(opts.waitMs, cfg.waitTimeoutMs));
    if (waitMs <= 0 || opts.signal?.aborted) return null;
    opts.onWait?.();
    const deadline = Date.now() + waitMs;
    const st = state();
    while (Date.now() < deadline) {
      if (opts.signal?.aborted || this.released) return null;
      const got = await new Promise<string | null>((resolve) => {
        let settled = false;
        const finish = (v: string | null) => {
          if (settled) return;
          settled = true;
          st.waiters.delete(waiter);
          clearTimeout(timer);
          opts.signal?.removeEventListener('abort', onAbort);
          resolve(v);
        };
        const waiter: Waiter = { keys: new Set(order), wake: () => finish(tryNow()) };
        const onAbort = () => finish(null);
        const timer = setTimeout(() => finish(tryNow()), Math.max(20, Math.min(1000, deadline - Date.now())));
        st.waiters.add(waiter);
        opts.signal?.addEventListener('abort', onAbort, { once: true });
      });
      if (got) return got;
    }
    return null;
  }
}

export function createModelLease(): ModelLease {
  return new ModelLease();
}

/** 仅供本地测试：查看某 key 当前占用数。 */
export function currentHolders(key: string): number {
  return prune(key).length;
}

/** 仅供本地测试：清空全部占用。 */
export function resetConcurrencyStateForTest(): void {
  const st = state();
  st.holders.clear();
  st.cfgCache.mtime = -1;
}
