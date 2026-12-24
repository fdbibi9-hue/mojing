/**
 * 墨荆原生内购：服务端直连 MPAY（易支付 V1）+ 认证库记账。
 *
 * 流程：
 *   1. App GET  /api/purchase/packages          套餐列表（服务端定价）
 *   2. App POST /api/purchase/order             创建订单 → 调 MPAY mapi.php 拿收银台地址
 *   3. App GET  /api/purchase/status?outTradeNo 查询订单；顺带向 MPAY 查单，已付则立刻入账
 *   4. MPAY     /api/purchase/notify            异步通知（验签 → 幂等入账 → 返回 success）
 *
 * 订单表 mj_purchase_order 建在 shushu-auth 的 PostgreSQL 里；积分入账写 user.points 与
 * point_transaction（type=purchase, reference=outTradeNo，唯一索引天然幂等）。
 */
import fs from 'node:fs';
import crypto from 'node:crypto';
import { Pool } from 'pg';

export type PurchasePackage = {
  id: string;
  points: number;
  price: string;      // 实付（元，两位小数字符串）
  original: string;   // 划线原价
  tag: string;
  title: string;
  desc: string;
  badge?: string;
  limitOnce?: boolean;
};

/** 套餐与发卡站同价：体验装每人限购 1 次。 */
export const PACKAGES: PurchasePackage[] = [
  { id: 'trial', points: 5000, price: '0.01', original: '0.01', tag: '体验', title: '5000 积分 · 体验装', desc: '首次体验专享，每人限购 1 次', badge: '限购 1 次', limitOnce: true },
  { id: 'p3000', points: 3000, price: '24.00', original: '30.00', tag: '轻量', title: '3000 积分', desc: '日常快速解读，够用一阵', badge: '8 折' },
  { id: 'p10000', points: 10000, price: '70.00', original: '100.00', tag: '常用', title: '10000 积分', desc: '完整解读与合盘一起用', badge: '7 折' },
  { id: 'p20000', points: 20000, price: '120.00', original: '200.00', tag: '进阶', title: '20000 积分', desc: '深度排盘与专题解读', badge: '6 折' },
  { id: 'p50000', points: 50000, price: '250.00', original: '500.00', tag: '长期', title: '50000 积分', desc: '整月乃至整季深度使用', badge: '5 折' },
];

function findPackage(id: string): PurchasePackage | undefined {
  return PACKAGES.find((p) => p.id === id);
}

// ── 配置读取（只在服务端；不写进仓库） ──────────────────────────────

function parseEnvFile(file: string): Record<string, string> {
  const out: Record<string, string> = {};
  try {
    for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
      const m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$/);
      if (!m) continue;
      let v = m[2];
      if (v.length > 1 && ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'")))) {
        v = v.slice(1, -1);
      }
      out[m[1]] = v;
    }
  } catch { /* ignore */ }
  return out;
}

type PayConfig = { pid: string; key: string; base: string; publicBase: string; notifyUrl: string; returnUrl: string; site: string };

let _payConfig: PayConfig | null = null;
function payConfig(): PayConfig {
  if (_payConfig) return _payConfig;
  const f = parseEnvFile('/etc/mojing-purchase.env');
  const pid = f.MPAY_PID || process.env.MPAY_PID || '1001';
  const key = f.MPAY_KEY || process.env.MPAY_KEY || '';
  const base = (f.MPAY_BASE || process.env.MPAY_BASE || 'http://127.0.0.1:18082').replace(/\/+$/, '');
  const publicBase = (f.MPAY_PUBLIC_BASE || process.env.MPAY_PUBLIC_BASE || 'https://shushu.cyou').replace(/\/+$/, '');
  const site = (f.MOJING_SITE || process.env.MOJING_SITE || 'https://shushu.cyou').replace(/\/+$/, '');
  _payConfig = {
    pid,
    key,
    base,
    publicBase,
    notifyUrl: `${site}/api/purchase/notify`,
    returnUrl: `${site}/api/purchase/return`,
    site,
  };
  return _payConfig;
}

export function payConfigured(): boolean {
  return payConfig().key.length > 0;
}

export const AUTH_SERVICE_URL = (process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100').replace(/\/+$/, '');

// ── 数据库 ──────────────────────────────────────────────────────────

let _pool: Pool | null = null;
function pool(): Pool {
  if (_pool) return _pool;
  const env = parseEnvFile('/opt/shushu-auth/.env');
  _pool = new Pool({
    host: env.DATABASE_HOST || process.env.DATABASE_HOST || '127.0.0.1',
    port: Number(env.DATABASE_PORT || process.env.DATABASE_PORT || 5432),
    user: env.DATABASE_USERNAME || process.env.DATABASE_USERNAME || 'shushu_auth',
    password: env.DATABASE_PASSWORD || process.env.DATABASE_PASSWORD || '',
    database: env.DATABASE_NAME || process.env.DATABASE_NAME || 'shushu_auth',
    max: 4,
  });
  return _pool;
}

let _schemaReady = false;
export async function ensurePurchaseSchema(): Promise<void> {
  if (_schemaReady) return;
  await pool().query(`
    CREATE TABLE IF NOT EXISTS mj_purchase_order (
      out_trade_no varchar(64) PRIMARY KEY,
      user_id integer NOT NULL,
      package_id varchar(24) NOT NULL,
      package_title text,
      points integer NOT NULL,
      money numeric(10,2) NOT NULL,
      pay_type varchar(16),
      status varchar(16) NOT NULL DEFAULT 'pending',
      trade_no text,
      created_at timestamptz NOT NULL DEFAULT now(),
      paid_at timestamptz
    );
    CREATE INDEX IF NOT EXISTS idx_mj_purchase_order_user ON mj_purchase_order(user_id, created_at DESC);
  `);
  _schemaReady = true;
}

// ── 认证 ────────────────────────────────────────────────────────────

export type AuthUser = { id: number; email?: string; points?: number };

export async function authUser(req: Request): Promise<{ user?: AuthUser; error?: Response }> {
  const token = (req.headers.get('x-auth-token') || '').trim() ||
    (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '').trim();
  if (!token) {
    return { error: Response.json({ error: 'login_required', message: '请先登录后再充值。' }, { status: 401 }) };
  }
  try {
    const res = await fetch(`${AUTH_SERVICE_URL}/api/v1/auth/me`, {
      headers: { Authorization: `Bearer ${token}` },
      cache: 'no-store',
      signal: AbortSignal.timeout(8000),
    });
    if (res.status === 401) {
      return { error: Response.json({ error: 'login_expired', message: '登录已过期，请重新登录。' }, { status: 401 }) };
    }
    if (!res.ok) {
      return { error: Response.json({ error: 'auth_unavailable', message: '登录服务暂时不可用，请稍后再试。' }, { status: 503 }) };
    }
    const data = await res.json().catch(() => null);
    const id = Number(data?.id ?? data?.user?.id ?? 0);
    if (!id) {
      return { error: Response.json({ error: 'login_required', message: '请先登录后再充值。' }, { status: 401 }) };
    }
    return { user: { id, email: data?.email, points: Number(data?.points ?? 0) } };
  } catch {
    return { error: Response.json({ error: 'auth_unavailable', message: '登录服务暂时不可用，请稍后再试。' }, { status: 503 }) };
  }
}

// ── 易支付 V1 签名 ──────────────────────────────────────────────────

export function epaySign(params: Record<string, string>, key: string): string {
  const clean: Record<string, string> = {};
  for (const [k, v] of Object.entries(params)) {
    if (k === 'sign' || k === 'sign_type') continue;
    if (v === null || v === undefined || v === '') continue;
    clean[k] = String(v);
  }
  const names = Object.keys(clean).sort();
  const raw = names.map((n) => `${n}=${clean[n]}`).join('&') + key;
  return crypto.createHash('md5').update(raw, 'utf8').digest('hex');
}

export function verifyNotify(params: Record<string, string>): boolean {
  const cfg = payConfig();
  if (!cfg.key) return false;
  const sign = (params.sign || '').toLowerCase();
  if (!/^[0-9a-f]{32}$/.test(sign)) return false;
  const expect = epaySign(params, cfg.key);
  try {
    return crypto.timingSafeEqual(Buffer.from(sign, 'utf8'), Buffer.from(expect, 'utf8'));
  } catch {
    return false;
  }
}

// ── 调 MPAY 下单 / 查单 ─────────────────────────────────────────────

export type MpayCreateResult = { ok: true; payUrl: string; tradeNo: string } | { ok: false; message: string };

export async function mpayCreate(input: {
  outTradeNo: string;
  name: string;
  money: string;
  type: 'alipay' | 'wxpay';
  clientIp: string;
  userId: number;
}): Promise<MpayCreateResult> {
  const cfg = payConfig();
  if (!cfg.key) return { ok: false, message: '支付通道尚未配置，请联系客服。' };
  const params: Record<string, string> = {
    pid: cfg.pid,
    out_trade_no: input.outTradeNo,
    name: input.name,
    money: input.money,
    type: input.type,
    clientip: input.clientIp || '127.0.0.1',
    device: 'mobile',
    notify_url: cfg.notifyUrl,
    return_url: cfg.returnUrl,
    param: `uid_${input.userId}`,
  };
  params.sign = epaySign(params, cfg.key);
  params.sign_type = 'MD5';
  const body = new URLSearchParams(params).toString();
  let res: Response;
  try {
    res = await fetch(`${cfg.base}/mapi.php`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body,
      cache: 'no-store',
      signal: AbortSignal.timeout(15000),
    });
  } catch {
    return { ok: false, message: '支付网关连接超时，请稍后重试；如已扣款请勿重复支付。' };
  }
  const data = await res.json().catch(() => null);
  if (!res.ok || !data || Number(data.code) !== 1 || !data.payurl) {
    return { ok: false, message: (data && (data.msg || data.message)) || `支付下单失败（HTTP ${res.status}）` };
  }
  // MPAY 在服务端内网地址下会返回 http://127.0.0.1/cashier/...，改写为对外的收款域名
  let payUrl = String(data.payurl);
  try {
    const u = new URL(payUrl);
    payUrl = `${cfg.publicBase}${u.pathname}${u.search}`;
  } catch { /* 保留原值 */ }
  return { ok: true, payUrl, tradeNo: String(data.trade_no || '') };
}

export type MpayOrderState = { ok: true; status: number; money: string; tradeNo: string } | { ok: false };

export async function mpayQuery(outTradeNo: string): Promise<MpayOrderState> {
  const cfg = payConfig();
  if (!cfg.key) return { ok: false };
  const body = new URLSearchParams({ act: 'order', pid: cfg.pid, key: cfg.key, out_trade_no: outTradeNo }).toString();
  try {
    const res = await fetch(`${cfg.base}/api.php`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body,
      cache: 'no-store',
      signal: AbortSignal.timeout(8000),
    });
    const data = await res.json().catch(() => null);
    if (!data || Number(data.code) !== 1) return { ok: false };
    return {
      ok: true,
      status: Number(data.status) === 1 ? 1 : 0,
      money: String(data.money ?? ''),
      tradeNo: String(data.trade_no ?? ''),
    };
  } catch {
    return { ok: false };
  }
}

// ── 订单落库 / 入账 ─────────────────────────────────────────────────

export type OrderRow = {
  out_trade_no: string;
  user_id: number;
  package_id: string;
  package_title: string | null;
  points: number;
  money: string;
  status: string;
  trade_no: string | null;
  created_at: string;
  paid_at: string | null;
};

export async function getOrder(outTradeNo: string): Promise<OrderRow | null> {
  await ensurePurchaseSchema();
  const r = await pool().query('SELECT * FROM mj_purchase_order WHERE out_trade_no = $1', [outTradeNo]);
  return (r.rows[0] as OrderRow) || null;
}

export async function countPaidTrial(userId: number): Promise<number> {
  await ensurePurchaseSchema();
  const r = await pool().query(
    "SELECT count(*)::int AS n FROM mj_purchase_order WHERE user_id = $1 AND package_id = 'trial' AND status = 'paid'",
    [userId],
  );
  return Number(r.rows[0]?.n || 0);
}

export async function createPendingOrder(input: {
  outTradeNo: string;
  userId: number;
  pkg: PurchasePackage;
  payType: string;
}): Promise<void> {
  await ensurePurchaseSchema();
  await pool().query(
    `INSERT INTO mj_purchase_order (out_trade_no, user_id, package_id, package_title, points, money, pay_type, status)
     VALUES ($1,$2,$3,$4,$5,$6,$7,'pending')`,
    [input.outTradeNo, input.userId, input.pkg.id, input.pkg.title, input.pkg.points, input.pkg.price, input.payType],
  );
}

export type SettleResult = { credited: boolean; alreadyPaid: boolean; balance: number };

/**
 * 幂等入账：只有 pending → paid 的那一次会加积分；重复调用返回 alreadyPaid。
 * 金额校验在调用方完成。
 */
export async function settleOrder(outTradeNo: string, tradeNo: string): Promise<SettleResult> {
  await ensurePurchaseSchema();
  const client = await pool().connect();
  try {
    await client.query('BEGIN');
    const sel = await client.query('SELECT * FROM mj_purchase_order WHERE out_trade_no = $1 FOR UPDATE', [outTradeNo]);
    const order = sel.rows[0] as OrderRow | undefined;
    if (!order) {
      await client.query('ROLLBACK');
      return { credited: false, alreadyPaid: false, balance: 0 };
    }
    const u = await client.query('SELECT points FROM "user" WHERE id = $1 FOR UPDATE', [order.user_id]);
    if (!u.rows[0]) {
      await client.query('ROLLBACK');
      return { credited: false, alreadyPaid: false, balance: 0 };
    }
    if (order.status === 'paid') {
      await client.query('COMMIT');
      return { credited: false, alreadyPaid: true, balance: Number(u.rows[0].points || 0) };
    }
    const balance = Number(u.rows[0].points || 0) + Number(order.points);
    await client.query('UPDATE "user" SET points = $1 WHERE id = $2', [balance, order.user_id]);
    await client.query(
      `UPDATE mj_purchase_order SET status = 'paid', trade_no = $1, paid_at = now() WHERE out_trade_no = $2`,
      [tradeNo || order.trade_no || '', outTradeNo],
    );
    // 唯一索引 UQ_point_transaction_user_type_reference：重复 reference 不重复记账
    await client.query(
      `INSERT INTO point_transaction ("userId", amount, type, reference, "balanceAfter", metadata, "createdAt")
       VALUES ($1, $2, 'purchase', $3, $4, $5::jsonb, now())
       ON CONFLICT ("userId", type, reference) DO NOTHING`,
      [
        order.user_id,
        Number(order.points),
        outTradeNo,
        balance,
        JSON.stringify({ packageId: order.package_id, title: order.package_title, money: order.money, tradeNo }),
      ],
    );
    await client.query('COMMIT');
    return { credited: true, alreadyPaid: false, balance };
  } catch (e) {
    try { await client.query('ROLLBACK'); } catch { /* ignore */ }
    throw e;
  } finally {
    client.release();
  }
}

export { findPackage };