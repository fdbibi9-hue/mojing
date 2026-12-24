/**
 * POST /api/bazi-reverse — 盲派反查时辰（确定性计算，不调用模型）
 * body: { year, month, day, gender, city?, events: [{year, type}] }
 */
import { reverseHour, type EventType } from '@/lib/bazi/reverse';
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const VALID_TYPES = new Set<EventType>([
  'marry', 'child', 'wealthGain', 'promote', 'wealthLoss', 'disaster', 'move',
  'study', 'careerChange', 'marryBreak', 'bereave',
]);

export async function POST(req: Request) {
  if (rateLimited(clientIp(req), 60)) return tooManyRequests();

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'invalid JSON body' }), { status: 400 });
  }

  const year = Number(body.year);
  const month = Number(body.month);
  const day = Number(body.day);
  const gender = body.gender === 'female' ? 'female' : body.gender === 'male' ? 'male' : '';
  if (!Number.isInteger(year) || year < 1900 || year > 2026) return new Response(JSON.stringify({ error: '年份范围：1900–2026' }), { status: 400 });
  if (!Number.isInteger(month) || month < 1 || month > 12) return new Response(JSON.stringify({ error: '月份不合法' }), { status: 400 });
  if (!Number.isInteger(day) || day < 1 || day > 31) return new Response(JSON.stringify({ error: '日期不合法' }), { status: 400 });
  if (!gender) return new Response(JSON.stringify({ error: '需要性别' }), { status: 400 });

  const rawEvents = Array.isArray(body.events) ? body.events : [];
  const events: import('@/lib/bazi/reverse').ReverseEvent[] = [];
  for (const e of rawEvents.slice(0, 30)) {
    if (!e || typeof e !== 'object') continue;
    const rec = e as Record<string, unknown>;
    const y = Number(rec.year);
    const t = String(rec.type || '');
    if (!Number.isInteger(y) || y < 1900 || y > 2026) continue;
    if (t === 'custom') {
      const label = String(rec.label || '').trim();
      const tone = String(rec.tone || '');
      if (!label || label.length > 40) continue;
      if (tone !== 'good' && tone !== 'bad') continue;
      events.push({ year: y, type: 'custom', label, tone });
      continue;
    }
    if (!VALID_TYPES.has(t as EventType)) continue;
    events.push({ year: y, type: t as EventType });
  }
  if (events.length < 1) return new Response(JSON.stringify({ error: '至少提供一件人生大事（如结婚年份）' }), { status: 400 });

  const city = typeof body.city === 'string' && body.city.trim() ? body.city.trim() : undefined;
  const clues: import('@/lib/bazi/reverse').ReverseClues = {};
  if (body.clues && typeof body.clues === 'object') {
    const c = body.clues as Record<string, unknown>;
    const keys = ['face', 'sleep', 'whorl', 'pinky', 'siblings'] as const;
    for (const key of keys) {
      if (typeof c[key] === 'string') (clues as Record<string, string>)[key] = c[key] as string;
    }
  }

  try {
    const result = reverseHour({
      year, month, day,
      gender: gender as 'male' | 'female',
      city,
      events,
      clues,
    });
    return new Response(JSON.stringify(result), {
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e instanceof Error ? e.message : '反查失败' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
}
