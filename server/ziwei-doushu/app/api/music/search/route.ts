/** 歌曲搜索：?q=关键词（兼容 keywords）→ 登录后每次搜索按服务器设置扣除积分，Cookie 只在服务端。 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { HAS_VIP_COOKIE, searchSongs } from '@/lib/music/netease';
import { guard } from '@/lib/api/music-guard';
import { clientIp } from '@/lib/api/rate-limit';
import { loadPointRules } from '@/lib/purchase/catalog';

const AUTH_SERVICE_URL = (process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100').replace(/\/+$/, '');

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
    },
  });
}

function extractToken(req: Request): string {
  const xToken = (req.headers.get('x-auth-token') || '').trim();
  if (xToken) return xToken;
  const auth = (req.headers.get('authorization') || '').trim();
  if (auth.toLowerCase().startsWith('bearer ')) return auth.slice(7).trim();
  return '';
}

export async function GET(req: Request): Promise<Response> {
  const denied = guard(req);
  if (denied) return denied;

  const sp = new URL(req.url).searchParams;
  const q = (sp.get('q') || sp.get('keywords') || '').trim();
  if (!q) return json(200, { songs: [] });

  const token = extractToken(req);
  if (!token) {
    const cost = loadPointRules().musicSearchCost;
    return json(401, {
      error: 'login_required',
      message: cost > 0 ? `请先登录后再搜索音乐（每次搜索消耗 ${cost} 积分）。` : '请先登录后再搜索音乐。',
    });
  }

  const requestId =
    (req.headers.get('x-request-id') || '').trim().slice(0, 64) ||
    `ms-${clientIp(req)}-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`.slice(0, 64);

  let charge: Response;
  try {
    charge = await fetch(`${AUTH_SERVICE_URL}/api/v1/rewards/music-search`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ keyword: q.slice(0, 120), requestId }),
      cache: 'no-store',
      signal: AbortSignal.timeout(10000),
    });
  } catch {
    return json(503, { error: 'auth_unavailable', message: '积分服务暂时不可用，请稍后再试。' });
  }

  const chargeData = await charge.json().catch(() => null) as Record<string, unknown> | null;
  if (charge.status === 401 || charge.status === 403) {
    return json(401, { error: 'login_expired', message: '登录已过期，请重新登录。' });
  }
  if (charge.status === 402) {
    const errors = (chargeData?.errors as Record<string, unknown> | undefined) || {};
    const required = Number(errors.required ?? loadPointRules().musicSearchCost);
    const balance = Number(errors.balance ?? 0);
    return json(402, {
      error: 'insufficient_points',
      message: `积分不足，搜索音乐需消耗 ${required} 积分`,
      required,
      balance,
    });
  }
  if (!charge.ok) {
    return json(503, { error: 'points_unavailable', message: '积分服务暂时不可用，请稍后再试。' });
  }

  const cost = Number(chargeData?.cost ?? loadPointRules().musicSearchCost);
  const limit = Math.min(20, Math.max(1, Number(sp.get('limit')) || 10));
  try {
    const songs = await searchSongs(q, limit);
    return json(200, {
      songs,
      cost,
      balance: Number(chargeData?.balance ?? 0),
      vipEnabled: HAS_VIP_COOKIE,
    });
  } catch (e) {
    // 上游网易云异常时自动退还本次扣除的积分，确保账目一致
    let refunded = false;
    try {
      const rf = await fetch(`${AUTH_SERVICE_URL}/api/v1/rewards/music-search-refund`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ requestId, reason: '音乐搜索上游异常退还' }),
        cache: 'no-store',
        signal: AbortSignal.timeout(8000),
      });
      if (rf.ok) {
        const rfData = await rf.json().catch(() => null) as { refunded?: boolean } | null;
        refunded = !!rfData?.refunded;
      }
    } catch {
      // 忽略退还请求异常，继续返回 502
    }
    return json(502, {
      songs: [],
      error: 'upstream_error',
      message: refunded
        ? (cost > 0 ? `音乐搜索服务暂时异常，已自动退还 ${cost} 积分，请稍后重试。` : '音乐搜索服务暂时异常，请稍后重试。')
        : (e instanceof Error ? e.message : String(e)),
      refunded,
    });
  }
}
