/**
 * 墨荆会员服务端配置与查询（2027-01-01）：
 * - 会员权益按 user.membershipLevel + membershipExpiresAt 实时计算，过期后自动失效；
 * - 每日免费解读次数记录在 membership_free_interpret（按 Asia/Shanghai 自然日）；
 * - 首月优惠按该等级历史已支付订单判断，之后恢复原价；
 * - VIP1 自选最多 3 个付费模型群组，VIP2 解锁全部模型群组。
 */
import fs from 'node:fs';
import { Pool } from 'pg';
import { MODEL_GROUPS, cleanGroups } from '@/lib/ai/model-group-config';
import { countPaidMembershipLevel } from '@/lib/purchase/mpay';

export const PAID_GROUPS = ['chatgpt', 'gemini', 'claude', 'glm', 'qwen', 'hunyuan', 'kimi', 'mimo', 'minimax', 'stepfun'] as const;
export const VIP1_GROUP_LIMIT = 3;
export const MEMBERSHIP_DAILY_FREE: Record<number, number> = { 0: 0, 1: 3, 2: 10 };
export const MEMBERSHIP_CHECKIN_BONUS: Record<number, number> = { 0: 0, 1: 200, 2: 500 };
export const MEMBERSHIP_NAMES: Record<number, string> = { 0: '免费用户', 1: '一级会员', 2: '二级会员' };

export type MembershipPlanDef = {
  level: 1 | 2;
  id: string;
  name: string;
  subtitle: string;
  firstPrice: string;
  renewPrice: string;
  firstTag: string;
  badge: string;
  days: number;
  benefits: string[];
};

export const MEMBERSHIP_PLANS: MembershipPlanDef[] = [
  {
    level: 1,
    id: 'vip1',
    name: '一级会员',
    subtitle: 'VIP',
    firstPrice: '9.90',
    renewPrice: '59.00',
    firstTag: '首月 9.9 元',
    badge: '轻量进阶',
    days: 30,
    benefits: [
      '任选 3 个付费模型群组免费解锁',
      '每日免费解读 3 次',
      '每日签到额外 +200 积分（共 300 积分/天）',
      '到期自动收回会员权益，回到免费版',
    ],
  },
  {
    level: 2,
    id: 'vip2',
    name: '二级会员',
    subtitle: 'VIP PRO',
    firstPrice: '68.00',
    renewPrice: '128.00',
    firstTag: '首月 68 元',
    badge: '全模型解锁',
    days: 30,
    benefits: [
      '解锁全部模型群组（全部 12 类）',
      '每日免费解读 10 次',
      '每日签到额外 +500 积分（共 600 积分/天）',
      '到期自动收回会员权益，回到免费版',
    ],
  },
];

export type MembershipPeriodId = 'month' | 'quarter' | 'year';

export const MEMBERSHIP_PERIODS: Array<{ id: MembershipPeriodId; name: string; months: number; days: number; discount: number; discountLabel: string }> = [
  { id: 'month', name: '月卡', months: 1, days: 30, discount: 1, discountLabel: '' },
  { id: 'quarter', name: '季卡', months: 3, days: 90, discount: 0.3, discountLabel: '3 折' },
  { id: 'year', name: '年卡', months: 12, days: 365, discount: 0.6, discountLabel: '6 折' },
];

export function normalizeMembershipPeriod(raw: unknown): MembershipPeriodId {
  return raw === 'quarter' || raw === 'year' ? raw : 'month';
}

function money2(n: number): string {
  return (Math.round(n * 100) / 100).toFixed(2);
}

function buildPeriodQuote(def: MembershipPlanDef, periodId: MembershipPeriodId, firstMonthEligible: boolean) {
  const period = MEMBERSHIP_PERIODS.find((p) => p.id === periodId) || MEMBERSHIP_PERIODS[0];
  const monthly = Number(def.renewPrice) || 0;
  const original = monthly * period.months;
  if (period.id === 'month') {
    const first = firstMonthEligible;
    const price = first ? def.firstPrice : def.renewPrice;
    return {
      id: period.id,
      name: period.name,
      months: 1,
      days: 30,
      price,
      originalPrice: def.renewPrice,
      discountLabel: '',
      firstMonthEligible: first,
      firstTag: def.firstTag,
      priceLabel: first ? `${def.firstTag}，之后 ${def.renewPrice} 元/月` : `${def.renewPrice} 元/月`,
    };
  }
  const price = money2(original * period.discount);
  return {
    id: period.id,
    name: period.name,
    months: period.months,
    days: period.days,
    price,
    originalPrice: money2(original),
    discountLabel: period.discountLabel,
    firstMonthEligible: false,
    firstTag: '',
    priceLabel: `${period.discountLabel} · 原价 ¥${money2(original)}`,
  };
}

function parseEnvFile(file: string): Record<string, string> {
  const out: Record<string, string> = {};
  try {
    for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
      const m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$/);
      if (!m) continue;
      let v = m[2];
      if (v.length > 1 && ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'")))) v = v.slice(1, -1);
      out[m[1]] = v;
    }
  } catch { /* ignore */ }
  return out;
}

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
export async function ensureMembershipSchema(): Promise<void> {
  if (_schemaReady) return;
  await pool().query(`
    ALTER TABLE public."user" ADD COLUMN IF NOT EXISTS "membershipLevel" smallint NOT NULL DEFAULT 0;
    ALTER TABLE public."user" ADD COLUMN IF NOT EXISTS "membershipExpiresAt" timestamptz NULL;
    ALTER TABLE public."user" ADD COLUMN IF NOT EXISTS "membershipSelectedGroups" text[] NOT NULL DEFAULT ARRAY[]::text[];
    CREATE TABLE IF NOT EXISTS public.membership_free_interpret (
      id bigserial PRIMARY KEY,
      user_id integer NOT NULL,
      date text NOT NULL,
      request_id text NOT NULL,
      created_at timestamptz NOT NULL DEFAULT now(),
      UNIQUE (user_id, request_id)
    );
    CREATE INDEX IF NOT EXISTS idx_membership_free_interpret_user_date ON public.membership_free_interpret(user_id, date);
    ALTER TABLE public.mj_purchase_order ADD COLUMN IF NOT EXISTS membership_level smallint NULL;
    ALTER TABLE public.mj_purchase_order ADD COLUMN IF NOT EXISTS membership_days integer NULL;
    ALTER TABLE public.mj_purchase_order ADD COLUMN IF NOT EXISTS membership_promo boolean NOT NULL DEFAULT false;
  `);
  _schemaReady = true;
}

function shanghaiDate(now = new Date()): string {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Shanghai', year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(now);
  const v = (t: string) => parts.find((p) => p.type === t)?.value || '';
  return `${v('year')}-${v('month')}-${v('day')}`;
}

function readCheckinBase(): number {
  try {
    const raw = JSON.parse(fs.readFileSync(process.env.REWARDS_SETTINGS_FILE || '/opt/shushu-auth/rewards-settings.json', 'utf8'));
    const n = Number(raw?.checkin);
    return Number.isFinite(n) ? n : 100;
  } catch { return 100; }
}

export type MembershipSummary = {
  level: number;
  rawLevel: number;
  active: boolean;
  name: string;
  expiresAt: string | null;
  selectedGroups: string[];
  dailyFreeLimit: number;
  dailyFreeUsed: number;
  dailyFreeRemaining: number;
  checkinBasePoints: number;
  checkinBonus: number;
  checkinPoints: number;
  date: string;
};

export async function getMembershipSummary(userId: number): Promise<MembershipSummary> {
  await ensureMembershipSchema();
  const r = await pool().query(
    'SELECT "membershipLevel", "membershipExpiresAt", "membershipSelectedGroups" FROM public."user" WHERE id = $1 AND "deletedAt" IS NULL LIMIT 1',
    [userId],
  );
  const row = r.rows[0] || {};
  const rawLevel = Number(row.membershipLevel) || 0;
  const exp = row.membershipExpiresAt ? new Date(row.membershipExpiresAt) : null;
  const now = new Date();
  const level = (rawLevel === 1 || rawLevel === 2) && exp && exp.getTime() > now.getTime() ? rawLevel : 0;
  const date = shanghaiDate(now);
  const limit = MEMBERSHIP_DAILY_FREE[level] || 0;
  let used = 0;
  if (level > 0) {
    const u = await pool().query(
      'SELECT count(*)::int AS n FROM public.membership_free_interpret WHERE user_id = $1 AND date = $2',
      [userId, date],
    );
    used = Number(u.rows[0]?.n || 0);
  }
  const checkinBasePoints = readCheckinBase();
  const checkinBonus = level > 0 ? (MEMBERSHIP_CHECKIN_BONUS[level] || 0) : 0;
  return {
    level,
    rawLevel,
    active: level > 0,
    name: MEMBERSHIP_NAMES[level] || '免费用户',
    expiresAt: exp ? exp.toISOString() : null,
    selectedGroups: Array.isArray(row.membershipSelectedGroups) ? row.membershipSelectedGroups.map(String) : [],
    dailyFreeLimit: limit,
    dailyFreeUsed: used,
    dailyFreeRemaining: Math.max(0, limit - used),
    checkinBasePoints,
    checkinBonus,
    checkinPoints: checkinBasePoints + checkinBonus,
    date,
  };
}

export function groupCatalog() {
  return MODEL_GROUPS.map((g) => ({
    id: g.id,
    name: g.name,
    free: g.id === 'deepseek',
    vip1Selectable: (PAID_GROUPS as readonly string[]).includes(g.id),
    vip2Unlocked: true,
  }));
}

export async function getPlansForUser(userId: number | null) {
  const membership: MembershipSummary = userId
    ? await getMembershipSummary(userId)
    : {
        level: 0, rawLevel: 0, active: false, name: '免费用户', expiresAt: null, selectedGroups: [],
        dailyFreeLimit: 0, dailyFreeUsed: 0, dailyFreeRemaining: 0,
        checkinBasePoints: readCheckinBase(), checkinBonus: 0, checkinPoints: readCheckinBase(), date: shanghaiDate(),
      };
  const plans = [];
  for (const def of MEMBERSHIP_PLANS) {
    let paidCount = 0;
    if (userId) {
      try { paidCount = await countPaidMembershipLevel(userId, def.level); } catch { paidCount = 0; }
    }
    const isSameActive = membership.active && membership.level === def.level;
    const firstMonthEligible = paidCount === 0 && !isSameActive;
    const higherActive = membership.active && membership.level > def.level;
    const periods = MEMBERSHIP_PERIODS.map((p) => buildPeriodQuote(def, p.id, firstMonthEligible));
    const monthQuote = periods[0];
    const price = monthQuote.price;
    const purchasable = !higherActive;
    plans.push({
      level: def.level,
      id: def.id,
      name: def.name,
      subtitle: def.subtitle,
      badge: def.badge,
      days: def.days,
      price,
      firstPrice: def.firstPrice,
      renewPrice: def.renewPrice,
      originalPrice: def.renewPrice,
      firstMonthEligible,
      firstTag: def.firstTag,
      paidCount,
      isCurrent: isSameActive,
      isRenewal: isSameActive,
      purchasable,
      disabledReason: higherActive ? '当前二级会员有效期内无需购买一级会员' : '',
      benefits: def.benefits,
      priceLabel: monthQuote.priceLabel,
      periods,
    });
  }
  return {
    plans,
    membership,
    groups: groupCatalog(),
    vip1GroupLimit: VIP1_GROUP_LIMIT,
    payMethods: [
      { id: 'alipay', name: '支付宝' },
      { id: 'wxpay', name: '微信支付' },
    ],
  };
}

export async function getPlanOrderQuote(userId: number, level: number, periodRaw: unknown = 'month') {
  const periodId = normalizeMembershipPeriod(periodRaw);
  const data = await getPlansForUser(userId);
  const plan = data.plans.find((p) => p.level === level);
  if (!plan) return null;
  const periods = (plan as { periods?: Array<Record<string, unknown>> }).periods || [];
  const selected = periods.find((p) => p.id === periodId) || periods[0];
  if (!selected) return null;
  return {
    ...plan,
    period: String(selected.id || 'month'),
    periodName: String(selected.name || '月卡'),
    months: Number(selected.months || 1),
    days: Number(selected.days || plan.days || 30),
    price: String(selected.price || plan.price),
    originalPrice: String(selected.originalPrice || plan.renewPrice),
    discountLabel: String(selected.discountLabel || ''),
    firstMonthEligible: selected.firstMonthEligible === true,
    firstTag: String(selected.firstTag || ''),
    priceLabel: String(selected.priceLabel || plan.priceLabel || ''),
  };
}

export async function selectVip1Groups(userId: number, rawGroups: unknown) {
  await ensureMembershipSchema();
  const summary = await getMembershipSummary(userId);
  if (!summary.active) throw Object.assign(new Error('会员已到期，请先开通或续费会员'), { status: 403, code: 'membership_inactive' });
  if (summary.level === 2) throw Object.assign(new Error('二级会员已解锁全部模型，无需自选'), { status: 400, code: 'vip2_all_unlocked' });
  const groups = cleanGroups(rawGroups).filter((g) => (PAID_GROUPS as readonly string[]).includes(g));
  if (groups.length < 1 || groups.length > VIP1_GROUP_LIMIT) {
    throw Object.assign(new Error(`请选择 1-${VIP1_GROUP_LIMIT} 个付费模型群组`), { status: 400, code: 'invalid_groups' });
  }
  await pool().query('UPDATE public."user" SET "membershipSelectedGroups" = $1::text[], "updatedAt" = now() WHERE id = $2', [groups, userId]);
  return { selectedGroups: groups, membership: await getMembershipSummary(userId) };
}

export function membershipErrorResponse(e: unknown): Response {
  const err = e as { status?: number; message?: string; code?: string };
  const status = Number(err?.status) >= 400 && Number(err?.status) < 600 ? Number(err.status) : 500;
  return Response.json({ error: err?.code || 'membership_error', message: err?.message || '会员服务暂时不可用，请稍后再试。' }, { status, headers: { 'Cache-Control': 'no-store' } });
}
