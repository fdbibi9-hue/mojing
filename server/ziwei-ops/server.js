/**
 * 墨荆运维服务端（零依赖，Node 22）
 * 部署：/opt/ziwei-ops/{server.js, dashboard.html, config.json}
 * systemd: ziwei-ops.service，只监听内网地址（默认 32190），由 nginx 映射 https://shushu.cyou/ops/
 * 安全模型：/api/login 用 PIN 换取 HMAC 签名的 HttpOnly Cookie；其余 /api/* 需有效会话。
 * 注意：config.json 含敏感配置，必须保持 chmod 600；不要提交到仓库。
 */
'use strict';

const http = require('http');
const fs = require('fs');
const path = require('path');
const os = require('os');
const crypto = require('crypto');
const net = require('net');
const { execFile, spawn } = require('child_process');
const { createCdnMonitor } = require('./lib/cdn_monitor');
const { createContainerMonitor } = require('./lib/container_monitor');
const { createSecurityAudit } = require('./lib/security_audit');
const { scoreHealth } = require('./lib/health_score');
const { createAiRuntimeMonitor } = require('./lib/ai_runtime_monitor');
const { createCloudSecurityMonitor } = require('./lib/cloud_security_monitor');
const { createAuthPolicyMonitor } = require('./lib/auth_policy_monitor');

// 2026-11-30 安全模型：config.json（含 PIN 明文）不再驻留服务器。
// PIN 优先读环境变量 PANEL_PIN（由 systemd wrapper 从 /etc/ziwei/env.enc 解密注入），
// config.json 仅作本地开发兜底；两者皆无时只读接口可用，鉴权接口返回 401。
let CFG = null;
try { CFG = JSON.parse(fs.readFileSync(path.join(__dirname, 'config.json'), 'utf8')); } catch { CFG = null; }
const PANEL_PIN = String(process.env.OPS_PANEL_PIN || process.env.PANEL_PIN || (CFG && CFG.pin) || '');
const PORT = Number(process.env.OPS_PORT || (CFG && CFG.port) || 32190);
// 运维后台：服务只绑定内网 IP（config.json bindHost），由 nginx 映射域名 https://shushu.cyou/ops/ 反代。
const HOST = String(process.env.OPS_BIND_HOST || (CFG && CFG.bindHost) || '127.0.0.1');
const SITE_PORT = Number((CFG && CFG.sitePort) || 3000);
const PUBLIC_IP = String((CFG && CFG.publicIp) || '127.0.0.1');
const DASH = path.join(__dirname, 'dashboard.html');

// 发卡数据库已迁到内网数据节点，通过 SSH 隧道 172.18.0.1:13307 访问。
if (CFG && CFG.fakaDb) {
  process.env.FAKA_DB_HOST = process.env.FAKA_DB_HOST || String(CFG.fakaDb.host || '');
  process.env.FAKA_DB_PORT = process.env.FAKA_DB_PORT || String(CFG.fakaDb.port || '');
  process.env.FAKA_DB_USER = process.env.FAKA_DB_USER || String(CFG.fakaDb.user || '');
  process.env.FAKA_DB_PASSWORD = process.env.FAKA_DB_PASSWORD || String(CFG.fakaDb.password || '');
}
// 2026-11-30：明文 env 不再驻留服务器。候选链：
//   /run/ziwei-ops-env —— systemd wrapper 从 /etc/ziwei/env.enc 解密注入（重启自动恢复）
//   /etc/ziwei/ziwei.env —— 手动恢复窗口期的临时明文
const SITE_ENV_CANDIDATES = ['/run/ziwei-ops-env', '/etc/ziwei/ziwei.env'];
const SITE_ENV = SITE_ENV_CANDIDATES[0];
function readEnvText() {
  for (const p of SITE_ENV_CANDIDATES) {
    try {
      const txt = fs.readFileSync(p, 'utf8');
      if (txt && txt.includes('=')) return txt;
    } catch { /* 下一个候选 */ }
  }
  return null;
}

// ── 小工具 ────────────────────────────────────────────────
function run(cmd, args, opts = {}) {
  return new Promise((resolve) => {
    execFile(cmd, args, { timeout: opts.timeout || 12000, maxBuffer: 8 * 1024 * 1024, encoding: 'utf8', env: opts.env || process.env }, (err, stdout, stderr) => {
      resolve({ err, out: String(stdout || ''), errOut: String(stderr || '') });
    });
  });
}

// ── 2026-12-20 只读接口 SWR 缓存 + 单飞合并 ─────────────────────
// 面板启动会一次并发 30+ 个只读接口，其中多个接口要派生子进程（du/journalctl/psql/docker/openssl 等）；
// 在 2 核机器上并发堆积会把事件循环拖垮，表现为面板长时间打不开、接口 499/上游超时。
// 策略（stale-while-revalidate）：
//   1) 首次请求等待计算并写入缓存（同一 key 并发只算一份）；
//   2) 之后无论是否过期都立即返回上次结果；过期后在后台「串行队列」里逐个刷新（一次只跑一个子进程活）。
//   3) 后台刷新失败保留旧值，隔 15s 再试，不阻塞用户请求。
const RO_CACHE = new Map();
let roBgBusy = false;
const roBgQueue = [];
function roBgDrain() {
  if (roBgBusy) return;
  roBgBusy = true;
  (async () => {
    while (roBgQueue.length) {
      const key = roBgQueue.shift();
      const ent = RO_CACHE.get(key);
      if (!ent || ent.pending || ent.refreshing) continue;
      if (Date.now() - ent.ts < ent.ttl) continue;
      ent.refreshing = true;
      try {
        const data = await ent.fn();
        ent.data = data; ent.ts = Date.now(); ent.err = null; ent.hasData = true;
      } catch (e) {
        ent.err = String((e && e.message) || e).slice(0, 200);
        ent.ts = Date.now() - ent.ttl + 15000; // 失败后 15s 再刷新，期间继续返回旧值
      } finally { ent.refreshing = false; }
    }
    roBgBusy = false;
  })();
}
function roCached(key, ttlMs, fn) {
  const hit = RO_CACHE.get(key);
  if (hit) {
    if (!hit.pending) {
      if (!hit.refreshing && Date.now() - hit.ts >= ttlMs) { roBgQueue.push(key); roBgDrain(); }
      return Promise.resolve(hit.data);
    }
    return hit.promise; // 首次计算中：并发请求共享同一个 Promise
  }
  const entry = { key, ttl: ttlMs, fn, ts: 0, pending: true, refreshing: false, hasData: false, data: undefined, err: null, promise: null };
  entry.promise = Promise.resolve().then(fn).then(
    (data) => { entry.pending = false; entry.hasData = true; entry.data = data; entry.ts = Date.now(); return data; },
    (e) => { RO_CACHE.delete(key); throw e; }
  );
  RO_CACHE.set(key, entry);
  return entry.promise;
}
const apiOverviewC = () => roCached('overview', 15000, apiOverview);
const apiBaotaC = () => roCached('baota', 120000, apiBaota);
const apiPublicCheckC = () => roCached('public-check', 120000, apiPublicCheck);
// 发布清单改为「清单文件 mtime/size 变化即失效」：原先 SWR 只在有请求时才后台刷新，
// 发布新版本后第一次打开运维 App 仍会拿到启动预热时缓存的旧版本（如 v2.4.5）。
const RELEASE_MANIFEST_PATH = '/opt/ziwei/ziwei-doushu/public/app-version.json';
let releaseManifestSig = null;
async function releaseManifestChanged() {
  let sig = 'missing';
  try { const st = await fs.promises.stat(RELEASE_MANIFEST_PATH); sig = `${st.mtimeMs}:${st.size}:${st.ino}`; } catch { /* ignore */ }
  try {
    const st2 = await fs.promises.stat(path.join('/opt/ziwei/ziwei-doushu/public', 'download', 'files', 'app-version.json'));
    sig += `|${st2.mtimeMs}:${st2.size}`;
  } catch { /* ignore */ }
  if (releaseManifestSig === null) { releaseManifestSig = sig; return false; }
  if (sig !== releaseManifestSig) { releaseManifestSig = sig; return true; }
  return false;
}
const apiReleaseC = async () => { if (await releaseManifestChanged()) { RO_CACHE.delete('release'); RO_CACHE.delete('release-check'); } return roCached('release', 120000, apiRelease); };
const apiReleaseCheckC = async () => { if (await releaseManifestChanged()) { RO_CACHE.delete('release'); RO_CACHE.delete('release-check'); } return roCached('release-check', 120000, apiReleaseCheck); };
const apiTimersC = () => roCached('timers', 120000, apiTimers);
const apiBackupsC = () => roCached('backups', 300000, apiBackups);
const apiNetInfoC = () => roCached('net-info', 120000, apiNetInfo);
const collectSecurityC = () => roCached('security', 120000, collectSecurity);
const apiDomainC = () => roCached('domain', 120000, apiDomain);
const apiStorageC = () => roCached('storage', 300000, apiStorage);
const apiHealthC = () => roCached('health', 60000, apiHealth);
const apiContainersC = () => roCached('containers', 60000, apiContainers);
const apiMaterialsC = () => roCached('materials', 300000, apiMaterials);
const apiWebInfoC = () => roCached('web-info', 120000, apiWebInfo);
const apiLogStatsC = () => roCached('log-stats', 120000, apiLogStats);
const apiBlocklistC = () => roCached('blocklist', 120000, apiBlocklist);
const apiBalancesC = () => roCached('balances', 120000, apiBalances);
const publicModelGroupsC = () => roCached('model-groups', 30000, publicModelGroups);

const SECURITY_HEADERS = {
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'no-referrer',
  'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',
};

function json(res, code, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(code, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    ...SECURITY_HEADERS,
  });
  res.end(body);
}

function requestIp(req) {
  const cf = String(req.headers['cf-connecting-ip'] || '').trim();
  if (cf) return cf;
  const real = String(req.headers['x-real-ip'] || '').trim();
  if (real) return real;
  const xff = String(req.headers['x-forwarded-for'] || '').split(',').map((v) => v.trim()).filter(Boolean);
  return xff[xff.length - 1] || String(req.socket.remoteAddress || '');
}

function cookieAttrs(req, maxAgeSec) {
  const host = String(req.headers.host || '').split(':')[0].toLowerCase();
  const isHttps = String(req.headers['x-forwarded-proto'] || '').toLowerCase() === 'https' || host === 'shushu.cyou';
  return `HttpOnly; SameSite=Strict; Path=/${isHttps ? '; Secure' : ''}; Max-Age=${maxAgeSec}`;
}


// ── 运维本地昵称（仅本面板展示，不写认证库、不改用户资料）────────
const ALIAS_DIR = path.join(__dirname, 'data');
const ALIAS_FILE = path.join(ALIAS_DIR, 'aliases.json');
function readAliases() {
  try {
    const raw = JSON.parse(fs.readFileSync(ALIAS_FILE, 'utf8'));
    return raw && typeof raw === 'object' && !Array.isArray(raw) ? raw : {};
  } catch {
    return {};
  }
}
function writeAliases(map) {
  fs.mkdirSync(ALIAS_DIR, { recursive: true });
  const tmp = ALIAS_FILE + '.tmp-' + process.pid;
  fs.writeFileSync(tmp, JSON.stringify(map, null, 2) + '\n', { mode: 0o600 });
  fs.renameSync(tmp, ALIAS_FILE);
}
function cleanAlias(value) {
  return String(value == null ? '' : value)
    .replace(/[\u0000-\u001f\u007f]/g, '')
    .trim()
    .slice(0, 40);
}

function safeEqual(a, b) {
  const ab = Buffer.from(String(a));
  const bb = Buffer.from(String(b));
  if (ab.length !== bb.length) return false;
  return crypto.timingSafeEqual(ab, bb);
}

// ── 面板登录（仅 PIN）────────────────────────────────────────────
// 旧 App 已下线，登录只接受 { pin }，不再保留用户名/密码入口。
// 登录后发 HMAC 签名的 HttpOnly + SameSite=Strict Cookie（HTTPS 下加 Secure）。
const PIN_SOURCE = process.env.OPS_PANEL_PIN ? 'OPS_PANEL_PIN' : process.env.PANEL_PIN ? 'PANEL_PIN' : (CFG && CFG.pin) ? 'config.json' : 'none';
console.log('[ops] PIN source: ' + PIN_SOURCE);

const PANEL_USER = String(process.env.OPS_PANEL_USER || (CFG && CFG.username) || 'zhbr');
const PANEL_PASSWORD = String(process.env.OPS_PANEL_PASSWORD || (CFG && CFG.password) || '');
const PANEL_SECRET = String(process.env.OPS_PANEL_SECRET || (CFG && CFG.secret) || 'ziwei-ops-dev-secret-change-me');
const SESSION_TTL_SEC = 12 * 60 * 60;
const COOKIE_NAME = 'zwops';
const AUTH_SERVICE_URL = String(process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100').replace(/\/+$/, '');
const OPS_ADMIN_EMAIL = String(process.env.OPS_ADMIN_EMAIL || 'zhbr@shushu.local');
const OPS_ADMIN_PASSWORD = String(process.env.OPS_ADMIN_PASSWORD || PANEL_PASSWORD);

function b64url(buf) {
  return Buffer.from(buf).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}
function signSession(user) {
  const payload = b64url(JSON.stringify({ u: user, exp: Date.now() + SESSION_TTL_SEC * 1000 }));
  const sig = b64url(crypto.createHmac('sha256', PANEL_SECRET).update(payload).digest());
  return `${payload}.${sig}`;
}
function verifySession(token) {
  if (!token || !token.includes('.')) return null;
  const [payload, sig] = token.split('.');
  const expect = b64url(crypto.createHmac('sha256', PANEL_SECRET).update(payload).digest());
  if (!safeEqual(sig, expect)) return null;
  try {
    const data = JSON.parse(Buffer.from(payload.replace(/-/g, '+').replace(/_/g, '/'), 'base64').toString('utf8'));
    if (!data || data.u !== PANEL_USER || !data.exp || data.exp < Date.now()) return null;
    return data;
  } catch { return null; }
}
function cookies(req) {
  const raw = String(req.headers.cookie || '');
  const out = {};
  for (const part of raw.split(';')) {
    const i = part.indexOf('=');
    if (i <= 0) continue;
    const key = part.slice(0, i).trim();
    const val = part.slice(i + 1).trim();
    try { out[key] = decodeURIComponent(val); } catch { out[key] = val; }
  }
  return out;
}
function currentSession(req) {
  return verifySession(cookies(req)[COOKIE_NAME]);
}
function loginFail(res, ip) {
  // 限制失败记录表体积，避免伪造 IP 撑爆内存。
  if (failLog.size > 5000) {
    const now = Date.now();
    for (const [k, v] of failLog) if (now - (v.ts || 0) > 10 * 60 * 1000) failLog.delete(k);
    if (failLog.size > 5000) failLog.clear();
  }
  const rec = failLog.get(ip) || { n: 0, ts: 0 };
  if (Date.now() - rec.ts > 10 * 60 * 1000) rec.n = 0;
  rec.n += 1; rec.ts = Date.now(); failLog.set(ip, rec);
  if (rec.n > 10) return json(res, 429, { error: 'too many attempts' });
  const delay = Math.min(2000, rec.n * 180);
  setTimeout(() => json(res, 401, { error: 'bad credentials' }), delay);
}
function authOk(req, res) {
  if (currentSession(req)) return true;
  json(res, 401, { error: 'login required' });
  return false;
}
function readJsonBody(req, limit = 8000) {
  return new Promise((resolve) => {
    let body = '';
    let bytes = 0;
    let tooLarge = false;
    let settled = false;
    const finish = (value) => { if (!settled) { settled = true; resolve(value); } };
    req.on('data', (chunk) => {
      if (tooLarge) return; // 继续排空请求体，保证 413 响应能正常发回
      bytes += chunk.length;
      if (bytes > limit) { tooLarge = true; body = ''; finish(null); return; }
      body += chunk;
    });
    req.on('end', () => {
      if (tooLarge) return finish(null);
      try { finish(JSON.parse(body || '{}')); } catch { finish(null); }
    });
    req.on('error', () => finish(null));
    req.on('aborted', () => finish(null));
  });
}

// 管理后台代理：面板不保存用户密码，只保存短时 JWT；过期后自动重新登录。
let adminToken = '';
let adminTokenExp = 0;
async function getAdminToken(force = false) {
  if (!force && adminToken && Date.now() < adminTokenExp) return adminToken;
  if (!OPS_ADMIN_PASSWORD) throw new Error('OPS_ADMIN_PASSWORD 未配置');
  const r = await fetch(`${AUTH_SERVICE_URL}/api/v1/auth/email/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: OPS_ADMIN_EMAIL, password: OPS_ADMIN_PASSWORD }),
    signal: AbortSignal.timeout(8000),
  });
  if (!r.ok) throw new Error(`管理员登录失败（${r.status}）`);
  const d = await r.json();
  adminToken = d.token;
  adminTokenExp = Date.now() + Math.max(60, Number(d.tokenExpires || 0) - 60) * 1000;
  return adminToken;
}
async function proxyAdmin(path, method = 'GET', body) {
  const call = async (force) => {
    const token = await getAdminToken(force);
    return fetch(`${AUTH_SERVICE_URL}/api/v1${path}`, {
      method,
      headers: { Authorization: `Bearer ${token}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
      body: body ? JSON.stringify(body) : undefined,
      signal: AbortSignal.timeout(12000),
    });
  };
  let r = await call(false);
  if (r.status === 401) r = await call(true);
  const text = await r.text();
  let data; try { data = JSON.parse(text); } catch { data = { raw: text.slice(0, 500) }; }
  return { status: r.status, data };
}

// ── 发卡订单权益：读取 acg 订单、自动/人工审核、发放积分与模型群组 ──
const fakaPoints = require('./faka_points')({ run, proxyAdmin });
const fakaPointsReady = fakaPoints.ensure().catch((e) => console.error('[faka-points] ensure failed:', e.message));

// 支付成功自动到账：每 10 秒扫一次已支付未发放订单；串行、可重入保护。
let autoPayBusy = false;
async function autoPayTick() {
  if (autoPayBusy) return;
  autoPayBusy = true;
  try {
    if (fakaPointsReady && typeof fakaPointsReady.catch === 'function') await fakaPointsReady.catch(() => {});
    await fakaPoints.ensure();
    const r = await fakaPoints.autoIssue({ limit: 20, actor: 'auto' });
    if (r.issued) console.log(`[faka-points] auto issued ${r.issued}/${r.checked}`);
    if (r.failed) console.warn('[faka-points] auto issue failed', r.items.filter((x) => !x.ok));
  } catch (e) {
    console.error('[faka-points] auto issue tick failed:', e.message);
  } finally {
    autoPayBusy = false;
  }
}
setTimeout(() => { void autoPayTick(); }, 4000);
setInterval(() => { void autoPayTick(); }, 10000);

// ── 发卡优惠券：直接读写信箱库 acg_coupon ──
const createOpsV110Ext = require('./lib/ops_v110_ext');
const createOpsV111Cluster = require('./lib/ops_v111_cluster');
const createOpsV132Remote = require('./lib/ops_v132_remote');
const getOpsV132Remote = () => (global.__opsV132Remote || (global.__opsV132Remote = createOpsV132Remote({ run, writeFileAtomic, configSnapshot, apiBlocklist })));
const fakaCoupons = require('./faka_coupons')({ run });

// 登录失败限速
const failLog = new Map(); // ip -> {n, ts}

// ── 系统信息读取 ──────────────────────────────────────────
function memInfo() {
  try {
    const txt = fs.readFileSync('/proc/meminfo', 'utf8');
    const get = (k) => {
      const m = new RegExp(`^${k}:\\s+(\\d+)`, 'm').exec(txt);
      return m ? Number(m[1]) : 0; // kB
    };
    return {
      memTotalKb: get('MemTotal'),
      memAvailableKb: get('MemAvailable'),
      swapTotalKb: get('SwapTotal'),
      swapFreeKb: get('SwapFree'),
    };
  } catch {
    return { memTotalKb: 0, memAvailableKb: 0, swapTotalKb: 0, swapFreeKb: 0 };
  }
}

function hostUptimeSec() {
  try {
    return Number(fs.readFileSync('/proc/uptime', 'utf8').split(' ')[0]);
  } catch {
    return 0;
  }
}

const SERVICES = [
  'ziwei', 'ziwei-ops', 'shushu-auth',
  'shushu-db-tunnel', 'mojing-faka-db-tunnel', 'nginx', 'mihomo',
  'fail2ban', 'mojing-ddns.timer',
];
const RESTARTABLE = new Set([
  'ziwei', 'ziwei-ops', 'shushu-auth',
  'shushu-db-tunnel', 'mihomo',
]);

async function serviceInfo(name) {
  const fields = ['ActiveState', 'SubState', 'MainPID', 'NRestarts', 'MemoryCurrent', 'UnitFileState'];
  const args = ['show', name, ...fields.flatMap((f) => ['-p', f]), '--no-pager'];
  const r = await run('systemctl', args, { timeout: 8000 });
  if (r.err && !r.out) return { name, error: String(r.err.message || r.errOut) };
  const kv = {};
  for (const line of r.out.split('\n')) {
    const i = line.indexOf('=');
    if (i > 0) kv[line.slice(0, i)] = line.slice(i + 1);
  }
  let uptimeSec = 0;
  const pid = Number(kv.MainPID || 0);
  if (pid > 0) {
    const ps = await run('ps', ['-o', 'etimes=', '-p', String(pid)], { timeout: 6000 });
    uptimeSec = Number((ps.out || '').trim()) || 0;
  }
  const memCur = Number(kv.MemoryCurrent);
  return {
    name,
    active: kv.ActiveState || 'unknown',
    sub: kv.SubState || '',
    enabled: (kv.UnitFileState || '').replace('vendor ', '') === 'enabled',
    restarts: Number(kv.NRestarts || 0),
    memoryMb: memCur > 0 ? Math.round(memCur / 1024 / 1024) : null,
    uptimeSec,
  };
}

// ── AI key（从站点 .env.local 读，缓存）──────────────────
let aiKeyCache = null;
function aiKey() {
  if (aiKeyCache) return aiKeyCache;
  const txt = readEnvText();
  const m = txt ? /^AI_1_KEY=(.+)$/m.exec(txt) : null;
  aiKeyCache = m ? m[1].trim() : '';
  return aiKeyCache;
}

// ── 测活策略（2026-12-27 v2.7.0）────────────────────────────────
// 后台与启动流程仍然零测活：绝不自动、批量或定时向上游发送探测。
// 仅当运维在面板点击「测活」时，POST /api/model-pool/probe 才对指定模型做一次轻量探测。
// 面板日常仍读取主站本机回环 /api/runtime-health 的进程内存快照（冷却层、限流计数）。
// ── 二级入口：所有 API 清单（名字 + 来源 + 模型，不含 key）────────
function readAllSources() {
  const txt = readEnvText();
  if (!txt) return [];
  const m = /^AI_SOURCES=(.+)$/m.exec(txt);
  if (!m) return [];
  try { const arr = JSON.parse(m[1].trim()); return Array.isArray(arr) ? arr : []; } catch { return []; }
}

// 模型白名单：与 lib/ai/model-policy.ts 的 TEXT_SMART_GROUPS / VISION_ORDER 保持一致。
// 运维面板只展示这些模型；AI_SOURCES 里即便残留旧模型也不会出现在列表/探测里。
const DYNAMIC_POOL_FILE = '/opt/ziwei/ziwei-doushu/data/ai-dynamic-pool.json';
// 运维面板保存后写这里；站点启动时读取（改完自动重启 ziwei）。
const MODEL_POOL_FILE = '/opt/ziwei/ziwei-doushu/data/ai-model-pool.json';
const MODEL_SCORES_FILE = '/opt/ziwei/ziwei-doushu/data/model-scores.json';
const TEXT_ORDER = [
  { no: '00', ids: [], dynamic: true },
  { no: '01', ids: ['kimi-k3.1-pro|antdigital', 'qwen4-max|antdigital', 'minimax-m4|antdigital', 'glm-5.4|antdigital'] },
  { no: '02', ids: ['claude-opus-4-5|speed4', 'claude-sonnet-4-5|speed4', 'claude-haiku-5-5|xxs', 'deepseek-v4.1-flash|speed4', 'gemini-3-flash|speed4', 'gemini-2.5-pro|speed4', 'gemini-3.1-pro|speed4', 'deepseek-v4.1-flash-1214|xxs', 'glm-5.3-flash|xxs', 'gpt-6-luna|xxs', 'gpt-6.1-sol|xxs', 'gpt-6.2-sol|xxs', 'gpt-6.3-astra|xxs', 'minimax-m3.1-flash|xxs', 'qwen4-35b|xxs', 'step-5-preview|xxs'] },
  { no: '03', ids: ['抗截断-gemini-4-neon|77625', 'gemini-3.8-flash|gemini', 'gemini-3.6-flash|gemini', 'gemini-3.5-flash-lite|gemini', '0z-deepseek-v4.1-flash|77625', 'gemini-3-flash|77625', 'gemini-3.1-flash|77625', 'gemini-3.1-flash-lite|77625', 'gemini-3.1-pro|77625', 'gemini-3.5-flash-lite|77625', 'gemini-3.6-flash|77625', 'gemini-3.8-flash|77625', 'gemini-4-h|77625', 'gemini-4-neon|77625', 'gemini-helium|77625', 'x-deepseek-v4.1-flash|77625', '抗截断-gemini-3-flash|77625', '抗截断-gemini-3.1-pro|77625', '抗截断-gemini-3.8-flash|77625', '抗截断-gemini-4-h|77625', '抗截断-gemini-helium|77625'] },
  { no: '04', ids: ['deepseek-v4-1-flash-1017|coarena', 'deepseek-flash|sensenova'] },
  { no: '05', ids: ['glm-5.3|sensenova', 'kimi-k3|sensenova'] },
  { no: '06', ids: ['freecode/free|freecode', 'milionseek/deepseek-v4.1-flash-free|milionseek', 'opencode-zen-free/deepseek-v4.1-flash-free|opencode', 'opencode-zen-free/mimo-v2.6-flash-free|opencode', 'opencode-zen-free/hy4-flash-free|opencode'] },
  { no: '07', ids: ['gpt-6.1-sol|arcabox', 'gpt-6.2-sol|arcabox', 'gpt-6.3-astra|arcabox'] },
  { no: '08', ids: ['@cf/qwen/qwen3.8-27b|cloudflare'] },
  { no: '09', ids: ['DeepSeek-V4.1-Flash|amd_radeon', 'DeepSeek-V4-Flash|amd_radeon', 'Gemma-4-31B-IT|amd_radeon', 'GLM-5.3-Flash|amd_radeon', 'Hy4.1-flash|amd_radeon', 'MiMo-V2.6-Flash|amd_radeon', 'Qwen3.8-27B|amd_radeon', 'Qwen3.8-Flash-Next|amd_radeon', 'Qwen4-35B-A3B|amd_radeon'] },
  { no: '10', ids: ['gpt-6.1-sol|xingchi', 'gpt-6.3-astra|xingchi'] },
  { no: '11', ids: ['claude-haiku-4-5|turborouter', 'claude-sonnet-5-5|turborouter', 'claude-opus-5|turborouter', 'gpt-6-sol|turborouter', 'gpt-6-astra|turborouter', 'claude-opus-4-8|turborouter', 'gpt-6-1-terra|turborouter', 'gpt-6-luna|turborouter', 'claude-fable-5|turborouter', 'gpt-6.2-sol|turborouter', 'gpt-6.2-astra|turborouter', 'gpt-6.3-astra|turborouter', 'claude-opus-5-5|turborouter', 'claude-fable-5-2|turborouter', 'gpt-6-1-sol|turborouter', 'claude-fable-5-1|turborouter', 'claude-sonnet-4-6|turborouter', 'claude-opus-4-7|turborouter', 'claude-haiku-5-5|turborouter', 'deepseek-v4.1-flash|turborouter', 'claude-opus-4-6|turborouter', 'gpt-5.6-terra|turborouter', 'gpt-5.6-luna|turborouter', 'claude-sonnet-5|turborouter', 'gpt-5.6-sol|turborouter'] },
];
const VISION_ORDER_OPS = [
  { no: '01', ids: ['opencode-zen-free/deepseek-v4.1-flash-free|opencode', 'opencode-zen-free/mimo-v2.6-flash-free|opencode', 'opencode-zen-free/hy4-flash-free|opencode', 'glm-4.6v-flash|zhipu-free'] },
];
const DEFAULT_TEXT_GROUPS = TEXT_ORDER.filter((g) => !g.dynamic).map((g) => g.ids);
const DEFAULT_VISION_ORDER = VISION_ORDER_OPS.map((g) => g.ids);
const DEFAULT_DYNAMIC_SOURCES = ['cloudflare'];

function cleanIdList(arr) {
  if (!Array.isArray(arr)) return [];
  return arr.map((v) => String(v == null ? '' : v).trim()).filter(Boolean);
}

function flattenIdList(arr) {
  if (typeof arr === 'string' && arr.trim()) return [arr.trim()];
  if (!Array.isArray(arr)) return [];
  const out = [];
  for (const v of arr) {
    if (Array.isArray(v)) out.push(...flattenIdList(v));
    else if (typeof v === 'string' && v.trim()) out.push(v.trim());
  }
  return out;
}

function toIds(x) {
  return Array.isArray(x)
    ? x.filter((s) => typeof s === 'string' && s.trim()).map((s) => s.trim())
    : (typeof x === 'string' && x.trim() ? [x.trim()] : []);
}

/** 读取运维可编辑的模型池。文件存在时严格按文件（允许「智能选择」为空 = 已清空）。 */
function readModelPool() {
  let raw = null;
  try { raw = JSON.parse(fs.readFileSync(MODEL_POOL_FILE, 'utf8')); } catch { raw = null; }
  const hasFile = !!(raw && typeof raw === 'object');
  const textRaw = Array.isArray(raw && raw.text)
    ? raw.text.map(cleanIdList).filter((g) => g.length)
    : [];
  const text = textRaw.length ? textRaw : DEFAULT_TEXT_GROUPS;
  const visionRaw = flattenIdList(raw && raw.vision);
  const vision = visionRaw.length ? visionRaw : flattenIdList(DEFAULT_VISION_ORDER);
  const dynamicSources = Array.isArray(raw && raw.dynamicSources)
    ? cleanIdList(raw.dynamicSources)
    : DEFAULT_DYNAMIC_SOURCES;
  return {
    text,
    vision,
    dynamicSources: dynamicSources.length ? dynamicSources : DEFAULT_DYNAMIC_SOURCES,
    updatedAt: raw && raw.updatedAt ? String(raw.updatedAt) : '',
    configured: hasFile,
  };
}

function readDynamicPicks(sources = DEFAULT_DYNAMIC_SOURCES) {
  try {
    const d = JSON.parse(fs.readFileSync(DYNAMIC_POOL_FILE, 'utf8'));
    const picks = d && d.text && d.text.picks;
    if (!picks || typeof picks !== 'object') return [];
    const out = [];
    for (const source of sources) {
      const arr = Array.isArray(picks[source]) ? picks[source] : [];
      const best = arr.slice().sort((a, b) => (Number(b.score) || 0) - (Number(a.score) || 0))[0];
      if (best && best.id) out.push({ source, id: String(best.id), label: String(best.label || best.id), score: best.score });
    }
    return out;
  } catch { return []; }
}

function apiList() {
  const srcs = readAllSources();
  const pool = readModelPool();
  const byKey = new Map();
  const bySource = new Map();
  for (const s of srcs) {
    bySource.set(s.id, s);
    for (const model of flattenIdList(s.models)) byKey.set(model + '|' + s.id, { src: s, model });
  }
  const catalogText = [...TEXT_ORDER.filter((g) => !g.dynamic).flatMap((g) => g.ids)];
  const extraText = flattenIdList(pool.text).filter((id) => !catalogText.includes(id));
  const textIds = [...catalogText, ...extraText];
  const textGroups = (pool.text.length ? pool.text : [TEXT_ORDER.filter((g) => !g.dynamic).flatMap((g) => g.ids)])
    .map((ids, i) => ({ no: String(i + 1).padStart(2, '0'), ids: toIds(ids) }));
  const visionIds = flattenIdList(pool.vision).length ? flattenIdList(pool.vision) : flattenIdList(DEFAULT_VISION_ORDER);
  const visionGroupSrc = Array.isArray(pool.vision) && pool.vision.length
    ? (pool.vision.every((x) => typeof x === 'string') ? [pool.vision] : pool.vision)
    : [visionIds];
  const visionGroups = visionGroupSrc
    .map((ids, i) => ({ no: String(i + 1).padStart(2, '0'), ids: toIds(ids).length ? toIds(ids) : flattenIdList(ids) }));
  const list = [];
  const seen = new Set();
  const push = (id, no, group, role, labelHint) => {
    if (typeof id !== 'string') return;
    id = id.trim();
    const seenKey = `${group}::${id}`;
    if (!id || seen.has(seenKey)) return;
    seen.add(seenKey);
    const cut = id.lastIndexOf('|');
    const model = cut >= 0 ? id.slice(0, cut) : id;
    const source = cut >= 0 ? id.slice(cut + 1) : '';
    const hit = byKey.get(id);
    const src = hit ? hit.src : bySource.get(source);
    list.push({
      id, model, source,
      displayName: modelDisplayName(model, source),
      label: labelHint || (src && src.label) || source,
      kind: (src && src.kind) || 'openai',
      order: no, group, role,
      configured: !!(hit || (role === '动态 00' && src)),
    });
  };
  // 00：动态源各取分数第一；运行时由站点随机。
  for (const p of readDynamicPicks(pool.dynamicSources)) push(p.id + '|' + p.source, '00', '文字', '动态 00', p.label);
  // 固定文字模型目录始终列出（即便智能选择已清空，面板仍可查看/探测/配置分组）
  for (const id of catalogText) push(id, '—', '文字', '固定', null);
  for (const g of textGroups) {
    for (const id of g.ids) if (!catalogText.includes(id)) push(id, g.no, '文字', '固定', null);
  }
  for (const g of visionGroups) {
    for (const id of g.ids) push(id, g.no, '图像', '固定', null);
  }
  const groupRank = (g) => (g.group === '文字' ? 0 : 1);
  const orderRank = (a) => {
    const orders = a.group === '文字' ? textGroups : visionGroups;
    const i = orders.findIndex((g) => g.no === a.order);
    return i < 0 ? 99 : i;
  };
  list.sort((a, b) => groupRank(a) - groupRank(b) || orderRank(a) - orderRank(b));
  return list;
}

function readModelScores() {
  try {
    const raw = JSON.parse(fs.readFileSync(MODEL_SCORES_FILE, 'utf8'));
    const body = raw && typeof raw === 'object' ? raw.scores : null;
    if (!body || typeof body !== 'object') return {};
    const out = {};
    for (const [id, val] of Object.entries(body)) {
      const n = Number(val);
      if (String(id || '').trim() && Number.isFinite(n)) out[String(id).trim()] = n;
    }
    return out;
  } catch { return {}; }
}

/** 文字智能队列：固定目录 + 已配置模型去重后按评分降序（每次刷新实时重算，旧手动分组已废弃）。 */
const APP_REMOTE_CONFIG_FILE = '/opt/ziwei/ziwei-doushu/data/app-remote-config.json';

const OPS_PANEL_COPY_FILE = '/opt/ziwei-ops/data/ops-panel-copy.json';
const DEFAULT_OPS_PANEL_COPY = {"modelPoolBanner":"按评分自动选模型 · 改评分马上生效，不用重启主站","securityBanner":"自动拦攻击已开启 · 可以查看各条规则拦了多少人","hotConfigNotice":"模型名单、群组、显示名、渠道名、评分规则和安全说明都由云端下发，改完不用重装运维 App","overviewTitle":"现在整体顺不顺","metricNodes":"三台服务器","metricNodesHintOk":"都正常，不用管","metricNodesHintBad":"有机器异常，点下面查看","metricServices":"关键服务","metricServicesHint":"主站、登录、网站网关","metricAlerts":"需要留意的告警","metricAlertsHintOk":"没有问题","metricAlertsHintBad":"有告警，点这里看","metricBan":"自动拦住的攻击","metricBanHint":"一共拦过 {total} 次，数字大通常是好事","releaseBadge":"用户安装包现在是 v{version}（{size}）","releaseBadgeLoading":"正在读取安装包版本…","quickTitle":"常用操作","quickSubtitle":"常用功能一键直达；会改线上内容的操作，执行前都会再问你一遍","quickInspect":"一键巡检","quickFx":"画质与提示","quickModels":"模型评分","quickSyncCdn":"同步下载站","quickSyncCdnBusy":"同步中…","quickPromo":"发码发券","quickTunnel":"加密连线","syncCdnTitle":"把官网和安装包同步到下载站","syncCdnMessage":"把最新官网页面、下载页和安装包推到下载站，大约 3~15 秒。确认现在就做？","nodesTitle":"三台服务器状态","nodesSubtitle":"主服跑业务 · 数据服存账号和日志 · 下载站负责官网和安装包","nodesAllOk":"全部正常","nodesHasIssue":"有异常","nodeMain":"主服务器","nodeMainRole":"负责网站、AI 解读和这个运维后台","nodeData":"数据服务器","nodeDataRole":"负责账号、积分和每天的日志归档","nodeCdn":"下载站节点","nodeCdnRole":"用户下载官网页面和安装包走这里","nodeOkLatency":"连得上 · 响应 {ms}","nodeOk":"连线正常","nodeBad":"连不上，需要检查加密连线","nodeCdnOk":"在线 · 响应 {ms}","nodeCdnBad":"异常了，点下面去检查","archiveLogs":"马上打包日志","archiveLogsBusy":"归档中…","archiveLogsTitle":"立即归档三机日志","archiveLogsMessage":"把三台机器的日志马上打包存到数据服务器。确认现在做？","goServerManage":"去服务器管理页","siteTitle":"官网 · 知识库 · 安装包版本","siteSubtitle":"看官网能不能打开、知识库有多少内容、用户装的是哪个版本","siteAllOk":"都能打开","sitePending":"还在核对","siteEmpty":"还没拿到官网和知识库状态","siteEmptyHint":"往下拉一下就能重新检测","siteOkBadge":"正常 · {ms} 毫秒","siteBadBadge":"打不开（代码 {code}）","kbCats":"知识库大类","kbItems":"知识库条目","kbItemsHint":"扩充知识库后这里会自动变多","kbReadFail":"读取失败","releaseLine":"用户现在能下到的版本：v{version}（{size}）","releaseHint":"配套资源 {resource} · 点这里看更新说明","hardwareTitle":"主服务器占用情况","hardwareSubtitle":"超过 80% 就偏高了，建议看看是不是内存太满，或者清一下日志缓存","memLabel":"内存占用","swapLabel":"备用内存 (Swap)","diskLabel":"系统磁盘","businessTitle":"用户概况与对外访问检测","businessSubtitle":"看注册和活跃情况；也可以手动再测一遍官网能不能打开","probeBusy":"检测中…","probeAction":"再测一遍","usersTotal":"一共注册了多少人","usersToday":"今天有多少人在用 / 签到","gradeOk":"健康","gradeWarn":"需关注","tunnelOnline":"连线正常","tunnelReconnecting":"重连中","tunnelOffline":"连线断开","tunnelDirect":"直连","tunnelBanner":"加密连线断了，点右侧立刻重连","reconnect":"一键重连","reconnecting":"重连中…","fxPageTitle":"画质特效与新手提示","fxSectionTitle":"画质与特效强度","fxSectionSubtitle":"管 App 画面好看程度；改完立刻生效，不用重新发安装包","hintsSectionTitle":"给新手看的提示文案","hintsSectionSubtitle":"写给新用户看的说明；不填也不会影响别的设置","saveAction":"检查并保存","reloadAction":"重新加载","infraFxTab":"画质与提示","infraServerTab":"服务器","infraSecurityTab":"安全防护","infraFxHint":"改 App 的画面特效和提示文案，保存后立刻生效，不用重新发安装包","infraServerHint":"看服务器跑得顺不顺、查日志、做备份；重启之类的危险操作会先问你一遍","infraSecurityHint":"自动拦住乱撞的攻击 IP、黑名单和告警记录；数字变大通常说明拦截在起作用"};

function loadOpsPanelCopy() {
  const out = Object.assign({}, DEFAULT_OPS_PANEL_COPY);
  try {
    const raw = JSON.parse(fs.readFileSync(OPS_PANEL_COPY_FILE, 'utf8'));
    const src = (raw && typeof raw === 'object' && raw.panelCopy && typeof raw.panelCopy === 'object')
      ? raw.panelCopy
      : (raw && typeof raw === 'object' ? raw : null);
    if (src) {
      for (const [k, v] of Object.entries(src)) {
        if (typeof v === 'string' && v.trim()) out[String(k)] = v.trim();
      }
    }
  } catch {}
  return out;
}

function saveOpsPanelCopy(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) throw new Error('请求体无效');
  const incoming = (body.panelCopy && typeof body.panelCopy === 'object') ? body.panelCopy : body;
  const merged = loadOpsPanelCopy();
  for (const [k, v] of Object.entries(incoming)) {
    const key = String(k || '').trim();
    if (!key || key.length > 80) continue;
    if (v === null) { delete merged[key]; continue; }
    const text = String(v).trim();
    if (text.length > 600) throw new Error('文案「' + key + '」超过 600 字');
    if (text) merged[key] = text;
  }
  const doc = {
    version: 1,
    note: '墨荆运维 App 界面文案热更新。改这里后，运维 App 下次同步云端配置即可生效，不用重新发安装包。',
    updatedAt: new Date().toISOString(),
    panelCopy: merged,
  };
  try { if (typeof configSnapshot === 'function') configSnapshot('运维 App 界面文案热更新'); } catch {}
  writeFileAtomic(OPS_PANEL_COPY_FILE, JSON.stringify(doc, null, 2) + String.fromCharCode(10), 0o644);
  return { ok: true, updatedAt: doc.updatedAt, panelCopy: merged };
}
const FAIL2BAN_JAIL_LABELS = {
  sshd: 'SSH 防暴力破解',
  'nginx-scanner': 'Web 漏洞扫描拦截',
  recidive: '累犯长效封禁',
  'nginx-http-auth': 'HTTP 认证防爆破',
  'nginx-limit-req': '请求频率拦截',
};

function saveModelScores(body) {
  if (!body || typeof body !== 'object') throw new Error('请求体无效');
  const updates = {};
  if (body.scores && typeof body.scores === 'object' && !Array.isArray(body.scores)) {
    for (const [k, v] of Object.entries(body.scores)) {
      const id = String(k || '').trim();
      const num = Number(v);
      if (!id || id.length > 180) continue;
      if (!Number.isFinite(num) || num < 0 || num > 200) throw new Error('模型评分须在 0~200 之间');
      updates[id] = Math.round(num * 10) / 10;
    }
  } else if (body.id != null && body.score != null) {
    const id = String(body.id || '').trim();
    const num = Number(body.score);
    if (!id || id.length > 180) throw new Error('模型 ID 不合法');
    if (!Number.isFinite(num) || num < 0 || num > 200) throw new Error('评分须在 0~200 之间');
    updates[id] = Math.round(num * 10) / 10;
  }
  const keys = Object.keys(updates);
  if (!keys.length) throw new Error('未提供有效的评分更新项');
  let doc = { version: 1, updatedAt: new Date().toISOString(), note: '智能文字队列按 score 降序；每次刷新实时读取本文件（mtime 热更新，无需重启）。不测活；失败直接换下一个。', scores: {} };
  try {
    const raw = JSON.parse(fs.readFileSync(MODEL_SCORES_FILE, 'utf8'));
    if (raw && typeof raw === 'object') doc = raw;
    if (!doc.scores || typeof doc.scores !== 'object') doc.scores = {};
  } catch {}
  for (const k of keys) doc.scores[k] = updates[k];
  doc.updatedAt = new Date().toISOString();
  writeFileAtomic(MODEL_SCORES_FILE, JSON.stringify(doc, null, 2) + String.fromCharCode(10), 0o644);
  return { ok: true, updatedCount: keys.length, updatedAt: doc.updatedAt, scores: updates };
}

function apiOpsRemoteConfig() {
  let smartSelect = null;
  try {
    const rc = JSON.parse(fs.readFileSync(APP_REMOTE_CONFIG_FILE, 'utf8'));
    if (rc && typeof rc === 'object' && rc.smartSelect && typeof rc.smartSelect === 'object') smartSelect = rc.smartSelect;
  } catch {}
  return {
    ok: true,
    version: '1.3.2',
    updatedAt: new Date().toISOString(),
    ...dynamicLabelMeta(),
    smartSelect: smartSelect || { enabled: true, cooldownMinutes: 5, backupPenalty: 4, defaultBaseScore: 62 },
    fail2banJailLabels: FAIL2BAN_JAIL_LABELS,
    panelCopy: loadOpsPanelCopy(),
    features: { modelProbeEnabled: false, pureScoreMode: true, hotCopyEnabled: true },
  };
}
function autoScoreTextQueue(pool = readModelPool()) {
  const catalog = TEXT_ORDER.filter((g) => !g.dynamic).flatMap((g) => g.ids);
  const all = [...new Set([...catalog, ...flattenIdList(pool.text)])];
  const scores = readModelScores();
  const scoreOf = (id) => {
    const n = Number(scores[id]);
    return Number.isFinite(n) ? n : 0;
  };
  const order = new Map(all.map((id, i) => [id, i]));
  return all.slice().sort((a, b) => (scoreOf(b) - scoreOf(a)) || ((order.get(a) || 0) - (order.get(b) || 0)));
}

/** 面板展示：模型池 + API 源（绝不返回 key）。文字队列按评分自动排序，旧手动排序已废弃。 */
function publicModelPool() {
  const pool = readModelPool();
  const sources = readAllSources().map((s) => ({
    id: String(s.id || ''),
    label: String(s.label || s.id || ''),
    base: String(s.base || ''),
    kind: String(s.kind || 'openai'),
    models: Array.isArray(s.models) ? s.models.map(String) : [],
    hasKey: !!s.key,
  }));
  const ranked = autoScoreTextQueue(pool);
  const scores = readModelScores();
  return {
    text: ranked.length ? [ranked] : [],
    vision: flattenIdList(pool.vision),
    dynamicSources: pool.dynamicSources,
    dynamicPicks: readDynamicPicks(pool.dynamicSources),
    autoScore: true,
    smartQueue: ranked,
    scores: Object.fromEntries(ranked.map((id) => [id, Number.isFinite(Number(scores[id])) ? Number(scores[id]) : 0])),
    deprecated: { textGroups: true, interpretPriority: true },
    updatedAt: pool.updatedAt,
    configured: pool.configured,
    sources,
    ...dynamicLabelMeta(),
  };
}

function normalizePoolGroups(input, field, maxGroups, maxItems, allowEmpty = false) {
  if (!Array.isArray(input)) throw new Error(`${field} 必须是数组`);
  const out = [];
  for (const raw of input.slice(0, maxGroups)) {
    const ids = cleanIdList(raw);
    if (!ids.length) continue;
    for (const id of ids) {
      if (id.length > 180) throw new Error(`${field} 模型 ID 过长`);
      if (!id.includes('|')) throw new Error(`模型「${id}」缺少来源，应为 model|source`);
      if (out.flat().includes(id)) throw new Error(`模型「${id}」重复`);
    }
    if (ids.length > maxItems) throw new Error(`${field} 单组模型过多`);
    out.push(ids);
  }
  if (!out.length && !allowEmpty) throw new Error(`${field} 至少保留 1 个模型`);
  return out;
}

function sanitizeSources(input) {
  if (!Array.isArray(input) || !input.length) throw new Error('至少保留 1 个 API 源');
  if (input.length > 40) throw new Error('API 源最多 40 个');
  const old = new Map(readAllSources().map((s) => [String(s.id), s]));
  const seen = new Set();
  return input.map((raw) => {
    const id = String((raw && raw.id) || '').trim();
    if (!/^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$/.test(id)) throw new Error(`API ID 不合法：${id || '空'}`);
    if (seen.has(id)) throw new Error(`API ID 重复：${id}`);
    seen.add(id);
    const label = String((raw && raw.label) || id).trim().slice(0, 40);
    const base = String((raw && raw.base) || '').trim().replace(/\/+$/, '');
    if (!/^https?:\/\/[^\s]+$/i.test(base) || base.length > 300) throw new Error(`API ${id} 的 Base URL 不合法`);
    const kind = String((raw && raw.kind) || 'openai').trim().toLowerCase();
    if (!/^[a-z0-9_-]{1,20}$/.test(kind)) throw new Error(`API ${id} 的协议类型不合法`);
    const models = cleanIdList(raw && raw.models).slice(0, 120);
    if (!models.length) throw new Error(`API ${id} 至少配置 1 个模型`);
    for (const m of models) {
      if (m.length > 160 || /[\r\n]/.test(m)) throw new Error(`API ${id} 的模型 ID 不合法`);
    }
    const key = String((raw && raw.key) || '').trim();
    if (key.length > 600 || /[\r\n]/.test(key)) throw new Error(`API ${id} 的密钥不合法`);
    const oldSrc = old.get(id);
    const finalKey = key || (oldSrc && oldSrc.key) || '';
    if (!finalKey) throw new Error(`API ${id} 缺少密钥`);
    return { ...(oldSrc || {}), id, label, base, kind, key: finalKey, models };
  });
}

function writeFileAtomic(file, data, mode = 0o644) {
  const tmp = `${file}.tmp-${process.pid}-${Date.now()}`;
  fs.writeFileSync(tmp, data, { mode });
  fs.renameSync(tmp, file);
  try { fs.chmodSync(file, mode); } catch { /* ignore */ }
}

async function writeEncryptedEnv(nextText) {
  const tmp = `/etc/ziwei/.env-tmp-${crypto.randomBytes(8).toString('hex')}`;
  const enc = `${tmp}.enc`;
  try {
    fs.writeFileSync(tmp, nextText, { mode: 0o600 });
    const r = await run('openssl', ['enc', '-aes-256-cbc', '-pbkdf2', '-iter', '300000', '-salt', '-in', tmp, '-out', enc, '-pass', 'file:/etc/ziwei/secret.key'], { timeout: 20000 });
    if (r.err) throw new Error('加密 env 失败：' + String(r.errOut || r.err.message).slice(0, 160));
    const check = await run('openssl', ['enc', '-d', '-aes-256-cbc', '-pbkdf2', '-iter', '300000', '-in', enc, '-pass', 'file:/etc/ziwei/secret.key'], { timeout: 20000 });
    if (check.err || !check.out.includes('AI_SOURCES=')) throw new Error('env 加密校验失败');
    try { fs.copyFileSync('/etc/ziwei/env.enc', `/etc/ziwei/env.enc.bak-pool-${Date.now()}`); } catch { /* first run */ }
    fs.renameSync(enc, '/etc/ziwei/env.enc');
    fs.chmodSync('/etc/ziwei/env.enc', 0o600);
    // 运维进程后续读取的明文副本（tmpfs，600）。
    try { fs.writeFileSync('/run/ziwei-ops-env', nextText, { mode: 0o600 }); } catch { /* ignore */ }
  } finally {
    try { fs.unlinkSync(tmp); } catch { /* ignore */ }
    try { fs.unlinkSync(enc); } catch { /* ignore */ }
  }
}

async function saveModelPool(body) {
  if (!body || typeof body !== 'object') throw new Error('请求体无效');
  const sources = sanitizeSources(body.sources);
  // 2026-12-21：旧「文字智能分组/顺序」已废弃，body.text 不再接受写入；文字队列由评分表实时生成。
  const vision = normalizePoolGroups(body.vision, '图像智能', 10, 20, true);
  const sourceIds = new Set(sources.map((s) => s.id));
  // 删除 API 后同步清理其模型，避免留下永远不可用的条目。
  const cleanGroups = (groups) => groups
    .map((ids) => ids.filter((id) => sourceIds.has(id.slice(id.lastIndexOf('|') + 1))))
    .filter((ids) => ids.length);
  const cleanText = [];
  const cleanVision = cleanGroups(vision);
  // 文字分组固定留空（兼容字段）；图像顺序与动态 00 来源照常保存。
  const dynamicSources = cleanIdList(body.dynamicSources).filter((id) => sourceIds.has(id));
  if (!dynamicSources.length) throw new Error('请至少保留 1 个动态 00 来源');

  const envText = readEnvText();
  if (!envText) throw new Error('服务器 env 不可读');
  const line = 'AI_SOURCES=' + JSON.stringify(sources);
  const lines = envText.split('\n');
  let hit = false;
  for (let i = 0; i < lines.length; i += 1) {
    if (lines[i].startsWith('AI_SOURCES=')) { lines[i] = line; hit = true; break; }
  }
  if (!hit) lines.push(line);
  const nextEnv = lines.join('\n').replace(/\n*$/, '\n');

  const pool = {
    text: cleanText,
    vision: cleanVision,
    dynamicSources,
    updatedAt: new Date().toISOString(),
    updatedBy: 'ops-auto-score-v1',
    note: '文字智能按 data/model-scores.json 评分自动排序；text 字段废弃留空。',
  };
  try { configSnapshot('自动：保存模型池前'); } catch { /* 快照失败不阻断保存 */ }
  const poolTmp = `${MODEL_POOL_FILE}.tmp-${process.pid}-${Date.now()}`;
  fs.writeFileSync(poolTmp, JSON.stringify(pool, null, 2) + '\n', { mode: 0o644 });
  try {
    await writeEncryptedEnv(nextEnv);
    fs.renameSync(poolTmp, MODEL_POOL_FILE);
    try { fs.chmodSync(MODEL_POOL_FILE, 0o644); } catch { /* ignore */ }
  } catch (e) {
    try { fs.unlinkSync(poolTmp); } catch { /* ignore */ }
    throw e;
  }

  const r = await run('systemctl', ['restart', 'ziwei'], { timeout: 30000 });
  await new Promise((s) => setTimeout(s, 2200));
  return {
    ok: !r.err,
    restarted: !r.err,
    restartError: r.err ? String(r.errOut || r.err.message || '重启失败').slice(0, 200) : '',
    textCount: autoScoreTextQueue({ text: [], vision: cleanVision, dynamicSources }).length,
    visionCount: cleanVision.length,
    sourceCount: sources.length,
  };
}


// ── AI 模型群组（11 组：DeepSeek 为默认用户组，其余按需授权）──
// 模型标准展示名（与主站 lib/ai/model-display-labels.ts 保持一致；只影响展示，不改上游真实 model ID）
const MODEL_DISPLAY_LABELS = {
  "deepseek-v4-1-flash-1017": "DeepSeek V4.1 Flash 1017",
  "deepseek-flash": "DeepSeek V4.1 Flash 0731",
  "opencode-zen-free/deepseek-v4.1-flash-free": "DeepSeek V4.1 Flash 1214",
  "freecode/free": "DeepSeek V4.1 Flash 0731（备用）",
  "milionseek/deepseek-v4.1-flash-free": "DeepSeek v4.1 1017（备用）",
  "claude-opus-4-5": "Claude Opus 4.5",
  "claude-sonnet-4-5": "Claude Sonnet 4.5",
  "claude-haiku-5-5": "Claude Haiku 5.5",
  "抗截断-gemini-4-neon": "Gemini 4 Neon",
  "gemini-3.8-flash": "Gemini 3.8 Flash",
  "gemini-3.6-flash": "Gemini 3.6 Flash",
  "gemini-3.5-flash-lite": "Gemini 3.5 Flash Lite",
  "gpt-6.1-sol": "GPT-6.1 Sol",
  "gpt-6.2-sol": "GPT-6.2 Sol",
  "gpt-6.3-astra": "GPT-6.3 Astra",
  "qwen4-max": "Qwen 4 Max",
  "@cf/qwen/qwen3.8-27b": "Qwen 3.8 27B",
  "kimi-k3.1-pro": "Kimi K3.1 Pro",
  "kimi-k3": "Kimi K3",
  "glm-5.4": "GLM-5.4",
  "glm-5.3": "GLM-5.3",
  "glm-4.6v-flash": "GLM-4.6V Flash",
  "minimax-m4": "MiniMax M4",
  "opencode-zen-free/mimo-v2.6-flash-free": "MiMo V2.6 Flash",
  "opencode-zen-free/hy4-flash-free": "HY-4 Flash",
  "opencode-zen-free/big-pickle": "Big Pickle",
  "opencode-zen-free/iceman-free": "Iceman",
  "opencode-zen-free/nemotron-3.5-super-vl-free": "Nemotron 3.5 Super VL",
  "opencode-zen-free/nemotron-3.5-lightning-free": "Nemotron 3.5 Lightning",
  "opencode-zen-free/flint-v1.1-free": "Flint V1.1",
  "DeepSeek-V4.1-Flash": "DeepSeek V4.1 Flash 1214（备用）",
  "DeepSeek-V4-Flash": "DeepSeek V4 Flash",
  "Gemma-4-31B-IT": "Gemma 4 31B",
  "GLM-5.3-Flash": "GLM-5.3 Flash",
  "Hy4.1-flash": "HY-4.1 Flash",
  "MiMo-V2.6-Flash": "MiMo V2.6 Flash（备用）",
  "MiniCPM5-2B": "MiniCPM 5 2B",
  "MiniCPM-V-4.7-1B": "MiniCPM-V 4.7 1B",
  "MiniCPM-V-4.7-35B-A3B": "MiniCPM-V 4.7 35B A3B",
  "Muse-Glimmer-1.5-30B": "Muse Glimmer 1.5 30B",
  "Qwen3.8-27B": "Qwen 3.8 27B（备用）",
  "Qwen3.8-Flash-Next": "Qwen 3.8 Flash Next",
  "Qwen4-35B-A3B": "Qwen 4 35B A3B",
  "ROCm-Handbook-27B": "ROCm Handbook 27B",
  "gpt-6.1-sol|xingchi": "GPT-6.1 Sol（备用）",
  "gpt-6.3-astra|xingchi": "GPT-6.3 Astra（备用）",
  "claude-haiku-4-5": "Claude Haiku 4.5",
  "claude-sonnet-5-5": "Claude Sonnet 5.5",
  "claude-opus-5": "Claude Opus 5",
  "gpt-6-sol": "GPT-6 Sol",
  "gpt-6-astra": "GPT-6 Astra",
  "claude-opus-4-8": "Claude Opus 4.8",
  "gpt-6-1-terra": "GPT-6.1 Terra",
  "gpt-6-luna": "GPT-6 Luna",
  "claude-fable-5": "Claude Fable 5",
  "gpt-6.2-sol|turborouter": "GPT-6.2 Sol（备用）",
  "gpt-6.2-astra": "GPT-6.2 Astra",
  "gpt-6.3-astra|turborouter": "GPT-6.3 Astra（备用2）",
  "claude-opus-5-5": "Claude Opus 5.5",
  "claude-fable-5-2": "Claude Fable 5.2",
  "gpt-6-1-sol": "GPT-6.1 Sol（备用2）",
  "claude-fable-5-1": "Claude Fable 5.1",
  "claude-sonnet-4-6": "Claude Sonnet 4.6",
  "claude-opus-4-7": "Claude Opus 4.7",
  "claude-haiku-5-5|turborouter": "Claude Haiku 5.5（备用）",
  "deepseek-v4.1-flash|turborouter": "DeepSeek V4.1 Flash",
  "claude-opus-4-6": "Claude Opus 4.6",
  "gpt-5.6-terra": "GPT-5.6 Terra",
  "gpt-5.6-luna": "GPT-5.6 Luna",
  "claude-sonnet-5": "Claude Sonnet 5",
  "gpt-5.6-sol": "GPT-5.6 Sol",
  "0z-deepseek-v4.1-flash|77625": "DeepSeek V4.1 Flash（备用）",
  "77625|77625": "77625",
  "gemini-3-flash|77625": "Gemini 3 Flash",
  "gemini-3.1-flash|77625": "Gemini 3.1 Flash",
  "gemini-3.1-flash-lite|77625": "Gemini 3.1 Flash Lite",
  "gemini-3.1-pro|77625": "Gemini 3.1 Pro",
  "gemini-3.5-flash-lite|77625": "Gemini 3.5 Flash Lite（备用）",
  "gemini-3.6-flash|77625": "Gemini 3.6 Flash（备用）",
  "gemini-3.8-flash|77625": "Gemini 3.8 Flash（备用）",
  "gemini-4-h|77625": "Gemini 4 H",
  "gemini-4-neon|77625": "Gemini 4 Neon（备用）",
  "gemini-helium|77625": "Gemini Helium",
  "sensenova-6.9-flash|77625": "SenseNova 6.9 Flash",
  "x-deepseek-v4.1-flash|77625": "X DeepSeek V4.1 Flash",
  "抗截断-gemini-3-flash|77625": "Gemini 3 Flash（备用2）",
  "抗截断-gemini-3.1-pro|77625": "Gemini 3.1 Pro（备用2）",
  "抗截断-gemini-3.8-flash|77625": "Gemini 3.8 Flash（备用2）",
  "抗截断-gemini-4-h|77625": "Gemini 4 H（备用）",
  "抗截断-gemini-helium|77625": "Gemini Helium（备用）",
  "入梦 Flash|speed4": "入梦 Flash",
  "deepseek-v4.1-flash|speed4": "DeepSeek V4.1 Flash（备用2）",
  "gemini-3-flash|speed4": "Gemini 3 Flash（备用）",
  "gemini-2.5-pro|speed4": "Gemini 2.5 Pro",
  "gemini-3.1-pro|speed4": "Gemini 3.1 Pro（备用）",
  "agnes-3-flash|xxs": "Agnes 3 Flash",
  "deepseek-v4.1-flash-1214|xxs": "DeepSeek V4.1 Flash 1214（备用2）",
  "glm-5.3-flash|xxs": "GLM-5.3 Flash（备用）",
  "gpt-6-luna|xxs": "GPT-6 Luna（备用）",
  "gpt-6.1-sol|xxs": "GPT-6.1 Sol（备用3）",
  "gpt-6.2-sol|xxs": "GPT-6.2 Sol（备用2）",
  "gpt-6.3-astra|xxs": "GPT-6.3 Astra（备用3）",
  "minimax-m3.1-flash|xxs": "MiniMax M3.1 Flash",
  "qwen4-35b|xxs": "Qwen 4 35B",
  "step-5-preview|xxs": "Step 5 Preview",
  "subq-savant-1.4|xxs": "SubQ Savant 1.4",
};

// ── T-32：展示名动态下发 ──
// 模型展示名以主站 lib/ai/model-display-labels.ts 为准（按 mtime 缓存），读取失败时回退本文件 MODEL_DISPLAY_LABELS。
// 群组名以 data/model-groups.json 的 groups[] 为准；免费群组以主站 lib/ai/model-access.ts 的 FREE_MODEL_GROUPS 为准。
const MAIN_DISPLAY_LABELS_FILE = '/opt/ziwei/ziwei-doushu/lib/ai/model-display-labels.ts';
const MAIN_MODEL_ACCESS_FILE = '/opt/ziwei/ziwei-doushu/lib/ai/model-access.ts';
const _labelFileCache = new Map();
function readTextCached(file) {
  let mtime = -1;
  try { mtime = fs.statSync(file).mtimeMs; } catch { return null; }
  const hit = _labelFileCache.get(file);
  if (hit && hit.mtime === mtime) return hit.txt;
  try {
    const txt = fs.readFileSync(file, 'utf8');
    _labelFileCache.set(file, { mtime, txt });
    return txt;
  } catch { return null; }
}
function liveModelDisplayLabels() {
  const txt = readTextCached(MAIN_DISPLAY_LABELS_FILE);
  const out = {};
  if (txt) {
    const start = txt.indexOf('MODEL_DISPLAY_LABELS');
    const open = start >= 0 ? txt.indexOf('{', start) : -1;
    const close = open >= 0 ? txt.indexOf('\n};', open) : -1;
    if (open >= 0 && close > open) {
      const body = txt.slice(open + 1, close);
      const re = /^\s*(['"])((?:\\.|(?!\1).)+)\1\s*:\s*(['"])((?:\\.|(?!\3).)*)\3\s*,?\s*$/gm;
      let m;
      while ((m = re.exec(body))) {
        const k = m[2].replace(/\\(['"\\])/g, '$1').trim();
        const v = m[4].replace(/\\(['"\\])/g, '$1').trim();
        if (k && v) out[k] = v;
      }
    }
  }
  return Object.keys(out).length ? out : { ...MODEL_DISPLAY_LABELS };
}
function liveModelGroupDefs() {
  const raw = readModelGroupsFile();
  if (Array.isArray(raw.groups)) {
    const defs = raw.groups
      .filter((g) => g && typeof g === 'object' && typeof g.id === 'string' && g.id.trim())
      .map((g) => ({ id: g.id.trim(), name: String(g.name || g.id).trim() || g.id.trim() }));
    if (defs.length) return defs;
  }
  return MODEL_GROUP_DEFS;
}
function liveFreeModelGroups() {
  const txt = readTextCached(MAIN_MODEL_ACCESS_FILE);
  if (txt) {
    const m = /FREE_MODEL_GROUPS[^=]*=\s*\[([^\]]*)\]/.exec(txt);
    if (m) {
      const ids = [...m[1].matchAll(/['"]([^'"]+)['"]/g)].map((x) => x[1].trim()).filter(Boolean);
      if (ids.length) return ids;
    }
  }
  return ['deepseek', 'other_cn'];
}
function liveSourceLabels() {
  const out = {};
  for (const s of readAllSources()) {
    const id = String((s && s.id) || '').trim();
    if (id) out[id] = String((s && s.label) || id).trim() || id;
  }
  return out;
}
function dynamicLabelMeta() {
  const groups = liveModelGroupDefs();
  return {
    modelDisplayLabels: liveModelDisplayLabels(),
    sourceLabels: liveSourceLabels(),
    groupLabels: Object.fromEntries(groups.map((g) => [g.id, g.name])),
    groupOrder: groups.map((g) => g.id),
    freeGroups: liveFreeModelGroups(),
  };
}

function modelDisplayName(model, source) {
  const raw = String(model || '').trim();
  const cut = raw.indexOf('|');
  const bare = cut >= 0 ? raw.slice(0, cut) : raw;
  const src = cut >= 0 ? raw.slice(cut + 1) : String(source || '').trim();
  const live = liveModelDisplayLabels();
  if (src) {
    const composite = `${bare}|${src}`;
    if (live[composite] || MODEL_DISPLAY_LABELS[composite]) return live[composite] || MODEL_DISPLAY_LABELS[composite];
  }
  return live[bare] || MODEL_DISPLAY_LABELS[bare] || bare;
}

const MODEL_GROUPS_FILE = '/opt/ziwei/ziwei-doushu/data/model-groups.json';
const MODEL_GROUP_DEFS = [
  { id: 'chatgpt', name: 'ChatGPT' },
  { id: 'gemini', name: 'Gemini' },
  { id: 'claude', name: 'Claude' },
  { id: 'deepseek', name: 'DeepSeek' },
  { id: 'glm', name: 'GLM' },
  { id: 'qwen', name: '千问' },
  { id: 'hunyuan', name: '混元' },
  { id: 'kimi', name: 'Kimi' },
  { id: 'mimo', name: 'Mimo' },
  { id: 'minimax', name: 'MiniMax' },
  { id: 'stepfun', name: '阶跃星辰' },
  { id: 'other_cn', name: '其他模型' },
];
const MODEL_GROUP_IDS = MODEL_GROUP_DEFS.map((g) => g.id);
function heuristicGroup(id) {
  const raw = String(id || '').trim();
  const model = (raw.split('|')[0] || '').toLowerCase();
  if (!model) return 'other_cn';
  if (/(^|[\/_-])(gpt|gpt-oss|chatgpt)([\/_.-]|$)/.test(model) || model.startsWith('gpt-') || model.includes('openai/')) return 'chatgpt';
  if (model.includes('gemini') || model.includes('gemma')) return 'gemini';
  if (model.includes('claude')) return 'claude';
  if (model.includes('deepseek')) return 'deepseek';
  if (model.includes('glm') || model.includes('z-ai') || model.includes('zhipu')) return 'glm';
  if (model.includes('qwen') || model.includes('qwq')) return 'qwen';
  if (model.includes('kimi')) return 'kimi';
  if (model.includes('hunyuan') || /(^|[\/_\-])hy[34]([\/_.\-]|$)/.test(model)) return 'hunyuan';
  if (model.includes('minimax')) return 'minimax';
  if (model.includes('mimo')) return 'mimo';
  return 'other_cn';
}
function readModelGroupsFile() {
  try {
    const raw = JSON.parse(fs.readFileSync(MODEL_GROUPS_FILE, 'utf8'));
    if (raw && typeof raw === 'object') return raw;
  } catch { /* ignore */ }
  return { version: 1, groups: MODEL_GROUP_DEFS, modelGroups: {} };
}
function modelGroupOf(id, mapping) {
  const raw = String(id || '').trim();
  if (!raw) return 'other_cn';
  const map = mapping && typeof mapping === 'object' ? mapping : {};
  if (MODEL_GROUP_IDS.includes(map[raw])) return map[raw];
  const bare = raw.split('|')[0];
  if (MODEL_GROUP_IDS.includes(map[bare])) return map[bare];
  return heuristicGroup(raw);
}
function modelGroupLabel(id) {
  return (MODEL_GROUP_DEFS.find((g) => g.id === id) || { name: id }).name;
}
async function runPsql(sql) {
  const pgHost = process.env.AUTH_DB_HOST || '127.0.0.1'; const pgPort = String(process.env.AUTH_DB_PORT || '15432'); const pgUser = process.env.AUTH_DB_USERNAME || 'shushu_auth'; const pgDb = process.env.AUTH_DB_NAME || 'shushu_auth'; return await run('psql', ['-h', pgHost, '-p', pgPort, '-U', pgUser, '-d', pgDb, '-v', 'ON_ERROR_STOP=1', '-tAc', sql], { timeout: 15000, env: { ...process.env, PGPASSWORD: process.env.AUTH_DB_PASSWORD || '' } });
}
async function userGroupsFromDb() {
  const sql = "SELECT COALESCE(json_agg(json_build_object('id', id, 'username', COALESCE(username,''), 'email', COALESCE(email,''), 'groups', \"modelGroups\", 'banned', (\"bannedAt\" IS NOT NULL), 'status', COALESCE(\"reviewStatus\",''), 'createdAt', \"createdAt\") ORDER BY id), '[]'::json) FROM public.\"user\" WHERE \"deletedAt\" IS NULL";
  const r = await runPsql(sql);
  if (r.err) return { error: String(r.errOut || r.err.message || '读取用户失败').slice(0, 200), items: [] };
  try {
    const arr = JSON.parse(String(r.out || '[]').trim() || '[]');
    return {
      error: '',
      items: (Array.isArray(arr) ? arr : []).map((u) => ({
        id: Number(u.id),
        username: String(u.username || ''),
        email: String(u.email || ''),
        groups: Array.isArray(u.groups) ? u.groups.filter((g) => MODEL_GROUP_IDS.includes(g)) : [],
        banned: !!u.banned,
        status: String(u.status || ''),
        createdAt: u.createdAt || null,
      })),
    };
  } catch (e) {
    return { error: '解析用户列表失败', items: [] };
  }
}
async function publicModelGroups() {
  const raw = readModelGroupsFile();
  const map = (raw.modelGroups && typeof raw.modelGroups === 'object') ? raw.modelGroups : {};
  const srcs = readAllSources();
  const models = [];
  const seen = new Set();
  const add = (id, kind) => {
    if (typeof id !== 'string') return;
    id = id.trim();
    if (!id || seen.has(id)) return;
    seen.add(id);
    const cut = id.lastIndexOf('|');
    const model = cut >= 0 ? id.slice(0, cut) : id;
    const source = cut >= 0 ? id.slice(cut + 1) : '';
    models.push({ id, model, source, kind, group: modelGroupOf(id, map), displayName: modelDisplayName(model, source) });
  };
  const pool = readModelPool();
  const catalogText = TEXT_ORDER.filter((g) => !g.dynamic).flatMap((g) => g.ids);
  for (const id of catalogText) add(id, '文字');
  for (const id of flattenIdList(pool.text)) add(id, '文字');
  for (const id of (flattenIdList(pool.vision).length ? flattenIdList(pool.vision) : flattenIdList(DEFAULT_VISION_ORDER))) add(id, '图像');
  for (const p of readDynamicPicks(pool.dynamicSources)) add(p.id + '|' + p.source, '动态 00');
  const users = await userGroupsFromDb();
  const ranked = autoScoreTextQueue(pool);
  const smart = { text: ranked.length ? [ranked] : [], vision: flattenIdList(pool.vision), cleared: false, autoScore: true };
  return {
    groups: liveModelGroupDefs(),
    ...dynamicLabelMeta(),
    modelGroups: Object.fromEntries(models.map((m) => [m.id, m.group])),
    models,
    smart,
    sources: srcs.map((s) => ({ id: s.id, label: s.label || s.id })),
    users: users.items,
    usersError: users.error,
    updatedAt: String(raw.updatedAt || ''),
  };
}
function saveModelGroups(body) {
  if (!body || typeof body !== 'object') throw new Error('请求体无效');
  const raw = readModelGroupsFile();
  const current = (raw.modelGroups && typeof raw.modelGroups === 'object') ? { ...raw.modelGroups } : {};
  if (body.modelGroups && typeof body.modelGroups === 'object') {
    for (const [id, g] of Object.entries(body.modelGroups)) {
      const modelId = String(id || '').trim();
      const group = String(g || '').trim();
      if (!modelId || modelId.length > 180) throw new Error('模型 ID 不合法');
      if (!MODEL_GROUP_IDS.includes(group)) throw new Error(`未知群组：${group}`);
      current[modelId] = group;
    }
  }
  const next = {
    version: 1,
    groups: MODEL_GROUP_DEFS,
    modelGroups: current,
    updatedAt: new Date().toISOString(),
  };
  try { configSnapshot('自动：保存模型分组前'); } catch { /* 快照失败不阻断保存 */ }
  writeFileAtomic(MODEL_GROUPS_FILE, JSON.stringify(next, null, 2) + '\n', 0o644);
  return { ok: true, modelGroups: current, updatedAt: next.updatedAt };
}
async function setUserModelGroups(body) {
  if (!body || typeof body !== 'object') throw new Error('请求体无效');
  const userId = Number(body.userId);
  if (!Number.isInteger(userId) || userId <= 0) throw new Error('用户 ID 不合法');
  const groups = cleanIdList(body.groups).filter((g) => MODEL_GROUP_IDS.includes(g));
  const uniq = [...new Set(groups)];
  if (!uniq.length) throw new Error('至少选择一个模型群组');
  const arrLit = 'ARRAY[' + uniq.map((g) => `'${g}'`).join(',') + ']::text[]';
  const r = await runPsql(`UPDATE public.\"user\" SET \"modelGroups\" = ${arrLit} WHERE id = ${userId}`);
  if (r.err) throw new Error('保存用户群组失败：' + String(r.errOut || r.err.message || '').slice(0, 160));
  return { ok: true, userId, groups: uniq };
}

// 批量调整用户模型群组：mode = add / remove / replace；结果至少保留一个群组
async function batchSetUserModelGroups(body) {
  if (!body || typeof body !== 'object') throw new Error('请求体无效');
  const mode = String(body.mode || 'add');
  if (!['add', 'remove', 'replace'].includes(mode)) throw new Error('批量模式不合法');
  const userIds = [...new Set((Array.isArray(body.userIds) ? body.userIds : []).map((v) => Number(v)).filter((v) => Number.isInteger(v) && v > 0))];
  if (!userIds.length) throw new Error('请先选择用户');
  if (userIds.length > 500) throw new Error('一次最多处理 500 个用户');
  const groups = [...new Set(cleanIdList(body.groups).filter((g) => MODEL_GROUP_IDS.includes(g)))];
  if (!groups.length) throw new Error('请至少选择一个群组');
  const cur = await userGroupsFromDb();
  if (cur.error) throw new Error('读取用户失败：' + cur.error);
  const map = new Map(cur.items.map((u) => [Number(u.id), Array.isArray(u.groups) ? u.groups : []]));
  const updates = [];
  const skipped = [];
  for (const id of userIds) {
    if (!map.has(id)) { skipped.push({ id, reason: '用户不存在' }); continue; }
    const before = map.get(id).filter((g) => MODEL_GROUP_IDS.includes(g));
    let after;
    if (mode === 'add') after = [...new Set([...before, ...groups])];
    else if (mode === 'remove') after = before.filter((g) => !groups.includes(g));
    else after = groups;
    after = MODEL_GROUP_IDS.filter((g) => after.includes(g));
    if (!after.length) { skipped.push({ id, reason: '至少保留一个群组' }); continue; }
    if (after.length === before.length && after.every((g, i) => g === before[i])) continue;
    updates.push({ id, groups: after });
  }
  if (!updates.length) return { ok: true, updated: 0, skipped, groups };
  const values = updates.map((u) => `(${u.id}, ARRAY[${u.groups.map((g) => `'${g}'`).join(',')}]::text[])`).join(',');
  const sql = `UPDATE public."user" AS u SET "modelGroups" = v.groups FROM (VALUES ${values}) AS v(id, groups) WHERE u.id = v.id AND u."deletedAt" IS NULL RETURNING u.id`;
  const r = await runPsql(sql);
  if (r.err) throw new Error('批量保存用户群组失败：' + String(r.errOut || r.err.message || '').slice(0, 160));
  return { ok: true, updated: updates.length, skipped, groups };
}

async function readProbeKey() {
  const r = await run('openssl', [
    'enc', '-d', '-aes-256-cbc', '-pbkdf2', '-iter', '300000',
    '-in', '/etc/ziwei/probe-key.enc', '-pass', 'file:/etc/ziwei/secret.key',
  ], { timeout: 8000 });
  return r.err ? '' : String(r.out || '').trim();
}

async function apiRuntimeHealth() {
  const key = await readProbeKey();
  if (!key) return { error: '探测密钥不可用', disabled: [] };
  const r = await run('curl', ['-sS', '--max-time', '10', '-H', 'x-probe-key: ' + key, `http://127.0.0.1:${SITE_PORT}/api/runtime-health`], { timeout: 12000 });
  try {
    const d = JSON.parse(r.out);
    return d && typeof d === 'object' ? d : { disabled: [] };
  } catch {
    return { error: '站点运行层接口不可用（需重启 ziwei 服务）', disabled: [] };
  }
}

async function apiRuntimeClear(scope = 'models') {
  const key = await readProbeKey();
  if (!key) return { error: '冷却密钥不可用' };
  const safeScope = ['models', 'rate', 'all'].includes(scope) ? scope : 'models';
  const r = await run('curl', [
    '-sS', '--max-time', '10', '-X', 'POST',
    '-H', 'x-probe-key: ' + key, '-H', 'Content-Type: application/json',
    '-d', JSON.stringify({ scope: safeScope }),
    `http://127.0.0.1:${SITE_PORT}/api/runtime-health`,
  ], { timeout: 12000 });
  try { return JSON.parse(r.out); } catch { return { error: '清空失败：站点无有效响应' }; }
}

// 依赖注入：只读快照整理与缓存放在独立模块 lib/ai_runtime_monitor.js
const aiRuntimeMonitor = createAiRuntimeMonitor({
  getSnapshot: () => apiRuntimeHealth(),
  clearScope: (scope) => apiRuntimeClear(scope),
  ttlMs: 15000,
});

// 探测全部（不分流动/固定层），供二级入口「探测全部」按钮
let probeAllState = { running: false, last: null };
async function probeAllApis() {
  // 2026-12-21：全程不测活，保留函数名仅为兼容旧调用方（绝不向上游发请求）。
  return { disabled: true, running: false, last: null, error: '模型测活已停用' };
}

// ── 三级入口：各 API 余额（能查的真查，不能查的标注需网页查看）────
// curlGet：带可选 header 的 GET，返回解析后的 JSON 或 null
async function curlGet(url, headers = []) {
  const args = ['-s', '--max-time', '12', '-x', 'http://127.0.0.1:7890', url, ...headers];
  const r = await run('curl', args, { timeout: 15000 });
  try { return JSON.parse(r.out); } catch { return null; }
}

// 按 provider 类型查余额；返回 { code, text, kind }，kind: amount|usage|manual
async function balanceOf(src) {
  const base = String(src.base || '').replace(/\/$/, '');
  const key = String(src.key || '');
  const id = src.id;
  const auth = ['-H', 'Authorization: Bearer ' + key];
  try {
    // zhipu 智谱：账户余额（元）
    if (id === 'zhipu') {
      let d = await curlGet('https://open.bigmodel.cn/api/biz/account/query-customer-account-report', auth);
      let bal = d && (d.data && (d.data.availableBalance != null ? d.data.availableBalance : d.data.balance));
      if (bal == null) {
        const d2 = await curlGet('https://open.bigmodel.cn/api/paas/v4/users/me/balance', auth);
        bal = d2 && d2.data && (d2.data.availableBalance != null ? d2.data.availableBalance : d2.data.balance);
      }
      if (bal != null) return { kind: 'amount', code: 'ok', text: `余额 ¥${Number(bal).toFixed(2)}` };
    }
    // New API 系（xxs / speed4 / 77625）：/api/usage/token/ → total_available
    if (id === 'xxs' || id === 'speed4' || id === '77625') {
      const root = base.replace(/\/v1$/, '');
      const d = await curlGet(root + '/api/usage/token/', auth);
      const data = d && d.data;
      if (data) {
        if (data.unlimited_quota) return { kind: 'amount', code: 'ok', text: '无限额度' };
        if (data.total_available != null) {
          const usd = Number(data.total_available) / 500000;
          return { kind: 'amount', code: 'ok', text: `剩余 $${usd.toFixed(2)}（已用 ${Number(data.total_used || 0).toLocaleString()}）` };
        }
      }
    }
    // coarena / mimo：官方已无 /credits、/credit_grants 端点（实测 404），标注需网页查看
    if (id === 'coarena') return { kind: 'manual', code: 'manual', text: '无公开余额接口，coarena.ai 控制台查看' };
    if (id === 'mimo') return { kind: 'manual', code: 'manual', text: '无公开余额接口，cpcx 控制台查看' };
    // cloudflare：无余额概念，只能查用量（这里标注免费额度口径）
    if (id === 'cloudflare') {
      return { kind: 'usage', code: 'manual', text: '免费 10000 Neurons/天（UTC 重置），无余额接口' };
    }
    // 其余：需网页登录查看
    const manualMap = {
      scnet: '控制台→模型服务→Token Plan 查看',
      'scnet-tp': '控制台→模型服务→Token Plan 查看',
      sensenova: '控制台 Token Plan 查看（需登录态）',
      xfyun: '讯飞控制台 CLI 查看余额',
      gemini: 'AI Studio / Cloud Console 查看',
      bailucode: '控制台 /api_platform 查看额度',
    };
    return { kind: 'manual', code: 'manual', text: manualMap[id] || '需网页登录查看' };
  } catch (e) {
    return { kind: 'manual', code: 'error', text: '查询失败：' + (e && e.message ? e.message : 'unknown') };
  }
}

async function apiBalances() {
  const srcs = readAllSources();
  const out = [];
  // 按 source 去重（同一 source 只查一次余额）
  for (const s of srcs) {
    const b = await balanceOf(s);
    out.push({ source: s.id, label: s.label || s.id, ...b });
  }
  return { ts: Date.now(), items: out };
}

function decorateRewards(data) {
  const out = data && typeof data === 'object' && !Array.isArray(data) ? { ...data } : {};
  if (out.musicSearchCost == null || out.musicSearchCost === '') out.musicSearchCost = 300;
  else {
    const n = Number(out.musicSearchCost);
    out.musicSearchCost = Number.isFinite(n) ? n : 300;
  }
  return out;
}

function probeJoin(base, suffix) {
  return String(base || '').replace(/\/+$/, '') + suffix;
}

function probeChatUrls(base) {
  const b = String(base || '').replace(/\/+$/, '');
  if (/\/v1$/i.test(b)) return [probeJoin(b, '/chat/completions')];
  return [probeJoin(b, '/chat/completions'), probeJoin(b, '/v1/chat/completions')];
}

function probeModelsUrls(base) {
  const b = String(base || '').replace(/\/+$/, '');
  if (/\/v1$/i.test(b)) return [probeJoin(b, '/models')];
  return [probeJoin(b, '/models'), probeJoin(b, '/v1/models')];
}

function isGoogleSource(src) {
  const kind = String((src && src.kind) || '').toLowerCase();
  const base = String((src && src.base) || '');
  return kind === 'google' || /generativelanguage\.googleapis\.com/i.test(base);
}

function googleProbePlan(src, model) {
  const raw = String((src && src.base) || 'https://generativelanguage.googleapis.com/v1beta').replace(/\/+$/, '');
  const openaiBase = /\/openai$/i.test(raw) ? raw : ( /\/v1beta$/i.test(raw) || /\/v1$/i.test(raw) ? probeJoin(raw, '/openai') : probeJoin(raw, '/v1beta/openai') );
  const nativeBase = raw.replace(/\/openai$/i, '');
  const nativeRoot = /\/v1beta$/i.test(nativeBase) || /\/v1$/i.test(nativeBase)
    ? nativeBase
    : probeJoin(nativeBase, '/v1beta');
  return {
    chatUrl: probeJoin(openaiBase, '/chat/completions'),
    modelsUrl: probeJoin(openaiBase, '/models'),
    generateUrl: probeJoin(nativeRoot, '/models/' + encodeURIComponent(model) + ':generateContent'),
    nativeModelsUrl: probeJoin(nativeRoot, '/models'),
  };
}

function sanitizeProbeMessage(text) {
  return String(text || '')
    .replace(/Bearer\s+\S+/gi, 'Bearer ***')
    .replace(/(api[_-]?key|authorization|token|secret|password)\s*[:=]\s*\S+/gi, '$1=***')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 180);
}

function resolveProbeTarget(body) {
  const srcs = readAllSources();
  const rawId = String((body && body.id) || '').trim();
  let provider = String((body && body.provider) || '').trim();
  let model = String((body && body.model) || '').trim();
  if (rawId) {
    const cut = rawId.lastIndexOf('|');
    if (cut >= 0) {
      if (!model) model = rawId.slice(0, cut);
      if (!provider) provider = rawId.slice(cut + 1);
    } else if (!model) {
      model = rawId;
    }
  }
  if (!provider || !model) throw new Error('请提供模型池 id，或 provider + model');
  if (model.length > 180 || /[\r\n]/.test(model)) throw new Error('模型 ID 不合法');
  if (!/^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$/.test(provider)) throw new Error('渠道 ID 不合法');
  const src = srcs.find((s) => String(s.id) === provider);
  if (!src) throw new Error('未找到对应上游渠道');
  if (!src.base) throw new Error('该渠道未配置 Base URL');
  if (!src.key) throw new Error('该渠道未配置密钥');
  return { src, provider, model, id: model + '|' + provider };
}

async function probeFetch(url, opts) {
  const started = Date.now();
  try {
    const r = await fetch(url, { ...opts, signal: AbortSignal.timeout(10000) });
    const text = await r.text();
    return { status: r.status, ok: r.ok, text, latencyMs: Date.now() - started, error: '' };
  } catch (e) {
    return { status: 0, ok: false, text: '', latencyMs: Date.now() - started, error: String((e && e.message) || e) };
  }
}

async function probeViaCurl(url, method, headers, body) {
  const started = Date.now();
  const args = ['-sS', '--max-time', '10', '-x', 'http://127.0.0.1:7890', '-o', '-', '-w', '\n%{http_code}', '-X', method];
  for (const [k, v] of Object.entries(headers || {})) args.push('-H', `${k}: ${v}`);
  if (body) args.push('-d', body);
  args.push(url);
  const r = await run('curl', args, { timeout: 12000 });
  const raw = String(r.out || '');
  const nl = raw.lastIndexOf('\n');
  const text = nl >= 0 ? raw.slice(0, nl) : raw;
  const status = nl >= 0 ? Number(raw.slice(nl + 1)) || 0 : 0;
  return {
    status,
    ok: status >= 200 && status < 300,
    text,
    latencyMs: Date.now() - started,
    error: r.err ? String(r.errOut || r.err.message || 'curl failed').slice(0, 160) : '',
  };
}

async function probeRequest(url, method, headers, body) {
  const first = await probeFetch(url, {
    method,
    headers,
    body: body || undefined,
  });
  if (first.status) return first;
  return probeViaCurl(url, method, headers, body);
}

function probeResult(ok, last, model, provider, message, checkedAt) {
  return {
    ok: !!ok,
    status: (last && last.status) || 0,
    latencyMs: (last && last.latencyMs) || 0,
    model,
    provider,
    message: message || (ok ? '正常' : '探测失败'),
    checkedAt,
  };
}

async function probeGoogleModel(src, provider, model, checkedAt) {
  const key = String(src.key || '');
  const plan = googleProbePlan(src, model);
  const openaiHeaders = {
    'Content-Type': 'application/json',
    Authorization: 'Bearer ' + key,
    'x-goog-api-key': key,
  };
  const googleHeaders = {
    'Content-Type': 'application/json',
    'x-goog-api-key': key,
  };
  const chatPayload = JSON.stringify({
    model,
    messages: [{ role: 'user', content: 'ping' }],
    max_tokens: 1,
    stream: false,
  });
  let last = await probeRequest(plan.chatUrl, 'POST', openaiHeaders, chatPayload);
  if (last.ok) return probeResult(true, last, model, provider, '正常', checkedAt);

  const genPayload = JSON.stringify({
    contents: [{ role: 'user', parts: [{ text: 'ping' }] }],
    generationConfig: { maxOutputTokens: 1 },
  });
  last = await probeRequest(plan.generateUrl, 'POST', googleHeaders, genPayload);
  if (last.ok) return probeResult(true, last, model, provider, '正常', checkedAt);

  last = await probeRequest(plan.modelsUrl, 'GET', { Authorization: 'Bearer ' + key, 'x-goog-api-key': key }, '');
  if (last.ok) {
    const listed = String(last.text || '').includes(model);
    return probeResult(true, last, model, provider, listed ? '正常（models 列表可达）' : '渠道可达（models 列表未精确匹配该模型）', checkedAt);
  }

  last = await probeRequest(plan.nativeModelsUrl, 'GET', { 'x-goog-api-key': key }, '');
  if (last.ok) {
    const listed = String(last.text || '').includes(model);
    return probeResult(true, last, model, provider, listed ? '正常（models 列表可达）' : '渠道可达（models 列表未精确匹配该模型）', checkedAt);
  }

  const detail = sanitizeProbeMessage(last.error || last.text || '探测失败');
  return probeResult(false, last, model, provider, detail || '探测失败', checkedAt);
}

async function probeModelPool(body) {
  const { src, provider, model } = resolveProbeTarget(body || {});
  const checkedAt = new Date().toISOString();
  if (isGoogleSource(src)) return probeGoogleModel(src, provider, model, checkedAt);
  const headers = {
    'Content-Type': 'application/json',
    Authorization: 'Bearer ' + String(src.key || ''),
  };
  const payload = JSON.stringify({
    model,
    messages: [{ role: 'user', content: 'ping' }],
    max_tokens: 1,
    stream: false,
  });
  let last = { status: 0, ok: false, text: '', latencyMs: 0, error: '' };
  for (const url of probeChatUrls(src.base)) {
    last = await probeRequest(url, 'POST', headers, payload);
    if (last.ok) return probeResult(true, last, model, provider, '正常', checkedAt);
    if (last.status && last.status !== 404 && last.status !== 405) break;
  }
  if (!last.ok) {
    for (const url of probeModelsUrls(src.base)) {
      const fb = await probeRequest(url, 'GET', { Authorization: headers.Authorization }, '');
      last = fb;
      if (fb.ok) {
        const listed = String(fb.text || '').includes(model);
        return probeResult(true, fb, model, provider, listed ? '正常（models 列表可达）' : '渠道可达（models 列表未精确匹配该模型）', checkedAt);
      }
      if (fb.status && fb.status !== 404 && fb.status !== 405) break;
    }
  }
  const detail = sanitizeProbeMessage(last.error || last.text || '探测失败');
  return probeResult(false, last, model, provider, detail || '探测失败', checkedAt);
}

// ── 归属地（服务器 / 内网数据节点）──────────────────────────
// 只查 IP 归属，缓存 6 小时；查不到时保留 null，前端不显示错误。
const GEO_TTL_MS = 6 * 60 * 60 * 1000;
const geoCache = new Map();
function geoLabel(g) {
  if (!g) return null;
  const parts = [g.country, g.regionName, g.city].filter(Boolean);
  return parts.length ? parts.join(' · ') : null;
}
async function lookupGeo(ipOrHost) {
  const key = String(ipOrHost || 'self');
  const hit = geoCache.get(key);
  if (hit && Date.now() - hit.ts < GEO_TTL_MS) return hit.data;
  let target = key === 'self' ? '' : key;
  if (key !== 'self' && !/^\d{1,3}(\.\d{1,3}){3}$/.test(key)) {
    const h = await run('getent', ['hosts', key], { timeout: 4000 });
    const m = /(\d{1,3}(?:\.\d{1,3}){3})/.exec(h.out || '');
    if (m) target = m[1];
  }
  const url = `http://ip-api.com/json/${target}?lang=zh-CN&fields=status,country,regionName,city,isp,query`;
  const r = await run('curl', ['-sS', '--max-time', '6', url], { timeout: 8000 });
  let data = null;
  try {
    const j = JSON.parse(String(r.out || '').trim());
    if (j && j.status === 'success') {
      data = {
        country: j.country || '',
        region: j.regionName || '',
        city: j.city || '',
        isp: j.isp || '',
        ip: j.query || (target || null),
        label: geoLabel(j),
      };
    }
  } catch { /* ignore */ }
  geoCache.set(key, { ts: Date.now(), data });
  return data;
}
async function serverLocation() {
  return lookupGeo('self');
}
function dataNodeLocation() {
  return { country: '中国', regionName: '四川', city: '成都', isp: '内网私网', ip: '10.0.0.20', label: '内网 · 成都' };
}

// ── API 处理器 ────────────────────────────────────────────
const EXTRA_LOCAL_SERVICES = ['mojing-bot-api', 'kb-hot-api', 'lite-status-fast'];

async function remoteSystemdState(unit) {
  const r = await run('ssh', [
    '-i', '/root/.ssh/id_ed25519_cdn_sync',
    '-o', 'BatchMode=yes',
    '-o', 'IdentitiesOnly=yes',
    '-o', 'ConnectTimeout=8',
    'root@198.51.100.20',
    'systemctl', 'is-active', unit,
  ], { timeout: 12000 }).catch((e) => ({ err: e, out: '' }));
  const state = String(r.out || '').trim().split(/\s+/).pop() || '';
  if (state === 'active') return { name: unit, active: 'active', sub: 'running', ok: true, restartable: false, detail: '快快服务器上正在运行' };
  if (state === 'inactive' || state === 'failed' || state === 'dead') return { name: unit, active: state, sub: state, ok: false, restartable: false, detail: '快快服务器上未运行' };
  return { name: unit, active: 'unknown', ok: null, restartable: false, detail: '暂时无法直接检测' };
}

async function tunnelReady(url, name, detailOk) {
  try {
    const res = await fetch(url, { signal: AbortSignal.timeout(4000) });
    const text = await res.text();
    let ready = 0;
    try { ready = Number(JSON.parse(text).readyConnections || 0); } catch { ready = 0; }
    const ok = res.ok && ready > 0;
    return { name, active: ok ? 'active' : 'failed', ok, restartable: false, detail: ok ? (detailOk + ' · 已连接 ' + ready + ' 条') : '隧道当前没有可用连接' };
  } catch {
    return { name, active: 'unknown', ok: null, restartable: false, detail: '暂时无法直接检测' };
  }
}

async function remoteTunnelReady(name) {
  const r = await run('ssh', [
    '-i', '/root/.ssh/id_ed25519_cdn_sync',
    '-o', 'BatchMode=yes',
    '-o', 'IdentitiesOnly=yes',
    '-o', 'ConnectTimeout=8',
    'root@198.51.100.20',
    'curl -s --max-time 4 http://127.0.0.1:20242/ready',
  ], { timeout: 12000 }).catch(() => ({ out: '' }));
  try {
    const doc = JSON.parse(String(r.out || '').trim());
    const ready = Number(doc.readyConnections || 0);
    const ok = Number(doc.status) === 200 && ready > 0;
    return { name, active: ok ? 'active' : 'failed', ok, restartable: false, detail: ok ? ('Cloudflare 隧道已连接 ' + ready + ' 条') : '隧道当前没有可用连接' };
  } catch {
    return { name, active: 'unknown', ok: null, restartable: false, detail: '暂时无法直接检测' };
  }
}

async function liteManifestStatus() {
  const manifestFile = '/opt/ziwei/lite-status-fast/manifest.json';
  try {
    const doc = JSON.parse(await fs.promises.readFile(manifestFile, 'utf8'));
    const src = doc && typeof doc === 'object' && doc.files && typeof doc.files === 'object' ? doc.files : doc;
    const entries = Object.entries(src || {});
    if (!entries.length) return { ok: false, detail: '清单是空的', checkedAt: new Date().toISOString() };
    const problems = [];
    for (const [file, digest] of entries) {
      const expect = String(digest && typeof digest === 'object' ? (digest.sha256 || digest.hash || '') : digest).toLowerCase();
      try {
        const buf = await fs.promises.readFile(file);
        const got = crypto.createHash('sha256').update(buf).digest('hex');
        if (got !== expect) problems.push(path.basename(file) + ' 已变化');
      } catch {
        problems.push(path.basename(file) + ' 读不到');
      }
    }
    return {
      ok: problems.length === 0,
      files: entries.length,
      detail: problems.length === 0 ? ('清单核对通过，共 ' + entries.length + ' 个文件') : problems.slice(0, 3).join('；'),
      checkedAt: new Date().toISOString(),
    };
  } catch (e) {
    return { ok: false, detail: '清单读不到', checkedAt: new Date().toISOString() };
  }
}

async function extraMonitorServices() {
  const local = await Promise.all(EXTRA_LOCAL_SERVICES.map(async (name) => ({ ...(await serviceInfo(name)), restartable: false })));
  const [qqbot, cdnClient, fakaTunnel, cdnTunnel] = await Promise.all([
    remoteSystemdState('mojing-dsh-qqbot'),
    remoteSystemdState('cloudflared-cdn'),
    tunnelReady('http://127.0.0.1:20241/ready', 'faka-stack-zone', '发卡站 Cloudflare 隧道'),
    remoteTunnelReady('mojing-cdn'),
  ]);
  return [...local, qqbot, cdnClient, fakaTunnel, cdnTunnel];
}

async function apiOverview() {
  const [services, extras, liteManifest, mem, disk, location] = await Promise.all([
    Promise.all(SERVICES.map(async (name) => ({ ...(await serviceInfo(name)), restartable: RESTARTABLE.has(name) }))),
    extraMonitorServices().catch(() => []),
    liteManifestStatus().catch(() => null),
    Promise.resolve(memInfo()),
    fs.promises.statfs('/').catch(() => null),
    serverLocation().catch(() => null),
  ]);
  let diskTotalGb = 0;
  let diskAvailGb = 0;
  if (disk) {
    diskTotalGb = (disk.blocks * disk.bsize) / 1024 ** 3;
    diskAvailGb = (disk.bavail * disk.bsize) / 1024 ** 3;
  }
  return {
    hostname: os.hostname(),
    kernel: os.release(),
    node: process.version,
    loadavg: os.loadavg().map((x) => Number(x.toFixed(2))),
    cpuCount: os.cpus().length,
    uptimeSec: hostUptimeSec(),
    mem, diskTotalGb: Number(diskTotalGb.toFixed(1)), diskAvailGb: Number(diskAvailGb.toFixed(1)),
    location,
    services: [...services, ...extras],
    liteManifest,
  };
}

async function apiBaota() {
  const clean = (v) => String(v || '').replace(/\x1b\[[0-9;]*m/g, '').trim();
  const [bt, nginx, mysqld] = await Promise.all([
    run('bt', ['status'], { timeout: 8000 }).catch(() => ({ out: '' })),
    serviceInfo('nginx').catch(() => ({ name: 'nginx', error: 'unavailable' })),
    serviceInfo('mysqld').catch(() => ({ name: 'mysqld', error: 'unavailable' })),
  ]);
  let panelPort = '';
  try { panelPort = (await fs.promises.readFile('/www/server/panel/data/port.pl', 'utf8')).trim(); } catch { /* ignore */ }
  let panelVersion = '';
  try {
    const m = /\b(\d+\.\d+\.\d+)\b/.exec(await fs.promises.readFile('/www/server/panel/class/common.py', 'utf8'));
    panelVersion = m ? m[1] : '';
  } catch { /* ignore */ }
  const dir = '/www/server/panel/vhost/nginx';
  let files = [];
  try { files = (await fs.promises.readdir(dir)).filter((f) => f.endsWith('.conf') && !f.startsWith('0.')); } catch { /* ignore */ }
  const sites = [];
  for (const file of files.slice(0, 30)) {
    if (file.includes('phpfpm_status') || file.includes('waf2monitor')) continue;
    let txt = '';
    try { txt = await fs.promises.readFile(path.join(dir, file), 'utf8'); } catch { continue; }
    const names = [...txt.matchAll(/server_name\s+([^;]+);/g)].map((m) => m[1].trim()).filter(Boolean);
    if (!names.length) continue;
    if (names.every((n) => /^(127\.0\.0\.1|localhost|_)$/.test(n))) continue;
    const root = (/^\s*root\s+([^;]+);/m.exec(txt) || [])[1] || '';
    const cert = (/ssl_certificate\s+([^;]+);/.exec(txt) || [])[1] || '';
    const proxy = (/proxy_pass\s+([^;]+);/.exec(txt) || [])[1] || '';
    let sslExpires = '';
    if (cert) {
      const r = await run('openssl', ['x509', '-enddate', '-noout', '-in', cert], { timeout: 5000 }).catch(() => ({ out: '' }));
      const m = /notAfter=(.+)/.exec(r.out || '');
      if (m) sslExpires = m[1].trim();
    }
    sites.push({
      name: [...new Set(names)].join(' · '),
      root: root || null,
      proxy: proxy || null,
      ssl: !!cert,
      sslExpires: sslExpires || null,
      config: file,
    });
  }
  return {
    panel: {
      running: /already running/i.test(clean(bt.out)),
      version: panelVersion || null,
      port: panelPort || null,
      note: '面板仅监听本机，不对外暴露；此处为只读概览。',
    },
    services: { nginx, mysqld },
    sites,
    updatedAt: new Date().toISOString(),
  };
}

async function apiPublicCheck() {
  /**
   * 入口连通性矩阵：内网探测优先，公网域名单独列一条。
   * expect 支持数组；宝塔登录页返回 401 也算“服务可达”。
   */
  const check = async (url, expect = '200', opts = {}) => {
    const expected = Array.isArray(expect) ? expect.map(String) : [String(expect)];
    const args = ['-sS', '-L', '-o', '/dev/null', '-w', '%{http_code} %{time_total}', '--max-time', String(opts.maxTime || 7)];
    if (opts.head) args.push('-I');
    if (opts.insecure) args.push('-k');
    args.push(url);
    const attempt = async () => {
      try {
        const r = await run('curl', args, { timeout: (opts.maxTime || 7) * 1000 + 2500 });
        const [code, sec] = String(r.out || '').trim().split(/\s+/);
        const c = code || '000';
        return { url, code: c, ms: sec ? Math.round(Number(sec) * 1000) : null, expect: expected.join('/'), ok: expected.includes(c) };
      } catch {
        return { url, code: '000', ms: null, expect: expected.join('/'), ok: false };
      }
    };
    const first = await attempt();
    if (first.ok) return first;
    // 墨荆补丁：偶发网络抖动/Cloudflare 瞬时错误时重试一次，避免探针误报失败
    await new Promise((resolve) => setTimeout(resolve, 400));
    const second = await attempt();
    return second.ok ? second : { ...second, ms: second.ms ?? first.ms };
  };

  let manifest = null;
  try { manifest = JSON.parse(await fs.promises.readFile('/opt/ziwei/ziwei-doushu/public/app-version.json', 'utf8')); } catch { /* ignore */ }
  let btPort = '8888';
  try { btPort = (await fs.promises.readFile('/www/server/panel/data/port.pl', 'utf8')).trim() || btPort; } catch { /* ignore */ }

  const siteBase = `http://127.0.0.1:${SITE_PORT}`;
  const webBase = 'https://shushu.cyou';
  const apkUrl = manifest && manifest.apkUrl ? manifest.apkUrl : `${webBase}/files/mojing-1.0.1-v101.apk`;

  const defs = [
    { id: 'site-api-local', group: '主站', label: '主站 API（内网直连）', url: `${siteBase}/api/models`, expect: '200' },
    { id: 'site-api-public', group: '主站', label: '主站 API（公网域名）', url: `${webBase}/api/models`, expect: '200' },
    { id: 'web-root', group: '网页', label: '网页客户端', url: `${webBase}/`, expect: '200' },
    { id: 'download-page', group: '网页', label: '下载页 download.html', url: `${webBase}/download.html`, expect: '200' },
    { id: 'version', group: '网页', label: '版本清单 app-version.json', url: `${webBase}/app-version.json`, expect: '200' },
    { id: 'res-manifest', group: '网页', label: '资源热更清单 res/v2/manifest.json', url: `${webBase}/res/v2/manifest.json`, expect: '200' },
    { id: 'apk', group: '下载', label: /^https?:\/\/cdn\.shushu\.cyou\//.test(apkUrl) ? 'Android 安装包（CDN）' : 'Android 安装包', url: apkUrl, expect: '200', head: true },
    { id: 'auth', group: '认证', label: '认证服务 3100', url: 'http://127.0.0.1:3100/', expect: '200' },
    { id: 'bt-panel', group: '运维', label: `宝塔面板 127.0.0.1:${btPort}`, url: `https://127.0.0.1:${btPort}/`, expect: ['200', '302', '401'], insecure: true },
    { id: 'cdn-health', group: 'CDN', label: 'CDN 节点健康检查 cdn.shushu.cyou', url: 'https://cdn.shushu.cyou/cdn-health', expect: '200' },
    { id: 'cdn-download', group: 'CDN', label: 'CDN 下载页 cdn.shushu.cyou/download.html', url: 'https://cdn.shushu.cyou/download.html', expect: '200' },
    { id: 'cdn-version', group: 'CDN', label: 'CDN 版本清单 cdn.shushu.cyou/app-version.json', url: 'https://cdn.shushu.cyou/app-version.json', expect: '200' },
    { id: 'data-node', group: '数据', label: '数据节点 10.0.0.20:8088', url: 'http://10.0.0.20:8088/status.json', expect: '200' },
    { id: 'lite', group: '网页', label: '线上简易版 shushu.cyou/lite', url: `${webBase}/lite`, expect: '200' },
    { id: 'ops-panel', group: '运维', label: `运维内网监听 ${HOST}:${PORT}（网页前端已下线，应为 404）`, url: `http://${HOST}:${PORT}/`, expect: '404' },
    { id: 'ops-domain', group: '运维', label: '公网运维入口 https://shushu.cyou/ops/（已关闭，应为 404）', url: 'https://shushu.cyou/ops/', expect: '404' },
  ];

  const entries = (await Promise.all(defs.map(async (d) => ({ ...d, ...(await check(d.url, d.expect, d)) }))));
  const byId = Object.fromEntries(entries.map((e) => [e.id, e]));
  const allOk = entries.every((e) => e.ok);
  return {
    mode: 'api-only',
    entries,
    groups: [...new Set(entries.map((e) => e.group))],
    ok: allOk,
    okCount: entries.filter((e) => e.ok).length,
    total: entries.length,
    updatedAt: new Date().toISOString(),
    // 兼容旧版 App 字段
    api: byId['site-api-local'],
    version: byId.version,
    apk: byId.apk,
    ops: byId['ops-domain'],
    root: byId['web-root'],
    node: byId['data-node'],
    localPanel: byId['ops-panel'],
    publicPanel: byId['ops-domain'],
  };
}

/** 发布清单：版本号、安装包是否就位、文件大小 */
async function apiRelease() {
  const dir = '/opt/ziwei/ziwei-doushu/public';
  let manifest = null;
  let opsManifest = null;
  try { manifest = JSON.parse(await fs.promises.readFile(path.join(dir, 'app-version.json'), 'utf8')); } catch { /* ignore */ }
  try { opsManifest = JSON.parse(await fs.promises.readFile(path.join(__dirname, 'ops-version.json'), 'utf8')); } catch { /* ignore */ }
  const fileInfo = async (url) => {
    if (!url) return null;
    let name = '';
    let rel = '';
    try { name = path.basename(new URL(url).pathname); rel = new URL(url).pathname.replace(/^\/+/, ''); } catch { return null; }
    const p = rel.startsWith('files/') ? path.join(dir, 'download', rel) : path.join(dir, rel || name);
    const st = await fs.promises.stat(p).catch(() => null);
    return { name, exists: !!st, bytes: st ? st.size : 0 };
  };
  const opsFile = opsManifest && opsManifest.apkUrl ? await fileInfo(opsManifest.apkUrl) : null;
  const opsWeb = opsManifest ? {
    webUrl: opsManifest.webUrl || 'https://shushu.cyou/ops/',
    versionCode: opsManifest.versionCode,
    versionName: opsManifest.versionName,
    deprecated: !!opsManifest.deprecated,
  } : null;
  const apkInfo = manifest ? await fileInfo(manifest.apkUrl) : null;
  if (apkInfo && !apkInfo.exists && manifest && manifest.apkUrl) {
    try {
      const hr = await fetch(String(manifest.apkUrl), { method: 'HEAD', redirect: 'follow', signal: AbortSignal.timeout(8000) });
      if (hr.ok) { apkInfo.exists = true; apkInfo.bytes = Number(hr.headers.get('content-length') || 0) || Number(manifest.apkBytes || 0); apkInfo.servedBy = '快快本地直出'; }
    } catch { /* ignore */ }
  }
  return {
    latestVersion: manifest && manifest.versionName ? String(manifest.versionName) : '',
    versionCode: manifest && manifest.versionCode ? Number(manifest.versionCode) : 0,
    apkSize: manifest && manifest.apkSize ? String(manifest.apkSize) : '',
    publishedAt: manifest && manifest.publishedAt ? String(manifest.publishedAt) : '',
    manifest,
    apk: apkInfo,
    ops: opsFile ? {
      ...opsFile,
      apkUrl: opsManifest.apkUrl,
      versionCode: opsManifest.versionCode,
      versionName: opsManifest.versionName,
    } : null,
    opsWeb,
  };
}

/** 资源热更 v2 路径与校验（v2.1 发布工作流） */
const RES_ROOT = '/opt/ziwei/ziwei-doushu/public';
const RES_MANIFEST_FILE = path.join(RES_ROOT, 'res', 'v2', 'manifest.json');
const RES_LATEST_FILE = path.join(RES_ROOT, 'res', 'latest.json');
const APP_VERSION_FILE = path.join(RES_ROOT, 'app-version.json');
const APP_VERSION_COPY = path.join(RES_ROOT, 'download', 'files', 'app-version.json');
const DOWNLOAD_HTML = path.join(RES_ROOT, 'download.html');
const OPS_NGINX_CONF = '/www/server/panel/vhost/nginx/shushu.cyou.conf';
const EXPECTED_SIGNER_SHA256 = '468b0770ec15f2b8bb6993b5625cfbc69d28cef8effcb681f0d102aab98df195';

/** 热更包 URL → 本地路径（仅允许 res/v2/packages 下的单层 zip 文件名，杜绝路径穿越） */
function resPackagePath(url) {
  try {
    const u = new URL(String(url || ''));
    const m = /^\/res\/v2\/packages\/([A-Za-z0-9][A-Za-z0-9._-]{0,120}\.zip)$/.exec(u.pathname);
    if (!m) return null;
    return path.join(RES_ROOT, 'res', 'v2', 'packages', m[1]);
  } catch { return null; }
}
function resActiveRelease(manifest) {
  return (manifest && Array.isArray(manifest.releases) ? manifest.releases : []).find((r) => r && !r.disabled) || null;
}
function resReleaseNote(r) {
  return (r && r.notes && (r.notes['zh-CN'] || r.notes.en)) || '';
}
function resLegacyLatest(r) {
  return {
    resourceVersion: String((r && r.resourceVersion) || ''),
    packUrl: String((r && r.full && r.full.url) || ''),
    packSize: Number((r && r.full && r.full.size) || 0),
    packSha256: String((r && r.full && r.full.sha256) || ''),
    notes: String(resReleaseNote(r) || '').slice(0, 240),
  };
}
function sha256File(file) {
  return new Promise((resolve, reject) => {
    const h = crypto.createHash('sha256');
    const st = fs.createReadStream(file);
    st.on('error', reject);
    st.on('data', (d) => h.update(d));
    st.on('end', () => resolve(h.digest('hex')));
  });
}
function backupResManifest(tag) {
  const ts = new Date().toISOString().replace(/[-:TZ.]/g, '').slice(0, 14);
  const backup = `/opt/ziwei/backup-res-manifest-${ts}${tag ? '-' + tag : ''}.json`;
  fs.mkdirSync(path.dirname(backup), { recursive: true });
  fs.copyFileSync(RES_MANIFEST_FILE, backup);
  let latestBackup = '';
  try { latestBackup = `${backup}.latest.json`; fs.copyFileSync(RES_LATEST_FILE, latestBackup); } catch { /* legacy latest 不存在则跳过 */ }
  return { backup, latestBackup };
}

/** 资源热更 v2 清单：版本、发布时间、rollout 与包校验 */
async function apiResReleases() {
  try {
    const m = JSON.parse(await fs.promises.readFile(RES_MANIFEST_FILE, 'utf8'));
    const releases = await Promise.all((m.releases || []).slice(0, 12).map(async (r) => {
      const full = r.full || {};
      const pkg = resPackagePath(full.url);
      const st = pkg ? await fs.promises.stat(pkg).catch(() => null) : null;
      return {
        resourceVersion: r.resourceVersion,
        publishedAt: r.publishedAt || '',
        disabled: !!r.disabled,
        forceUpdate: !!r.forceUpdate,
        rollout: (r.rollout && r.rollout.percent != null) ? r.rollout.percent : 100,
        minAppVersion: r.minAppVersion || '',
        size: Number(full.size) || 0,
        sha256: String(full.sha256 || ''),
        fileCount: Number(full.fileCount) || 0,
        unpackedSize: Number(full.unpackedSize) || 0,
        url: String(full.url || ''),
        note: resReleaseNote(r),
        packageExists: !!st,
        packageBytes: st ? st.size : 0,
      };
    }));
    const active = resActiveRelease(m);
    return {
      updatedAt: m.updatedAt || '',
      latest: active ? active.resourceVersion : ((m.releases && m.releases[0] && m.releases[0].resourceVersion) || ''),
      disabledCount: (m.releases || []).filter((r) => r && r.disabled).length,
      releases,
    };
  } catch (e) {
    return { error: String(e && e.message || e), releases: [] };
  }
}

/** 单个热更版本详情与完整性校验：文件存在、大小、SHA-256、ZIP 完整性与条目/解压体积 */
async function apiResVerify(body) {
  const rv = String((body && body.resourceVersion) || '').trim();
  if (!rv) throw new Error('缺少 resourceVersion');
  const m = JSON.parse(await fs.promises.readFile(RES_MANIFEST_FILE, 'utf8'));
  const r = (m.releases || []).find((x) => x && x.resourceVersion === rv);
  if (!r) throw new Error('清单里没有这个资源版本');
  const full = r.full || {};
  const items = [];
  const add = (id, label, ok, detail) => items.push({ id, label, ok: !!ok, detail: String(detail || '') });
  add('manifest', '清单条目存在', true, `${rv} · ${r.disabled ? '已停用' : '启用中'} · 灰度 ${(r.rollout && r.rollout.percent != null) ? r.rollout.percent : 100}%`);
  const pkg = resPackagePath(full.url);
  add('url', '包链接可解析', !!pkg, full.url || '（空）');
  const st = pkg ? await fs.promises.stat(pkg).catch(() => null) : null;
  add('file', '包文件存在', !!st, st ? `${st.size} 字节` : '本地未找到包文件');
  if (st) {
    const expectSize = Number(full.size) || 0;
    add('size', '包大小与清单一致', Number(st.size) === expectSize, `实际 ${st.size} / 清单 ${expectSize}`);
    let actualSha = '';
    try { actualSha = await sha256File(pkg); } catch (e) { actualSha = ''; }
    const expectSha = String(full.sha256 || '').toLowerCase();
    add('sha256', 'SHA-256 与清单一致', !!actualSha && actualSha === expectSha, actualSha ? `${actualSha.slice(0, 16)}… / 清单 ${expectSha.slice(0, 16)}…` : '计算失败');
    const py = [
      'import sys,zipfile,json',
      'z=zipfile.ZipFile(sys.argv[1])',
      'bad=z.testzip()',
      'names=z.namelist()',
      'infos=[i for i in z.infolist() if i.filename!="_index.json" and not i.is_dir()]',
      'print(json.dumps({"bad":bad,"count":len(infos),"size":sum(i.file_size for i in infos),"hasIndex":"_index.json" in names}))',
    ].join('\n');
    const zr = await run('python3', ['-c', py, pkg], { timeout: 12000 }).catch((e) => ({ err: e, out: '', errOut: '' }));
    let zj = null;
    try { zj = JSON.parse(String(zr.out || '').trim().split('\n').pop()); } catch { /* ignore */ }
    const zipOk = !zr.err && zj && zj.bad == null && zj.hasIndex;
    add('zip', 'ZIP 完整且含 _index.json', zipOk, zipOk ? 'testzip 通过' : String((zr.errOut || (zr.err && zr.err.message) || '解析失败')).slice(0, 120));
    if (zj) {
      add('entries', '文件数与清单一致', Number(zj.count) === Number(full.fileCount || 0), `实际 ${zj.count} / 清单 ${Number(full.fileCount || 0)}`);
      add('unpacked', '解压体积与清单一致', Number(zj.size) === Number(full.unpackedSize || 0), `实际 ${zj.size} / 清单 ${Number(full.unpackedSize || 0)}`);
    }
  }
  return {
    resourceVersion: rv, url: String(full.url || ''), disabled: !!r.disabled,
    checkedAt: new Date().toISOString(), ok: items.length > 0 && items.every((i) => i.ok), items,
  };
}

/** 资源变更预演：只读，返回将发生的变更（不写盘） */
async function apiResPlan(body) {
  const action = String((body && body.action) || '').trim();
  if (!['disable', 'rollback'].includes(action)) throw new Error('action 仅支持 disable / rollback');
  const m = JSON.parse(await fs.promises.readFile(RES_MANIFEST_FILE, 'utf8'));
  const releases = Array.isArray(m.releases) ? m.releases : [];
  const beforeActive = resActiveRelease(m);
  const diff = [];
  let target = null;
  if (action === 'disable') {
    const rv = String((body && body.resourceVersion) || '').trim();
    target = releases.find((r) => r && r.resourceVersion === rv);
    if (!target) throw new Error('找不到要停用的资源版本');
    if (target.disabled) throw new Error('该资源版本已经停用');
    const activeCount = releases.filter((r) => r && !r.disabled).length;
    if (activeCount <= 1) throw new Error('至少保留一个启用的资源版本，不能停用最后一个');
    diff.push(`停用资源版本 ${rv}（当前${target === beforeActive ? '为最新启用版' : '非最新启用版'}）`);
    const next = releases.find((r) => r && !r.disabled && r !== target);
    if (next && target === beforeActive) diff.push(`最新启用版将由 ${rv} 变为 ${next.resourceVersion}，/res/latest.json 同步更新`);
    else diff.push('/res/latest.json 无需变化');
  } else {
    const rv = String((body && body.toVersion) || '').trim();
    target = releases.find((r) => r && r.resourceVersion === rv);
    if (!target) throw new Error('找不到要回滚到的资源版本');
    const idx = releases.indexOf(target);
    if (idx === 0 && !target.disabled) throw new Error('目标已经是当前首个启用版本，无需回滚');
    const newer = releases.slice(0, idx).filter((r) => r && !r.disabled);
    for (const r of newer) diff.push(`停用更新的资源版本 ${r.resourceVersion}`);
    if (target.disabled) diff.push(`重新启用目标版本 ${rv}`);
    if (idx > 0) diff.push(`将 ${rv} 移到清单首位作为最新启用版本`);
    diff.push(`/res/latest.json 同步为 ${rv}（${target.full && target.full.url ? target.full.url : '无包链接'}）`);
  }
  return { ok: true, action, dryRun: true, diff, beforeLatest: beforeActive ? beforeActive.resourceVersion : '', manifestUpdatedAt: m.updatedAt || '' };
}

/** 资源变更执行：二次确认，先备份 manifest 与 latest.json，再原子写盘并同步 /res/latest.json */
async function apiResExecute(body) {
  if (!body || body.confirm !== true) throw new Error('需要确认后才可执行');
  const action = String(body.action || '').trim();
  if (!['disable', 'rollback'].includes(action)) throw new Error('action 仅支持 disable / rollback');
  const m = JSON.parse(await fs.promises.readFile(RES_MANIFEST_FILE, 'utf8'));
  const releases = Array.isArray(m.releases) ? m.releases : [];
  const before = resActiveRelease(m);
  const bk = backupResManifest(action);
  const changed = [];
  if (action === 'disable') {
    const rv = String(body.resourceVersion || '').trim();
    const r = releases.find((x) => x && x.resourceVersion === rv);
    if (!r) throw new Error('找不到要停用的资源版本');
    if (r.disabled) throw new Error('该资源版本已经停用');
    if (releases.filter((x) => x && !x.disabled).length <= 1) throw new Error('至少保留一个启用的资源版本');
    r.disabled = true;
    changed.push(`停用 ${rv}`);
  } else {
    const rv = String(body.toVersion || '').trim();
    const idx = releases.findIndex((x) => x && x.resourceVersion === rv);
    if (idx < 0) throw new Error('找不到要回滚到的资源版本');
    const target = releases[idx];
    for (let i = 0; i < idx; i++) {
      const r = releases[i];
      if (r && !r.disabled) { r.disabled = true; changed.push(`停用 ${r.resourceVersion}`); }
    }
    if (target.disabled) { target.disabled = false; changed.push(`启用 ${rv}`); }
    if (idx > 0) { releases.splice(idx, 1); releases.unshift(target); changed.push(`置顶 ${rv}`); }
    m.releases = releases;
  }
  const active = resActiveRelease(m);
  if (!active) throw new Error('操作后没有启用版本，已中止');
  m.updatedAt = new Date().toISOString();
  writeFileAtomic(RES_MANIFEST_FILE, JSON.stringify(m, null, 2) + '\n', 0o644);
  let legacySynced = false;
  if (!before || active.resourceVersion !== before.resourceVersion || action === 'rollback') {
    writeFileAtomic(RES_LATEST_FILE, JSON.stringify(resLegacyLatest(active)) + '\n', 0o644);
    legacySynced = true;
  }
  return {
    ok: true, action, changed, backup: bk.backup, latestBackup: bk.latestBackup || '',
    activeVersion: active.resourceVersion, legacySynced,
  };
}

/** APK 发布前检查：版本号、包 SHA、签名证书、下载页 / 版本清单 / nginx 规则一致性 */
async function apiReleaseCheck() {
  const items = [];
  const add = (id, label, ok, detail) => items.push({ id, label, ok: !!ok, detail: String(detail || '') });
  let av = null;
  try { av = JSON.parse(await fs.promises.readFile(APP_VERSION_FILE, 'utf8')); } catch { /* ignore */ }
  const ver = String((av && av.versionName) || '').trim();
  const code = Number((av && av.versionCode) || 0);
  add('manifest', '版本清单可读且版本号有效', !!ver && code > 0, ver ? `${ver} / ${code}` : 'app-version.json 缺失或格式错误');
  if (!ver) return { ok: false, checkedAt: new Date().toISOString(), expectedSigner: EXPECTED_SIGNER_SHA256, items };

  let copy = null;
  try { copy = JSON.parse(await fs.promises.readFile(APP_VERSION_COPY, 'utf8')); } catch { /* ignore */ }
  add('copy', '两份 app-version.json 一致', !!copy && copy.versionName === ver && Number(copy.versionCode) === code && copy.apkSha256 === av.apkSha256,
    copy ? `副本 ${copy.versionName || '—'} / ${copy.versionCode || '—'}` : '副本缺失或不可读');

  const apkUrl = String(av.apkUrl || '');
  let apkName = '';
  try { apkName = path.basename(new URL(apkUrl).pathname); } catch { /* ignore */ }
  const escapedVer = ver.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const apkNameOk = new RegExp(`^mojing-${escapedVer}-(?:universal|arm64)\\.apk$`).test(apkName);
  add('apk-name', '包文件名包含当前版本', apkNameOk, apkName || '（apkUrl 无法解析）');
  const apkPath = /^mojing-[0-9A-Za-z._-]+\.apk$/.test(apkName) ? path.join(RES_ROOT, 'download', 'files', apkName) : null;
  const st = apkPath ? await fs.promises.stat(apkPath).catch(() => null) : null;
  add('apk-file', '安装包文件存在', !!st, st ? `${st.size} 字节` : 'download/files 下未找到安装包');
  if (st) {
    const expectSha = String(av.apkSha256 || '').toLowerCase();
    let actualSha = '';
    try { actualSha = await sha256File(apkPath); } catch { /* ignore */ }
    add('sha256', '安装包 SHA-256 与清单一致', !!actualSha && actualSha === expectSha, actualSha ? `${actualSha.slice(0, 16)}… / ${expectSha.slice(0, 16)}…` : '计算失败');
    const py = [
      'import sys,struct,hashlib,os',
      'f=open(sys.argv[1],"rb"); sz=os.fstat(f.fileno()).st_size',
      'f.seek(max(0,sz-65557)); tail=f.read()',
      'i=tail.rfind(b"PK\\x05\\x06"); assert i>=0,"no eocd"',
      'cd=struct.unpack_from("<I",tail,i+16)[0]',
      'f.seek(cd-24); foot=f.read(24)',
      'bs=struct.unpack_from("<Q",foot,0)[0]',
      'assert foot[8:24]==b"APK Sig Block 42","no sig block"',
      'f.seek(cd-bs-8); block=f.read(bs+8)',
      'pos=8; end=len(block)-24; sig=None',
      'while pos+12<=end:',
      ' pl=struct.unpack_from("<Q",block,pos)[0]; pos+=8',
      ' pid=struct.unpack_from("<I",block,pos)[0]; pos+=4',
      ' val=block[pos:pos+pl-4]',
      ' if pid==0x7109871a: sig=val',
      ' pos+=pl-4',
      'assert sig is not None,"no v2 signature"',
      'def lp(b,o):',
      ' n=struct.unpack_from("<I",b,o)[0]; return b[o+4:o+4+n],o+4+n',
      's,_=lp(sig,0); sg,_=lp(s,0); sd,_=lp(sg,0); dg,o=lp(sd,0); cs,o=lp(sd,o); c,_=lp(cs,0)',
      'print(hashlib.sha256(c).hexdigest())',
    ].join('\n');
    const cr = await run('python3', ['-c', py, apkPath], { timeout: 15000 }).catch((e) => ({ err: e, out: '', errOut: '' }));
    const cert = String(cr.out || '').trim().split('\n').pop();
    add('cert', 'APK 签名证书 SHA-256 与归档一致', cert === EXPECTED_SIGNER_SHA256, cert ? `${cert.slice(0, 16)}… / ${EXPECTED_SIGNER_SHA256.slice(0, 16)}…` : '无法读取 v2 签名证书');
  }

  let html = '';
  try { html = await fs.promises.readFile(DOWNLOAD_HTML, 'utf8'); } catch { /* ignore */ }
  const htmlOk = html.includes(ver) && html.includes(apkName);
  add('download-page', '下载页包含当前版本与包链接', htmlOk, html ? (htmlOk ? '版本与包名均匹配' : '页面缺少当前版本号或包名') : 'download.html 不可读');

  let conf = '';
  try { conf = await fs.promises.readFile(OPS_NGINX_CONF, 'utf8'); } catch { /* ignore */ }
  const nginxOk = conf.includes(`(?!${escapedVer}-)`) &&
    (conf.includes(`请安装最新版 ${ver}`) || conf.includes(`最新版 ${ver}`)) &&
    (conf.includes(`mojing-${ver}-arm64.apk?v=${ver}`) || conf.includes(`mojing-${ver}-universal.apk?v=${ver}`));
  add('nginx', 'nginx 旧包 410 与旧入口跳转已指向当前版本', nginxOk, nginxOk ? '规则一致' : 'nginx 配置仍含旧版本或缺少新版本规则');

  let latest = null, resManifest = null;
  try { latest = JSON.parse(await fs.promises.readFile(RES_LATEST_FILE, 'utf8')); } catch { /* ignore */ }
  try { resManifest = JSON.parse(await fs.promises.readFile(RES_MANIFEST_FILE, 'utf8')); } catch { /* ignore */ }
  const active = resActiveRelease(resManifest);
  const resOk = !!active && !!latest && latest.resourceVersion === active.resourceVersion &&
    String(latest.packSha256 || '') === String((active.full && active.full.sha256) || '');
  add('hot-latest', '热更 latest.json 与 v2 启用版本一致', resOk, latest && active ? `${latest.resourceVersion || '—'} ↔ ${active.resourceVersion || '—'}` : '清单不可读');

  return {
    ok: items.length > 0 && items.every((i) => i.ok),
    checkedAt: new Date().toISOString(),
    versionName: ver, versionCode: code,
    expectedSigner: EXPECTED_SIGNER_SHA256,
    items,
  };
}

/** API 日志摘要：只统计 middleware 写入的 [api-access]，不读取请求参数 */
let logStatsCache = { ts: 0, data: null };
async function apiLogStats() {
  if (logStatsCache.data && Date.now() - logStatsCache.ts < 30000) return logStatsCache.data;
  const r = await run('journalctl', ['-u', 'ziwei', '--since', '-24h', '--no-pager', '--output=cat'], { timeout: 15000 });
  const lines = String(r.out || '').split('\n').filter((x) => x.includes('[api-access]'));
  const counts = new Map();
  for (const line of lines) {
    const m = /\[api-access\] \S+ \S+ (\S+)/.exec(line);
    if (m) counts.set(m[1], (counts.get(m[1]) || 0) + 1);
  }
  const top = [...counts.entries()].sort((a, b) => b[1] - a[1]).slice(0, 5).map(([path, count]) => ({ path, count }));
  const disk = await run('journalctl', ['--disk-usage'], { timeout: 8000 });
  const diskText = String(disk.out || '');
  const diskMatch = diskText.match(/([\d.]+\s*[KMGTP]?B?)/i);
  const data = {
    calls24h: lines.length,
    top,
    logSize: diskMatch ? diskMatch[1].replace(/\s+/g, '') : (diskText.split('\n')[0] || '—'),
    retentionDays: 180,
    ts: Date.now(),
  };
  logStatsCache = { ts: Date.now(), data };
  return data;
}


async function apiRelayProbe(runNow) {
  return { probeFree: true, disabled: true, auto: false, running: false, note: '模型测活已全面移除（零测活），仅展示真实请求产生的临时冷却层' };
}


// ── 内网数据节点（仅私网 10.0.0.20）只读状态 ─────────────
// 节点每 30 秒写 status.json；主站只经私网 HTTP 读取，不暴露公网。
const DATA_NODE_STATUS = 'http://10.0.0.20:8088/status.json';
let dataNodeCache = { ts: 0, data: null };
async function apiDataNode(force = false) {
  if (!force && dataNodeCache.data && Date.now() - dataNodeCache.ts < 30000) {
    return { ...dataNodeCache.data, cached: true };
  }
  const startedAt = Date.now();
  let lastErr = null;
  for (let attempt = 0; attempt < 2; attempt++) {
    const r = await run("curl", ["--noproxy", "*", "-sS", "--max-time", "8", DATA_NODE_STATUS], { timeout: 10000 });
    const latencyMs = Date.now() - startedAt;
    try {
      const data = JSON.parse(String(r.out || "").trim());
      if (!data || data.ok !== true) throw new Error(data && data.error ? data.error : "节点状态异常");
      const result = { ...data, ok: true, host: "10.0.0.20", source: "data-node", location: dataNodeLocation(), latencyMs,
        ageSec: data.ts ? Math.max(0, Math.round((Date.now() - Number(data.ts)) / 1000)) : null };
      dataNodeCache = { ts: Date.now(), data: result };
      return result;
    } catch (e) {
      lastErr = { ok: false, host: "10.0.0.20", source: "data-node", latencyMs, error: r.err ? (r.errOut || r.err.message || "数据节点不可达") : (e.message || "状态格式异常"), ts: Date.now() };
      if (attempt === 0) await new Promise((res) => setTimeout(res, 700));
    }
  }
  return lastErr;
}


// ── 资料库存：主站运行副本 + 数据节点主副本 ─────────────
async function dirStat(root) {
  let files = 0, bytes = 0, latest = 0;
  async function walk(dir) {
    let entries;
    try { entries = await fs.promises.readdir(dir, { withFileTypes: true }); } catch { return; }
    for (const ent of entries) {
      const p = path.join(dir, ent.name);
      if (ent.isDirectory()) { await walk(p); continue; }
      if (!ent.isFile()) continue;
      const st = await fs.promises.stat(p).catch(() => null);
      if (!st) continue;
      files += 1; bytes += st.size; if (st.mtimeMs > latest) latest = st.mtimeMs;
    }
  }
  await walk(root);
  return { files, bytes, latest: latest ? new Date(latest).toISOString() : null };
}

async function apiMaterials() {
  const pub = '/opt/ziwei/ziwei-doushu/public';
  const web = path.join(pub, 'web');
  const defs = [
    { id: 'web', label: '网页客户端', dir: web },
    { id: 'knowledge', label: '知识库', dir: path.join(web, 'knowledge') },
    { id: 'knowledge-bases', label: '知识库索引', dir: path.join(web, 'knowledge-bases') },
    { id: 'knowledge-datasets', label: '知识库数据集', dir: path.join(web, 'knowledge-datasets') },
    { id: 'library', label: '古籍原典库', dir: path.join(web, 'library') },
    { id: 'datasets', label: '术数数据集', dir: path.join(web, 'datasets') },
    { id: 'fonts', label: '字体资源', dir: path.join(pub, 'fonts') },
    { id: 'music', label: '音乐资源', dir: path.join(web, 'music') },
    { id: 'downloads', label: '安装包目录', dir: path.join(pub, 'download', 'files') },
  ];
  const items = [];
  for (const d of defs) {
    const st = await dirStat(d.dir);
    items.push({ id: d.id, label: d.label, files: st.files, bytes: st.bytes, updatedAt: st.latest, ok: st.files > 0 });
  }
  // 热更新资源包：Flutter 客户端时代已取代旧 Web 版离线资料包 4.3.2
  const resPkgs = await dirStat(path.join(pub, 'res', 'v2', 'packages'));
  items.push({ id: 'res-packages', label: '热更新资源包 v2', files: resPkgs.files, bytes: resPkgs.bytes, updatedAt: resPkgs.latest, ok: resPkgs.files > 0 });
  // 数据节点：v4 与下载归档（节点只提供统计，不暴露文件系统）
  const node = await apiDataNode().catch(() => null);
  if (node && node.ok) {
    items.push({ id: 'v4', label: 'v4 数据集（节点主副本）', files: Number(node.v4Years) || 0, bytes: Number(node.v4Bytes) || 0, updatedAt: node.ts ? new Date(Number(node.ts)).toISOString() : null, ok: Number(node.v4Years) > 0 });
    items.push({ id: 'node-downloads', label: '节点下载归档', files: Number(node.downloadFiles) || 0, bytes: Number(node.downloadBytes) || 0, updatedAt: node.ts ? new Date(Number(node.ts)).toISOString() : null, ok: Number(node.downloadFiles) > 0 });
  } else {
    items.push({ id: 'v4', label: 'v4 数据集（节点主副本）', files: 0, bytes: 0, updatedAt: null, ok: false });
  }
  return { ts: Date.now(), items };
}

// ── 网页探测：网页客户端 / 下载页 / 版本清单 / 热更新清单 ──
async function webProbe(label, url) {
  const started = Date.now();
  try {
    const ctl = new AbortController();
    const timer = setTimeout(() => ctl.abort(), 12000);
    try {
      const r = await fetch(url, { redirect: 'follow', cache: 'no-store', signal: ctl.signal, headers: { 'user-agent': 'MojingOps/1.0.0 (+https://shushu.cyou)' } });
      const text = await r.text();
      return {
        label, url, code: r.status, ok: r.ok, ms: Date.now() - started,
        bytes: Buffer.byteLength(text, 'utf8'),
        cf: r.headers.get('cf-cache-status') || '',
        cache: r.headers.get('cache-control') || '',
        server: r.headers.get('server') || '',
        cdnCache: r.headers.get('x-cache-status') || '',
        cdnNode: r.headers.get('x-cdn-node') || '',
      };
    } finally {
      clearTimeout(timer);
    }
  } catch (e) {
    return { label, url, code: '000', ok: false, ms: Date.now() - started, bytes: 0, cf: '', cache: '', server: '', error: String(e.message || e).slice(0, 120) };
  }
}

async function apiWebInfo() {
  const targets = [
    { label: '网页客户端', url: 'https://shushu.cyou/' },
    { label: '下载页', url: 'https://shushu.cyou/download.html' },
    { label: '版本清单', url: 'https://shushu.cyou/app-version.json' },
    { label: '热更新清单', url: 'https://shushu.cyou/res/v2/manifest.json' },
    { label: 'CDN 下载页', url: 'https://cdn.shushu.cyou/download.html' },
    { label: 'CDN 版本清单', url: 'https://cdn.shushu.cyou/app-version.json' },
  ];
  const items = await Promise.all(targets.map((x) => webProbe(x.label, x.url)));
  return { ts: Date.now(), items };
}

// ── 自建 CDN 边缘节点（独立监测模块，公网只读探测）──
const cdnMonitor = createCdnMonitor({
  fs, path, fetch, run,
  manifestPath: '/opt/ziwei/ziwei-doushu/public/app-version.json',
  downloadHtmlPath: '/opt/ziwei/ziwei-doushu/public/download.html',
  base: 'https://cdn.shushu.cyou',
  defaultNode: 'kk-js-cdn-01',
});
const apiCdn = (force = false) => cdnMonitor.probe(force);

// ── 注册认证与平台安装包矩阵只读监测（纯本地文件 + systemctl 状态，零网络探测/零邮件/零模型测活）──
const authPolicyMonitor = createAuthPolicyMonitor({ fs, run });

// ── API 请求日志：只读 journald 的 [api-access] 行 ─────
async function apiRequestLogs(query) {
  const q = String(query.get('q') || '').trim().toLowerCase();
  const limit = Math.min(300, Math.max(20, Number(query.get('limit') || 150) || 150));
  const hours = Math.min(72, Math.max(1, Number(query.get('hours') || 24) || 24));
  const r = await run('journalctl', ['-u', 'ziwei', '--since', `-${hours}h`, '--no-pager', '--output=cat'], { timeout: 15000 });
  const lines = String(r.out || '').split('\n').filter((x) => x.includes('[api-access]'));
  const parsed = [];
  for (const line of lines) {
    const m = /^\[api-access\]\s+(\S+)\s+(\S+)\s+(\S+)\s+ip=(\S+)\s+ua="(.*)"\s*$/.exec(line);
    if (!m) continue;
    const item = { ts: m[1], method: m[2], path: m[3], ip: m[4], ua: m[5] };
    if (q && !(`${item.path} ${item.ip} ${item.ua}`.toLowerCase().includes(q))) continue;
    parsed.push(item);
  }
  parsed.reverse();
  return { ts: Date.now(), hours, total: parsed.length, items: parsed.slice(0, limit) };
}

async function apiV4Info() {
  const base = '/opt/ziwei/data/v4.0';
  const out = { rawZst: 0, rawBytes: 0, indexJson: 0, cacheJsonl: 0, cacheBytes: 0 };
  const walk = async (dir, ext, acc) => {
    const files = await fs.promises.readdir(dir).catch(() => null);
    if (!files) return;
    for (const f of files) {
      if (!f.endsWith(ext)) continue;
      acc.n += 1;
      const st = await fs.promises.stat(path.join(dir, f)).catch(() => null);
      if (st) acc.bytes += st.size;
    }
  };
  const raw = { n: 0, bytes: 0 };
  const idx = { n: 0, bytes: 0 };
  const cache = { n: 0, bytes: 0 };
  await Promise.all([
    walk(path.join(base, 'raw'), '.zst', raw),
    walk(path.join(base, 'index'), '.json', idx),
    walk(path.join(base, 'cache'), '.jsonl', cache),
  ]);
  out.rawZst = raw.n;
  out.rawBytes = raw.bytes;
  out.indexJson = idx.n;
  out.cacheJsonl = cache.n;
  out.cacheBytes = cache.bytes;
  // 本机保留运行副本；内网节点为主副本，本机缺失时复用节点统计。
  const node = await apiDataNode().catch(() => null);
  const remoteOk = !!(node && node.ok);
  const remoteYears = remoteOk ? Number(node.v4Years) || 0 : 0;
  const remoteBytes = remoteOk ? Number(node.v4Bytes) || 0 : 0;
  out.remote = { ok: remoteOk, years: remoteYears, bytes: remoteBytes };
  out.source = raw.n ? 'local' : (remoteOk ? 'node' : 'none');
  if (!out.rawZst && remoteYears) {
    out.rawZst = remoteYears;
    out.rawBytes = remoteBytes;
  }
  return out;
}

async function apiLogs(query) {
  const service = String(query.get('service') || 'ziwei');
  if (!SERVICES.includes(service)) return { error: 'unknown service' };
  const lines = Math.min(300, Math.max(20, Number(query.get('lines') || 100) || 100));
  const r = await run('journalctl', ['-u', service, '--no-pager', '-n', String(lines), '--output=short-iso'], { timeout: 12000 });
  return { service, lines: lines, text: (r.out || '').slice(-60000) };
}

/**
 * 日志下载：只导出最近 180 天（6 个月），流式输出，避免把几个 G 的日志读进内存。
 * 安全：仍走 x-panel-pin；service 白名单；days 上限 180。
 */
function downloadLogs(res, query) {
  const service = String(query.get('service') || 'ziwei');
  if (!SERVICES.includes(service)) return json(res, 400, { error: 'unknown service' });
  const days = Math.min(180, Math.max(1, Number(query.get('days') || 180) || 180));
  const stamp = new Date().toISOString().slice(0, 10).replace(/-/g, '');
  const filename = `${service}-logs-${stamp}-${days}d.txt`;
  res.writeHead(200, {
    'Content-Type': 'text/plain; charset=utf-8',
    'Content-Disposition': `attachment; filename="${filename}"`,
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  const child = spawn('journalctl', [
    '-u', service, '--since', `-${days} days`, '--no-pager', '--output=short-iso',
  ], { stdio: ['ignore', 'pipe', 'pipe'] });
  child.stdout.pipe(res);
  child.stderr.on('data', () => { /* journalctl 的提示不写进下载文件 */ });
  child.on('error', () => {
    if (!res.headersSent) res.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('journalctl failed');
  });
  child.on('close', (code) => {
    if (!res.writableEnded) {
      if (code && code !== 0) res.end(`\n\n[journalctl exited ${code}]\n`);
      else res.end();
    }
  });
  res.on('close', () => { try { child.kill('SIGTERM'); } catch { /* ignore */ } });
}

async function apiRestart(body) {
  const service = String((body && body.service) || '');
  if (!SERVICES.includes(service)) return { error: 'unknown service' };
  if (service === 'ziwei-ops') {
    setTimeout(() => { run('systemctl', ['restart', 'ziwei-ops'], { timeout: 15000 }).catch(() => {}); }, 800);
    return { ok: true, scheduled: true, message: 'ziwei-ops 将在 1 秒内异步重启' };
  }
  if (!RESTARTABLE.has(service)) return { error: '该服务为只读状态，不支持从面板重启' };
  const r = await run('systemctl', ['restart', service], { timeout: 30000 });
  if (r.err) return { error: String(r.err.message || r.errOut).slice(0, 200), ok: false };
  await new Promise((s) => setTimeout(s, 2500));
  const info = await serviceInfo(service);
  const extra = {};

  return { ok: true, service: info, ...extra };
}


// ── v2.0 系统运营：定时任务 / 备份 / 证书与端口 / 操作审计 / 诊断报告 ──

// 操作审计（JSONL，2MB 轮转，保留一份 .1）
const AUDIT_DIR = path.join(__dirname, 'data');
const AUDIT_FILE = path.join(AUDIT_DIR, 'audit.jsonl');
function appendAudit(rec) {
  try {
    fs.mkdirSync(AUDIT_DIR, { recursive: true });
    try {
      const st = fs.statSync(AUDIT_FILE);
      if (st.size > 2 * 1024 * 1024) fs.renameSync(AUDIT_FILE, AUDIT_FILE + '.1');
    } catch { /* 尚无文件 */ }
    fs.appendFileSync(AUDIT_FILE, JSON.stringify(rec) + '\n', { mode: 0o600 });
  } catch { /* ignore */ }
}
async function apiAudit(limit = 120) {
  const max = Math.max(1, Math.min(300, Number(limit) || 120));
  let txt = '';
  try { txt = await fs.promises.readFile(AUDIT_FILE, 'utf8'); } catch { return { items: [], total: 0, updatedAt: null }; }
  const all = txt.split('\n').filter(Boolean);
  const items = [];
  for (const line of all.slice(-max).reverse()) {
    try { items.push(JSON.parse(line)); } catch { /* 跳过坏行 */ }
  }
  let updatedAt = null;
  try { updatedAt = (await fs.promises.stat(AUDIT_FILE)).mtime.toISOString(); } catch { /* ignore */ }
  return { items, total: all.length, updatedAt };
}

// systemd 定时任务
// 定时任务：把 systemd 的英文单元名与日历表达式翻译成人话。
// 每个任务给三样东西——叫什么的（title）、干什么的（desc）、多久一次（freq），
// 前端只负责排版，不再自己猜。
const TIMER_DICT = {
  'mojing-ddns': { title: '域名解析自动同步', desc: '每 5 分钟看一次公网 IP，变了就更新 Cloudflare 上的 A 记录', group: 'biz' },
  'ziwei-backup': { title: '站点数据备份', desc: '打包数据库与关键配置，留一份可回滚的备份点', group: 'biz' },
  'ziwei-data-node-backup': { title: '同步到内网数据节点', desc: '把古籍、知识库与数据集推到 10.0.0.20', group: 'biz' },
  'ziwei-cache-clean': { title: '站点缓存清理', desc: '清掉 Next.js 运行缓存，防止磁盘被旧缓存吃满', group: 'biz' },
  'ziwei-cleanup': { title: '站点垃圾清理', desc: '删过期临时文件与旧日志', group: 'biz' },
  'ziwei-github-server': { title: '代码快照推送 GitHub', desc: '把服务器上的代码打包成一次提交推到私有仓库', group: 'biz' },
  'ziwei-dynamic-00': { title: '00 动态模型刷新', desc: '每 10 天仅用 Cloudflare 实测选出唯一最优模型', group: 'biz' },
  'shushu-cleanup': { title: '站点临时文件清理', desc: '清掉上传与渲染产生的临时文件', group: 'biz' },
  'shushu-db-backup-sync': { title: '数据库备份同步', desc: '把数据库备份复制到备份目录', group: 'biz' },
  'shushu-log-sync': { title: '访问日志归档', desc: '把 nginx 访问日志搬到归档目录', group: 'biz' },
  'certbot': { title: 'HTTPS 证书续期', desc: '证书到期前自动续，续完重载 nginx', group: 'biz' },
  'logrotate': { title: '日志轮转', desc: '系统日志按天切割，避免无限长大', group: 'os' },
  'apt-daily': { title: '安全更新检查', desc: '每天检查一次系统安全补丁', group: 'os' },
  'apt-daily-upgrade': { title: '安全更新安装', desc: '自动装安全补丁（不重启的服务热更）', group: 'os' },
  'fstrim': { title: '磁盘空间回收', desc: '告诉 SSD 哪些块可以回收', group: 'os' },
  'dpkg-db-backup': { title: '软件包数据库备份', desc: '备份 dpkg 状态，装坏了能查', group: 'os' },
  'man-db': { title: '手册索引更新', desc: '重建 man 手册索引', group: 'os' },
  'systemd-tmpfiles-clean': { title: '系统临时文件清理', desc: '清 /tmp 与 /var/tmp 的过期文件', group: 'os' },
  'e2scrub_all': { title: '文件系统体检', desc: '只读扫描 ext4 元数据有没有坏块', group: 'os' },
  'fwupd-refresh': { title: '固件信息刷新', desc: '拉一次固件元数据，不做升级', group: 'os' },
  'snapd.snap-repair': { title: 'Snap 组件自检', desc: '检查 snap 运行环境是否正常', group: 'os' },
  'apport-autoreport': { title: '崩溃报告上报', desc: '把系统崩溃记录打包上报', group: 'os' },
  'motd-news': { title: '登录提示更新', desc: '拉取登录欢迎语（可关）', group: 'noise' },
  'update-notifier-download': { title: '更新提示下载', desc: '下载更新提示数据（可关）', group: 'noise' },
  'update-notifier-motd': { title: '更新提示刷新', desc: '刷新登录时的更新提醒（可关）', group: 'noise' },
  'ua-timer': { title: '系统订阅检查', desc: 'Ubuntu Advantage 订阅状态检查（可关）', group: 'noise' },
};

// 把 OnCalendar 表达式翻成中文频率；翻译不了就原样给表达式，不硬编。
function calendarZh(expr) {
  const e = String(expr || '').trim();
  if (!e) return '';
  const low = e.toLowerCase();
  if (low === 'hourly') return '每小时';
  if (low === 'daily' || low === 'midnight') return '每天 00:00';
  if (low === 'weekly') return '每周一次';
  if (low === 'monthly') return '每月一次';
  if (low === 'yearly' || low === 'annually') return '每年一次';
  if (/^\*:0\/(\d+)$/.test(e)) return `每 ${e.split('/')[1]} 分钟`;
  let m = /^\*-\*-\* \*:0\/(\d+)$/.exec(e);
  if (m) return `每 ${m[1]} 分钟`;
  // 每月固定几天：*-*-01,11,21 05:10:00
  m = /^\*-\*-(\d{1,2}(?:,\d{1,2})*) (\d{1,2}):(\d{2})(?::\d{2})?$/.exec(e);
  if (m) {
    const days = m[1].split(',').map((d) => String(Number(d)));
    return `每月 ${days.join('、')} 日 ${String(m[2]).padStart(2, '0')}:${m[3]}`;
  }
  // 每天固定小时：*-*-* 05,11,17,23:00:00
  m = /^\*-\*-\* (\d{1,2}(?:,\d{1,2})*):(\d{2})(?::\d{2})?$/.exec(e);
  if (m) {
    const hs = m[1].split(',');
    if (m[2] === '00') return hs.length > 1 ? `每天 ${hs.map((h) => String(Number(h))).join('、')} 点` : `每天 ${String(Number(hs[0])).padStart(2, '0')}:00`;
    return hs.length > 1 ? `每天 ${hs.map((h) => String(Number(h)) + ':' + m[2]).join('、')}` : `每天 ${String(Number(hs[0])).padStart(2, '0')}:${m[2]}`;
  }
  // 每周几
  m = /^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]* \*-\*-\* (\d{1,2}):(\d{2})/.exec(e);
  if (m) {
    const w = { mon: '一', tue: '二', wed: '三', thu: '四', fri: '五', sat: '六', sun: '日' }[m[1].toLowerCase().slice(0, 3)];
    return `每周${w} ${String(m[2]).padStart(2, '0')}:${m[3]}`;
  }
  m = /^\*-\*-\* \*:(\d{2})\/(\d+)/.exec(e);
  if (m) return `每 ${m[2]} 分钟`;
  return e;
}

const DUR_ZH = (min) => {
  const u = [['年', 525600], ['个月', 43200], ['天', 1440], ['小时', 60], ['分钟', 1]];
  for (const [label, size] of u) {
    if (min >= size) {
      return `${Math.floor(min / size)} ${label}`;
    }
  }
  return '不到 1 分钟';
};
// "5min" / "2h" / "30s" / "1d" → 分钟
function spanMin(v) {
  const m = /^(\d+)\s*(us|ms|s|sec|min|h|hr|d|day|w)?/.exec(String(v || '').trim());
  if (!m) return 0;
  const n = Number(m[1]) || 0;
  const unit = (m[2] || 's').toLowerCase();
  if (unit.startsWith('d')) return n * 1440;
  if (unit.startsWith('w')) return n * 10080;
  if (unit.startsWith('h')) return n * 60;
  if (unit.startsWith('min')) return n;
  if (unit.startsWith('us') || unit.startsWith('ms')) return 0;
  return n / 60;
}

async function apiTimers() {
  const r = await run('systemctl', ['list-timers', '--all', '--no-pager', '--output=json'], { timeout: 8000 });
  let arr = [];
  try { arr = JSON.parse(String(r.out || '[]')); } catch { arr = []; }
  const us2iso = (v) => (v && Number(v) > 0) ? new Date(Number(v) / 1000).toISOString() : null;
  const nowMs = Date.now();
  const raw = (Array.isArray(arr) ? arr : []).filter((x) => x && x.unit);
  const units = raw.map((x) => x.unit);

  // 频率：逐个单元问一次（systemctl show 多单元输出的属性与 Id 顺序不稳定，
  // 会串行错位，单单元查询最稳）。并发 6 路，28 个任务约 0.3 秒。
  const freqMap = new Map();
  const pickFreq = (txt) => {
    let text = '';
    const cal = /OnCalendar=([^;}]+)/.exec(txt);
    if (cal) text = calendarZh(cal[1].trim());
    if (!text) {
      const boot = /OnBoot(?:USec|Sec)=([^;}]+)/.exec(txt) || /OnStartup(?:USec|Sec)=([^;}]+)/.exec(txt);
      const active = /OnUnitActive(?:USec|Sec)=([^;}]+)/.exec(txt);
      const inactive = /OnUnitInactive(?:USec|Sec)=([^;}]+)/.exec(txt);
      const parts = [];
      if (boot) parts.push(`开机 ${DUR_ZH(spanMin(boot[1]))}后`);
      if (active) parts.push(`${parts.length ? '之后' : ''}每 ${DUR_ZH(spanMin(active[1]))}`);
      if (inactive) parts.push(`${parts.length ? '之后' : ''}闲置 ${DUR_ZH(spanMin(inactive[1]))}再跑一次`);
      text = parts.join('，');
      // 「每 1 天」读起来别扭，化成年/月/天/小时/分钟的说法
      text = text.replace(/每 1 (个月|天|小时|分钟)/g, '每$1').replace(/每个月/g, '每月');
    }
    return text;
  };
  for (let i = 0; i < units.length; i += 6) {
    const slice = units.slice(i, i + 6);
    const res = await Promise.all(slice.map((u) => run('systemctl', ['show', u, '-p', 'TimersCalendar', '-p', 'TimersMonotonic', '--no-pager'], { timeout: 6000 })));
    slice.forEach((u, k) => {
      const text = pickFreq(String((res[k] && res[k].out) || ''));
      if (text) freqMap.set(u, text);
    });
  }

  const items = raw.map((x) => {
    const next = us2iso(x.next);
    // systemctl --output=json 的 left 字段在部分版本实际是绝对时间（与 next 同量级），不能直接当时长；统一由 next 反算。
    const leftSec = next ? Math.max(0, Math.round((new Date(next).getTime() - nowMs) / 1000)) : null;
    const base = String(x.unit || '').replace(/\.timer$/, '');
    const dict = TIMER_DICT[base] || {};
    return {
      unit: x.unit,
      title: dict.title || base,
      desc: dict.desc || (x.activates ? `执行 ${String(x.activates).replace(/\.service$/, '')}` : '未绑定服务'),
      group: dict.group || 'other',
      freq: freqMap.get(x.unit) || '',
      activates: x.activates || '',
      next,
      last: us2iso(x.last),
      leftSec,
    };
  });
  // 业务任务排前面，系统任务居中，噪音任务最后；同组按下次执行时间
  const rank = { biz: 0, os: 1, other: 2, noise: 3 };
  items.sort((a, b) => (rank[a.group] - rank[b.group]) || String(a.next || 'zzz').localeCompare(String(b.next || 'zzz')));
  return {
    items: items.slice(0, 40),
    counts: {
      biz: items.filter((i) => i.group === 'biz').length,
      os: items.filter((i) => i.group === 'os').length,
      noise: items.filter((i) => i.group === 'noise').length,
      total: items.length,
    },
    ts: Date.now(),
  };
}

// 备份点：/opt/ziwei 下的 backup* 目录与 backup-*.json 文件
async function apiBackups() {
  const root = '/opt/ziwei';
  let names = [];
  try { names = await fs.promises.readdir(root); } catch { return { items: [], ts: Date.now() }; }
  const picked = [];
  for (const name of names) {
    if (!/^backup/i.test(name)) continue;
    const full = path.join(root, name);
    try {
      const st = await fs.promises.stat(full);
      if (st.isDirectory()) {
        let count = 0;
        try { count = (await fs.promises.readdir(full)).length; } catch { /* ignore */ }
        picked.push({ type: 'dir', name, path: full, mtime: st.mtime.toISOString(), bytes: 0, files: count });
      } else if (st.isFile()) {
        picked.push({ type: 'file', name, path: full, mtime: st.mtime.toISOString(), bytes: st.size, files: 1 });
      }
    } catch { /* ignore */ }
  }
  picked.sort((a, b) => String(b.mtime).localeCompare(String(a.mtime)));
  const top = picked.slice(0, 40);
  const dirs = top.filter((x) => x.type === 'dir').slice(0, 24).map((x) => x.path);
  if (dirs.length) {
    const du = await run('du', ['-sk', ...dirs], { timeout: 9000 });
    const map = new Map();
    for (const line of String(du.out || '').split('\n')) {
      const m = /^(\d+)\s+(.+)$/.exec(line.trim());
      if (m) map.set(m[2], Number(m[1]) * 1024);
    }
    for (const it of top) if (it.type === 'dir' && map.has(it.path)) it.bytes = map.get(it.path);
  }
  for (const it of top) it.verified = it.type === 'dir' ? (Number(it.files) || 0) > 0 : (Number(it.bytes) || 0) > 0;
  return { items: top, total: picked.length, ts: Date.now() };
}

// 证书有效期 + 监听端口（只读本机）
async function apiNetInfo() {
  const out = { domain: 'shushu.cyou', cert: null, ports: [], publicPorts: [], ts: Date.now() };
  const certCmd = "echo | timeout 8 openssl s_client -connect 127.0.0.1:443 -servername shushu.cyou 2>/dev/null | openssl x509 -noout -enddate -subject 2>/dev/null";
  const cr = await run('bash', ['-lc', certCmd], { timeout: 10000 });
  const txt = String(cr.out || '');
  const mEnd = /notAfter=(.+)/.exec(txt);
  const mSub = /subject=(.+)/.exec(txt);
  if (mEnd) {
    const end = new Date(mEnd[1].trim());
    if (!Number.isNaN(end.getTime())) {
      out.cert = { domain: 'shushu.cyou', subject: mSub ? mSub[1].trim() : '', notAfter: end.toISOString(), daysLeft: Math.ceil((end.getTime() - Date.now()) / 86400000) };
    }
  }
  const sr = await run('ss', ['-ltnH'], { timeout: 6000 });
  const seen = new Set();
  const ports = [];
  const isPublicAddr = (raw) => {
    let a = String(raw || '').replace(/^\[|\]$/g, '').toLowerCase();
    if (a.startsWith('::ffff:')) a = a.slice(7);
    if (!a || a === '*' || a === '0.0.0.0' || a === '::') return true; // 通配监听
    if (a === 'localhost' || a === '::1' || a.startsWith('127.')) return false;
    if (/^\d{1,3}(\.\d{1,3}){3}$/.test(a)) {
      const [o1, o2] = a.split('.').map(Number);
      if (o1 === 10 || (o1 === 172 && o2 >= 16 && o2 <= 31) || (o1 === 192 && o2 === 168) || (o1 === 169 && o2 === 254) || (o1 === 100 && o2 >= 64 && o2 <= 127)) return false;
      return true;
    }
    if (/^(fc|fd|fe8|fe9|fea|feb)/.test(a)) return false; // 私网/链路本地 IPv6
    return true;
  };
  for (const line of String(sr.out || '').split('\n')) {
    const cols = line.trim().split(/\s+/);
    if (cols.length < 4) continue;
    const local = cols[3] || '';
    const i = local.lastIndexOf(':');
    if (i < 0) continue;
    const port = local.slice(i + 1);
    const addr = local.slice(0, i);
    if (!port || seen.has(local)) continue;
    seen.add(local);
    ports.push({ addr, port, public: isPublicAddr(addr) });
  }
  out.ports = ports.sort((a, b) => Number(a.port) - Number(b.port)).slice(0, 60);
  out.publicPorts = out.ports.filter((x) => x.public);
  const expectedPublic = readPortBaseline();
  out.expectedPublicPorts = expectedPublic;
  out.unexpectedPublic = out.publicPorts.filter((x) => !expectedPublic.includes(String(x.port)));
  return out;
}

// ── Docker 容器状态（只读，独立采集模块）───────────────
const containerMonitor = createContainerMonitor({ run, fs });
const apiContainers = () => containerMonitor.collect();

// ── 安全基线（只读，独立采集模块）───────────────────────
const securityAudit = createSecurityAudit({ run, fs });
const cloudSecurityMonitor = createCloudSecurityMonitor({ rootDir: __dirname });
const collectSecurity = () => securityAudit.collect();

// ── 域名与 DDNS（只读）─────────────────────────────────────
async function apiDomain() {
  const out = { ok: false, domain: 'shushu.cyou', ddns: {}, timer: {}, dns: { ips: [] }, lastLog: [], ts: Date.now() };
  try {
    const st = JSON.parse(await fs.promises.readFile('/var/lib/mojing-ddns/state.json', 'utf8'));
    out.ddns = {
      ip: String(st.ip || ''), source: String(st.source || ''), updatedAt: String(st.updatedAt || ''),
      changed: Array.isArray(st.changed) ? st.changed : [],
      unchanged: Array.isArray(st.unchanged) ? st.unchanged : [],
      missing: Array.isArray(st.missing) ? st.missing : [],
      failed: Array.isArray(st.failed) ? st.failed : [],
    };
  } catch { out.ddns = { error: 'DDNS 状态文件不可读' }; }
  const tr = await run('systemctl', ['show', 'mojing-ddns.timer', '-p', 'ActiveState', '-p', 'NextElapseUSecRealtime', '-p', 'LastTriggerUSec'], { timeout: 6000 });
  const kv = {};
  for (const line of String(tr.out || '').split('\n')) { const i = line.indexOf('='); if (i > 0) kv[line.slice(0, i)] = line.slice(i + 1); }
  out.timer = { active: kv.ActiveState === 'active', next: kv.NextElapseUSecRealtime || '', last: kv.LastTriggerUSec || '' };
  const dr = await run('getent', ['ahostsv4', 'shushu.cyou'], { timeout: 6000 });
  out.dns.ips = [...new Set(String(dr.out || '').split('\n').map((l) => l.trim().split(/\s+/)[0]).filter(Boolean))];
  try {
    const log = await fs.promises.readFile('/var/log/mojing-ddns.log', 'utf8');
    out.lastLog = log.trim().split('\n').slice(-3);
  } catch { out.lastLog = []; }
  const st = out.ddns || {};
  out.ok = out.timer.active && !st.error && (st.failed || []).length === 0 && (st.missing || []).length === 0;
  return out;
}

// ── 存储体检（只读，不改任何文件）────────────────────────
async function apiStorage() {
  const defs = [
    { id: 'journal', label: '系统日志 journal', dir: '/var/log/journal', advice: '可用 journalctl --vacuum-time=3d 清理旧日志' },
    { id: 'logs', label: '运行日志 /var/log', dir: '/var/log', advice: '检查大体积日志并配置 logrotate' },
    { id: 'apt', label: 'APT 缓存', dir: '/var/cache/apt', advice: '可用 apt-get clean 清理' },
    { id: 'npm', label: 'npm 缓存', dir: '/root/.npm', advice: '可用 npm cache clean --force 清理' },
    { id: 'rootcache', label: 'root 缓存', dir: '/root/.cache', advice: '确认无进程使用后可清理' },
    { id: 'tmp', label: '临时目录 /tmp', dir: '/tmp', advice: '可清理 7 天前的临时文件（先确认无运行中任务）' },
    { id: 'docker', label: 'Docker 数据', dir: '/var/lib/docker', advice: '慎动；用 docker system df 查看可回收空间' },
  ];
  const paths = defs.map((d) => d.dir).filter((d) => fs.existsSync(d));
  const duMap = new Map();
  if (paths.length) {
    const du = await run('timeout', ['12', 'du', '-sk', ...paths], { timeout: 14000 });
    for (const line of String(du.out || '').split('\n')) {
      const m = /^(\d+)\s+(.+)$/.exec(line.trim());
      if (m) duMap.set(m[2], Number(m[1]) * 1024);
    }
  }
  const items = defs.map((d) => ({ id: d.id, label: d.label, path: d.dir, bytes: duMap.get(d.dir) || 0, exists: fs.existsSync(d.dir), advice: d.advice }));
  let disk = null;
  try {
    const st = await fs.promises.statfs('/');
    const total = st.blocks * st.bsize;
    const avail = st.bavail * st.bsize;
    disk = { totalBytes: total, availBytes: avail, usedPct: total ? Math.round((1 - avail / total) * 100) : 0 };
  } catch { /* ignore */ }
  return { ts: Date.now(), disk, items };
}

// ── 综合体检评分（只读，采集与评分规则解耦）────────────────
async function apiHealth() {
  const [overview, security, dataNode, netInfo, domain, backups, containers, cdn] = await Promise.all([
    apiOverviewC().catch(() => null),
    collectSecurityC().catch(() => null),
    apiDataNode().catch(() => null),
    apiNetInfoC().catch(() => null),
    apiDomainC().catch(() => null),
    apiBackupsC().catch(() => null),
    apiContainersC().catch(() => null),
    apiCdn().catch(() => null),
  ]);
  return scoreHealth({ overview, security, dataNode, netInfo, domain, backups, containers, cdn });
}


// ── v2.0.5 运维增强：告警中心 / 趋势采样 / 黑名单 / 端口基线 / 配置快照 / 安全清理 ──
const OPS_DATA_DIR = path.join(__dirname, 'data');
const PORT_BASELINE_FILE = path.join(OPS_DATA_DIR, 'port-baseline.json');
const DEFAULT_PUBLIC_PORTS = ['80', '443', '22888'];
const ALERTS_FILE = path.join(OPS_DATA_DIR, 'alerts.json');
const METRICS_FILE = path.join(OPS_DATA_DIR, 'metrics-history.json');
const CONFIG_HISTORY_DIR = path.join(OPS_DATA_DIR, 'config-history');
const CONFIG_TRACKED = [
  { id: 'model-groups', label: '模型分组', path: '/opt/ziwei/ziwei-doushu/data/model-groups.json' },
  { id: 'ai-model-pool', label: '智能模型池', path: '/opt/ziwei/ziwei-doushu/data/ai-model-pool.json' },
  { id: 'ai-dynamic-pool', label: '动态模型池', path: '/opt/ziwei/ziwei-doushu/data/ai-dynamic-pool.json' },
];

function ensureOpsDataDir() {
  try { fs.mkdirSync(OPS_DATA_DIR, { recursive: true, mode: 0o700 }); } catch { /* ignore */ }
}
function readPortBaseline() {
  try {
    const j = JSON.parse(fs.readFileSync(PORT_BASELINE_FILE, 'utf8'));
    const arr = Array.isArray(j.ports) ? j.ports.map(String).filter((x) => /^\d{1,5}$/.test(x)) : [];
    if (arr.length) return [...new Set(arr)];
  } catch { /* 未设置基线时用默认 */ }
  return [...DEFAULT_PUBLIC_PORTS];
}
function savePortBaseline(ports) {
  const clean = [...new Set((Array.isArray(ports) ? ports : []).map((p) => String(p).trim()).filter((p) => /^\d{1,5}$/.test(p) && Number(p) >= 1 && Number(p) <= 65535))].slice(0, 50);
  if (!clean.length) throw new Error('至少保留 1 个公网端口');
  ensureOpsDataDir();
  writeFileAtomic(PORT_BASELINE_FILE, JSON.stringify({ ports: clean, updatedAt: new Date().toISOString() }, null, 2) + '\n', 0o600);
  return { ports: clean, updatedAt: new Date().toISOString() };
}

// 黑名单：UFW deny 规则 + Fail2ban 当前封禁
async function apiBlocklist() {
  const ur = await run('ufw', ['status'], { timeout: 6000 });
  const ufwMap = new Map();
  for (const raw of String(ur.out || '').split(String.fromCharCode(10))) {
    const m = /^(.+?)\s+DENY\s+(?:IN\s+)?([0-9a-fA-F:.]+)(?:\s+#\s*(.*))?$/.exec(raw.trim());
    if (!m) continue;
    const ip = m[2];
    if (!net.isIP(ip)) continue;
    if (!ufwMap.has(ip)) ufwMap.set(ip, { ip, comment: (m[3] || '').trim() });
  }
  const jails = [];
  const f2bSet = new Set();
  let fail2banActive = false;
  let fail2banTotalBanned = 0;
  try {
    const st = await run('fail2ban-client', ['status'], { timeout: 6000 });
    const stOut = String(st.out || '');
    const mList = /Jail list:\s*(.*)/.exec(stOut);
    if (!st.err && mList) {
      fail2banActive = true;
      const jailNames = mList[1].split(',').map((s) => s.trim()).filter(Boolean);
      for (const jName of jailNames) {
        const jr = await run('fail2ban-client', ['status', jName], { timeout: 5000 });
        const jtxt = String(jr.out || '');
        const parseNum = (re) => { const m = re.exec(jtxt); return m ? (Number(m[1]) || 0) : 0; };
        const currentlyFailed = parseNum(/Currently failed:\s*(\d+)/);
        const totalFailed = parseNum(/Total failed:\s*(\d+)/);
        const currentlyBanned = parseNum(/Currently banned:\s*(\d+)/);
        const totalBanned = parseNum(/Total banned:\s*(\d+)/);
        const mBan = /Banned IP list:\s*(.*)/.exec(jtxt);
        const bannedIps = mBan ? mBan[1].trim().split(/\s+/).filter((ip) => net.isIP(ip)) : [];
        for (const ip of bannedIps) f2bSet.add(ip);
        fail2banTotalBanned += totalBanned;
        jails.push({ name: jName, label: FAIL2BAN_JAIL_LABELS[jName] || jName, currentlyFailed, totalFailed, currentlyBanned, totalBanned, bannedIps });
      }
    }
  } catch {}
  const ufw = [...ufwMap.values()].sort((a, b) => a.ip.localeCompare(b.ip));
  const f2b = [...f2bSet];
  return { ts: Date.now(), ufw, fail2ban: f2b, fail2banActive, fail2banCurrentBanned: f2b.length, fail2banTotalBanned, jails, fail2banJailLabels: FAIL2BAN_JAIL_LABELS, total: ufw.length + f2b.length };
}
async function addBlockIp(body) {
  const ip = String((body && body.ip) || '').trim();
  if (!net.isIP(ip)) throw new Error('IP 地址不合法');
  if (/^(127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.)/.test(ip)) throw new Error('不允许拉黑内网/回环地址');
  const cur = await apiBlocklist();
  if (cur.ufw.some((x) => x.ip === ip)) return { ok: true, ip, already: true };
  const r = await run('ufw', ['insert', '1', 'deny', 'from', ip, 'comment', 'mojing-ops-manual'], { timeout: 10000 });
  if (r.err) throw new Error('拉黑失败：' + String(r.errOut || r.err.message || '').slice(0, 160));
  return { ok: true, ip, added: true };
}
async function removeBlockIp(body) {
  const ip = String((body && body.ip) || '').trim();
  if (!net.isIP(ip)) throw new Error('IP 地址不合法');
  const cur = await apiBlocklist();
  const inUfw = cur.ufw.some((x) => x.ip === ip);
  const inF2b = cur.fail2ban.includes(ip);
  const steps = [];
  if (inUfw) {
    const r = await run('ufw', ['--force', 'delete', 'deny', 'from', ip], { timeout: 10000 });
    steps.push({ type: 'ufw', ok: !r.err, detail: r.err ? String(r.errOut || r.err.message || '').slice(0, 160) : '已从 UFW 黑名单移除' });
  }
  if (inF2b) {
    const matchingJails = (Array.isArray(cur.jails) ? cur.jails.filter((j) => Array.isArray(j.bannedIps) && j.bannedIps.includes(ip)).map((j) => j.name) : []); const targetJails = matchingJails.length ? matchingJails : ['sshd']; let lastR = { err: null, errOut: '' }; for (const jn of targetJails) { lastR = await run('fail2ban-client', ['set', jn, 'unbanip', ip], { timeout: 8000 }); } const r = lastR;
    steps.push({ type: 'fail2ban', ok: !r.err, detail: r.err ? String(r.errOut || r.err.message || '').slice(0, 160) : '已从 Fail2ban 解封' });
  }
  if (!inUfw && !inF2b) throw new Error('黑名单中没有这个 IP');
  return { ok: steps.every((x) => x.ok), ip, steps };
}

// 配置快照（保存模型池/分组前自动留档，可手动快照与回滚）
function configSnapshot(label) {
  ensureOpsDataDir();
  fs.mkdirSync(CONFIG_HISTORY_DIR, { recursive: true, mode: 0o700 });
  const id = `${Date.now()}-${crypto.randomBytes(2).toString('hex')}`;
  const dir = path.join(CONFIG_HISTORY_DIR, id);
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  const files = [];
  for (const t of CONFIG_TRACKED) {
    try {
      const buf = fs.readFileSync(t.path);
      const name = path.basename(t.path);
      fs.writeFileSync(path.join(dir, name), buf, { mode: 0o600 });
      files.push({ id: t.id, name, label: t.label, bytes: buf.length, sha256: crypto.createHash('sha256').update(buf).digest('hex') });
    } catch { /* 文件不存在则跳过 */ }
  }
  const meta = { id, at: new Date().toISOString(), label: String(label || '手动快照').slice(0, 80), files };
  fs.writeFileSync(path.join(dir, 'meta.json'), JSON.stringify(meta, null, 2), { mode: 0o600 });
  // 只保留最近 30 份
  try {
    const ids = fs.readdirSync(CONFIG_HISTORY_DIR).filter((x) => /^\d{13}-[0-9a-f]{4}$/.test(x)).sort().reverse();
    for (const old of ids.slice(30)) fs.rmSync(path.join(CONFIG_HISTORY_DIR, old), { recursive: true, force: true });
  } catch { /* ignore */ }
  return meta;
}
function apiConfigHistory() {
  let ids = [];
  try { ids = fs.readdirSync(CONFIG_HISTORY_DIR).filter((x) => /^\d{13}-[0-9a-f]{4}$/.test(x)).sort().reverse(); } catch { /* none */ }
  const items = [];
  for (const id of ids.slice(0, 30)) {
    try {
      const meta = JSON.parse(fs.readFileSync(path.join(CONFIG_HISTORY_DIR, id, 'meta.json'), 'utf8'));
      items.push({ id, at: meta.at, label: meta.label || '', files: Array.isArray(meta.files) ? meta.files.map((f) => ({ id: f.id, label: f.label, bytes: f.bytes })) : [] });
    } catch { /* skip bad */ }
  }
  return { ts: Date.now(), items, total: items.length };
}
async function restoreConfigSnapshot(body) {
  const id = String((body && body.id) || '').trim();
  if (!/^\d{13}-[0-9a-f]{4}$/.test(id)) throw new Error('快照 ID 不合法');
  const dir = path.join(CONFIG_HISTORY_DIR, id);
  const meta = JSON.parse(await fs.promises.readFile(path.join(dir, 'meta.json'), 'utf8'));
  if (!meta || !Array.isArray(meta.files) || !meta.files.length) throw new Error('快照内容为空');
  const pre = configSnapshot('自动：回滚前快照');
  const restored = [];
  for (const f of meta.files) {
    const tracked = CONFIG_TRACKED.find((t) => t.id === f.id);
    if (!tracked) continue;
    const src = path.join(dir, path.basename(f.name || tracked.id + '.json'));
    const buf = await fs.promises.readFile(src);
    if (f.sha256 && crypto.createHash('sha256').update(buf).digest('hex') !== f.sha256) throw new Error(`快照文件校验失败：${tracked.label}`);
    writeFileAtomic(tracked.path, buf, 0o644);
    restored.push({ id: tracked.id, label: tracked.label, bytes: buf.length });
  }
  return { ok: true, restored, preSnapshot: pre.id };
}

// 存储安全清理（只清 journal/apt/npm 缓存，需显式 confirm）
async function storageClean(body) {
  if (!body || body.confirm !== true) throw new Error('需要确认后才可清理');
  const freeBytes = async () => { try { const st = await fs.promises.statfs('/'); return st.bavail * st.bsize; } catch { return null; } };
  const beforeFree = await freeBytes();
  const steps = [];
  const jr = await run('journalctl', ['--vacuum-time=3d'], { timeout: 20000 });
  steps.push({ id: 'journal', label: '清理 3 天前 journal 日志', ok: !jr.err, detail: String(jr.out || jr.errOut || (jr.err && jr.err.message) || '').trim().split('\n').slice(-1)[0] || '' });
  const ar = await run('apt-get', ['clean'], { timeout: 15000 });
  steps.push({ id: 'apt', label: '清理 APT 缓存', ok: !ar.err, detail: ar.err ? String(ar.errOut || ar.err.message || '').slice(0, 140) : '已清理' });
  const nr = await run('/opt/node22/bin/node', ['/opt/node22/lib/node_modules/npm/bin/npm-cli.js', 'cache', 'clean', '--force'], { timeout: 20000 });
  steps.push({ id: 'npm', label: '清理 npm 缓存', ok: !nr.err, detail: nr.err ? String(nr.errOut || nr.err.message || '').slice(0, 140) : '已清理' });
  const afterFree = await freeBytes();
  return {
    ok: steps.every((x) => x.ok),
    freedBytes: beforeFree != null && afterFree != null ? Math.max(0, afterFree - beforeFree) : 0,
    beforeFreeBytes: beforeFree, afterFreeBytes: afterFree, steps,
  };
}

// 指标趋势采样：每分钟一次，保留 72 小时（1 分钟粒度）
let metricsBusy = false;
function readMetricsFile() {
  try {
    const arr = JSON.parse(fs.readFileSync(METRICS_FILE, 'utf8'));
    return Array.isArray(arr) ? arr : [];
  } catch { return []; }
}
async function sampleMetrics() {
  if (metricsBusy) return;
  metricsBusy = true;
  try {
    const mem = memInfo();
    const memUsedPct = mem.memTotalKb ? Math.round((1 - mem.memAvailableKb / mem.memTotalKb) * 1000) / 10 : null;
    const swapUsedPct = mem.swapTotalKb ? Math.round((1 - mem.swapFreeKb / mem.swapTotalKb) * 1000) / 10 : null;
    let diskUsedPct = null;
    try { const st = await fs.promises.statfs('/'); diskUsedPct = Math.round((1 - (st.bavail * st.bsize) / (st.blocks * st.bsize)) * 1000) / 10; } catch { /* ignore */ }
    const node = await apiDataNode().catch(() => null);
    let apiMs = null;
    const r = await run('curl', ['-sS', '-o', '/dev/null', '-w', '%{http_code} %{time_total}', '--max-time', '5', `http://127.0.0.1:${SITE_PORT}/api/models`], { timeout: 7000 });
    const [code, sec] = String(r.out || '').trim().split(/\s+/);
    if (code && code.startsWith('2') && sec) apiMs = Math.round(Number(sec) * 1000);
    const sample = {
      at: Date.now(), memUsedPct, swapUsedPct, diskUsedPct,
      load1: Number(os.loadavg()[0].toFixed(2)),
      dataNodeMs: node && node.ok ? Number(node.latencyMs) || 0 : null,
      apiMs,
    };
    const arr = readMetricsFile();
    arr.push(sample);
    const cutoff = Date.now() - 72 * 3600 * 1000;
    const pruned = arr.filter((x) => x && Number(x.at) >= cutoff).slice(-4320);
    ensureOpsDataDir();
    writeFileAtomic(METRICS_FILE, JSON.stringify(pruned), 0o600);
  } catch { /* ignore */ } finally { metricsBusy = false; }
}
function apiMetricsHistory(query) {
  const hours = Math.max(1, Math.min(72, Number(query.get('hours') || 24) || 24));
  const all = readMetricsFile();
  const cutoff = Date.now() - hours * 3600 * 1000;
  const items = all.filter((x) => x && Number(x.at) >= cutoff);
  return { ts: Date.now(), hours, items, total: all.length, latest: items.length ? items[items.length - 1] : null };
}

// 告警中心：后台每分钟评估，变化事件落在 alerts.json
let alertRuntime = { updatedAt: null, lastEvalAt: 0, active: [], history: [] };
let alertLoaded = false;
let alertBusy = false;
let alertNetCache = { ts: 0, data: null };
let alertContainerCache = { ts: 0, data: null };
function loadAlertsFile() {
  if (alertLoaded) return;
  alertLoaded = true;
  try {
    const j = JSON.parse(fs.readFileSync(ALERTS_FILE, 'utf8'));
    if (j && typeof j === 'object') {
      alertRuntime = {
        updatedAt: j.updatedAt || null,
        lastEvalAt: Number(j.lastEvalAt) || 0,
        active: Array.isArray(j.active) ? j.active : [],
        history: Array.isArray(j.history) ? j.history : [],
      };
    }
  } catch { /* first run */ }
}
function saveAlertsFile() {
  ensureOpsDataDir();
  try { writeFileAtomic(ALERTS_FILE, JSON.stringify(alertRuntime, null, 2), 0o600); } catch { /* ignore */ }
}
async function collectAlertItems() {
  const now = Date.now();
  const out = [];
  const critical = ['ziwei', 'ziwei-ops', 'shushu-auth', 'shushu-db-tunnel', 'mojing-faka-db-tunnel', 'nginx', 'fail2ban', 'mojing-ddns.timer'];
  const sr = await run('systemctl', ['is-active', ...critical], { timeout: 8000 });
  const stLines = String(sr.out || '').split('\n').map((x) => x.trim());
  critical.forEach((svc, i) => { if (stLines[i] && stLines[i] !== 'active') out.push({ id: 'service:' + svc, level: 'bad', title: '服务未运行：' + svc, detail: 'systemd 状态：' + stLines[i] }); });
  const mem = memInfo();
  if (mem.memTotalKb) {
    const pct = Math.round((1 - mem.memAvailableKb / mem.memTotalKb) * 100);
    if (pct >= 92) out.push({ id: 'memory', level: 'bad', title: '内存水位过高', detail: `已用 ${pct}%` });
    else if (pct >= 85) out.push({ id: 'memory', level: 'warn', title: '内存水位偏高', detail: `已用 ${pct}%` });
  }
  if (mem.swapTotalKb) {
    const pct = Math.round((1 - mem.swapFreeKb / mem.swapTotalKb) * 100);
    if (pct >= 90) out.push({ id: 'swap', level: 'warn', title: 'Swap 使用率偏高', detail: `已用 ${pct}%` });
  }
  try {
    const st = await fs.promises.statfs('/');
    const pct = Math.round((1 - (st.bavail * st.bsize) / (st.blocks * st.bsize)) * 100);
    if (pct >= 92) out.push({ id: 'disk', level: 'bad', title: '磁盘空间紧张', detail: `已用 ${pct}%` });
    else if (pct >= 85) out.push({ id: 'disk', level: 'warn', title: '磁盘使用率偏高', detail: `已用 ${pct}%` });
  } catch { /* ignore */ }
  const node = await apiDataNode().catch(() => null);
  if (!node || !node.ok) out.push({ id: 'datanode', level: 'bad', title: '数据节点不可达', detail: (node && node.error) || '私网 10.0.0.20 状态异常' });
  const cdn = await apiCdn().catch(() => null);
  if (!cdn || !cdn.ok) out.push({ id: 'cdn', level: 'bad', title: 'CDN 边缘节点异常', detail: (cdn && cdn.error) || 'cdn.shushu.cyou 探测失败' });
  else if (cdn.cert && Number(cdn.cert.daysLeft) <= 14) out.push({ id: 'cdn-tls', level: Number(cdn.cert.daysLeft) <= 7 ? 'bad' : 'warn', title: 'CDN 证书临近到期', detail: `剩余 ${cdn.cert.daysLeft} 天` });
  else if (cdn.hitCount < cdn.packageTotal) out.push({ id: 'cdn-cache', level: 'warn', title: 'CDN 缓存未全部命中', detail: `${cdn.hitCount}/${cdn.packageTotal} HIT` });
  if (!alertNetCache.data || now - alertNetCache.ts > 300000) {
    alertNetCache = { ts: now, data: await apiNetInfo().catch(() => null) };
  }
  const net = alertNetCache.data;
  if (net && net.cert) {
    const days = Number(net.cert.daysLeft);
    if (days <= 7) out.push({ id: 'tls', level: 'bad', title: 'HTTPS 证书即将到期', detail: `剩余 ${days} 天` });
    else if (days <= 14) out.push({ id: 'tls', level: 'warn', title: 'HTTPS 证书临近到期', detail: `剩余 ${days} 天` });
  }
  if (net && Array.isArray(net.unexpectedPublic) && net.unexpectedPublic.length) {
    out.push({ id: 'ports', level: 'warn', title: '发现基线外公网端口', detail: [...new Set(net.unexpectedPublic.map((x) => String(x.port)))].join('、') });
  }
  try {
    const st = JSON.parse(await fs.promises.readFile('/var/lib/mojing-ddns/state.json', 'utf8'));
    const bad = [...(st.failed || []), ...(st.missing || [])];
    if (bad.length) out.push({ id: 'ddns', level: 'bad', title: 'DDNS 记录同步异常', detail: bad.slice(0, 6).join('、') });
    else if (st.updatedAt) {
      const iso = String(st.updatedAt).replace(/^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2}:\d{2})([+-]\d{2})(\d{2})$/, '$1T$2$3:$4');
      const ageMin = Math.round((now - new Date(iso).getTime()) / 60000);
      if (Number.isFinite(ageMin) && ageMin > 20) out.push({ id: 'ddns', level: 'warn', title: 'DDNS 超过 20 分钟未更新', detail: `${ageMin} 分钟前` });
    }
  } catch { out.push({ id: 'ddns', level: 'warn', title: 'DDNS 状态不可读', detail: '状态文件缺失或格式异常' }); }
  if (!alertContainerCache.data || now - alertContainerCache.ts > 120000) {
    alertContainerCache = { ts: now, data: await apiContainers().catch(() => null) };
  }
  const cont = alertContainerCache.data;
  if (cont && Array.isArray(cont.items)) {
    for (const c of cont.items) {
      if (/^faka-/.test(c.name) && c.status !== 'running') out.push({ id: 'container:' + c.name, level: 'bad', title: '容器未运行：' + c.name, detail: '状态 ' + c.status });
      else if (/^faka-/.test(c.name) && c.restarts > 5) out.push({ id: 'container-restart:' + c.name, level: 'warn', title: '容器反复重启：' + c.name, detail: `累计重启 ${c.restarts} 次` });
    }
  }
  try {
    const names = await fs.promises.readdir('/opt/ziwei');
    let newest = 0;
    for (const n of names) {
      if (!/^backup/i.test(n)) continue;
      const s = await fs.promises.stat(path.join('/opt/ziwei', n)).catch(() => null);
      if (s && s.mtimeMs > newest) newest = s.mtimeMs;
    }
    if (newest) {
      const ageDay = Math.floor((now - newest) / 86400000);
      if (ageDay > 20) out.push({ id: 'backup', level: 'bad', title: '最近备份过旧', detail: `${ageDay} 天前` });
      else if (ageDay > 10) out.push({ id: 'backup', level: 'warn', title: '最近备份偏旧', detail: `${ageDay} 天前` });
    } else {
      out.push({ id: 'backup', level: 'warn', title: '未发现备份点', detail: '/opt/ziwei 下无 backup* 文件或目录' });
    }
  } catch { /* ignore */ }
  return out;
}
async function evaluateAlerts() {
  loadAlertsFile();
  if (alertBusy) return alertRuntime;
  alertBusy = true;
  try {
    const now = Date.now();
    const prev = new Map((alertRuntime.active || []).map((a) => [a.id, a]));
    const found = await collectAlertItems();
    const active = found.map((a) => {
      const old = prev.get(a.id);
      return { ...a, since: old ? old.since : new Date(now).toISOString(), lastSeen: new Date(now).toISOString() };
    });
    const history = [...(alertRuntime.history || [])];
    for (const a of active) {
      const old = prev.get(a.id);
      if (!old || old.level !== a.level || old.detail !== a.detail) history.push({ at: new Date(now).toISOString(), type: 'open', id: a.id, level: a.level, title: a.title, detail: a.detail });
    }
    const activeIds = new Set(active.map((a) => a.id));
    for (const old of prev.values()) {
      if (!activeIds.has(old.id)) history.push({ at: new Date(now).toISOString(), type: 'resolved', id: old.id, level: 'ok', title: old.title, detail: '已恢复' });
    }
    alertRuntime = { updatedAt: new Date(now).toISOString(), lastEvalAt: now, active, history: history.slice(-120) };
    saveAlertsFile();
    return alertRuntime;
  } finally { alertBusy = false; }
}
async function apiAlerts(force) {
  loadAlertsFile();
  if (force) alertNetCache = { ts: 0, data: null };
  if (force || !alertRuntime.lastEvalAt || Date.now() - alertRuntime.lastEvalAt > 25000) return await evaluateAlerts();
  return alertRuntime;
}

// 一键诊断报告（JSON）：聚合核心只读状态，敏感字段不进入报告
async function apiDiagReport() {
  const settle = async (fn) => { try { return await fn(); } catch (e) { return { error: String((e && e.message) || e).slice(0, 200) }; } };
  const [overview, publicCheck, release, resReleases, materials, timers, backups, netInfo, audit, dataNode, cdn, security, storage, domain, containers, blocklist, alerts] = await Promise.all([
    settle(() => apiOverviewC()),
    settle(() => apiPublicCheckC()),
    settle(() => apiReleaseC()),
    settle(() => apiResReleases()),
    settle(() => apiMaterialsC()),
    settle(() => apiTimersC()),
    settle(() => apiBackupsC()),
    settle(() => apiNetInfoC()),
    settle(() => apiAudit(50)),
    settle(() => apiDataNode()),
    settle(() => apiCdn()),
    settle(() => collectSecurityC()),
    settle(() => apiStorageC()),
    settle(() => apiDomainC()),
    settle(() => apiContainersC()),
    settle(() => apiBlocklistC()),
    settle(() => apiAlerts(false)),
  ]);
  return {
    schema: 'mojing-ops-diag/5',
    generatedAt: new Date().toISOString(),
    opsVersion: (() => { try { return JSON.parse(fs.readFileSync(path.join(__dirname, 'ops-version.json'), 'utf8')); } catch { return null; } })(),
    overview, publicCheck, release, resReleases, materials, timers, backups, netInfo, audit, dataNode, cdn, security, storage, domain, containers, blocklist, alerts,
  };
}

// ── HTTP 服务 ─────────────────────────────────────────────
const server = http.createServer(async (req, res) => {
  const u = new URL(req.url, 'http://x');
  const p = u.pathname;

  if (p === '/' || p === '/dashboard.html' || p === '/index.html') {
    // 网页前端已下线，仅保留 /api/* 供纯原生客户端使用
    res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store', ...SECURITY_HEADERS });
    res.end('not found');
    return;
  }

  // 运维 App 更新清单：放在 /ops/ops-version.json，不经过主站
  if (p === '/ops-version.json') {
    try {
      const manifest = fs.readFileSync(path.join(__dirname, 'ops-version.json'), 'utf8');
      res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...SECURITY_HEADERS });
      res.end(manifest);
    } catch {
      res.writeHead(404, { 'Content-Type': 'application/json; charset=utf-8' });
      res.end('{"error":"manifest missing"}');
    }
    return;
  }

  if (!p.startsWith('/api/')) {
    res.writeHead(404, { 'Content-Type': 'text/plain' });
    res.end('not found');
    return;
  }

  // 登录 / 登出 / 当前会话：不要求已登录
  if (p === '/api/login' && req.method === 'POST') {
    const body = await readJsonBody(req);
    const ip = requestIp(req) || 'x';
    const pin = String((body && body.pin) || '').trim();
    // 手机键盘常把 A 打成 a；PIN 大小写不敏感，避免正确 PIN 被误判。
    const pinOk = !!PANEL_PIN && pin.length > 0 && (safeEqual(pin, PANEL_PIN) || safeEqual(pin.toLowerCase(), PANEL_PIN.toLowerCase()));
    if (!body || !pinOk) return loginFail(res, ip);
    const token = signSession(PANEL_USER);
    res.setHeader('Set-Cookie', `${COOKIE_NAME}=${encodeURIComponent(token)}; ${cookieAttrs(req, SESSION_TTL_SEC)}`);
    return json(res, 200, { ok: true, user: PANEL_USER, expiresIn: SESSION_TTL_SEC });
  }
  if (p === '/api/logout' && req.method === 'POST') {
    res.setHeader('Set-Cookie', `${COOKIE_NAME}=; ${cookieAttrs(req, 0)}`);
    return json(res, 200, { ok: true });
  }
  if (p === '/api/me') {
    const session = currentSession(req);
    if (!session) return json(res, 401, { error: 'login required' });
    return json(res, 200, { user: session.u, expiresAt: session.exp });
  }

  if (!authOk(req, res)) return;

  // 操作审计：所有已登录的写操作（POST/PATCH/PUT/DELETE）自动落盘，只记方法/路径/状态/时间/IP，不记请求体。
  if (!['GET', 'HEAD', 'OPTIONS'].includes(String(req.method || 'GET').toUpperCase())) {
    res.on('finish', () => {
      try {
        appendAudit({
          at: new Date().toISOString(),
          method: String(req.method || '').toUpperCase(),
          path: p,
          status: res.statusCode,
          ip: requestIp(req),
        });
      } catch { /* 审计失败不影响业务 */ }
    });
  }

  // 只读接口禁止非 GET 方法，避免语义混乱与误用。
  const READONLY_PATHS = new Set([
    '/api/overview', '/api/baota', '/api/public-check', '/api/runtime-health', '/api/release',
    '/api/timers', '/api/backups', '/api/net-info', '/api/audit', '/api/diag-report', '/api/res-releases', '/api/release/check',
    '/api/log-stats', '/api/apis', '/api/balances', '/api/data-node',
    '/api/materials', '/api/web-info', '/api/cdn', '/api/request-logs', '/api/v4-info', '/api/logs', '/api/logs/download',
    '/api/points-orders', '/api/faka/coupons', '/api/faka/commodities', '/api/admin/stats', '/api/admin/users', '/api/model-pool', '/api/model-groups',
    '/api/security', '/api/domain', '/api/storage', '/api/health', '/api/containers',
    '/api/alerts', '/api/metrics-history', '/api/blocklist', '/api/config-history', '/api/ai-runtime', '/api/cloud-security', '/api/auth-policy', '/api/ops-remote-config', '/api/ops-panel-copy', '/api/app-remote-config', '/api/mojing-status',
  ]);
  if (READONLY_PATHS.has(p) && !['GET', 'HEAD'].includes(String(req.method || '').toUpperCase())) {
    return json(res, 405, { error: 'method not allowed' });
  }

  try {
    if (p === '/api/overview') return json(res, 200, await apiOverviewC());
    if (p === '/api/baota') return json(res, 200, await apiBaotaC());
    if (p === '/api/public-check') {
      // 墨荆补丁：?refresh=1 绕过 120 秒缓存，运维 App「立即探测」实时重探
      const refresh = u.searchParams.get('refresh') === '1';
      return json(res, 200, refresh ? await apiPublicCheck() : await apiPublicCheckC());
    }
    if (p === '/api/runtime-health') return json(res, 200, await apiRuntimeHealth());
    if (p === '/api/runtime-health/clear' && req.method === 'POST') return json(res, 200, await apiRuntimeClear(u.searchParams.get('scope') || 'models'));
    if (p === '/api/ai-runtime') return json(res, 200, await aiRuntimeMonitor.read(u.searchParams.get('refresh') === '1'));
    if (p === '/api/ai-runtime/clear-rate' && req.method === 'POST') return json(res, 200, await aiRuntimeMonitor.clearRateLimit());
    if (p === '/api/release') return json(res, 200, await apiReleaseC());
    if (p === '/api/release/check') return json(res, 200, await apiReleaseCheckC());
    if (p === '/api/timers') return json(res, 200, await apiTimersC());
    if (p === '/api/backups') return json(res, 200, await apiBackupsC());
    if (p === '/api/net-info') return json(res, 200, await apiNetInfoC());
    if (p === '/api/security') return json(res, 200, await collectSecurityC());
    if (p === '/api/cloud-security') return json(res, 200, await cloudSecurityMonitor.read(u.searchParams.get('refresh') === '1'));
    if (p === '/api/domain') return json(res, 200, await apiDomainC());
    if (p === '/api/storage') return json(res, 200, await apiStorageC());
    if (p === '/api/health') return json(res, 200, await apiHealthC());
    if (p === '/api/containers') return json(res, 200, await apiContainersC());
    if (p === '/api/alerts') return json(res, 200, await apiAlerts(u.searchParams.get('refresh') === '1'));
    if (p === '/api/metrics-history') return json(res, 200, apiMetricsHistory(u.searchParams));
    if (p === '/api/blocklist') return json(res, 200, await apiBlocklist());
    if (p === '/api/config-history') return json(res, 200, apiConfigHistory());
    if (p === '/api/audit') return json(res, 200, await apiAudit(Number(u.searchParams.get('limit')) || 120));
    if (p === '/api/diag-report') return json(res, 200, await apiDiagReport());
    if (p === '/api/res-releases') return json(res, 200, await apiResReleases());
    if (p === '/api/res-releases/verify' && req.method === 'POST') {
      const body = await readJsonBody(req, 16 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await apiResVerify(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/res-releases/plan' && req.method === 'POST') {
      const body = await readJsonBody(req, 16 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await apiResPlan(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/res-releases/execute' && req.method === 'POST') {
      const body = await readJsonBody(req, 16 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await apiResExecute(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/log-stats') return json(res, 200, await apiLogStatsC());

    // 二级入口：所有 API 清单 + 探测全部
    if (p === '/api/apis') return json(res, 200, { apis: apiList(), ...dynamicLabelMeta() });
    // 模型池编辑：读取（不含 key）与保存（写 env + pool 文件并重启站点）
    if (p === '/api/model-groups' && req.method === 'GET') return json(res, 200, await publicModelGroupsC());
    if (p === '/api/model-groups/save' && req.method === 'POST') {
      const body = await readJsonBody(req, 256 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, saveModelGroups(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 300) }); }
    }
    if (p === '/api/model-groups/user' && req.method === 'POST') {
      const body = await readJsonBody(req, 16 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await setUserModelGroups(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 300) }); }
    }
    if (p === '/api/model-groups/users/batch' && req.method === 'POST') {
      const body = await readJsonBody(req, 64 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await batchSetUserModelGroups(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 300) }); }
    }
    if (p === '/api/ops-remote-config' && req.method === 'GET') return json(res, 200, apiOpsRemoteConfig());
    if (p === '/api/ops-panel-copy' && req.method === 'GET') return json(res, 200, { ok: true, panelCopy: loadOpsPanelCopy() });
    if (p === '/api/ops-panel-copy/save' && req.method === 'POST') {
      const body = await readJsonBody(req, 256 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, saveOpsPanelCopy(body)); }
      catch (e) { return json(res, 400, { ok: false, error: String((e && e.message) || e).slice(0, 240) }); }
    }
    if (p === '/api/app-remote-config' && req.method === 'GET') {
      try { return json(res, 200, getOpsV132Remote().readAppRemoteConfig()); }
      catch (e) { return json(res, 500, { ok: false, error: String((e && e.message) || e).slice(0, 240) }); }
    }
    if (p === '/api/app-remote-config/save' && req.method === 'POST') {
      const body = await readJsonBody(req, 256 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, getOpsV132Remote().saveAppRemoteConfig(body)); }
      catch (e) { return json(res, 400, { ok: false, error: String((e && e.message) || e).slice(0, 240) }); }
    }
    if (p === '/api/mojing-status' && req.method === 'GET') {
      try { return json(res, 200, await getOpsV132Remote().getMojingStatus(u.searchParams.get('refresh') === '1')); }
      catch (e) { return json(res, 500, { ok: false, error: String((e && e.message) || e).slice(0, 240) }); }
    }
    if (p === '/api/model-pool' && req.method === 'GET') return json(res, 200, publicModelPool());
    if (p === '/api/model-pool/scores' && req.method === 'POST') {
      const body = await readJsonBody(req, 64 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, saveModelScores(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 300) }); }
    }
    if (p === '/api/model-pool/probe' && req.method === 'POST') {
      const body = await readJsonBody(req, 16 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try {
        return json(res, 200, await probeModelPool(body));
      } catch (e) {
        return json(res, 400, {
          ok: false,
          status: 400,
          latencyMs: 0,
          model: String((body && body.model) || ''),
          provider: String((body && body.provider) || ''),
          message: String((e && e.message) || e).slice(0, 200),
          checkedAt: new Date().toISOString(),
        });
      }
    }
    if (p === '/api/port-baseline' && req.method === 'POST') {
      const body = await readJsonBody(req, 16 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, { ok: true, ...savePortBaseline(body.ports) }); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/blocklist/add' && req.method === 'POST') {
      const body = await readJsonBody(req, 8 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await addBlockIp(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/blocklist/remove' && req.method === 'POST') {
      const body = await readJsonBody(req, 8 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await removeBlockIp(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/storage/clean' && req.method === 'POST') {
      const body = await readJsonBody(req, 8 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await storageClean(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/config-history/snapshot' && req.method === 'POST') {
      const body = await readJsonBody(req, 8 * 1024);
      try { return json(res, 200, { ok: true, snapshot: configSnapshot((body && body.label) || '手动快照') }); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/config-history/restore' && req.method === 'POST') {
      const body = await readJsonBody(req, 8 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try { return json(res, 200, await restoreConfigSnapshot(body)); }
      catch (e) { return json(res, 400, { error: String((e && e.message) || e).slice(0, 200) }); }
    }
    if (p === '/api/model-pool/save' && req.method === 'POST') {
      const body = await readJsonBody(req, 512 * 1024);
      if (!body) return json(res, 413, { error: '请求体无效或过大' });
      try {
        return json(res, 200, await saveModelPool(body));
      } catch (e) {
        return json(res, 400, { error: String((e && e.message) || e).slice(0, 300) });
      }
    }
    // 三级入口：各 API 余额
    if (p === '/api/balances') return json(res, 200, await apiBalancesC());
    if (p === '/api/data-node') return json(res, 200, await apiDataNode(u.searchParams.get('refresh') === '1'));
    if (p === '/api/materials') return json(res, 200, await apiMaterialsC());
    if (p === '/api/web-info') return json(res, 200, await apiWebInfoC());
    if (p === '/api/cdn') return json(res, 200, await apiCdn(u.searchParams.get('refresh') === '1'));
    if (p === '/api/auth-policy') return json(res, 200, await authPolicyMonitor.read());
    if (p === '/api/request-logs') {
      const rlKey = 'request-logs:' + String(u.search || '').slice(0, 120);
      if (RO_CACHE.size > 200 && !RO_CACHE.has(rlKey)) RO_CACHE.delete(RO_CACHE.keys().next().value);
      return json(res, 200, { ...(await roCached(rlKey, 60000, () => apiRequestLogs(u.searchParams))), ...dynamicLabelMeta() });
    }
    if (p === '/api/v4-info') return json(res, 200, await apiV4Info());
    if (p === '/api/logs') return json(res, 200, await apiLogs(u.searchParams));
    if (p === '/api/logs/download') return downloadLogs(res, u.searchParams);
    if (p === '/api/restart' && req.method === 'POST') {
      let body = '';
      for await (const chunk of req) body += chunk;
      if (body.length > 2000) return json(res, 413, { error: 'body too large' });
      let parsed = {};
      try { parsed = JSON.parse(body || '{}'); } catch { return json(res, 400, { error: 'bad json' }); }
      return json(res, 200, await apiRestart(parsed));
    }

    // ── 发卡支付记录：全部订单、单据详情、自动到账、异常扣分 ──
    if (p === '/api/points-orders' && req.method === 'GET') {
      try {
        return json(res, 200, { items: await fakaPoints.listPayments({
          q: u.searchParams.get('q') || '',
          status: u.searchParams.get('status') || 'all',
          limit: u.searchParams.get('limit') || 200,
        }) });
      } catch (e) {
        return json(res, 500, { error: e.message || '读取支付记录失败' });
      }
    }
    if (p === '/api/faka/commodities' && req.method === 'GET') {
      try {
        return json(res, 200, { items: await fakaPoints.listCommodities() });
      } catch (e) {
        return json(res, 500, { error: e.message || '读取商品失败' });
      }
    }
    if (p === '/api/faka/commodities/status' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      try {
        return json(res, 200, await fakaPoints.setCommodityStatus(body.id, body.status));
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '更新商品状态失败' });
      }
    }
    if (p === '/api/points-orders/auto' && req.method === 'POST') {
      try {
        const actor = (currentSession(req) || {}).u || 'ops';
        return json(res, 200, await fakaPoints.autoIssue({ limit: 50, actor }));
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '自动补发失败' });
      }
    }
    if (p === '/api/points-orders/deduct' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body || !body.tradeNo) return json(res, 400, { error: '缺少订单号' });
      try {
        const actor = (currentSession(req) || {}).u || 'ops';
        return json(res, 200, await fakaPoints.deduct(String(body.tradeNo), body.points, body.reason, actor));
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '扣分失败' });
      }
    }
    if (p === '/api/points-orders/approve' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body || !body.tradeNo) return json(res, 400, { error: '缺少订单号' });
      try {
        const actor = (currentSession(req) || {}).u || 'ops';
        return json(res, 200, await fakaPoints.approve(String(body.tradeNo), actor));
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '审核失败' });
      }
    }

    if (p === '/api/points-orders/revoke' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body || !body.tradeNo) return json(res, 400, { error: '缺少订单号' });
      try {
        const actor = (currentSession(req) || {}).u || 'ops';
        return json(res, 200, await fakaPoints.revoke(String(body.tradeNo), body.reason, actor));
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '没收权益失败' });
      }
    }
    if (p === '/api/points-orders/reject' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body || !body.tradeNo) return json(res, 400, { error: '缺少订单号' });
      try {
        const actor = (currentSession(req) || {}).u || 'ops';
        return json(res, 200, await fakaPoints.reject(String(body.tradeNo), body.reason, actor));
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '拒绝失败' });
      }
    }

    // ── 发卡优惠券：列表 / 生成 / 锁定 / 解锁 / 删除 ──
    if (p === '/api/faka/coupons' && req.method === 'GET') {
      try {
        return json(res, 200, await fakaCoupons.list({
          q: u.searchParams.get('q'),
          status: u.searchParams.get('status'),
          limit: u.searchParams.get('limit'),
        }));
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '读取优惠券失败' });
      }
    }
    if (p === '/api/faka/coupons/create' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      try {
        const actor = (currentSession(req) || {}).u || 'ops';
        return json(res, 200, await fakaCoupons.create(body, actor));
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '生成优惠券失败' });
      }
    }
    if (p === '/api/faka/coupons/lock' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      try { return json(res, 200, await fakaCoupons.lock(body)); }
      catch (e) { return json(res, e.status || 500, { error: e.message || '锁定失败' }); }
    }
    if (p === '/api/faka/coupons/unlock' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      try { return json(res, 200, await fakaCoupons.unlock(body)); }
      catch (e) { return json(res, e.status || 500, { error: e.message || '解锁失败' }); }
    }
    if (p === '/api/faka/coupons/delete' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      try { return json(res, 200, await fakaCoupons.remove(body)); }
      catch (e) { return json(res, e.status || 500, { error: e.message || '删除失败' }); }
    }
    if (p === '/api/faka/coupons/commodity' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      try { return json(res, 200, await fakaCoupons.setCommodityCoupon(body)); }
      catch (e) { return json(res, e.status || 500, { error: e.message || '设置商品优惠券开关失败' }); }
    }

    // ── 运维本地昵称：只存本面板，不触碰认证服务 ──
    if (p === '/api/aliases' && req.method === 'GET') {
      return json(res, 200, { items: readAliases() });
    }
    if (p === '/api/aliases' && req.method === 'POST') {
      const body = await readJsonBody(req);
      const userId = Number(body && body.userId);
      if (!Number.isInteger(userId) || userId <= 0) return json(res, 400, { error: 'bad userId' });
      const alias = cleanAlias(body && body.alias);
      const map = readAliases();
      if (!alias) {
        delete map[String(userId)];
      } else {
        map[String(userId)] = { alias, updatedAt: new Date().toISOString() };
      }
      writeAliases(map);
      return json(res, 200, { ok: true, userId, alias });
    }

    // ── 运营后台：用户数据 / 积分调整 / 兑换码 ──
    if (p === '/api/admin/stats' && req.method === 'GET') {
      const r = await proxyAdmin('/admin/stats'); return json(res, r.status, r.data);
    }
    if (p === '/api/admin/users' && req.method === 'GET') {
      const q = new URLSearchParams();
      for (const key of ['limit', 'offset', 'q']) if (u.searchParams.get(key)) q.set(key, u.searchParams.get(key));
      const r = await proxyAdmin(`/admin/users?${q.toString()}`); return json(res, r.status, r.data);
    }
    const pointsMatch = /^\/api\/admin\/users\/(\d+)\/points$/.exec(p);
    if (pointsMatch && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const r = await proxyAdmin(`/admin/users/${pointsMatch[1]}/points`, 'POST', body);
      return json(res, r.status, r.data);
    }
    const userMembershipMatch = /^\/api\/admin\/users\/(\d+)\/membership$/.exec(p);
    if (userMembershipMatch && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const r = await proxyAdmin(`/admin/users/${userMembershipMatch[1]}/membership`, 'POST', body);
      return json(res, r.status, r.data);
    }
    const userMatch = /^\/api\/admin\/users\/(\d+)$/.exec(p);
    if (userMatch && req.method === 'GET') {
      const r = await proxyAdmin(`/admin/users/${userMatch[1]}`); return json(res, r.status, r.data);
    }
    if (userMatch && req.method === 'DELETE') {
      const r = await proxyAdmin(`/admin/users/${userMatch[1]}`, 'DELETE'); return json(res, r.status, r.data);
    }
    const userStatusMatch = /^\/api\/admin\/users\/(\d+)\/status$/.exec(p);
    if (userStatusMatch && req.method === 'PATCH') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const r = await proxyAdmin(`/admin/users/${userStatusMatch[1]}/status`, 'PATCH', body);
      return json(res, r.status, r.data);
    }
    const userVerifyMailMatch = /^\/api\/admin\/users\/(\d+)\/verify-email$/.exec(p);
    if (userVerifyMailMatch && req.method === 'POST') {
      const r = await proxyAdmin(`/admin/users/${userVerifyMailMatch[1]}/verify-email`, 'POST', {});
      return json(res, r.status, r.data);
    }
    const userApproveMatch = /^\/api\/admin\/users\/(\d+)\/approve$/.exec(p);
    if (userApproveMatch && req.method === 'POST') {
      const r = await proxyAdmin(`/admin/users/${userApproveMatch[1]}/approve`, 'POST', {});
      return json(res, r.status, r.data);
    }
    const userRejectMatch = /^\/api\/admin\/users\/(\d+)\/reject$/.exec(p);
    if (userRejectMatch && req.method === 'POST') {
      const r = await proxyAdmin(`/admin/users/${userRejectMatch[1]}/reject`, 'POST', {});
      return json(res, r.status, r.data);
    }
    const userBanMatch = /^\/api\/admin\/users\/(\d+)\/ban$/.exec(p);
    if (userBanMatch && req.method === 'POST') {
      const body = await readJsonBody(req);
      const r = await proxyAdmin(`/admin/users/${userBanMatch[1]}/ban`, 'POST', body || {});
      return json(res, r.status, r.data);
    }
    const userUnbanMatch = /^\/api\/admin\/users\/(\d+)\/unban$/.exec(p);
    if (userUnbanMatch && req.method === 'POST') {
      const r = await proxyAdmin(`/admin/users/${userUnbanMatch[1]}/unban`, 'POST', {});
      return json(res, r.status, r.data);
    }
    const userPasswordMatch = /^\/api\/admin\/users\/(\d+)\/password$/.exec(p);
    if (userPasswordMatch && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const r = await proxyAdmin(`/admin/users/${userPasswordMatch[1]}/password`, 'POST', body);
      return json(res, r.status, r.data);
    }
    if (p === '/api/admin/settings/rewards' && req.method === 'GET') {
      const r = await proxyAdmin('/admin/settings/rewards');
      return json(res, r.status, r.status >= 200 && r.status < 300 ? decorateRewards(r.data) : r.data);
    }
    if (p === '/api/admin/settings/rewards' && req.method === 'PATCH') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const payload = { ...body };
      if (Object.prototype.hasOwnProperty.call(body, 'musicSearchCost')) {
        const n = Number(body.musicSearchCost);
        if (!Number.isFinite(n) || n < 0) return json(res, 400, { error: 'musicSearchCost 需为非负数字' });
        payload.musicSearchCost = n;
      }
      const r = await proxyAdmin('/admin/settings/rewards', 'PATCH', payload);
      return json(res, r.status, r.status >= 200 && r.status < 300 ? decorateRewards(r.data) : r.data);
    }
    if (p === '/api/admin/redemption-codes' && req.method === 'GET') {
      const q = new URLSearchParams();
      for (const key of ['limit', 'offset', 'active']) if (u.searchParams.get(key)) q.set(key, u.searchParams.get(key));
      const r = await proxyAdmin(`/admin/redemption-codes?${q.toString()}`); return json(res, r.status, r.data);
    }
    if (p === '/api/admin/redemption-codes' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const r = await proxyAdmin('/admin/redemption-codes', 'POST', body);
      return json(res, r.status, r.data);
    }
    const codeMatch = /^\/api\/admin\/redemption-codes\/(\d+)$/.exec(p);
    if (codeMatch && req.method === 'PATCH') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const r = await proxyAdmin(`/admin/redemption-codes/${codeMatch[1]}`, 'PATCH', body);
      return json(res, r.status, r.data);
    }
    if (codeMatch && req.method === 'DELETE') {
      const r = await proxyAdmin(`/admin/redemption-codes/${codeMatch[1]}`, 'DELETE');
      return json(res, r.status, r.data);
    }

    // v1.1.0 扩展运维接口（发码发券 / 系统详情 / 公告 / 备份 / 全量测速）
    if (!global.__opsV110Ext) {
      global.__opsV110Ext = createOpsV110Ext({
        dataDir: path.join(__dirname, 'data'),
        run,
        proxyAdmin,
        fakaCoupons,
        apiDataNode,
        apiModelProbe: (b) => probeModelPool(b),
        publicModelPool,
        apiList,
        json,
        readJsonBody,
        currentSession,
      });
    }
    if (!global.__opsV111Cluster) {
      global.__opsV111Cluster = createOpsV111Cluster({ run, json, apiDataNode });
    }
    const v111Handled = await global.__opsV111Cluster.handle(req, res, p, u);
    if (v111Handled !== null) return;
    const v110Handled = await global.__opsV110Ext.handle(req, res, p, u);
    if (v110Handled !== null) return;

    json(res, 404, { error: 'unknown api' });
  } catch (e) {
    json(res, 500, { error: String((e && e.message) || e).slice(0, 200) });
  }
});

server.listen(PORT, HOST, () => {
  console.log(`[ziwei-ops] listening on ${HOST}:${PORT} (intranet web only)`);
  // 2026-12-20 启动后台预热：顺序跑一遍重接口填充只读缓存，避免刚重启后首次打开面板长时间卡住。
  setTimeout(async () => {
    const warm = [apiOverviewC, apiContainersC, apiDataNode, apiAlerts, apiTimersC, apiReleaseC, apiResReleases,
      apiNetInfoC, collectSecurityC, apiDomainC, apiBlocklistC, apiBalancesC, apiPublicCheckC, apiWebInfoC,
      apiMaterialsC, apiLogStatsC, apiBackupsC, apiHealthC, apiStorageC, apiReleaseCheckC, publicModelGroupsC, () => apiCdn(false)];
    for (const fn of warm) {
      try { await fn(); } catch { /* 预热失败不影响服务 */ }
      await new Promise((r) => setTimeout(r, 150));
    }
    console.log('[ziwei-ops] read-only cache prewarmed');
  }, 2500);
});

// v2.0.5 后台采样：告警评估 + 资源趋势（每分钟一次；首轮延后 3 秒避免启动抖动）
setTimeout(() => { evaluateAlerts().catch(() => {}); sampleMetrics().catch(() => {}); }, 3000);
setInterval(() => { evaluateAlerts().catch(() => {}); }, 60000);
setInterval(() => { sampleMetrics().catch(() => {}); }, 60000);
