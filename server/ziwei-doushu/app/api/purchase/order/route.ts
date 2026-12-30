export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import crypto from 'node:crypto';
import {
  authUser,
  catalogUnavailable,
  countPaidTrial,
  createPendingOrder,
  findPackage,
  mpayCreate,
  payConfigured,
  type PurchasePackage,
} from '@/lib/purchase/mpay';

function clientIp(req: Request): string {
  const xff = req.headers.get('x-forwarded-for') || '';
  const first = xff.split(',')[0]?.trim();
  return (first || req.headers.get('x-real-ip') || '127.0.0.1').replace(/[^0-9a-fA-F:.]/g, '') || '127.0.0.1';
}

export async function POST(req: Request): Promise<Response> {
  const { user, error } = await authUser(req);
  if (error || !user) return error ?? Response.json({ error: 'login_required', message: '请先登录后再充值。' }, { status: 401 });
  if (!payConfigured()) {
    return Response.json({ error: 'pay_unavailable', message: '支付通道暂未开通，请稍后再试或联系客服。' }, { status: 503 });
  }
  let body: { packageId?: string; payType?: string } = {};
  try { body = await req.json(); } catch { /* ignore */ }
  let pkg: PurchasePackage | undefined;
  try {
    pkg = findPackage(String(body?.packageId || ''));
  } catch (e) {
    return catalogUnavailable(e);
  }
  if (!pkg) return Response.json({ error: 'bad_package', message: '请选择有效的积分套餐。' }, { status: 400 });
  const payType = body.payType === 'wxpay' ? 'wxpay' : 'alipay';

  if (pkg.limitOnce) {
    try {
      if ((await countPaidTrial(user.id, pkg.id)) > 0) {
        return Response.json({ error: 'sold_out', message: '体验装每人限购 1 次，你已购买过啦。' }, { status: 409 });
      }
    } catch { /* ignore */ }
  }

  const rand = crypto.randomBytes(3).toString('hex').toUpperCase();
  const outTradeNo = `MJ${Date.now()}${rand}`; // 1~64 字符，同一应用内唯一
  try {
    await createPendingOrder({ outTradeNo, userId: user.id, pkg, payType });
  } catch (e) {
    return Response.json(
      { error: 'db_error', message: '订单创建失败，请稍后重试。' },
      { status: 503 },
    );
  }

  const created = await mpayCreate({
    outTradeNo,
    name: pkg.title,
    money: pkg.price,
    type: payType,
    clientIp: clientIp(req),
    userId: user.id,
  });
  if (!created.ok) {
    return Response.json({ error: 'pay_create_failed', message: created.message, outTradeNo }, { status: 502 });
  }
  return Response.json({
    outTradeNo,
    tradeNo: created.tradeNo,
    payUrl: created.payUrl,
    packageId: pkg.id,
    points: pkg.points,
    money: pkg.price,
    payType,
    status: 'pending',
  }, { headers: { 'Cache-Control': 'no-store' } });
}