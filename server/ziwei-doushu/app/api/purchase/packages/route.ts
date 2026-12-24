export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { PACKAGES, authUser, countPaidTrial, payConfigured } from '@/lib/purchase/mpay';

export async function GET(req: Request): Promise<Response> {
  const { user } = await authUser(req);
  let trialUsed = false;
  if (user) {
    try {
      trialUsed = (await countPaidTrial(user.id)) > 0;
    } catch { /* 表未建时忽略 */ }
  }
  return Response.json(
    {
      packages: PACKAGES.map((p) => ({ ...p, soldOut: p.limitOnce ? trialUsed : false })),
      payMethods: [
        { id: 'alipay', name: '支付宝' },
        { id: 'wxpay', name: '微信支付' },
      ],
      configured: payConfigured(),
      loggedIn: Boolean(user),
      balance: user?.points ?? null,
    },
    { headers: { 'Cache-Control': 'no-store' } },
  );
}