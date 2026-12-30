/**
 * Cloudflare Turnstile 人机验证（仅针对 Web 浏览器端请求）。
 *
 * - 公开 Site Key：TURNSTILE_SITE_KEY / NEXT_PUBLIC_TURNSTILE_SITE_KEY
 * - 私密 Secret：TURNSTILE_SECRET_KEY（只在服务端使用，不下发前端）
 * - 已发布的原生客户端（墨荆 App：UA「MojingApp/…」、Dart「Dart/…」；运维 App：UA「MojingOps/…」）
 *   以及脚本/服务端调用不带浏览器特征，不做 Turnstile 校验，保持原有行为。
 */

const SITEVERIFY_URL = 'https://challenges.cloudflare.com/turnstile/v0/siteverify';
const WEB_HOSTS = new Set(['shushu.cyou', 'www.shushu.cyou']);
const NATIVE_UA = /^(MojingApp\/|MojingOps\/|Dart\/)/i;

export function turnstileSiteKey(): string {
  return (process.env.TURNSTILE_SITE_KEY || process.env.NEXT_PUBLIC_TURNSTILE_SITE_KEY || '').trim();
}

function turnstileSecret(): string {
  return (process.env.TURNSTILE_SECRET_KEY || '').trim();
}

export function turnstileConfigured(): boolean {
  return Boolean(turnstileSiteKey() && turnstileSecret());
}

function hostOf(value: string | null): string {
  if (!value) return '';
  try { return new URL(value).hostname.toLowerCase(); } catch { return ''; }
}

/** 判断请求是否来自本站网页（浏览器）。原生 App 与非浏览器客户端返回 false。 */
export function isWebBrowserRequest(req: Request): boolean {
  const ua = req.headers.get('user-agent') || '';
  if (NATIVE_UA.test(ua) || /mojingops/i.test(ua)) return false;
  if (WEB_HOSTS.has(hostOf(req.headers.get('origin')))) return true;
  if (WEB_HOSTS.has(hostOf(req.headers.get('referer')))) return true;
  const sfs = (req.headers.get('sec-fetch-site') || '').toLowerCase();
  if (sfs && /mozilla\//i.test(ua)) return true;
  return false;
}

function clientIp(req: Request): string {
  return (req.headers.get('cf-connecting-ip') || '').trim()
    || (req.headers.get('x-forwarded-for') || '').split(',')[0].trim()
    || (req.headers.get('x-real-ip') || '').trim();
}

export type TurnstileResult = { ok: true } | { ok: false; reason: 'missing' | 'invalid' | 'unavailable' };

export function turnstileTokenFrom(req: Request, body: unknown): string {
  const h = (req.headers.get('cf-turnstile-response') || req.headers.get('x-turnstile-token') || '').trim();
  if (h) return h.slice(0, 4096);
  if (body && typeof body === 'object') {
    const b = body as Record<string, unknown>;
    const t = b.turnstileToken ?? b['cf-turnstile-response'];
    if (typeof t === 'string') return t.trim().slice(0, 4096);
  }
  return '';
}

export async function verifyTurnstileToken(token: string, req: Request, expectedAction?: string): Promise<TurnstileResult> {
  if (!token) return { ok: false, reason: 'missing' };
  const secret = turnstileSecret();
  if (!secret) return { ok: false, reason: 'unavailable' };
  const form = new URLSearchParams({ secret, response: token });
  const ip = clientIp(req);
  if (ip) form.set('remoteip', ip);
  try {
    const res = await fetch(SITEVERIFY_URL, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: form.toString(),
      cache: 'no-store',
      signal: AbortSignal.timeout(8000),
    });
    if (!res.ok) return { ok: false, reason: 'unavailable' };
    const data = (await res.json().catch(() => null)) as { success?: boolean; hostname?: string; action?: string; 'error-codes'?: string[] } | null;
    if (!data || data.success !== true) {
      const codes = data?.['error-codes'] || [];
      if (codes.includes('internal-error') || codes.includes('missing-input-secret') || codes.includes('invalid-input-secret')) {
        console.warn('[turnstile] siteverify error codes:', codes.join(','));
        if (codes.includes('missing-input-secret') || codes.includes('invalid-input-secret')) return { ok: false, reason: 'unavailable' };
      }
      return { ok: false, reason: 'invalid' };
    }
    if (data.hostname && !WEB_HOSTS.has(String(data.hostname).toLowerCase())) return { ok: false, reason: 'invalid' };
    if (expectedAction && data.action && data.action !== expectedAction) return { ok: false, reason: 'invalid' };
    return { ok: true };
  } catch {
    return { ok: false, reason: 'unavailable' };
  }
}

export function turnstileMessage(reason: 'missing' | 'invalid' | 'unavailable'): string {
  if (reason === 'missing') return '请先完成人机验证';
  if (reason === 'invalid') return '人机验证未通过或已过期，请重新验证';
  return '人机验证服务暂时不可用，请稍后再试';
}
