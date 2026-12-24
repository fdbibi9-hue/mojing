/** 播放地址：?id=歌曲ID → 服务端换址并签发短签名，音频实际走 /api/music/stream 代理。 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { getPlayUrl } from '@/lib/music/netease';
import { signMusicToken } from '@/lib/music/stream-token';
import { cacheSong } from '@/lib/music/cache';
import { guard } from '@/lib/api/music-guard';

const LEVELS = ['hires', 'lossless', 'exhigh', 'higher', 'standard'] as const;

function siteOrigin(req: Request): string {
  const configured = (process.env.NEXT_PUBLIC_SITE_URL || '').trim().replace(/\/+$/, '');
  if (/^https?:\/\//i.test(configured)) return configured;
  let host = req.headers.get('x-forwarded-host') || req.headers.get('host') || 'shushu.cyou';
  if (/^(127\.0\.0\.1|localhost|\[::1\])(:\d+)?$/i.test(host)) host = 'shushu.cyou';
  const proto = req.headers.get('x-forwarded-proto') || 'http';
  return `${proto}://${host}`;
}

export async function GET(req: Request): Promise<Response> {
  const denied = guard(req);
  if (denied) return denied;
  const sp = new URL(req.url).searchParams;
  const id = Number(sp.get('id'));
  if (!Number.isFinite(id) || id <= 0) {
    return Response.json({ error: 'invalid id' }, { status: 400 });
  }
  // 代理默认 320k mp3：跨公网更稳，也避免把 40MB 无损整首经服务器转发。
  const asked = (sp.get('level') || 'exhigh').toLowerCase();
  const maxLevel = LEVELS.includes(asked as (typeof LEVELS)[number]) ? asked : 'exhigh';
  try {
    const play = await getPlayUrl(id, maxLevel);
    if (!play) return Response.json({ error: 'no playable url' }, { status: 404 });
    const token = signMusicToken(play.id, play.level);
    // 先下载到本机缓存（最多保留 24 小时），App 播的是服务器上的同一个文件。
    const cached = await cacheSong(play).catch(() => null);
    const url = cached
      ? `${siteOrigin(req)}/api/music/cache?token=${encodeURIComponent(token)}`
      : `${siteOrigin(req)}/api/music/stream?token=${encodeURIComponent(token)}`;
    return Response.json(
      { ...play, url, proxy: true, cached: !!cached },
      { headers: { 'Cache-Control': 'no-store' } },
    );
  } catch (e) {
    return Response.json(
      { error: e instanceof Error ? e.message : String(e) },
      { status: 500, headers: { 'Cache-Control': 'no-store' } },
    );
  }
}
