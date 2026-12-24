/**
 * POST /api/bazi — 八字排盘（确定性计算，不调用模型）
 * body: BaziInput
 */
import { buildBaziChart, type BaziInput } from '@/lib/bazi/calc';
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

export async function POST(req: Request) {
  if (rateLimited(clientIp(req), 60)) return tooManyRequests();

  let body: Partial<BaziInput>;
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'invalid JSON body' }), { status: 400 });
  }

  if (!body || (body.calendar !== 'solar' && body.calendar !== 'lunar')) {
    return new Response(JSON.stringify({ error: '缺少排盘参数（calendar 需为 solar 或 lunar）' }), { status: 400 });
  }

  try {
    const chart = buildBaziChart(body as BaziInput);
    return new Response(JSON.stringify({ chart }), {
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e instanceof Error ? e.message : '排盘失败' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
}
