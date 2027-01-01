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

import {
  findModelPackageForSettlement,
  findSellableModelPackage,
  findSellablePackage,
  loadCatalog,
  type ModelGroupPackage,
  type PurchasePackage,
} from './catalog';
import { getEffectiveGroupsForUser } from '@/lib/ai/model-access';

// 套餐价格统一来自 data/app-remote-config.json（见 ./catalog），每次调用重新读取。
export { catalogUnavailable, type Catalog, type ModelGroupPackage, type PurchasePackage } from './catalog';
export { loadCatalog };

/** 当前在售的积分套餐；配置无效时抛错。 */
function findPackage(id: string): PurchasePackage | undefined {
  return findSellablePackage(id);
}

/** 创建新订单用：只找当前在售的模型套餐；配置无效时抛错。 */
export function findModelGroupPackageForSale(id: string): ModelGroupPackage | undefined {
  return findSellableModelPackage(id);
}

/** 结算与查询已有订单用：已停用或已删除的已知模型套餐仍可识别。 */
export function findModelGroupPackage(id: string): ModelGroupPackage | undefined {
  return findModelPackageForSettlement(id);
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
let _snapshotReady = false;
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
    ALTER TABLE mj_purchase_order ADD COLUMN IF NOT EXISTS membership_level smallint;
    ALTER TABLE mj_purchase_order ADD COLUMN IF NOT EXISTS membership_days integer;
    ALTER TABLE mj_purchase_order ADD COLUMN IF NOT EXISTS membership_promo boolean NOT NULL DEFAULT false;
  `);
  // 记录下单时要开通的模型，之后改动或删除套餐也不影响已有订单。失败时退回按套餐 id 识别。
  try {
    const col = await pool().query(
      `SELECT 1 FROM information_schema.columns
        WHERE table_schema = current_schema() AND table_name = 'mj_purchase_order' AND column_name = 'model_groups'`,
    );
    if (!col.rows.length) {
      await pool().query('ALTER TABLE mj_purchase_order ADD COLUMN IF NOT EXISTS model_groups text[]');
    }
    _snapshotReady = true;
  } catch (e) {
    console.warn('[purchase] 无法添加 model_groups 列：', e instanceof Error ? e.message : e);
  }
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
  model_groups?: string[] | null;
  membership_level?: number | null;
  membership_days?: number | null;
  membership_promo?: boolean | null;
};

/** 订单应开通的模型；积分订单一律按订单里保存的积分入账，返回 null。 */
export function orderModelGroups(order: OrderRow): string[] | null {
  if (Number(order.points) > 0) return null;
  if (Array.isArray(order.model_groups) && order.model_groups.length) return order.model_groups.map(String);
  return findModelGroupPackage(order.package_id)?.groups ?? null;
}

export async function getOrder(outTradeNo: string): Promise<OrderRow | null> {
  await ensurePurchaseSchema();
  const r = await pool().query('SELECT * FROM mj_purchase_order WHERE out_trade_no = $1', [outTradeNo]);
  return (r.rows[0] as OrderRow) || null;
}

export async function countPaidTrial(userId: number, packageId = 'trial'): Promise<number> {
  await ensurePurchaseSchema();
  const r = await pool().query(
    "SELECT count(*)::int AS n FROM mj_purchase_order WHERE user_id = $1 AND package_id = $2 AND status = 'paid'",
    [userId, packageId],
  );
  return Number(r.rows[0]?.n || 0);
}

export async function countPaidMembershipLevel(userId: number, level: number): Promise<number> {
  await ensurePurchaseSchema();
  const r = await pool().query(
    "SELECT count(*)::int AS n FROM mj_purchase_order WHERE user_id = $1 AND membership_level = $2 AND status = 'paid'",
    [userId, level],
  );
  return Number(r.rows[0]?.n || 0);
}

export async function getModelGroups(userId: number): Promise<string[]> {
  await ensurePurchaseSchema();
  try {
    return await getEffectiveGroupsForUser(userId);
  } catch {
    const r = await pool().query('SELECT "modelGroups" AS groups FROM "user" WHERE id = $1', [userId]);
    const v = r.rows[0]?.groups;
    return Array.isArray(v) && v.length ? v.map(String) : ['deepseek'];
  }
}

export async function createPendingOrder(input: {
  outTradeNo: string;
  userId: number;
  pkg: {
    id: string;
    title: string;
    price: string;
    points: number;
    groups?: string[];
    membershipLevel?: number;
    membershipDays?: number;
    membershipPromo?: boolean;
  };
  payType: string;
}): Promise<void> {
  await ensurePurchaseSchema();
  if (input.pkg.membershipLevel) {
    await pool().query(
      `INSERT INTO mj_purchase_order
        (out_trade_no, user_id, package_id, package_title, points, money, pay_type, status,
         membership_level, membership_days, membership_promo)
       VALUES ($1,$2,$3,$4,$5,$6,$7,'pending',$8,$9,$10)`,
      [
        input.outTradeNo,
        input.userId,
        input.pkg.id,
        input.pkg.title,
        input.pkg.points,
        input.pkg.price,
        input.payType,
        input.pkg.membershipLevel,
        Math.max(1, Math.min(3650, Number(input.pkg.membershipDays) || 30)),
        !!input.pkg.membershipPromo,
      ],
    );
    return;
  }
  if (input.pkg.groups?.length && _snapshotReady) {
    await pool().query(
      `INSERT INTO mj_purchase_order (out_trade_no, user_id, package_id, package_title, points, money, pay_type, status, model_groups)
       VALUES ($1,$2,$3,$4,$5,$6,$7,'pending',$8::text[])`,
      [input.outTradeNo, input.userId, input.pkg.id, input.pkg.title, input.pkg.points, input.pkg.price, input.payType, input.pkg.groups],
    );
    return;
  }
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
    const baseBalance = Number(u.rows[0].points || 0);
    const modelGroups = orderModelGroups(order);
    const membershipLevel = Number(order.membership_level) || 0;
    if (!membershipLevel && !modelGroups && order.out_trade_no.startsWith('MJMG')) {
      // 认不出的模型订单不能当成 0 积分入账；保持未结算，等配置恢复后重试。
      throw new Error(`unknown model package: ${order.package_id}`);
    }
    let balance = baseBalance;
    if (membershipLevel === 1 || membershipLevel === 2) {
      // 会员订单：不增加积分；同等级续费或升级都在剩余有效期上顺延 30 天，到期由权益层自动收回。
      const m = await client.query(
        'SELECT "membershipLevel", "membershipExpiresAt" FROM "user" WHERE id = $1 FOR UPDATE',
        [order.user_id],
      );
      const cur = m.rows[0] || {};
      const now = new Date();
      const rawLevel = Number(cur.membershipLevel) || 0;
      const curExp = cur.membershipExpiresAt ? new Date(cur.membershipExpiresAt) : null;
      const eff = (rawLevel === 1 || rawLevel === 2) && curExp && curExp.getTime() > now.getTime() ? rawLevel : 0;
      const baseMs = eff > 0 && curExp ? curExp.getTime() : now.getTime();
      const days = Math.max(1, Math.min(3650, Number(order.membership_days) || 30));
      const nextLevel = Math.max(eff, membershipLevel);
      const nextExp = new Date(baseMs + days * 86400000);
      await client.query(
        'UPDATE "user" SET "membershipLevel" = $1, "membershipExpiresAt" = $2, "updatedAt" = now() WHERE id = $3',
        [nextLevel, nextExp.toISOString(), order.user_id],
      );
    } else if (modelGroups) {
      // 模型群组订单：不增加积分，只把目标群组并入账号现有 modelGroups（保留默认 deepseek）
      await client.query(
        `UPDATE "user"
            SET "modelGroups" = ARRAY(
              SELECT DISTINCT unnest(COALESCE("modelGroups", ARRAY['deepseek']::text[]) || $1::text[])
            )
          WHERE id = $2`,
        [modelGroups, order.user_id],
      );
    } else {
      balance = baseBalance + Number(order.points);
      await client.query('UPDATE "user" SET points = $1 WHERE id = $2', [balance, order.user_id]);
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
    }
    await client.query(
      `UPDATE mj_purchase_order SET status = 'paid', trade_no = $1, paid_at = now() WHERE out_trade_no = $2`,
      [tradeNo || order.trade_no || '', outTradeNo],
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