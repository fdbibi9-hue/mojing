/**
 * 网易云音乐服务端客户端（Cookie 只在服务端，绝不返回前端）。
 * 用 music.163.com 的非加密 web API：
 *  - 搜索：/api/search/get/web
 *  - 播放 URL：/api/song/enhance/player/url/v1（hires → lossless → exhigh 自动降级）
 */
export const runtime = 'nodejs';

export type MusicHit = {
  id: number;
  name: string;
  artist: string;
  artists?: string[];
  album: string;
  picUrl: string;
  duration: number;
  fee?: number;
};

export type PlayUrl = {
  id: number;
  url: string;
  level: string;   // hires / lossless / exhigh / higher / standard
  br: number;      // 比特率
  type: string;    // flac / mp3
  size: number;
};

const COOKIE = (process.env.NETEASE_COOKIE || '').trim();
export const HAS_VIP_COOKIE = COOKIE.includes('MUSIC_U=');
export const NETEASE_UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36';
export const NETEASE_REFERER = 'https://music.163.com/';
const UA = NETEASE_UA;

/** 只允许代理网易云音乐 CDN，防止 /api/music/stream 被拿来做任意 URL 转发。 */
export function isAllowedMusicCdn(url: string): boolean {
  try {
    const host = new URL(url).hostname.toLowerCase();
    return host === 'music.126.net' || host.endsWith('.music.126.net');
  } catch {
    return false;
  }
}

async function webApi(path: string, form: Record<string, string>): Promise<any> {
  const body = Object.entries(form)
    .map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(v)}`)
    .join('&');
  const res = await fetch(`https://music.163.com${path}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-www-form-urlencoded',
      ...(COOKIE ? { Cookie: COOKIE } : {}),
      Referer: 'https://music.163.com/',
      'User-Agent': UA,
    },
    body,
    signal: AbortSignal.timeout(15000),
    cache: 'no-store',
  });
  if (!res.ok) throw new Error(`网易云 HTTP ${res.status}`);
  return res.json();
}

/** 搜索歌曲，最多 limit 条（默认 3）。 */
export async function searchSongs(keyword: string, limit = 3): Promise<MusicHit[]> {
  const want = Math.max(1, Math.min(20, limit));
  const data = await webApi('/api/search/get/web', {
    s: keyword,
    type: '1',
    offset: '0',
    limit: String(Math.min(60, Math.max(want * 4, 20))),
  });
  const songs = data?.result?.songs;
  if (!Array.isArray(songs)) return [];
  const hits: MusicHit[] = songs.map((s: any) => {
    const names: string[] = Array.isArray(s.artists)
      ? s.artists.map((a: any) => String(a.name || '')).filter(Boolean)
      : (s.artist?.name ? [String(s.artist.name)] : []);
    return {
      id: Number(s.id),
      name: String(s.name || ''),
      artist: names.join(' / '),
      artists: names,
      album: String(s.album?.name || ''),
      picUrl: String(s.album?.picUrl || s.album?.blurPicUrl || ''),
      duration: Number(s.duration || 0),
      fee: Number(s.fee || 0),
    };
  });
  // fee 0=免费 8=非会员免费：没有登录 Cookie 也能拿到播放地址；
  // fee 1=会员 4=付费专辑 会 404，过滤掉，免得用户点了播不出来。
  // 配置有效网易云会员 Cookie（含 MUSIC_U）时放行 fee=1 会员歌曲，仅过滤需单独购买的数字专辑 fee=4。
  return hits.filter((h) => h.id > 0 && h.fee !== 4 && (HAS_VIP_COOKIE || h.fee !== 1)).slice(0, want);
}

/** 取最高音质播放地址：hires → lossless → exhigh → higher → standard。maxLevel 封顶（手机 WebView 用 exhigh，部分机型 FLAC 解码发闷）。 */
export async function getPlayUrl(id: number, maxLevel?: string): Promise<PlayUrl | null> {
  const all = ['hires', 'lossless', 'exhigh', 'higher', 'standard'];
  const cap = all.indexOf(maxLevel || '');
  const levels = cap >= 0 ? all.slice(cap) : all;
  let fallback: PlayUrl | null = null;
  for (const level of levels) {
    try {
      const data = await webApi('/api/song/enhance/player/url/v1', {
        ids: `[${id}]`,
        level,
        encodeType: 'flac',
      });
      const info = data?.data?.[0];
      if (!info || info.code !== 200 || !info.url) continue;
      const hit: PlayUrl = {
        id,
        url: String(info.url),
        level,
        br: Number(info.br || 0),
        type: String(info.type || 'mp3'),
        size: Number(info.size || 0),
      };
      if (level === 'hires' || level === 'lossless') return hit; // 最高音质直接返回
      if (!fallback) fallback = hit;
    } catch {
      // 某个 level 失败就试下一个
    }
  }
  return fallback;
}
