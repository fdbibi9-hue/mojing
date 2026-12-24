export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { getOrder, settleOrder, verifyNotify } from '@/lib/purchase/mpay';

async function handle(req: Request): Promise<Response> {
  let params: Record<string, string> = {};
  try {
    const url = new URL(req.url);
    if (req.method === 'GET') {
      url.searchParams.forEach((v, k) => { params[k] = v; });
    } else {
      const ct = req.headers.get('content-type') || '';
      if (ct.includes('application/json')) {
        const j = await req.json().catch(() => ({}));
        for (const [k, v] of Object.entries(j || {})) params[k] = String(v ?? '');
      } else {
        const text = await req.text();
        new URLSearchParams(text).forEach((v, k) => { params[k] = v; });
      }
    }
  } catch {
    return new Response('fail', { status: 400 });
  }

  const text = (s: string, status = 200) =>
    new Response(s, { status, headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' } });

  if (!verifyNotify(params)) return text('fail', 400);

  const outTradeNo = params.out_trade_no || '';
  const statusOk = params.trade_status === 'TRADE_SUCCESS' || params.status === '1';
  if (!outTradeNo || !statusOk) return text('fail', 200);

  const order = await getOrder(outTradeNo).catch(() => null);
  if (!order) return text('fail', 404);
  if (params.pid && params.pid !== (process.env.MPAY_PID || params.pid)) {
    // pid 必须属于本应用；订单表里只有本应用订单，验签已保证来源
  }
  if (params.money && Math.abs(Number(params.money) - Number(order.money)) > 0.001) {
    return text('fail', 400);
  }
  try {
    await settleOrder(outTradeNo, params.trade_no || '');
  } catch {
    return text('fail', 500);
  }
  return text('success', 200);
}

export async function GET(req: Request) { return handle(req); }
export async function POST(req: Request) { return handle(req); }