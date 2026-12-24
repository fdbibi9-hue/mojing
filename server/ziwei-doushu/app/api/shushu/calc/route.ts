/**
 * POST /api/shushu/calc — 术数排盘（确定性，不调用模型）
 */
import { METHOD_MAP, type ShushuInput } from '@/lib/shushu/core';
import { calcShushu } from '@/lib/shushu';
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

export async function POST(req: Request) {
  if (rateLimited(clientIp(req), 60)) return tooManyRequests();

  let body: ShushuInput;
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'invalid JSON body' }), { status: 400 });
  }
  if (!body?.method || !METHOD_MAP[body.method]) {
    return new Response(JSON.stringify({ error: '未知术数方法' }), { status: 400 });
  }

  try {
    const result = await calcShushu(body);
    return new Response(JSON.stringify({ result }), {
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e instanceof Error ? e.message : '排盘失败' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
}
