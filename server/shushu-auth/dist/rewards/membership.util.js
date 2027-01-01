"use strict";
/** 墨荆会员权益公共逻辑（2027-01-01）。 */
const LEVEL_NAMES = { 1: "一级会员", 2: "二级会员" };
const DAILY_FREE_LIMIT = { 0: 0, 1: 3, 2: 10 };
const CHECKIN_BONUS = { 0: 0, 1: 200, 2: 500 };
const PAID_GROUPS = ["chatgpt", "gemini", "claude", "glm", "qwen", "hunyuan", "kimi", "mimo", "minimax", "stepfun"];

function effectiveLevel(level, expiresAt, now) {
  const lv = Number(level) || 0;
  const ts = expiresAt ? new Date(expiresAt).getTime() : 0;
  const n = (now || new Date()).getTime();
  if ((lv === 1 || lv === 2) && ts > n) return lv;
  return 0;
}

async function loadMembership(manager, userId) {
  const rows = await manager.query(
    "SELECT \"membershipLevel\", \"membershipExpiresAt\", \"membershipSelectedGroups\" FROM public.\"user\" WHERE id = $1 LIMIT 1",
    [userId],
  );
  const row = rows[0] || {};
  const rawLevel = Number(row.membershipLevel) || 0;
  const expiresAt = row.membershipExpiresAt ? new Date(row.membershipExpiresAt) : null;
  const level = effectiveLevel(rawLevel, expiresAt);
  const selected = Array.isArray(row.membershipSelectedGroups)
    ? row.membershipSelectedGroups.map(String)
    : [];
  return { rawLevel, level, active: level > 0, expiresAt: expiresAt ? expiresAt.toISOString() : null, selectedGroups: selected };
}

async function getFreeUsed(manager, userId, date) {
  const r = await manager.query(
    "SELECT count(*)::int AS n FROM public.membership_free_interpret WHERE user_id = $1 AND date = $2",
    [userId, date],
  );
  return Number((r[0] && r[0].n) || 0);
}

async function getMembershipState(manager, userId, today) {
  const m = await loadMembership(manager, userId);
  const limit = DAILY_FREE_LIMIT[m.level] || 0;
  const used = m.active ? await getFreeUsed(manager, userId, today) : 0;
  return {
    rawLevel: m.rawLevel,
    level: m.level,
    active: m.active,
    levelName: m.active ? LEVEL_NAMES[m.level] : "免费用户",
    expiresAt: m.expiresAt,
    selectedGroups: m.selectedGroups,
    freeLimit: limit,
    freeUsed: used,
    freeRemaining: Math.max(0, limit - used),
    checkinBonus: m.active ? (CHECKIN_BONUS[m.level] || 0) : 0,
  };
}

async function consumeFreeQuota(manager, userId, today, requestId, membership) {
  if (!membership || !membership.active) return { consumed: false, used: 0, limit: 0 };
  const limit = DAILY_FREE_LIMIT[membership.level] || 0;
  if (limit <= 0) return { consumed: false, used: 0, limit };
  const dup = await manager.query(
    "SELECT date FROM public.membership_free_interpret WHERE user_id = $1 AND request_id = $2 LIMIT 1",
    [userId, requestId],
  );
  if (dup.length) {
    const used = await getFreeUsed(manager, userId, today);
    return { consumed: true, duplicate: true, used, limit };
  }
  const used = await getFreeUsed(manager, userId, today);
  if (used >= limit) return { consumed: false, used, limit };
  await manager.query(
    "INSERT INTO public.membership_free_interpret (user_id, date, request_id) VALUES ($1, $2, $3)",
    [userId, today, requestId],
  );
  return { consumed: true, used: used + 1, limit };
}

async function extendMembership(manager, userId, level, days) {
  const lv = Number(level) === 2 ? 2 : 1;
  const addDays = Math.max(1, Math.min(3650, Number(days) || 0));
  const rows = await manager.query(
    "SELECT \"membershipLevel\", \"membershipExpiresAt\" FROM public.\"user\" WHERE id = $1 FOR UPDATE",
    [userId],
  );
  const cur = rows[0];
  if (!cur) throw new Error("user not found");
  const now = new Date();
  const eff = effectiveLevel(cur.membershipLevel, cur.membershipExpiresAt, now);
  const curExp = cur.membershipExpiresAt ? new Date(cur.membershipExpiresAt) : null;
  const baseMs = eff > 0 && curExp && curExp.getTime() > now.getTime() ? curExp.getTime() : now.getTime();
  const nextLevel = Math.max(eff, lv);
  const nextExp = new Date(baseMs + addDays * 86400000);
  await manager.query(
    "UPDATE public.\"user\" SET \"membershipLevel\" = $1, \"membershipExpiresAt\" = $2, \"updatedAt\" = now() WHERE id = $3",
    [nextLevel, nextExp.toISOString(), userId],
  );
  return { level: nextLevel, expiresAt: nextExp.toISOString(), addedDays: addDays };
}

module.exports = {
  LEVEL_NAMES,
  DAILY_FREE_LIMIT,
  CHECKIN_BONUS,
  PAID_GROUPS,
  effectiveLevel,
  loadMembership,
  getMembershipState,
  consumeFreeQuota,
  extendMembership,
};
