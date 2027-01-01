/**
 * 排盘 / AI 解读积分守卫：调用自有认证服务的 /rewards/ai-interpret。
 *
 * 排盘、本地、快速、完整四种模式都按运维面板配置计价；
 * 紫微整套（排盘 + 三档解读）传 system=ziwei，服务端按紫微价计价（标准价上浮 95%）。
 */
import { clientIp } from '@/lib/api/rate-limit';

const AUTH_SERVICE_URL = (process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100').replace(/\/+$/, '');

export type AiTier = 'chart' | 'local' | 'quick' | 'full';
export type AiSystem = 'standard' | 'ziwei' | 'heming';

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}

export async function guardAiPoints(req: Request, tier: AiTier, system: AiSystem = 'standard'): Promise<Response | null> {
  const token = (req.headers.get('x-auth-token') || '').trim();
  if (!token) {
    return json(401, {
      error: 'login_required',
      message: '请先登录后再排盘或解读。',
    });
  }

  const requestId =
    (req.headers.get('x-request-id') || '').trim() ||
    `srv-${clientIp(req)}-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;

  let meRes: Response;
  try {
    meRes = await fetch(`${AUTH_SERVICE_URL}/api/v1/auth/me`, {
      headers: { Authorization: `Bearer ${token}` },
      cache: 'no-store',
      signal: AbortSignal.timeout(8000),
    });
  } catch {
    return json(503, { error: 'auth_unavailable', message: '认证服务暂时不可用，请稍后再试。' });
  }
  if (meRes.status === 401) {
    return json(401, { error: 'login_expired', message: '登录已过期，请重新登录。' });
  }
  if (!meRes.ok) {
    return json(503, { error: 'auth_unavailable', message: '认证服务暂时不可用，请稍后再试。' });
  }

  let chargeRes: Response;
  try {
    chargeRes = await fetch(`${AUTH_SERVICE_URL}/api/v1/rewards/ai-interpret`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ mode: tier, requestId, system }),
      cache: 'no-store',
      signal: AbortSignal.timeout(10000),
    });
  } catch {
    return json(503, { error: 'auth_unavailable', message: '积分服务暂时不可用，请稍后再试。' });
  }

  if (chargeRes.status === 402) {
    const data = await chargeRes.json().catch(() => null);
    return json(402, {
      error: 'insufficient_points',
      message: '积分不足。可以每日签到，或邀请好友注册获得积分。',
      ...(data && typeof data === 'object' ? { detail: data } : {}),
    });
  }
  if (chargeRes.status === 401) {
    return json(401, { error: 'login_expired', message: '登录已过期，请重新登录。' });
  }
  if (!chargeRes.ok) {
    return json(503, { error: 'points_unavailable', message: '积分服务暂时不可用，请稍后再试。' });
  }

  return null;
}

/**
 * 延迟结算积分（2026-12-29）：
 * 解读积分原本在请求开始时预扣。为了支持「指定的付费模型因临时停用被换掉时本次不扣积分」，
 * 解读接口改为：开始时只校验登录与余额（不扣），请求结束时再按原接口扣费；若命中免扣判定则不扣。
 * 余额校验使用认证服务只读的 /rewards/summary 与 /auth/me，计价规则与认证服务 costFor 一致。
 */
const REWARDS_SETTINGS_FILE = process.env.REWARDS_SETTINGS_FILE || '/opt/shushu-auth/rewards-settings.json';

type Pricing = { quick: number; full: number; discount: number; ziweiSurcharge: number; hemingSurcharge: number };

async function readPricing(): Promise<Pricing> {
  const def: Pricing = { quick: 5, full: 10, discount: 0.9, ziweiSurcharge: 1.3, hemingSurcharge: 1.95 };
  try {
    const { promises: fsp } = await import('fs');
    const raw = JSON.parse(await fsp.readFile(REWARDS_SETTINGS_FILE, 'utf8')) as Record<string, unknown>;
    const num = (v: unknown, d: number) => (Number.isFinite(Number(v)) ? Number(v) : d);
    return {
      quick: num(raw.quick, def.quick),
      full: num(raw.full, def.full),
      discount: num(raw.discount, def.discount),
      ziweiSurcharge: num(raw.ziweiSurcharge, def.ziweiSurcharge),
      hemingSurcharge: num(raw.hemingSurcharge, def.hemingSurcharge),
    };
  } catch {
    return def;
  }
}

export type PointsTicket = {
  blocked: Response | null;
  /** 请求结束时结算一次：waived 为 true 则不扣。重复调用只结算一次。 */
  settle: (waived: boolean, reason?: string) => Promise<void>;
};

export async function beginDeferredAiPoints(req: Request, tier: AiTier, system: AiSystem = 'standard'): Promise<PointsTicket> {
  const noop = async () => {};
  const token = (req.headers.get('x-auth-token') || '').trim();
  if (!token) {
    return { blocked: json(401, { error: 'login_required', message: '请先登录后再排盘或解读。' }), settle: noop };
  }
  const requestId =
    (req.headers.get('x-request-id') || '').trim() ||
    'srv-' + clientIp(req) + '-' + Date.now() + '-' + Math.random().toString(36).slice(2, 8);

  let meRes: Response;
  try {
    meRes = await fetch(AUTH_SERVICE_URL + '/api/v1/auth/me', {
      headers: { Authorization: 'Bearer ' + token },
      cache: 'no-store',
      signal: AbortSignal.timeout(8000),
    });
  } catch {
    return { blocked: json(503, { error: 'auth_unavailable', message: '认证服务暂时不可用，请稍后再试。' }), settle: noop };
  }
  if (meRes.status === 401) {
    return { blocked: json(401, { error: 'login_expired', message: '登录已过期，请重新登录。' }), settle: noop };
  }
  if (!meRes.ok) {
    return { blocked: json(503, { error: 'auth_unavailable', message: '认证服务暂时不可用，请稍后再试。' }), settle: noop };
  }
  const me = (await meRes.json().catch(() => null)) as Record<string, unknown> | null;

  // 余额预检（只读，不扣分；有效会员当日仍有免费解读次数时直接放行）
  let balance: number | null = null;
  let verified = !!(me && me.emailVerifiedAt);
  let freeRemaining = 0;
  try {
    const sumRes = await fetch(AUTH_SERVICE_URL + '/api/v1/rewards', {
      headers: { Authorization: 'Bearer ' + token },
      cache: 'no-store',
      signal: AbortSignal.timeout(8000),
    });
    if (sumRes.ok) {
      const sum = (await sumRes.json().catch(() => null)) as Record<string, unknown> | null;
      if (sum && Number.isFinite(Number(sum.balance))) balance = Number(sum.balance);
      if (sum && typeof sum.emailVerified === 'boolean') verified = sum.emailVerified;
      if (sum) {
        const m = sum.membership && typeof sum.membership === 'object' ? (sum.membership as Record<string, unknown>) : null;
        if (m && m.active === true) {
          const fr = Number(sum.dailyFreeRemaining ?? m.freeRemaining ?? 0);
          if (Number.isFinite(fr) && fr > 0) freeRemaining = Math.floor(fr);
        }
      }
    }
  } catch { /* 概要不可用时退回用户信息里的积分 */ }
  if (balance === null && me && Number.isFinite(Number(me.points))) balance = Number(me.points);

  if (balance !== null) {
    const p = await readPricing();
    const base = tier === 'full' ? p.full : tier === 'quick' ? p.quick : 0;
    const surcharge = system === 'ziwei' ? p.ziweiSurcharge : system === 'heming' ? p.hemingSurcharge : 1;
    const cost = base ? Math.round(base * surcharge * (verified ? p.discount : 1) * 100) / 100 : 0;
    if (cost > 0 && balance < cost && freeRemaining <= 0) {
      return {
        blocked: json(402, {
          error: 'insufficient_points',
          message: '积分不足。可以每日签到，或邀请好友注册获得积分。',
          detail: { statusCode: 402, error: 'Insufficient points', errors: { points: 'insufficientPoints', required: cost, balance } },
        }),
        settle: noop,
      };
    }
  }

  let settled = false;
  const settle = async (waived: boolean, reason?: string) => {
    if (settled) return;
    settled = true;
    if (waived) {
      console.info('[points] 本次免扣积分：' + (reason || '指定的付费模型因临时停用被换用其他模型'));
      return;
    }
    try {
      const chargeRes = await fetch(AUTH_SERVICE_URL + '/api/v1/rewards/ai-interpret', {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ mode: tier, requestId, system }),
        cache: 'no-store',
        signal: AbortSignal.timeout(10000),
      });
      if (!chargeRes.ok) console.warn('[points] 解读结束后扣分未成功，HTTP', chargeRes.status);
    } catch (e) {
      console.warn('[points] 解读结束后扣分请求失败：', e instanceof Error ? e.message : String(e));
    }
  };
  return { blocked: null, settle };
}
