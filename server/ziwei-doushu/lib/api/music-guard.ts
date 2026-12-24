/**
 * 音乐接口轻量防护：全局固定窗口限流（共享桶）+ 同源校验。
 * 目的：防止公网任何人滥用网易云账号额度；不阻断站内正常点歌。
 *
 * 同源判定（2026-11-30 修正）：浏览器对同源 GET 请求不携带 Origin 头，
 * 只带 Referer；跨站请求才一定携带非本站 Origin。因此以「请求自身 Host」
 * 为基准：Origin / Referer 至少存在一个，且主机部分必须属于本站；
 * 两者都缺失才视为脚本/服务端调用拒绝。
 */
import { clientIp, rateLimited } from './rate-limit';

const MUSIC_RATE_MAX = Math.max(1, Number(process.env.MUSIC_RATE_LIMIT_PER_MIN) || 30);
const SITE_HOST = (process.env.NEXT_PUBLIC_SITE_URL || '')
  .replace(/^https?:\/\//, '').replace(/\/.*$/, '').toLowerCase();

/** 从 Origin/Referer 头取主机部分；无法解析返回空串（含字面量 "null"）。 */
function headerHost(raw: string | null): string {
  const v = (raw || '').trim().toLowerCase();
  if (!v || v === 'null') return '';
  if (/^https?:\/\//.test(v)) {
    try {
      return new URL(v).host.toLowerCase();
    } catch {
      return '';
    }
  }
  return v.replace(/\/.*$/, '');
}

/** 返回 null 表示放行；否则返回 429/403 响应。 */
export function guard(req: Request): Response | null {
  // 限流：所有来源统一，防止单桶打爆网易云额度
  if (rateLimited(clientIp(req), MUSIC_RATE_MAX)) {
    return new Response(JSON.stringify({ error: '请求过于频繁，请稍后再试' }), {
      status: 429,
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Retry-After': '60' },
    });
  }
  // 同源校验：以请求 Host 为基准，Origin/Referer 任一命中本站即放行；
  // 跨站浏览器请求必带非本站 Origin/Referer，会被拒绝；脚本调用
  // 两者皆缺，同样拒绝。
  const reqHost = (req.headers.get('host') || '').trim().toLowerCase();
  // 安卓/Windows 桌面壳从 appassets.local 读取静态页，再跨源请求本 API；
  // 这两个 Host 只允许壳内使用，不改变公网同源校验。
  const allowed = new Set([
    reqHost,
    SITE_HOST,
    'localhost',
    '127.0.0.1',
    'appassets.local',
    'appassets.androidplatform.net',
  ].filter(Boolean));
  const origin = headerHost(req.headers.get('origin'));
  const referer = headerHost(req.headers.get('referer'));
  if (!origin && !referer) {
    return new Response(JSON.stringify({ error: 'forbidden: missing origin' }), {
      status: 403, headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
  const bad = (origin !== '' && !allowed.has(origin)) || (referer !== '' && !allowed.has(referer));
  if (bad) {
    return new Response(JSON.stringify({ error: 'forbidden: bad origin' }), {
      status: 403, headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
  return null;
}


// 在线点歌每日额度：同一 IP 每天只允许发起 1 次搜索；本地曲库不计入。
const daily = new Map<string, string>();
export function dailyMusicGuard(req: Request): Response | null {
  const ip = clientIp(req) || 'unknown';
  const day = new Date(Date.now() + 8 * 3600_000).toISOString().slice(0, 10);
  if (daily.get(ip) === day) {
    return new Response(JSON.stringify({ error: '今日在线点歌次数已用完，明天再来；本地曲库可继续播放。' }), {
      status: 429,
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Retry-After': '3600' },
    });
  }
  if (daily.size > 5000) daily.clear();
  daily.set(ip, day);
  return null;
}
