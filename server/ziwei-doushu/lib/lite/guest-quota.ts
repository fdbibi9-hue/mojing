/**
 * 墨荆线上简易版 · 未登录访客「快速解读」限次（服务端真实计数）。
 *
 * 规则：未登录访客仅可免费体验 1 次快速解读。
 * 计数同时按「访客 HttpOnly Cookie 标识」与「客户端 IP」记录，任一维度已用满即拦截，
 * 清 Cookie 或换 Cookie 不能绕过同 IP 限制；计数持久化到磁盘，服务重启不丢失。
 * 仅供 /api/lite/interpret 使用，不改变 App 现有接口的登录与积分逻辑。
 */
import { promises as fs } from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

export const LITE_GUEST_COOKIE = 'mj_lite_guest';
export const LITE_GUEST_LIMIT = 1;
const COOKIE_MAX_AGE = 365 * 24 * 3600;
const RETAIN_MS = 180 * 24 * 3600 * 1000;

const STORE_FILE = process.env.LITE_GUEST_STORE
  || path.join(process.cwd(), 'data', 'lite-guest-usage.json');

type Store = { cookies: Record<string, number>; ips: Record<string, number> };

let cache: Store | null = null;
let chain: Promise<unknown> = Promise.resolve();

function withLock<T>(fn: () => Promise<T>): Promise<T> {
  const run = chain.then(fn, fn);
  chain = run.catch(() => undefined);
  return run;
}

async function load(): Promise<Store> {
  if (cache) return cache;
  try {
    const raw = await fs.readFile(STORE_FILE, 'utf8');
    const parsed = JSON.parse(raw) as Partial<Store>;
    cache = { cookies: parsed.cookies || {}, ips: parsed.ips || {} };
  } catch {
    cache = { cookies: {}, ips: {} };
  }
  return cache;
}

async function save(store: Store): Promise<void> {
  const cutoff = Date.now() - RETAIN_MS;
  for (const bag of [store.cookies, store.ips]) {
    for (const k of Object.keys(bag)) if (bag[k] < cutoff) delete bag[k];
  }
  await fs.mkdir(path.dirname(STORE_FILE), { recursive: true });
  const tmp = STORE_FILE + '.tmp';
  await fs.writeFile(tmp, JSON.stringify(store), { mode: 0o600 });
  await fs.rename(tmp, STORE_FILE);
}

/** IPv6 按 /64 前缀归并：同一宽带/手机网络的隐私地址轮换仍视为同一访客来源。 */
export function normalizeIp(ip: string): string {
  const mapped = ip.toLowerCase().replace(/^::ffff:(\d+\.\d+\.\d+\.\d+)$/, '$1');
  if (!mapped.includes(':')) return mapped;
  const [head, tail] = mapped.split('::');
  const h = head ? head.split(':') : [];
  const t = tail !== undefined && tail ? tail.split(':') : [];
  const missing = 8 - h.length - t.length;
  const full = tail !== undefined ? [...h, ...Array(Math.max(0, missing)).fill('0'), ...t] : h;
  if (full.length < 4) return mapped;
  return full.slice(0, 4).map((x) => (x || '0').replace(/^0+(?=.)/, '')).join(':') + '::/64';
}

function hash(v: string): string {
  return crypto.createHash('sha256').update('mojing-lite:' + v).digest('hex').slice(0, 32);
}

export function clientIpOf(req: Request): string {
  const cf = (req.headers.get('cf-connecting-ip') || '').trim();
  const real = (req.headers.get('x-real-ip') || '').trim();
  const xff = (req.headers.get('x-forwarded-for') || '').split(',')[0].trim();
  const ip = (cf || real || xff || 'unknown').replace(/[^0-9a-fA-F:.]/g, '').slice(0, 64) || 'unknown';
  return normalizeIp(ip);
}

function readCookie(req: Request, name: string): string {
  const raw = req.headers.get('cookie') || '';
  for (const part of raw.split(';')) {
    const i = part.indexOf('=');
    if (i < 0) continue;
    if (part.slice(0, i).trim() === name) return decodeURIComponent(part.slice(i + 1).trim());
  }
  return '';
}

export type GuestIdentity = { cookieId: string; isNew: boolean; ip: string };

export function guestIdentity(req: Request): GuestIdentity {
  const existing = readCookie(req, LITE_GUEST_COOKIE);
  const valid = /^[a-f0-9]{32}$/.test(existing);
  return {
    cookieId: valid ? existing : crypto.randomBytes(16).toString('hex'),
    isNew: !valid,
    ip: clientIpOf(req),
  };
}

export function guestCookieHeader(id: GuestIdentity): string | null {
  if (!id.isNew) return null;
  return `${LITE_GUEST_COOKIE}=${id.cookieId}; Path=/; Max-Age=${COOKIE_MAX_AGE}; HttpOnly; Secure; SameSite=Lax`;
}

export async function guestUsed(id: GuestIdentity): Promise<boolean> {
  const store = await load();
  return (store.cookies[hash('c:' + id.cookieId)] || 0) >= LITE_GUEST_LIMIT
    || (store.ips[hash('i:' + id.ip)] || 0) >= LITE_GUEST_LIMIT;
}

/** 预占一次额度：成功返回 release（失败时退回）；已用满返回 null。 */
export async function reserveGuestUse(id: GuestIdentity): Promise<null | (() => Promise<void>)> {
  return withLock(async () => {
    const store = await load();
    const ck = hash('c:' + id.cookieId);
    const ik = hash('i:' + id.ip);
    if ((store.cookies[ck] || 0) >= LITE_GUEST_LIMIT || (store.ips[ik] || 0) >= LITE_GUEST_LIMIT) return null;
    const now = Date.now();
    store.cookies[ck] = now;
    store.ips[ik] = now;
    await save(store);
    return async () => {
      await withLock(async () => {
        const s = await load();
        if (s.cookies[ck] === now) delete s.cookies[ck];
        if (s.ips[ik] === now) delete s.ips[ik];
        await save(s);
      });
    };
  });
}
