'use strict';
/**
 * 运维可编辑的积分/定价配置。
 * 文件：/opt/shushu-auth/rewards-settings.json（600）
 */
const fs = require('fs');
const path = require('path');

const FILE = process.env.REWARDS_SETTINGS_FILE || path.join(__dirname, '..', '..', 'rewards-settings.json');
const DEFAULTS = {
  chart: 5,
  local: 0,
  quick: 5,
  full: 10,
  checkin: 30,
  discount: 0.9,
  ziweiSurcharge: 1.3,
  hemingSurcharge: 1.95,
  defaultPoints: 10,
  referralBonus: 100,
  musicDownloadCost: 100,
  musicDownloadDailyLimit: 1,
};

function num(v, fallback, min, max) {
  const n = Number(v);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, n));
}

function normalize(raw) {
  const r = raw && typeof raw === 'object' ? raw : {};
  return {
    chart: num(r.chart, DEFAULTS.chart, 0, 100000),
    local: num(r.local, DEFAULTS.local, 0, 100000),
    quick: num(r.quick, DEFAULTS.quick, 0, 100000),
    full: num(r.full, DEFAULTS.full, 0, 100000),
    checkin: num(r.checkin, DEFAULTS.checkin, 0, 100000),
    discount: num(r.discount, DEFAULTS.discount, 0.1, 1),
    ziweiSurcharge: num(r.ziweiSurcharge, DEFAULTS.ziweiSurcharge, 1, 3),
    hemingSurcharge: num(r.hemingSurcharge, DEFAULTS.hemingSurcharge, 1, 3),
    defaultPoints: num(r.defaultPoints, DEFAULTS.defaultPoints, 0, 100000),
    referralBonus: num(r.referralBonus, DEFAULTS.referralBonus, 0, 100000),
    musicDownloadCost: num(r.musicDownloadCost, DEFAULTS.musicDownloadCost, 0, 100000),
    musicDownloadDailyLimit: Math.round(num(r.musicDownloadDailyLimit, DEFAULTS.musicDownloadDailyLimit, 0, 100)),
  };
}

function read() {
  try {
    return normalize(JSON.parse(fs.readFileSync(FILE, 'utf8')));
  } catch {
    return { ...DEFAULTS };
  }
}

function write(patch) {
  const next = normalize({ ...read(), ...(patch && typeof patch === 'object' ? patch : {}) });
  const tmp = `${FILE}.tmp-${process.pid}-${Date.now()}`;
  fs.writeFileSync(tmp, JSON.stringify(next, null, 2) + '\n', { mode: 0o600 });
  fs.renameSync(tmp, FILE);
  try { fs.chmodSync(FILE, 0o600); } catch { /* ignore */ }
  return next;
}

module.exports = { FILE, DEFAULTS, read, write };
