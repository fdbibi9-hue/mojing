/**
 * 在线点歌缓存：服务器用网易云 Cookie 换到地址后下载到本机，
 * 只保留 24 小时；App 从 /api/music/cache 取同一个文件。
 */
import { promises as fs } from 'fs';
import path from 'path';
import type { PlayUrl } from './netease';
import { NETEASE_REFERER, NETEASE_UA } from './netease';

const DIR = process.env.MUSIC_CACHE_DIR || '/tmp/shushu-music';
const TTL_MS = 24 * 60 * 60 * 1000;
const MAX_BYTES = 40 * 1024 * 1024;

export async function ensureCacheDir() {
  await fs.mkdir(DIR, { recursive: true });
}

export async function cleanupMusicCache() {
  try {
    await ensureCacheDir();
    const now = Date.now();
    const names = await fs.readdir(DIR);
    await Promise.all(names.map(async (name) => {
      const p = path.join(DIR, name);
      try {
        const st = await fs.stat(p);
        if (st.isFile() && now - st.mtimeMs > TTL_MS) await fs.unlink(p);
      } catch { /* ignore */ }
    }));
  } catch { /* ignore */ }
}

export async function cacheSong(play: PlayUrl): Promise<string | null> {
  await ensureCacheDir();
  await cleanupMusicCache();
  const ext = /flac/i.test(play.type) ? 'flac' : 'mp3';
  const target = path.join(DIR, `${play.id}-${play.level}.${ext}`);
  try {
    const st = await fs.stat(target);
    if (st.size > 0 && Date.now() - st.mtimeMs <= TTL_MS) return target;
  } catch { /* miss */ }

  const res = await fetch(play.url, {
    headers: { 'User-Agent': NETEASE_UA, Referer: NETEASE_REFERER, Accept: '*/*' },
    signal: AbortSignal.timeout(30000),
    cache: 'no-store',
  });
  if (!res.ok || !res.body) return null;
  const buf = Buffer.from(await res.arrayBuffer());
  if (!buf.length || buf.length > MAX_BYTES) return null;
  const tmp = target + '.part';
  await fs.writeFile(tmp, buf);
  await fs.rename(tmp, target);
  return target;
}

export async function findCached(id: number, level: string): Promise<string | null> {
  await ensureCacheDir();
  for (const ext of ['mp3', 'flac']) {
    const p = path.join(DIR, `${id}-${level}.${ext}`);
    try {
      const st = await fs.stat(p);
      if (st.size > 0 && Date.now() - st.mtimeMs <= TTL_MS) return p;
      if (Date.now() - st.mtimeMs > TTL_MS) await fs.unlink(p).catch(() => {});
    } catch { /* miss */ }
  }
  return null;
}
