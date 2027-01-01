/**
 * 用户模型群组访问层：
 * - 通过登录 token 调认证服务拿到 userId，再读认证库 public.user.modelGroups；
 * - 未带 token / token 失效时按默认「DeepSeek」处理（兼容未升级的老客户端与公开模型清单）；
 * - /api/models 与所有 AI 解读接口都用同一套过滤，保证不可见且不可用。
 */
import fs from 'node:fs';
import { Pool } from 'pg';
import { clientIp } from '@/lib/api/rate-limit';
import { cleanGroups, DEFAULT_MODEL_GROUP, MODEL_GROUPS, modelGroupOf, type ModelGroupId } from './model-group-config';

/** 免费群组：未登录访客与普通账号默认仅开放 DeepSeek 群组，其他群组按账号授权。 */
const FREE_MODEL_GROUPS: readonly ModelGroupId[] = ['deepseek'];
const PAID_MODEL_GROUPS: readonly ModelGroupId[] = [
  'chatgpt', 'gemini', 'claude', 'glm', 'qwen',
  'hunyuan', 'kimi', 'mimo', 'minimax', 'stepfun',
];
const ALL_MODEL_GROUPS: readonly ModelGroupId[] = MODEL_GROUPS.map((g) => g.id);
function withFreeGroups(groups: readonly ModelGroupId[]): ModelGroupId[] {
  const out = [...groups];
  for (const g of FREE_MODEL_GROUPS) if (!out.includes(g)) out.push(g);
  return out;
}

/** 合并基础账号群组与有效会员权益：VIP1 动态加入自选最多 3 个付费群组，VIP2 解锁全部；到期即不再并入。 */
export function computeEffectiveGroups(
  baseGroups: unknown,
  membershipLevel: unknown,
  membershipExpiresAt: unknown,
  selectedGroups: unknown,
  now = Date.now(),
): ModelGroupId[] {
  const base = cleanGroups(baseGroups);
  const out = withFreeGroups(base.length ? base : [DEFAULT_MODEL_GROUP]);
  const lv = Number(membershipLevel) || 0;
  const exp = membershipExpiresAt ? new Date(String(membershipExpiresAt)).getTime() : 0;
  if (!((lv === 1 || lv === 2) && exp > now)) return out;
  if (lv === 2) {
    for (const g of ALL_MODEL_GROUPS) if (!out.includes(g)) out.push(g);
    return out;
  }
  const chosen = cleanGroups(selectedGroups).filter((g) => PAID_MODEL_GROUPS.includes(g) && !out.includes(g)).slice(0, 3);
  for (const g of chosen) out.push(g);
  return out;
}

const AUTH_SERVICE_URL = (process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100').replace(/\/+$/, '');

export type ModelAccess = {
  userId: number | null;
  groups: ModelGroupId[];
  authenticated: boolean;
};

type DbRow = {
  modelGroups?: unknown;
  membershipLevel?: unknown;
  membershipExpiresAt?: unknown;
  membershipSelectedGroups?: unknown;
};
type GlobalWithPool = typeof globalThis & { __mojingAuthPool?: Pool };

function readAuthDbEnv(): Record<string, string> {
  const out: Record<string, string> = {};
  try {
    for (const line of fs.readFileSync('/opt/shushu-auth/.env', 'utf8').split(/\r?\n/)) {
      const m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$/);
      if (!m) continue;
      let v = m[2];
      if (v.length > 1 && ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'")))) v = v.slice(1, -1);
      out[m[1]] = v;
    }
  } catch { /* ignore */ }
  return out;
}

function getPool(): Pool | null {
  const env = readAuthDbEnv();
  const host = env.DATABASE_HOST || process.env.AUTH_DB_HOST || process.env.DATABASE_HOST;
  const database = env.DATABASE_NAME || process.env.AUTH_DB_NAME || process.env.DATABASE_NAME;
  if (!host || !database) return null;
  const g = globalThis as GlobalWithPool;
  if (!g.__mojingAuthPool) {
    g.__mojingAuthPool = new Pool({
      host,
      port: Number(env.DATABASE_PORT || process.env.AUTH_DB_PORT || process.env.DATABASE_PORT) || 5432,
      user: env.DATABASE_USERNAME || process.env.AUTH_DB_USERNAME || process.env.DATABASE_USERNAME,
      password: env.DATABASE_PASSWORD || process.env.AUTH_DB_PASSWORD || process.env.DATABASE_PASSWORD,
      database,
      max: 2,
      idleTimeoutMillis: 30_000,
      connectionTimeoutMillis: 3_000,
    });
  }
  return g.__mojingAuthPool;
}

const tokenCache = new Map<string, { userId: number; at: number }>();
const groupsCache = new Map<number, { groups: ModelGroupId[]; expiresAt: number; at: number }>();
const TOKEN_TTL = 60_000;
const GROUPS_TTL = 5_000;

function tokenKey(token: string): string {
  // 不保存明文 token，用轻量哈希做缓存键（不需要密码学强度）
  let h = 2166136261;
  for (let i = 0; i < token.length; i += 1) {
    h ^= token.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return `${token.length}:${h >>> 0}`;
}

export function defaultAccess(): ModelAccess {
  return { userId: null, groups: withFreeGroups([DEFAULT_MODEL_GROUP]), authenticated: false };
}

async function userIdFromToken(token: string): Promise<number | null> {
  const key = tokenKey(token);
  const hit = tokenCache.get(key);
  if (hit && Date.now() - hit.at < TOKEN_TTL) return hit.userId;
  try {
    const res = await fetch(`${AUTH_SERVICE_URL}/api/v1/auth/me`, {
      headers: { Authorization: `Bearer ${token}` },
      cache: 'no-store',
      signal: AbortSignal.timeout(4000),
    });
    if (!res.ok) return null;
    const data = await res.json().catch(() => null);
    const rawId = data && typeof data === 'object'
      ? ((data as Record<string, unknown>).id ?? (data as Record<string, unknown>).userId
        ?? ((data as Record<string, unknown>).user as Record<string, unknown> | undefined)?.id)
      : null;
    const id = Number(rawId);
    if (!Number.isInteger(id) || id <= 0) return null;
    tokenCache.set(key, { userId: id, at: Date.now() });
    return id;
  } catch {
    return null;
  }
}

async function groupsFromDb(userId: number): Promise<ModelGroupId[]> {
  const now = Date.now();
  const hit = groupsCache.get(userId);
  if (hit && now - hit.at < GROUPS_TTL && now < hit.expiresAt) return hit.groups;
  const pool = getPool();
  if (!pool) return withFreeGroups([DEFAULT_MODEL_GROUP]);
  try {
    const r = await pool.query<DbRow>(
      'SELECT "modelGroups", "membershipLevel", "membershipExpiresAt", "membershipSelectedGroups" FROM public."user" WHERE id = $1 AND "deletedAt" IS NULL LIMIT 1',
      [userId],
    );
    const row = r.rows[0];
    const finalGroups = computeEffectiveGroups(
      row?.modelGroups,
      row?.membershipLevel,
      row?.membershipExpiresAt,
      row?.membershipSelectedGroups,
      now,
    );
    const expMs = row?.membershipExpiresAt ? new Date(String(row.membershipExpiresAt)).getTime() : 0;
    // 会员到期时间早于常规缓存时，缓存也只保留到到期那一刻，确保到期后自动收回。
    const cacheUntil = expMs > now ? expMs : now + GROUPS_TTL;
    groupsCache.set(userId, { groups: finalGroups, expiresAt: cacheUntil, at: now });
    return finalGroups;
  } catch {
    return withFreeGroups([DEFAULT_MODEL_GROUP]);
  }
}

/** 供购买/会员接口读取当前账号的有效群组（包含会员权益）。 */
export async function getEffectiveGroupsForUser(userId: number): Promise<ModelGroupId[]> {
  return groupsFromDb(userId);
}

/** 登录后读取原始账号行，用于会员摘要与自选校验。 */
export async function getAuthUserMembershipRow(userId: number): Promise<DbRow | null> {
  const pool = getPool();
  if (!pool) return null;
  const r = await pool.query<DbRow>(
    'SELECT "modelGroups", "membershipLevel", "membershipExpiresAt", "membershipSelectedGroups" FROM public."user" WHERE id = $1 AND "deletedAt" IS NULL LIMIT 1',
    [userId],
  );
  return r.rows[0] || null;
}

/** 读取当前请求用户的模型群组（未登录/失效 token → DeepSeek）。 */
export async function resolveModelAccess(req: Request): Promise<ModelAccess> {
  const token = (req.headers.get('x-auth-token') || '').trim();
  if (!token) return defaultAccess();
  const userId = await userIdFromToken(token);
  if (!userId) return defaultAccess();
  const groups = await groupsFromDb(userId);
  return { userId, groups, authenticated: true };
}

export function isModelAllowedForGroups(id: string, groups: readonly string[]): boolean {
  if (!id) return false;
  if (!groups.length) return false;
  return groups.includes(modelGroupOf(id));
}

export function filterModelIdsByGroups<T extends string>(ids: readonly T[], groups: readonly string[]): T[] {
  return ids.filter((id) => isModelAllowedForGroups(id, groups));
}

export function groupLabelList(groups: readonly string[]): string {
  const names = MODEL_GROUPS.filter((g) => groups.includes(g.id)).map((g) => g.name);
  return names.length ? names.join('、') : '未分组';
}

/** 按群组取模型候选：优先已配置智能顺序（由调用方传入），过滤后为空时用目录顺序兜底。 */
export function pickAllowedIds(
  configuredIds: readonly string[],
  catalogIds: readonly string[],
  groups: readonly string[],
): string[] {
  const seen = new Set<string>();
  const out: string[] = [];
  for (const id of [...configuredIds, ...catalogIds]) {
    if (!id || seen.has(id)) continue;
    if (!isModelAllowedForGroups(id, groups)) continue;
    seen.add(id);
    out.push(id);
  }
  return out;
}

/** 供路由返回 403 使用：模型不在用户群组内。 */
export function forbiddenModelResponse(id: string, groups: readonly string[]): Response {
  const g = modelGroupOf(id);
  return new Response(JSON.stringify({
    error: 'model_not_allowed',
    message: `模型不在你所属的群组中（该模型属于 ${MODEL_GROUPS.find((x) => x.id === g)?.name || g}，你当前在 ${groupLabelList(groups)}）。`,
  }), {
    status: 403,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}

export { clientIp };
