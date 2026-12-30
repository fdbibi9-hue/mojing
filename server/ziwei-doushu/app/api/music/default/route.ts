/**
 * GET /api/music/default — 默认开屏背景曲《空山•野马》（零积分、仅限固定默认曲）。
 * 不接受任意歌曲 ID，绝不影响 /api/music/search（仍需登录且扣 1000 积分）。
 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { getPlayUrl } from '@/lib/music/netease';
import { signMusicToken } from '@/lib/music/stream-token';
import { cacheSong } from '@/lib/music/cache';
import { guard } from '@/lib/api/music-guard';

const DEFAULT_CANDIDATES = [
  {
    id: 2629771656,
    name: '空山•野马',
    artists: ['Bethybai', '岸炘'],
    artist: 'Bethybai / 岸炘',
    album: '电子空山',
    duration: 212903,
  },
  {
    id: 3472197497,
    name: '空山野马',
    artists: ['傅悦天'],
    artist: '傅悦天',
    album: '空山野马',
    duration: 209536,
  },
  {
    id: 3410138941,
    name: '空山野马（道家仙曲）',
    artists: ['锦鲤音乐'],
    artist: '锦鲤音乐',
    album: '空山野马（道家仙曲）',
    duration: 151740,
  },
] as const;

function siteOrigin(req: Request): string {
  const configured = (process.env.NEXT_PUBLIC_SITE_URL || '').trim().replace(/\/+$/, '');
  if (/^https?:\/\//i.test(configured)) return configured;
  let host = req.headers.get('x-forwarded-host') || req.headers.get('host') || 'shushu.cyou';
  if (/^(127\.0\.0\.1|localhost|\[::1\])(:\d+)?$/i.test(host)) host = 'shushu.cyou';
  const proto = req.headers.get('x-forwarded-proto') || 'https';
  return `${proto}://${host}`;
}

export async function GET(req: Request): Promise<Response> {
  const denied = guard(req);
  if (denied) return denied;

  for (const song of DEFAULT_CANDIDATES) {
    try {
      const play = await getPlayUrl(song.id, 'exhigh');
      if (!play) continue;
      const token = signMusicToken(play.id, play.level);
      const cached = await cacheSong(play).catch(() => null);
      const url = cached
        ? `${siteOrigin(req)}/api/music/cache?token=${encodeURIComponent(token)}`
        : `${siteOrigin(req)}/api/music/stream?token=${encodeURIComponent(token)}`;
      return Response.json(
        {
          song,
          id: play.id,
          url,
          level: play.level,
          br: play.br,
          type: play.type,
          size: play.size,
          proxy: true,
          cached: !!cached,
          isDefault: true,
          cost: 0,
        },
        { headers: { 'Cache-Control': 'no-store' } },
      );
    } catch {
      // try next fallback candidate
    }
  }

  return Response.json(
    { error: 'default_track_unavailable', message: '默认曲《空山野马》暂不可用，请稍后重试' },
    { status: 503, headers: { 'Cache-Control': 'no-store' } },
  );
}
