'use client';

/**
 * 积分扣费客户端：
 * - 联网：直接走认证服务，服务端按当前设置计价（紫微基础价上浮 30%、合盘基础价上浮 95%、邮箱验证 9 折）。
 * - 离线：先扣本地缓存余额，并把 requestId / mode / system 排进队列；
 *   恢复联网后由 AuthProvider 自动补扣，服务端用同一个 requestId 幂等。
 * - 本地排盘 / 本地解读 / AI 快速 / AI 完整共用同一套入口。
 */
import {
  AuthError,
  consumePoints,
  formatPoints,
  getAccessToken,
  getCachedUser,
  me,
  rewards,
  saveUser,
  type ChargeMode,
  type ChargeSystem,
  type RewardPricing,
  type RewardsSummary,
} from './auth';

export const REWARDS_CACHE_KEY = 'zwRewardsSummary';
export const PENDING_PREFIX = 'zwPendingCharges:';

const BASE_DEFAULT: RewardPricing = { chart: 5, local: 1, quick: 10, full: 30 };
const SUMMARY_DEFAULT: RewardsSummary = {
  balance: 0,
  todayCheckedIn: false,
  pricing: BASE_DEFAULT,
  ziweiPricing: { chart: 6.5, local: 1.3, quick: 13, full: 39 },
  hemingPricing: { chart: 9.75, local: 1.95, quick: 19.5, full: 58.5 },
  basePricing: BASE_DEFAULT,
  discountRate: 0.9,
  ziweiSurcharge: 1.3,
  hemingSurcharge: 1.95,
  emailVerified: false,
  checkinPoints: 50,
  referralBonus: 100,
};

function canStore(): boolean {
  return typeof window !== 'undefined';
}

function readJson<T>(key: string): T | null {
  try {
    const raw = canStore() ? localStorage.getItem(key) : '';
    return raw ? (JSON.parse(raw) as T) : null;
  } catch {
    return null;
  }
}

function writeJson(key: string, value: unknown): void {
  try {
    if (canStore()) localStorage.setItem(key, JSON.stringify(value));
  } catch {
    /* 配额或隐私模式忽略 */
  }
}

export function round2(n: number): number {
  return Math.round((Number(n) + Number.EPSILON) * 100) / 100;
}

export function cacheRewardsSummary(summary: RewardsSummary): void {
  writeJson(REWARDS_CACHE_KEY, summary);
  try {
    if (canStore()) window.dispatchEvent(new CustomEvent('zw:rewards-updated', { detail: summary }));
  } catch { /* ignore */ }
}

export function getCachedRewardsSummary(): RewardsSummary | null {
  const cached = readJson<RewardsSummary>(REWARDS_CACHE_KEY);
  if (!cached) return null;
  return {
    ...SUMMARY_DEFAULT,
    ...cached,
    pricing: { ...BASE_DEFAULT, ...(cached.pricing || {}) },
    ziweiPricing: { ...SUMMARY_DEFAULT.ziweiPricing, ...(cached.ziweiPricing || {}) },
    hemingPricing: { ...SUMMARY_DEFAULT.hemingPricing, ...(cached.hemingPricing || {}) },
    basePricing: { ...BASE_DEFAULT, ...(cached.basePricing || {}) },
  };
}

/** 离线时也尽量与线上一致；没有缓存就按默认价 + 本地用户邮箱验证状态估算。 */
export function offlinePrice(mode: ChargeMode, system: ChargeSystem = 'standard'): number {
  const cached = getCachedRewardsSummary();
  const user = getCachedUser();
  const verified = !!user?.emailVerifiedAt;
  const discount = verified ? Number(cached?.discountRate ?? SUMMARY_DEFAULT.discountRate) : 1;
  const surcharge = system === 'ziwei'
    ? Number(cached?.ziweiSurcharge ?? SUMMARY_DEFAULT.ziweiSurcharge)
    : system === 'heming'
      ? Number(cached?.hemingSurcharge ?? SUMMARY_DEFAULT.hemingSurcharge)
      : 1;
  // basePricing 是未打折、未加紫微的原始价；pricing/ziweiPricing 是服务端已算好的有效价。
  const table = cached?.basePricing ?? BASE_DEFAULT;
  const base = Number(table?.[mode] ?? BASE_DEFAULT[mode]);
  return round2(base * surcharge * discount);
}

export function currentModePrice(mode: ChargeMode, system: ChargeSystem = 'standard'): number {
  const cached = getCachedRewardsSummary();
  const table = system === 'ziwei' && cached?.ziweiPricing
    ? cached.ziweiPricing
    : system === 'heming' && cached?.hemingPricing
      ? cached.hemingPricing
      : cached?.pricing;
  return round2(Number(table?.[mode] ?? BASE_DEFAULT[mode]));
}

function userId(): number | null {
  return getCachedUser()?.id ?? null;
}

function queueKey(): string | null {
  const id = userId();
  return id ? `${PENDING_PREFIX}${id}` : null;
}

export type PendingCharge = {
  requestId: string;
  mode: ChargeMode;
  system: ChargeSystem;
  localCost: number;
  createdAt: number;
};

export function pendingCharges(): PendingCharge[] {
  const key = queueKey();
  return key ? readJson<PendingCharge[]>(key) || [] : [];
}

function saveQueue(list: PendingCharge[]): void {
  const key = queueKey();
  if (!key) return;
  if (list.length) writeJson(key, list);
  else {
    try {
      if (canStore()) localStorage.removeItem(key);
    } catch { /* ignore */ }
  }
}

function newRequestId(): string {
  try {
    if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') return crypto.randomUUID();
  } catch { /* ignore */ }
  return `zw-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
}

function updateLocalBalance(next: number): void {
  const user = getCachedUser();
  if (!user) return;
  const updated = { ...user, points: round2(next) };
  saveUser(updated);
  try {
    if (canStore()) window.dispatchEvent(new CustomEvent('zw:points-updated', { detail: { user: updated } }));
  } catch { /* ignore */ }
}

function toast(message: string, kind: 'error' | 'success' | 'info' = 'info'): void {
  try {
    if (canStore()) window.dispatchEvent(new CustomEvent('zw:toast', { detail: { message, kind } }));
  } catch { /* ignore */ }
}

export type ChargeResult = {
  ok: boolean;
  offline: boolean;
  cost: number;
  balance: number;
  message?: string;
};

/**
 * 扣一次积分。调用方在真正开始排盘 / 本地解读 / AI 请求前 await。
 * 余额不足返回 ok=false，并已弹出提示。
 */
export async function chargePoints(
  mode: ChargeMode,
  system: ChargeSystem = 'standard',
): Promise<ChargeResult> {
  const user = getCachedUser();
  if (!user) {
    toast('请先登录后再使用。', 'error');
    return { ok: false, offline: false, cost: 0, balance: 0, message: 'login_required' };
  }

  const offline = typeof navigator !== 'undefined' && navigator.onLine === false;
  const requestId = newRequestId();

  if (offline) {
    const cost = offlinePrice(mode, system);
    const balance = Number(user.points || 0);
    if (balance < cost) {
      toast(`积分不足：本次需要 ${formatPoints(cost)} 分，当前 ${formatPoints(balance)} 分。`, 'error');
      return { ok: false, offline: true, cost, balance, message: 'insufficient_points' };
    }
    const next = round2(balance - cost);
    updateLocalBalance(next);
    const list = pendingCharges();
    list.push({ requestId, mode, system, localCost: cost, createdAt: Date.now() });
    saveQueue(list);
    toast(`离线已扣 ${formatPoints(cost)} 分，联网后自动同步。`, 'info');
    return { ok: true, offline: true, cost, balance: next };
  }

  // 联网：先确保有 token；没有 token 视为未登录。
  if (!getAccessToken()) {
    toast('登录已失效，请重新登录。', 'error');
    return { ok: false, offline: false, cost: 0, balance: 0, message: 'login_required' };
  }

  try {
    const r = await consumePoints(mode, requestId, system);
    updateLocalBalance(Number(r.balance));
    return { ok: true, offline: false, cost: Number(r.cost), balance: Number(r.balance) };
  } catch (e) {
    if (e instanceof AuthError && e.status === 402) {
      const body = e.body as { errors?: { required?: number; balance?: number } } | null;
      const required = Number(body?.errors?.required ?? offlinePrice(mode, system));
      const balance = Number(body?.errors?.balance ?? user.points ?? 0);
      toast(`积分不足：本次需要 ${formatPoints(required)} 分，当前 ${formatPoints(balance)} 分。`, 'error');
      return { ok: false, offline: false, cost: required, balance, message: 'insufficient_points' };
    }
    if (e instanceof AuthError && (e.status === 401 || e.status === 403)) {
      toast('登录已过期，请重新登录。', 'error');
      return { ok: false, offline: false, cost: 0, balance: 0, message: 'login_required' };
    }
    // 网络闪断：退化为离线扣分，避免用户在弱网下完全用不了。
    const cost = offlinePrice(mode, system);
    const balance = Number(user.points || 0);
    if (balance < cost) {
      toast(`网络不可用，且本地积分不足（需要 ${formatPoints(cost)} 分）。`, 'error');
      return { ok: false, offline: true, cost, balance, message: 'offline_insufficient' };
    }
    const next = round2(balance - cost);
    updateLocalBalance(next);
    const list = pendingCharges();
    list.push({ requestId, mode, system, localCost: cost, createdAt: Date.now() });
    saveQueue(list);
    toast(`网络不稳定，已先扣 ${formatPoints(cost)} 分，恢复后自动同步。`, 'info');
    return { ok: true, offline: true, cost, balance: next };
  }
}

/** 联网恢复后按队列顺序补扣；遇到余额不足或网络失败就保留剩余队列。 */
export async function flushPendingCharges(): Promise<void> {
  if (typeof navigator !== 'undefined' && navigator.onLine === false) return;
  if (!getAccessToken()) return;
  const list = pendingCharges();
  if (!list.length) {
    // 即使没有待同步，也顺便刷新一次余额和定价缓存。
    await refreshRewardsCache().catch(() => undefined);
    return;
  }
  const remain: PendingCharge[] = [];
  for (let i = 0; i < list.length; i += 1) {
    const item = list[i];
    try {
      const r = await consumePoints(item.mode, item.requestId, item.system);
      updateLocalBalance(Number(r.balance));
    } catch (e) {
      if (e instanceof AuthError && e.status === 402) {
        // 余额不足：保留这条及后面的，等用户补积分后再同步。
        remain.push(...list.slice(i));
        toast('离线积分待同步：当前余额不足，补足积分后会自动继续。', 'error');
        break;
      }
      if (e instanceof AuthError && (e.status === 401 || e.status === 403)) {
        remain.push(...list.slice(i));
        break;
      }
      remain.push(...list.slice(i));
      break;
    }
  }
  saveQueue(remain);
  if (!remain.length) {
    await refreshRewardsCache().catch(() => undefined);
    toast('离线积分已同步。', 'success');
  }
}

export async function refreshRewardsCache(): Promise<RewardsSummary | null> {
  if (!getAccessToken()) return null;
  if (typeof navigator !== 'undefined' && navigator.onLine === false) return getCachedRewardsSummary();
  const [summary, user] = await Promise.all([rewards(), me()]);
  cacheRewardsSummary(summary);
  if (user) saveUser(user);
  try {
    if (canStore()) window.dispatchEvent(new CustomEvent('zw:points-updated', { detail: { user } }));
  } catch { /* ignore */ }
  return summary;
}
