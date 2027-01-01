export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { authUser } from '@/lib/purchase/mpay';
import { selectVip1Groups, membershipErrorResponse } from '@/lib/membership/server';
import { getEffectiveGroupsForUser } from '@/lib/ai/model-access';

export async function POST(req: Request): Promise<Response> {
  const { user, error } = await authUser(req);
  if (error || !user) return error ?? Response.json({ error: 'login_required', message: '请先登录。' }, { status: 401 });
  let body: { groups?: unknown } = {};
  try { body = await req.json(); } catch { /* ignore */ }
  try {
    const result = await selectVip1Groups(user.id, body?.groups);
    const effectiveGroups = await getEffectiveGroupsForUser(user.id);
    return Response.json({ ok: true, ...result, effectiveGroups }, { headers: { 'Cache-Control': 'no-store' } });
  } catch (e) {
    return membershipErrorResponse(e);
  }
}
