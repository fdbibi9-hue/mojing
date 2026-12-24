/**
 * GET /api/v4/lookup?year=1990&month=1&day=1&hour=0&gender=male
 *
 * 从本地 数据参考 开源解读数据参考（674,976 盘 × 13 维）取出一张盘的 13 维解读。
 * 只读本地数据，不调用任何付费上游。
 *
 * hour 为时辰地支索引 0–11（子=0 … 亥=11），不是钟点。
 */
import { isValidV4Birth, lookupV4, V4_SOURCE, V4_TOPICS, type V4Birth } from '@/lib/v4/lookup';
import { v4Capacity } from '@/lib/v4/year-cache';
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

// 只读接口但每次查询要流式解压目标年份（约 0.1–1s CPU/IO），不落盘；加轻量限流防公网扫描打满 CPU
const V4_RATE_MAX = Math.max(1, Number(process.env.V4_RATE_LIMIT_PER_MIN) || 30);

function badRequest(message: string, status = 400): Response {
  return new Response(JSON.stringify({ found: false, error: message }), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}

export async function GET(req: Request): Promise<Response> {
  if (rateLimited(clientIp(req), V4_RATE_MAX)) {
    return tooManyRequests();
  }

  const cap = v4Capacity();
  if (!cap.available) {
    return new Response(
      JSON.stringify({
        found: false,
        unavailable: true,
        error: cap.reason || '数据量超出当前服务器容量，暂时无法使用',
        capacity: cap,
      }),
      {
        status: 503,
        headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
      },
    );
  }

  const sp = new URL(req.url).searchParams;
  const num = (name: string): number => {
    const v = sp.get(name);
    return v === null || v.trim() === '' ? Number.NaN : Number(v);
  };
  const b: V4Birth = {
    year: num('year'),
    month: num('month'),
    day: num('day'),
    hour: num('hour'),
    gender: (sp.get('gender') || '') as V4Birth['gender'],
  };

  if (!isValidV4Birth(b)) {
    return badRequest('参数无效：需要 year(1950–2026)、month(1–12)、day、hour(0–11 时辰序号)、gender(male|female)');
  }

  try {
    const rec = await lookupV4(b);
    if (!rec) {
      return new Response(JSON.stringify({ found: false, error: '该日期不在数据参考中（1950–2026 的真实日期）' }), {
        status: 404,
        headers: { 'Content-Type': 'application/json; charset=utf-8' },
      });
    }
    return new Response(
      JSON.stringify({
        found: true,
        k: rec.k,
        y: rec.y,
        m: rec.m,
        d: rec.d,
        h: rec.h,
        g: rec.g,
        ms: rec.ms,
        t: rec.t ?? null,
        c: rec.c,
        topics: V4_TOPICS,
        source: V4_SOURCE,
      }),
      {
        status: 200,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Cache-Control': 'public, max-age=3600',
        },
      },
    );
  } catch (e) {
    return badRequest(`读取数据参考失败：${e instanceof Error ? e.message : String(e)}`, 500);
  }
}
