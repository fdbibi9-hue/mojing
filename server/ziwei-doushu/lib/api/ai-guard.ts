/**
 * 新模块共用的 AI 接口守卫：进程内限流 + 可选 API Key（同源免密钥）。
 * 与 /api/interpret 的策略保持一致，但独立成文件，避免改动既有路由。
 */
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

const API_KEY = (process.env.INTERPRET_API_KEY || '').trim();

export function guardAiRequest(req: Request, maxPerMin = 12): Response | null {
  if (rateLimited(clientIp(req), Math.max(1, Number(process.env.AI_RATE_LIMIT_PER_MIN) || maxPerMin))) {
    return tooManyRequests();
  }
  if (!API_KEY) return null;

  const host = (req.headers.get('host') || '').toLowerCase();
  const origin = (req.headers.get('origin') || '').toLowerCase()
    .replace(/^https?:\/\//, '')
    .replace(/\/.*$/, '');
  if (host && origin && (origin === host || origin === 'appassets.local' || origin === 'appassets.androidplatform.net')) return null;

  const key = req.headers.get('x-api-key') || '';
  if (key && key === API_KEY) return null;

  return new Response(JSON.stringify({ error: 'unauthorized' }), {
    status: 401,
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}
