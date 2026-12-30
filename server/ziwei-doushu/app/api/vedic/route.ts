/**
 * POST /api/vedic — 吠陀星盘计算（确定性，不调用模型）
 * 向后兼容升级：强化经纬度与时间参数校验，并补充结构化 summary。
 */
import { calcVedic, type VedicInput, type VedicChart } from '@/lib/vedic';
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

function buildVedicSummary(chart: VedicChart) {
  const moon = (chart.planets || []).find((p) => /moon|月/i.test(p.name));
  const today = new Date().toISOString().slice(0, 10);
  const seq = chart.dasha?.sequence || [];
  const md = seq.find((m) => m.start <= today && today <= m.end) || null;
  const ad = md ? (md.sub || []).find((s) => s.start <= today && today <= s.end) || null : null;
  return {
    lagna: chart.lagna?.sign || '',
    lagnaNakshatra: chart.lagna?.nakshatra || '',
    moonSign: moon?.sign || '',
    moonNakshatra: moon?.nakshatra || '',
    currentMahadasha: md ? `${md.lord}（${md.start} 至 ${md.end}）` : '',
    currentAntardasha: ad ? `${ad.lord}（${ad.start} 至 ${ad.end}）` : '',
  };
}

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
  const y = Number(body.year);
  const m = Number(body.month);
  const d = Number(body.day);
  const lat = Number(body.lat);
  const lon = Number(body.lon);
  if (!Number.isInteger(y) || y < 1900 || y > 2100 || !Number.isInteger(m) || m < 1 || m > 12 || !Number.isInteger(d) || d < 1 || d > 31) {
    return new Response(JSON.stringify({ error: '出生日期超出有效范围' }), { status: 400 });
  }
  if (!Number.isFinite(lat) || lat < -90 || lat > 90 || !Number.isFinite(lon) || lon < -180 || lon > 180) {
    return new Response(JSON.stringify({ error: '经纬度参数无效（lat: -90~90, lon: -180~180）' }), { status: 400 });
  }

  try {
    const chart = await calcVedic(body);
    const summary = buildVedicSummary(chart);
    return new Response(JSON.stringify({ chart, summary }), {
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e instanceof Error ? e.message : '排盘失败' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
}
