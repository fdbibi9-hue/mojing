/**
 * 自有认证服务客户端。
 *
 * 所有请求走站点同源 /api/auth/*，由 Next 服务端反向代理到
 * 127.0.0.1:3100 的 NestJS 认证服务；Windows / Android 离线壳里
 * layout 的 fetch 重写会把 /api/* 指到站点服务器，因此同样可用。
 */
export const AUTH_ACCESS_KEY = 'zwAuthToken';
export const AUTH_REFRESH_KEY = 'zwAuthRefresh';
export const AUTH_USER_KEY = 'zwAuthUser';

export type AuthUser = {
  id: number;
  email: string;
  username?: string | null;
  firstName?: string | null;
  lastName?: string | null;
  points: number | string;
  emailVerifiedAt?: string | null;
  reviewStatus?: string | null;
  role?: { id: number };
  status?: { id: number };
};

export type AuthSession = {
  token: string;
  refreshToken: string;
  tokenExpires?: number;
  user: AuthUser;
};

export type RewardPricing = {
  chart: number;
  local: number;
  quick: number;
  full: number;
};

export type RewardsSummary = {
  balance: number;
  todayCheckedIn: boolean;
  pricing: RewardPricing;
  ziweiPricing: RewardPricing;
  hemingPricing: RewardPricing;
  basePricing: RewardPricing;
  discountRate: number;
  ziweiSurcharge: number;
  hemingSurcharge: number;
  emailVerified: boolean;
  checkinPoints: number;
  referralBonus: number;
};

export type PointTransaction = {
  id: number;
  amount: number;
  type: string;
  reference?: string | null;
  balanceAfter: number;
  metadata?: Record<string, unknown> | null;
  createdAt: string;
};

export class AuthError extends Error {
  status: number;
  body: unknown;
  constructor(status: number, body: unknown) {
    const message =
      body && typeof body === 'object' && 'message' in body
        ? String((body as { message?: unknown }).message || '')
        : '';
    super(message || `认证请求失败（${status}）`);
    this.name = 'AuthError';
    this.status = status;
    this.body = body;
  }
}

function canUseStorage(): boolean {
  return typeof window !== 'undefined';
}

function read(key: string): string {
  try {
    return canUseStorage() ? localStorage.getItem(key) || '' : '';
  } catch {
    return '';
  }
}

function write(key: string, value: string): void {
  try {
    if (!canUseStorage()) return;
    if (value) localStorage.setItem(key, value);
    else localStorage.removeItem(key);
  } catch {
    /* 隐私模式忽略 */
  }
}

export function getAccessToken(): string {
  return read(AUTH_ACCESS_KEY);
}

export function getRefreshToken(): string {
  return read(AUTH_REFRESH_KEY);
}

export function getCachedUser(): AuthUser | null {
  try {
    const raw = read(AUTH_USER_KEY);
    return raw ? (JSON.parse(raw) as AuthUser) : null;
  } catch {
    return null;
  }
}

export function saveSession(session: AuthSession): void {
  write(AUTH_ACCESS_KEY, session.token || '');
  write(AUTH_REFRESH_KEY, session.refreshToken || '');
  write(AUTH_USER_KEY, JSON.stringify(session.user));
}

export function saveUser(user: AuthUser): void {
  write(AUTH_USER_KEY, JSON.stringify(user));
}

export function clearSession(): void {
  write(AUTH_ACCESS_KEY, '');
  write(AUTH_REFRESH_KEY, '');
  write(AUTH_USER_KEY, '');
}

/** 积分统一保留两位小数，展示时去掉无意义的尾零。 */
export function formatPoints(value: number | string | null | undefined): string {
  const n = Number(value);
  if (!Number.isFinite(n)) return '0';
  const rounded = Math.round((n + Number.EPSILON) * 100) / 100;
  if (Number.isInteger(rounded)) return String(rounded);
  return rounded.toFixed(2);
}

function newRequestId(): string {
  try {
    if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
      return crypto.randomUUID();
    }
  } catch {
    /* ignore */
  }
  return `zw-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
}

/** AI 接口用：用户 token + 单次请求幂等 id，不覆盖站点自己的 Authorization。 */
export function aiAuthHeaders(): Record<string, string> {
  const token = getAccessToken();
  return {
    ...(token ? { 'x-auth-token': token } : {}),
    'x-request-id': newRequestId(),
  };
}

function tokenExpiresSoon(token: string, withinMs = 90_000): boolean {
  try {
    const part = token.split('.')[1];
    if (!part) return false;
    const b64 = part.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(part.length / 4) * 4, '=');
    const payload = JSON.parse(atob(b64)) as { exp?: number };
    if (!payload.exp) return false;
    return payload.exp * 1000 - Date.now() < withinMs;
  } catch {
    return false;
  }
}

/** 异步版 AI 请求头：access token 快过期时先用 refresh token 续期，避免 15 分钟后全部 401。 */
export async function aiAuthHeadersAsync(): Promise<Record<string, string>> {
  const token = getAccessToken();
  if (token && tokenExpiresSoon(token) && getRefreshToken()) {
    await doRefresh();
  }
  return aiAuthHeaders();
}

type RequestOptions = { skipRefresh?: boolean };

function timeoutSignal(ms = 15_000): AbortSignal | undefined {
  try {
    if (typeof AbortSignal !== 'undefined' && typeof AbortSignal.timeout === 'function') {
      return AbortSignal.timeout(ms);
    }
  } catch {
    /* 旧 WebView 没有 AbortSignal.timeout */
  }
  try {
    const controller = new AbortController();
    setTimeout(() => controller.abort(), ms);
    return controller.signal;
  } catch {
    return undefined;
  }
}

function offlineApiUrl(path: string): string {
  if (typeof window === 'undefined') return path;
  const w = window as unknown as { __ZW_OFFLINE__?: boolean; __ZW_API_BASE__?: string };
  const host = window.location.hostname;
  let storedOffline = false;
  try {
    storedOffline = window.localStorage.getItem('zwOfflineMode') === '1';
  } catch {
    /* ignore */
  }
  const offline =
    w.__ZW_OFFLINE__ ||
    storedOffline ||
    /[?&]offline=1/.test(window.location.search) ||
    host === 'appassets.local' ||
    host === 'appassets.androidplatform.net';
  if (!offline) return path;
  const base = String(w.__ZW_API_BASE__ || process.env.NEXT_PUBLIC_API_BASE || 'https://shushu.cyou').replace(/\/+$/, '');
  return base + path;
}

async function rawFetch(path: string, init: RequestInit = {}): Promise<Response> {
  const headers = new Headers(init.headers || {});
  if (init.body && !headers.has('Content-Type')) headers.set('Content-Type', 'application/json');
  const token = getAccessToken();
  if (token) headers.set('Authorization', `Bearer ${token}`);
  return fetch(offlineApiUrl(`/api/auth/v1${path}`), { ...init, headers, signal: init.signal || timeoutSignal() });
}

/**
 * 同页只允许一个刷新请求在飞。
 *
 * 以前 rewards / referral / ledger 三个请求同时 401 时会各自拿旧 refresh token
 * 去轮换，服务端只认第一个，后两个失败后把刚写入的新会话 clearSession 掉，
 * 表现就是“签到和邀请码一直加载中，点签到报 401”。
 */
let refreshInFlight: Promise<boolean> | null = null;

async function performRefresh(): Promise<boolean> {
  const usedRefresh = getRefreshToken();
  if (!usedRefresh) return false;
  try {
    const res = await fetch(offlineApiUrl('/api/auth/v1/auth/refresh'), {
      method: 'POST',
      headers: { Authorization: `Bearer ${usedRefresh}` },
      signal: timeoutSignal(),
    });
    if (res.status === 401 || res.status === 403) {
      // 只有 refresh token 没有被别的请求换掉时才清会话，避免把新会话误删。
      if (getRefreshToken() === usedRefresh) clearSession();
      return false;
    }
    if (!res.ok) return false;
    const data = (await res.json()) as {
      token?: string;
      refreshToken?: string;
      tokenExpires?: number;
    };
    if (!data.token || !data.refreshToken) {
      if (getRefreshToken() === usedRefresh) clearSession();
      return false;
    }
    // 刷新期间用户可能已经重新登录；此时保留更新的会话，不要覆盖。
    if (getRefreshToken() !== usedRefresh) return true;
    const user = getCachedUser();
    if (user) saveSession({ token: data.token, refreshToken: data.refreshToken, tokenExpires: data.tokenExpires, user });
    else {
      write(AUTH_ACCESS_KEY, data.token);
      write(AUTH_REFRESH_KEY, data.refreshToken);
    }
    return true;
  } catch {
    // 网络抖动/离线不清会话，下一次请求还会再试。
    return false;
  }
}

async function doRefresh(): Promise<boolean> {
  if (!refreshInFlight) {
    refreshInFlight = performRefresh().finally(() => {
      refreshInFlight = null;
    });
  }
  return refreshInFlight;
}

async function request<T>(path: string, init: RequestInit = {}, opts: RequestOptions = {}): Promise<T> {
  let res = await rawFetch(path, init);
  // 即使 access token 已经被清掉，只要还有 refresh token 也应该尝试续期。
  if (res.status === 401 && !opts.skipRefresh && getRefreshToken()) {
    const beforeRefresh = getRefreshToken();
    const refreshed = await doRefresh();
    // 另一个标签页可能已经完成续期；只要 refresh token 变了就用新会话重试。
    if (refreshed || (getRefreshToken() && getRefreshToken() !== beforeRefresh)) {
      res = await rawFetch(path, init);
    }
  }
  const text = await res.text();
  let body: unknown = null;
  try {
    body = text ? JSON.parse(text) : null;
  } catch {
    body = text;
  }
  if (!res.ok) throw new AuthError(res.status, body);
  return body as T;
}

export async function login(identifier: string, password: string): Promise<AuthSession> {
  const value = identifier.trim();
  const session = await request<AuthSession>(
    '/auth/email/login',
    // 后端 DTO 对 email 字段有 @IsEmail 校验：用户名登录时不能再把用户名塞进 email，
    // 否则请求会在进入 validateLogin 之前被 422 拦掉。
    { method: 'POST', body: JSON.stringify(value.includes('@') ? { email: value, password } : { username: value, password }) },
    { skipRefresh: true },
  );
  saveSession(session);
  return session;
}

export async function sendRegisterCode(email: string): Promise<{ message: string; expiresMinutes?: number }> {
  return request('/auth/email/register-code', {
    method: 'POST',
    body: JSON.stringify({ email: email.trim() }),
  }, { skipRefresh: true });
}

/** 注册人机验证：拉取服务端算术题（5 分钟有效、一次性核销）。 */
export async function fetchRegisterCaptcha(): Promise<{ token: string; question: string; expiresIn: number }> {
  return request<{ token: string; question: string; expiresIn: number }>('/auth/captcha', {
    method: 'GET',
  }, { skipRefresh: true });
}

export async function register(input: {
  email: string;
  username?: string;
  password: string;
  inviteCode: string;
  code?: string;
  captchaToken?: string;
  captchaAnswer?: string;
  firstName?: string;
  lastName?: string;
}): Promise<AuthSession> {
  const session = await request<AuthSession>('/auth/email/register', {
    method: 'POST',
    body: JSON.stringify(input),
  }, { skipRefresh: true });
  if (session?.token && session?.refreshToken) saveSession(session);
  return session;
}

export async function resendConfirm(email: string): Promise<{ message: string }> {
  return request('/auth/email/resend', {
    method: 'POST',
    body: JSON.stringify({ email }),
  }, { skipRefresh: true });
}

export async function confirmEmail(hash: string): Promise<void> {
  await request('/auth/email/confirm', {
    method: 'POST',
    body: JSON.stringify({ hash }),
  }, { skipRefresh: true });
}

export async function confirmEmailCode(email: string, code: string): Promise<{ message: string; username?: string | null }> {
  return request('/auth/email/confirm-code', {
    method: 'POST',
    body: JSON.stringify({ email: email.trim(), code: code.trim() }),
  }, { skipRefresh: true });
}

/** 邮箱验证码登录：只对已注册邮箱发码，未注册也返回同一提示。 */
export async function sendLoginCode(email: string): Promise<{ message: string; email?: string; expiresMinutes?: number }> {
  return request('/auth/email/send-code', {
    method: 'POST',
    body: JSON.stringify({ email: email.trim() }),
  }, { skipRefresh: true });
}

/** 验证邮箱验证码并直接建立会话，不需要密码。 */
export async function loginWithEmailCode(email: string, code: string): Promise<AuthSession> {
  const session = await request<AuthSession>('/auth/email/code-login', {
    method: 'POST',
    body: JSON.stringify({ email: email.trim(), code: code.trim() }),
  }, { skipRefresh: true });
  saveSession(session);
  return session;
}

export async function forgotPassword(email: string): Promise<void> {
  await request('/auth/forgot/password', {
    method: 'POST',
    body: JSON.stringify({ email }),
  }, { skipRefresh: true });
}

export async function resetPassword(hash: string, password: string): Promise<void> {
  await request('/auth/reset/password', {
    method: 'POST',
    body: JSON.stringify({ hash, password }),
  }, { skipRefresh: true });
}

export async function resetPasswordCode(email: string, code: string, password: string): Promise<void> {
  await request('/auth/reset/password-code', {
    method: 'POST',
    body: JSON.stringify({ email: email.trim(), code: code.trim(), password }),
  }, { skipRefresh: true });
}

export async function me(): Promise<AuthUser> {
  const user = await request<AuthUser>('/auth/me');
  saveUser(user);
  return user;
}

export async function logout(): Promise<void> {
  try {
    await request('/auth/logout', { method: 'POST' });
  } catch {
    /* 服务端不可达也清本地 */
  } finally {
    clearSession();
  }
}

export async function rewards(): Promise<RewardsSummary> {
  return request('/rewards');
}

export async function checkIn(): Promise<{
  amount: number;
  balance: number;
  transactionId: number;
  date: string;
  checkinPoints: number;
}> {
  return request('/rewards/check-in', { method: 'POST' });
}

export async function ledger(limit = 20): Promise<PointTransaction[]> {
  return request(`/rewards/ledger?limit=${Math.max(1, Math.min(100, limit))}`);
}

export async function redeemCode(code: string): Promise<{
  amount: number;
  balance: number;
  transactionId: number;
  code: string;
  points: number;
}> {
  return request('/rewards/redeem', {
    method: 'POST',
    body: JSON.stringify({ code: code.trim().normalize('NFKC') }),
  });
}

export async function referral(): Promise<{
  code: string;
  usedCount: number;
  active: boolean;
  bonus: number;
}> {
  return request('/rewards/referral');
}

export async function validateInvite(code: string): Promise<{ valid: boolean; code: string }> {
  return request(`/referrals/validate?code=${encodeURIComponent(code)}`, {}, { skipRefresh: true });
}

export type ChargeMode = 'chart' | 'local' | 'quick' | 'full';
export type ChargeSystem = 'standard' | 'ziwei' | 'heming';

/** 服务端扣分：requestId 由客户端生成，离线补扣时复用同一个 id 保证幂等。 */
export async function consumePoints(
  mode: ChargeMode,
  requestId: string,
  system: ChargeSystem = 'standard',
): Promise<{ mode: ChargeMode; cost: number; amount: number; balance: number; transactionId: number }> {
  return request('/rewards/ai-interpret', {
    method: 'POST',
    body: JSON.stringify({ mode, requestId, system }),
  });
}
