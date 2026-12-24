/**
 * 进程内每 IP 固定窗口限流 + 客户端 IP 解析（Node runtime 各 API route 共用）。
 *
 * - 内存 Map 懒清理：超过软上限（500）时把已过期条目一次性清掉，防止长期运行内存泄漏。
 * - 服务直接暴露在服务器端口，没有可信代理注入客户端地址。
 * - 不信任任何客户端提供的 IP 头，统一使用共享桶，避免伪造头绕过限流。
 */

type Bucket = { count: number; resetAt: number };

const RATE_WINDOW_MS = 60_000;
const buckets = new Map<string, Bucket>();

export function rateLimited(ip: string, maxPerMin: number): boolean {
  const now = Date.now();
  if (buckets.size > 500) {
    for (const [k, b] of buckets) {
      if (now > b.resetAt) buckets.delete(k);
    }
  }
  const b = buckets.get(ip);
  if (!b || now > b.resetAt) {
    buckets.set(ip, { count: 1, resetAt: now + RATE_WINDOW_MS });
    return false;
  }
  if (b.count >= Math.max(1, maxPerMin)) return true;
  b.count += 1;
  return false;
}

export function clientIp(_req: Request): string {
  return 'direct';
}

/**
 * AI 解读接口限流键：优先按登录 token 哈希隔离到单个用户，
 * 避免所有用户共用 'direct' 同一个桶导致正常请求互相撞出 429。
 * 无 token 的请求仍归入共享桶。
 */
export function rateLimitKey(req: Request): string {
  const raw = (req.headers.get('x-auth-token') || req.headers.get('authorization') || '').trim();
  if (!raw) return clientIp(req);
  let h = 0x811c9dc5;
  for (let i = 0; i < raw.length; i++) {
    h ^= raw.charCodeAt(i);
    h = Math.imul(h, 0x01000193);
  }
  return `u:${(h >>> 0).toString(36)}`;
}

/** 组装一个 429 JSON 响应 */
export function tooManyRequests(): Response {
  return new Response(JSON.stringify({ error: 'too many requests' }), {
    status: 429,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Retry-After': '60' },
  });
}
