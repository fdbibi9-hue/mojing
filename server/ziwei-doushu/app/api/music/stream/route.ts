/**
 * 音频代理：浏览器/桌面壳只访问本站，服务器带 Cookie 换址并转发网易 CDN。
 * 支持 Range（拖动进度条）与 206，不把 Cookie、CDN 地址暴露给前端。
 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { getPlayUrl, isAllowedMusicCdn, NETEASE_REFERER, NETEASE_UA } from '@/lib/music/netease';
import { verifyMusicToken } from '@/lib/music/stream-token';

const LEVELS = new Set(['hires', 'lossless', 'exhigh', 'higher', 'standard']);

export async function GET(req: Request): Promise<Response> {
  const sp = new URL(req.url).searchParams;
  const token = sp.get('token');
  const payload = verifyMusicToken(token);
  if (!payload || !LEVELS.has(payload.level)) {
    return Response.json({ error: 'invalid or expired token' }, { status: 403 });
  }

  try {
    const play = await getPlayUrl(payload.id, payload.level);
    if (!play || !isAllowedMusicCdn(play.url)) {
      return Response.json({ error: 'no playable url' }, { status: 404 });
    }

    const headers: Record<string, string> = {
      'User-Agent': NETEASE_UA,
      Referer: NETEASE_REFERER,
      Accept: req.headers.get('accept') || '*/*',
    };
    const range = req.headers.get('range');
    if (range) headers.Range = range;
    const ifRange = req.headers.get('if-range');
    if (ifRange) headers['If-Range'] = ifRange;

    const upstream = await fetch(play.url, {
      method: 'GET',
      headers,
      redirect: 'follow',
      cache: 'no-store',
    });
    if (!upstream.ok && upstream.status !== 206) {
      return Response.json({ error: `upstream ${upstream.status}` }, { status: 502 });
    }
    if (!upstream.body) {
      return Response.json({ error: 'empty upstream body' }, { status: 502 });
    }

    const out = new Headers();
    for (const key of ['content-type', 'content-length', 'content-range', 'accept-ranges', 'etag', 'last-modified']) {
      const value = upstream.headers.get(key);
      if (value) out.set(key, value);
    }
    if (!out.has('content-type')) out.set('content-type', play.type === 'flac' ? 'audio/flac' : 'audio/mpeg');
    if (!out.has('accept-ranges')) out.set('accept-ranges', 'bytes');
    out.set('Cache-Control', 'private, max-age=600');
    if (sp.get('download') === '1') {
      const filename = (sp.get('name') || 'shushu-music.mp3')
        .replace(/[\\/:*?"<>|\r\n]/g, ' ')
        .replace(/\s+/g, ' ')
        .trim()
        .slice(0, 120) || 'shushu-music.mp3';
      out.set('Content-Disposition', `attachment; filename="shushu-music.mp3"; filename*=UTF-8''${encodeURIComponent(filename)}`);
    }
    out.set('Access-Control-Allow-Origin', '*');

    return new Response(upstream.body, { status: upstream.status, headers: out });
  } catch (e) {
    return Response.json(
      { error: e instanceof Error ? e.message : String(e) },
      { status: 502 },
    );
  }
}
