export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { authUser } from '@/lib/purchase/mpay';
import { getMembershipSummary, groupCatalog, membershipErrorResponse, VIP1_GROUP_LIMIT } from '@/lib/membership/server';
import { getEffectiveGroupsForUser } from '@/lib/ai/model-access';

export async function GET(req: Request): Promise<Response> {
  const { user, error } = await authUser(req);
  if (error || !user) return error ?? Response.json({ error: 'login_required', message: '请先登录。' }, { status: 401 });
  try {
    const membership = await getMembershipSummary(user.id);
    const effectiveGroups = await getEffectiveGroupsForUser(user.id);
    return Response.json(
      { membership, effectiveGroups, groups: groupCatalog(), vip1GroupLimit: VIP1_GROUP_LIMIT },
      { headers: { 'Cache-Control': 'no-store' } },
    );
  } catch (e) {
    return membershipErrorResponse(e);
  }
}
