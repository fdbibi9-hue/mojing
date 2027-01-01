export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { authUser, getModelGroups, getOrder, mpayQuery, orderModelGroups, settleOrder } from '@/lib/purchase/mpay';

/** App 轮询订单状态；若本地仍是 pending 会向 MPAY 主动查单，已付立即入账。 */
export async function GET(req: Request): Promise<Response> {
  const { user, error } = await authUser(req);
  if (error || !user) return error ?? Response.json({ error: 'login_required' }, { status: 401 });
  const outTradeNo = (new URL(req.url).searchParams.get('outTradeNo') || '').trim();
  if (!outTradeNo) return Response.json({ error: 'bad_request', message: '缺少订单号' }, { status: 400 });
  const order = await getOrder(outTradeNo).catch(() => null);
  if (!order) return Response.json({ error: 'not_found', message: '订单不存在' }, { status: 404 });
  if (Number(order.user_id) !== Number(user.id)) {
    return Response.json({ error: 'forbidden', message: '无权查看该订单' }, { status: 403 });
  }

  let status = order.status;
  let balance: number | null = null;
  if (status !== 'paid') {
    const q = await mpayQuery(outTradeNo);
    if (q.ok && q.status === 1 && Number(q.money) + 1e-9 >= Number(order.money)) {
      const r = await settleOrder(outTradeNo, q.tradeNo).catch(() => null);
      if (r && (r.credited || r.alreadyPaid)) {
        status = 'paid';
        balance = r.balance;
      }
    }
  }
  let modelGroups: string[] | null = null;
  if (status === 'paid' && orderModelGroups(order)) {
    try {
      modelGroups = await getModelGroups(Number(order.user_id));
    } catch { /* 忽略查询异常 */ }
  }
  let membership: unknown = null;
  if (status === 'paid' && Number(order.membership_level)) {
    try {
      const mod = await import('@/lib/membership/server');
      membership = await mod.getMembershipSummary(Number(order.user_id));
    } catch { /* 忽略查询异常 */ }
  }

  return Response.json(
    {
      outTradeNo,
      status,
      points: order.points,
      money: order.money,
      packageId: order.package_id,
      title: order.package_title,
      balance,
      modelGroups,
      membership,
      membershipLevel: order.membership_level ?? null,
      paidAt: order.paid_at,
    },
    { headers: { 'Cache-Control': 'no-store' } },
  );
}