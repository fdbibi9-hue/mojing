export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import crypto from 'node:crypto';
import {
  authUser,
  catalogUnavailable,
  createPendingOrder,
  mpayCreate,
  payConfigured,
} from '@/lib/purchase/mpay';
import { getPlanOrderQuote, membershipErrorResponse, normalizeMembershipPeriod } from '@/lib/membership/server';

function clientIp(req: Request): string {
  const xff = req.headers.get('x-forwarded-for') || '';
  const first = xff.split(',')[0]?.trim();
  return (first || req.headers.get('x-real-ip') || '127.0.0.1').replace(/[^0-9a-fA-F:.]/g, '') || '127.0.0.1';
}

export async function POST(req: Request): Promise<Response> {
  const { user, error } = await authUser(req);
  if (error || !user) return error ?? Response.json({ error: 'login_required', message: '请先登录后再开通会员。' }, { status: 401 });
  if (!payConfigured()) {
    return Response.json({ error: 'pay_unavailable', message: '支付通道暂未开通，请稍后再试或联系客服。' }, { status: 503 });
  }
  let body: { level?: number; payType?: string; period?: string } = {};
  try { body = await req.json(); } catch { /* ignore */ }
  const level = Number(body?.level) === 2 ? 2 : Number(body?.level) === 1 ? 1 : 0;
  if (!level) return Response.json({ error: 'bad_level', message: '请选择要开通的会员等级。' }, { status: 400 });
  const payType = body.payType === 'wxpay' ? 'wxpay' : 'alipay';
  const period = normalizeMembershipPeriod(body?.period);

  try {
    const quote = await getPlanOrderQuote(user.id, level, period);
    if (!quote) return Response.json({ error: 'bad_level', message: '会员套餐不存在。' }, { status: 400 });
    if (!quote.purchasable) {
      return Response.json({ error: 'higher_membership_active', message: quote.disabledReason || '当前会员等级更高，无需购买该套餐。' }, { status: 409 });
    }
    const rand = crypto.randomBytes(3).toString('hex').toUpperCase();
    const outTradeNo = `MJVIP${Date.now()}${rand}`;
    const periodTag = quote.period === 'year' ? 'Y' : quote.period === 'quarter' ? 'Q' : 'M';
    const packageId = `${level === 2 ? 'VIP2' : 'VIP1'}-${periodTag}`;
    const title = `${quote.name}·${quote.periodName}·${quote.days}天`;
    try {
      await createPendingOrder({
        outTradeNo,
        userId: user.id,
        pkg: {
          id: packageId,
          title,
          price: quote.price,
          points: 0,
          membershipLevel: level,
          membershipDays: quote.days,
          membershipPromo: quote.firstMonthEligible,
        },
        payType,
      });
    } catch {
      return Response.json({ error: 'db_error', message: '订单创建失败，请稍后重试。' }, { status: 503 });
    }
    const created = await mpayCreate({
      outTradeNo,
      name: `墨荆${quote.name}`,
      money: quote.price,
      type: payType,
      clientIp: clientIp(req),
      userId: user.id,
    });
    if (!created.ok) {
      return Response.json({ error: 'pay_create_failed', message: created.message, outTradeNo }, { status: 502 });
    }
    return Response.json(
      {
        outTradeNo,
        tradeNo: created.tradeNo,
        payUrl: created.payUrl,
        packageId,
        title,
        money: quote.price,
        payType,
        status: 'pending',
        membershipLevel: level,
        period: quote.period,
        periodName: quote.periodName,
        months: quote.months,
        days: quote.days,
        promo: quote.firstMonthEligible,
        originalPrice: quote.originalPrice,
        firstMonthEligible: quote.firstMonthEligible,
        renewPrice: quote.renewPrice,
      },
      { headers: { 'Cache-Control': 'no-store' } },
    );
  } catch (e) {
    if (e instanceof Error && e.name === 'CatalogError') return catalogUnavailable(e);
    return membershipErrorResponse(e);
  }
}
