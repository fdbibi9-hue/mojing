export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { authUser, payConfigured } from '@/lib/purchase/mpay';
import { getPlansForUser, membershipErrorResponse } from '@/lib/membership/server';

export async function GET(req: Request): Promise<Response> {
  const { user } = await authUser(req);
  try {
    const data = await getPlansForUser(user ? user.id : null);
    return Response.json(
      { ...data, configured: payConfigured(), loggedIn: Boolean(user), balance: user?.points ?? null },
      { headers: { 'Cache-Control': 'no-store' } },
    );
  } catch (e) {
    return membershipErrorResponse(e);
  }
}
