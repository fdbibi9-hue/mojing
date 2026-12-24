/** 本地缓存的在线歌曲：只接受本站签发的短 token，支持 Range。 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { promises as fs } from 'fs';
import { verifyMusicToken } from '@/lib/music/stream-token';
import { findCached } from '@/lib/music/cache';

export async function GET(req: Request): Promise<Response> {
  const token = new URL(req.url).searchParams.get('token');
  const payload = verifyMusicToken(token);
  if (!payload) return new Response('invalid token', { status: 403 });
  const file = await findCached(payload.id, payload.level);
  if (!file) return new Response('not cached', { status: 404 });
  const st = await fs.stat(file);
  const type = file.endsWith('.flac') ? 'audio/flac' : 'audio/mpeg';
  const sp = new URL(req.url).searchParams;
  const download = sp.get('download') === '1';
  const filename = (sp.get('name') || 'shushu-music.mp3')
    .replace(/[\\/:*?"<>|\r\n]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 120) || 'shushu-music.mp3';
  const disposition = download
    ? `attachment; filename="shushu-music.mp3"; filename*=UTF-8''${encodeURIComponent(filename)}`
    : '';
  const range = req.headers.get('range');
  if (range) {
    const m = /^bytes=(\d*)-(\d*)$/.exec(range);
    if (m) {
      const start = m[1] ? Number(m[1]) : 0;
      const end = m[2] ? Number(m[2]) : st.size - 1;
      if (start >= 0 && end < st.size && start <= end) {
        const data = await fs.readFile(file);
        return new Response(data.subarray(start, end + 1), {
          status: 206,
          headers: {
            'Content-Type': type,
            'Content-Range': `bytes ${start}-${end}/${st.size}`,
            'Accept-Ranges': 'bytes',
            'Content-Length': String(end - start + 1),
            'Cache-Control': download ? 'private, no-store' : 'private, max-age=3600',
            ...(disposition ? { 'Content-Disposition': disposition } : {}),
            'Access-Control-Allow-Origin': '*',
          },
        });
      }
    }
  }
  const data = await fs.readFile(file);
  return new Response(data, {
    headers: {
      'Content-Type': type,
      'Content-Length': String(st.size),
      'Accept-Ranges': 'bytes',
      'Cache-Control': download ? 'private, no-store' : 'private, max-age=3600',
      ...(disposition ? { 'Content-Disposition': disposition } : {}),
      'Access-Control-Allow-Origin': '*',
    },
  });
}
