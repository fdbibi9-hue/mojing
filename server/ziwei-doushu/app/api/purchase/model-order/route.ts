export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import crypto from 'node:crypto';
import {
  authUser,
  catalogUnavailable,
  createPendingOrder,
  findModelGroupPackageForSale,
  getModelGroups,
  mpayCreate,
  payConfigured,
  type ModelGroupPackage,
} from '@/lib/purchase/mpay';

function clientIp(req: Request): string {
  const xff = req.headers.get('x-forwarded-for') || '';
  const first = xff.split(',')[0]?.trim();
  return (first || req.headers.get('x-real-ip') || '127.0.0.1').replace(/[^0-9a-fA-F:.]/g, '') || '127.0.0.1';
}

export async function POST(req: Request): Promise<Response> {
  const { user, error } = await authUser(req);
  if (error || !user) return error ?? Response.json({ error: 'login_required', message: '请先登录后再购买。' }, { status: 401 });
  if (!payConfigured()) {
    return Response.json({ error: 'pay_unavailable', message: '支付通道暂未开通，请稍后再试或联系客服。' }, { status: 503 });
  }
  let body: { packageId?: string; payType?: string } = {};
  try { body = await req.json(); } catch { /* ignore */ }
  let pkg: ModelGroupPackage | undefined;
  try {
    pkg = findModelGroupPackageForSale(String(body?.packageId || ''));
  } catch (e) {
    return catalogUnavailable(e);
  }
  if (!pkg) return Response.json({ error: 'bad_package', message: '请选择有效的模型群组套餐。' }, { status: 400 });
  const payType = body.payType === 'wxpay' ? 'wxpay' : 'alipay';

  try {
    const current = await getModelGroups(user.id);
    if (pkg.groups.every((g) => current.includes(g))) {
      return Response.json({ error: 'already_owned', message: '你已拥有该模型群组，无需重复购买。' }, { status: 409 });
    }
  } catch { /* 查询失败时让下单继续，结算时再做幂等并集 */ }

  const rand = crypto.randomBytes(3).toString('hex').toUpperCase();
  const outTradeNo = `MJMG${Date.now()}${rand}`;
  try {
    await createPendingOrder({ outTradeNo, userId: user.id, pkg, payType });
  } catch {
    return Response.json({ error: 'db_error', message: '订单创建失败，请稍后重试。' }, { status: 503 });
  }

  const created = await mpayCreate({
    outTradeNo,
    name: `模型群组·${pkg.title}`,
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
    title: pkg.title,
    money: pkg.price,
    payType,
    status: 'pending',
  }, { headers: { 'Cache-Control': 'no-store' } });
}
