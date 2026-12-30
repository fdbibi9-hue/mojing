/**
 * GET /api/lite/status — 线上简易版状态：是否登录、未登录访客的免费快速解读是否已用完。
 * 首次访问会下发访客 HttpOnly Cookie（mj_lite_guest）。
 */
import { guestCookieHeader, guestIdentity, guestUsed } from '@/lib/lite/guest-quota';
import { liteToken, resolveLiteUser } from '@/lib/lite/auth';
import { filterModelIdsByGroups, resolveModelAccess } from '@/lib/ai/model-access';
import { MODEL_GROUPS } from '@/lib/ai/model-group-config';
import { TEXT_DISPLAY_IDS } from '@/lib/ai/model-policy';
import { turnstileConfigured, turnstileSiteKey } from '@/lib/api/turnstile';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

export async function GET(req: Request): Promise<Response> {
  const id = guestIdentity(req);
  const user = await resolveLiteUser(req);
  const used = await guestUsed(id);
  const loggedIn = user.state === 'ok';
  let groups: string[] = [];
  let groupLabels: string[] = [];
  let modelCount = 0;
  if (loggedIn) {
    const authHeaders = new Headers(req.headers);
    authHeaders.set('x-auth-token', liteToken(req));
    const probe = new Request(req.url, { headers: authHeaders });
    const access = await resolveModelAccess(probe);
    groups = access.groups;
    groupLabels = MODEL_GROUPS.filter((g) => groups.includes(g.id)).map((g) => g.name);
    modelCount = filterModelIdsByGroups(TEXT_DISPLAY_IDS, groups).length;
  }
  const headers = new Headers({ 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  const cookie = guestCookieHeader(id);
  if (cookie) headers.append('Set-Cookie', cookie);
  return new Response(JSON.stringify({
    loggedIn,
    groups,
    groupLabels,
    modelCount,
    guestUsed: used,
    guestRemaining: used ? 0 : 1,
    // 公开 Site Key（非机密），供简易版页面渲染 Turnstile。
    turnstileSiteKey: turnstileConfigured() ? turnstileSiteKey() : '',
  }), { status: 200, headers });
}
