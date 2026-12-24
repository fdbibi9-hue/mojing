/**
 * 音乐下载：100 积分/首，每天最多 1 首。
 *
 * 顺序刻意做成「先准备文件，再扣积分」：
 * 1. 服务端换址并缓存到本机，确认文件真的可下载；
 * 2. 调认证服务扣 100 分并写当日限购流水；
 * 3. 返回带短签名的下载地址。
 * 这样不会出现扣了积分却拿不到文件的情况。
 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { getPlayUrl } from '@/lib/music/netease';
import { cacheSong } from '@/lib/music/cache';
import { signMusicToken } from '@/lib/music/stream-token';
import { guard } from '@/lib/api/music-guard';

const AUTH_SERVICE_URL = (process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100').replace(/\/+$/, '');
const LEVEL = 'exhigh';

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}

function siteOrigin(req: Request): string {
  const configured = (process.env.NEXT_PUBLIC_SITE_URL || '').trim().replace(/\/+$/, '');
  if (/^https?:\/\//i.test(configured)) return configured;
  let host = req.headers.get('x-forwarded-host') || req.headers.get('host') || 'shushu.cyou';
  const local = /^(127\.0\.0\.1|localhost|\[::1\])(:\d+)?$/i.test(host);
  if (local && process.env.NODE_ENV !== 'development') host = 'shushu.cyou';
  const proto = req.headers.get('x-forwarded-proto') || (local ? 'http' : 'https');
  return `${proto}://${host}`;
}

function safeFilename(name: string, artist: string): string {
  const raw = `${name || 'shushu-music'}${artist ? ` - ${artist}` : ''}.mp3`;
  return raw.replace(/[\\/:*?"<>|\r\n]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 120) || 'shushu-music.mp3';
}

export async function POST(req: Request): Promise<Response> {
  const denied = guard(req);
  if (denied) return denied;

  const token = (req.headers.get('x-auth-token') || '').trim();
  if (!token) {
    return json(401, { error: 'login_required', message: '请先登录后再下载歌曲。' });
  }

  let body: { songId?: unknown; songName?: unknown; artist?: unknown; requestId?: unknown };
  try {
    body = await req.json();
  } catch {
    return json(400, { error: 'invalid_body', message: '请求格式不正确。' });
  }

  const songId = Number(body.songId);
  if (!Number.isInteger(songId) || songId <= 0) {
    return json(400, { error: 'invalid_song', message: '歌曲信息不正确。' });
  }
  const songName = String(body.songName || '').slice(0, 120);
  const artist = String(body.artist || '').slice(0, 120);
  const requestId = String(body.requestId || '').slice(0, 64) || undefined;
  const filename = safeFilename(songName, artist);

  // 先把文件准备好；在线换址或缓存失败时不扣积分。
  let cached: string | null = null;
  let play: Awaited<ReturnType<typeof getPlayUrl>> = null;
  try {
    play = await getPlayUrl(songId, LEVEL);
    if (!play) return json(404, { error: 'no_playable_url', message: '这首歌暂时没有可用音源。' });
    cached = await cacheSong(play).catch(() => null);
  } catch {
    return json(503, { error: 'music_unavailable', message: '音乐服务暂时不可用，请稍后再试。' });
  }

  // 扣积分 + 当日限购（认证服务事务内完成）。
  let charge: Response;
  try {
    charge = await fetch(`${AUTH_SERVICE_URL}/api/v1/rewards/music-download`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ songId, songName, artist, requestId }),
      cache: 'no-store',
      signal: AbortSignal.timeout(10000),
    });
  } catch {
    return json(503, { error: 'auth_unavailable', message: '积分服务暂时不可用，请稍后再试。' });
  }

  const data = await charge.json().catch(() => null);
  if (charge.status === 401 || charge.status === 403) {
    return json(401, { error: 'login_expired', message: '登录已过期，请重新登录。' });
  }
  if (charge.status === 402) {
    const required = Number((data as { errors?: { required?: number } } | null)?.errors?.required ?? 100);
    return json(402, {
      error: 'insufficient_points',
      message: `积分不足：下载一首需要 ${required} 分。可以每日签到，或邀请好友注册获得积分。`,
      detail: data,
    });
  }
  if (charge.status === 429) {
    return json(429, {
      error: 'daily_limit',
      message: '今天已经下载过一首了，每天最多下载 1 首，明天再来。',
      detail: data,
    });
  }
  if (!charge.ok) {
    return json(503, { error: 'points_unavailable', message: '积分服务暂时不可用，请稍后再试。' });
  }

  const signed = signMusicToken(play!.id, play!.level);
  const query = `token=${encodeURIComponent(signed)}&download=1&name=${encodeURIComponent(filename)}`;
  const url = cached
    ? `${siteOrigin(req)}/api/music/cache?${query}`
    : `${siteOrigin(req)}/api/music/stream?${query}`;

  return json(200, {
    url,
    filename,
    songId,
    cost: Number((data as { cost?: number } | null)?.cost ?? 100),
    balance: Number((data as { balance?: number } | null)?.balance ?? 0),
    remainingToday: Number((data as { remainingToday?: number } | null)?.remainingToday ?? 0),
    alreadyProcessed: !!(data as { alreadyProcessed?: boolean } | null)?.alreadyProcessed,
  });
}
