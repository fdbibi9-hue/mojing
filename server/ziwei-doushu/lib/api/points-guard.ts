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
