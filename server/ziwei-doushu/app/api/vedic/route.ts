/**
 * POST /api/vedic — 吠陀星盘计算（确定性，不调用模型）
 * body: VedicInput
 */
import { calcVedic, type VedicInput } from '@/lib/vedic';
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

export async function POST(req: Request) {
  if (rateLimited(clientIp(req), 40)) return tooManyRequests();

  let body: VedicInput;
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'invalid JSON body' }), { status: 400 });
  }

  if (!body || !body.year || !body.month || !body.day) {
    return new Response(JSON.stringify({ error: '缺少出生日期' }), { status: 400 });
  }

  try {
    const chart = await calcVedic(body);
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
