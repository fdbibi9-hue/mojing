/** 线上简易版 · 登录态识别（复用认证服务 /auth/me）。 */
const AUTH_SERVICE_URL = (process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100').replace(/\/+$/, '');

export function liteToken(req: Request): string {
  const x = (req.headers.get('x-auth-token') || '').trim();
  if (x) return x;
  const a = (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '').trim();
  return a;
}

export type LiteUserState = { state: 'none' } | { state: 'ok'; userId: number | null } | { state: 'expired' } | { state: 'unavailable' };

export async function resolveLiteUser(req: Request): Promise<LiteUserState> {
  const token = liteToken(req);
  if (!token) return { state: 'none' };
  try {
    const res = await fetch(`${AUTH_SERVICE_URL}/api/v1/auth/me`, {
      headers: { Authorization: `Bearer ${token}` },
      cache: 'no-store',
      signal: AbortSignal.timeout(8000),
    });
    if (res.status === 401 || res.status === 403) return { state: 'expired' };
    if (!res.ok) return { state: 'unavailable' };
    const data = (await res.json().catch(() => null)) as { id?: number } | null;
    return { state: 'ok', userId: data && typeof data.id === 'number' ? data.id : null };
  } catch {
    return { state: 'unavailable' };
  }
}
