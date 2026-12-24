/** 歌曲搜索：?q=关键词 → 最多 3 条。Cookie 只在服务端。 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { searchSongs } from '@/lib/music/netease';
import { guard } from '@/lib/api/music-guard';

export async function GET(req: Request): Promise<Response> {
  const denied = guard(req);
  if (denied) return denied;
  const sp = new URL(req.url).searchParams;
  // 兼容两种参数名：网页用 q，Flutter 客户端用 keywords。
  const q = (sp.get('q') || sp.get('keywords') || '').trim();
  if (!q) return Response.json({ songs: [] });
  const limit = Math.min(20, Math.max(1, Number(sp.get('limit')) || 10));
  try {
    const songs = await searchSongs(q, limit);
    return Response.json({ songs }, { headers: { 'Cache-Control': 'no-store' } });
  } catch (e) {
    return Response.json(
      { songs: [], error: e instanceof Error ? e.message : String(e) },
      { status: 500, headers: { 'Cache-Control': 'no-store' } },
    );
  }
}
