/**
 * 音乐代理短签名：只允许本站换取的播放地址经服务器转发，
 * 避免 /api/music/stream 变成公开的网易云带宽入口。
 */
import { createHmac, timingSafeEqual } from 'crypto';

const SECRET =
  (process.env.MUSIC_PROXY_SECRET || process.env.NETEASE_COOKIE || 'ziwei-music-proxy').trim();

const TTL_SECONDS = 15 * 60;

type Payload = { id: number; level: string; exp: number };

function sign(payload: string): string {
  return createHmac('sha256', SECRET).update(payload).digest('base64url');
}

export function signMusicToken(id: number, level: string): string {
  const exp = Math.floor(Date.now() / 1000) + TTL_SECONDS;
  const payload = `${id}.${level}.${exp}`;
  return `${payload}.${sign(payload)}`;
}

export function verifyMusicToken(token: string | null): Payload | null {
  if (!token) return null;
  const parts = token.split('.');
  if (parts.length !== 4) return null;
  const [rawId, level, rawExp, sig] = parts;
  const id = Number(rawId);
  const exp = Number(rawExp);
  if (!Number.isInteger(id) || id <= 0 || !Number.isFinite(exp) || !level) return null;
  if (exp < Math.floor(Date.now() / 1000)) return null;
  const expected = sign(`${rawId}.${level}.${rawExp}`);
  const a = Buffer.from(sig);
  const b = Buffer.from(expected);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  return { id, level, exp };
}
