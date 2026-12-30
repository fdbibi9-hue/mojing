'use strict';

/**
 * 墨荆 QQ 机器人内网接口（只监听 127.0.0.1:32191）
 * 由主站 Nginx /api/bot/ 反代，云电脑内运行于主服务器。
 * 接口：GET /health、POST /bind、POST /checkin
 * 鉴权：Authorization: Bearer <BOT_API_TOKEN>
 */
const http = require('http');
const fs = require('fs');
const { Pool } = require('/opt/shushu-auth/node_modules/pg');

const PORT = Number(process.env.BOT_API_PORT || 32191);
const TOKEN = String(process.env.BOT_API_TOKEN || '').trim();
const AUTH_ENV = '/opt/shushu-auth/.env';
const REWARDS_FILE = '/opt/shushu-auth/rewards-settings.json';
const CHECKIN_SETTINGS_FILE = '/opt/mojing-bot/checkin-settings.json';
const BONUS_EVERY_DAYS = 7;
const ANNOUNCE_FILE = '/opt/ziwei-ops/data/announcements.json';
const MAX_BODY = 16 * 1024;

function parseEnvFile(p) {
  const out = {};
  try {
    for (const raw of fs.readFileSync(p, 'utf8').split(/\r?\n/)) {
      const line = raw.trim();
      if (!line || line.startsWith('#')) continue;
      const i = line.indexOf('=');
      if (i < 1) continue;
      const k = line.slice(0, i).trim();
      let v = line.slice(i + 1).trim();
      if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) v = v.slice(1, -1);
      out[k] = v;
    }
  } catch (_) { /* ignore */ }
  return out;
}

const authEnv = parseEnvFile(AUTH_ENV);
const pool = new Pool({
  host: authEnv.DATABASE_HOST || '127.0.0.1',
  port: Number(authEnv.DATABASE_PORT || 15432),
  user: authEnv.DATABASE_USERNAME,
  password: authEnv.DATABASE_PASSWORD,
  database: authEnv.DATABASE_NAME,
  max: 4,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 5000,
});

function send(res, status, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'Content-Length': Buffer.byteLength(body),
  });
  res.end(body);
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > MAX_BODY) { reject(new Error('body_too_large')); req.destroy(); return; }
      chunks.push(c);
    });
    req.on('end', () => {
      try { resolve(chunks.length ? JSON.parse(Buffer.concat(chunks).toString('utf8')) : {}); }
      catch (_) { reject(new Error('invalid_json')); }
    });
    req.on('error', reject);
  });
}

function todayShanghai() {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Shanghai', year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(new Date());
  const v = (t) => (parts.find((p) => p.type === t) || {}).value || '';
  return `${v('year')}-${v('month')}-${v('day')}`;
}

function prevDate(dateStr) {
  const d = new Date(dateStr + 'T00:00:00Z');
  d.setUTCDate(d.getUTCDate() - 1);
  return d.toISOString().slice(0, 10);
}

function checkinPoints() {
  try {
    const s = JSON.parse(fs.readFileSync(REWARDS_FILE, 'utf8'));
    const n = Number(s.checkin);
    return Number.isFinite(n) && n > 0 ? n : 100;
  } catch (_) { return 100; }
}

// 每连续签到满 7 天的额外奖励；允许 0，文件缺失或数值无效时用 1
function weeklyBonusPoints() {
  try {
    const s = JSON.parse(fs.readFileSync(CHECKIN_SETTINGS_FILE, 'utf8'));
    const n = s && typeof s === 'object' ? s.weeklyBonus : undefined;
    return typeof n === 'number' && Number.isFinite(n) && n >= 0 ? Math.round(n * 100) / 100 : 100;
  } catch (_) { return 100; }
}

function fmtPoints(v) {
  return String(Math.round(Number(v) * 100) / 100);
}

function buildPointsHelp(baseAmount, weeklyBonus) {
  let rules = {};
  try { rules = JSON.parse(fs.readFileSync(REWARDS_FILE, 'utf8')) || {}; } catch (_) { /* 使用当前默认价格 */ }
  const price = (k, fallback) => {
    const v = rules[k];
    return typeof v === 'number' && Number.isFinite(v) && v >= 0 ? v : fallback;
  };
  const quick = price('quick', 300);
  const full = price('full', 900);
  const discount = price('discount', 0.9);
  const lines = [`积分说明：1 元 = 100 积分。快速解读 ${fmtPoints(quick)} 积分，完整解读 ${fmtPoints(full)} 积分；验证邮箱后分别为 ${fmtPoints(quick * discount)} 和 ${fmtPoints(full * discount)} 积分。${price('chart', 0) === 0 && price('local', 0) === 0 ? '排盘和本地解读免费。' : ''}`];
  let checkin = `QQ 每天签到得 ${fmtPoints(baseAmount)} 积分，和网站、App 一样。`;
  if (weeklyBonus > 0) {
    const total = fmtPoints(baseAmount * BONUS_EVERY_DAYS + weeklyBonus);
    checkin += `每连续签到 ${BONUS_EVERY_DAYS} 天，当天多得 ${fmtPoints(weeklyBonus)} 积分；连续签满 ${BONUS_EVERY_DAYS} 天共 ${total} 积分。中途断签会从第 1 天重新计算。`;
  }
  checkin += 'QQ 和网站/App 的签到分开计算，各可领一次。';
  lines.push(checkin);
  return lines.join('\n');
}

function normalizeOpenid(v) {
  const s = typeof v === 'string' ? v.trim() : '';
  return s && s.length <= 128 ? s : '';
}

async function ensureSchema() {
  await pool.query(`CREATE TABLE IF NOT EXISTS public.mojing_bot_binding (
    openid text PRIMARY KEY,
    user_id integer NOT NULL REFERENCES public."user"(id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
  )`);
  await pool.query(`CREATE TABLE IF NOT EXISTS public.mojing_qq_checkin_streak (
    user_id integer PRIMARY KEY REFERENCES public."user"(id) ON DELETE CASCADE,
    streak integer NOT NULL DEFAULT 0,
    last_date text NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now()
  )`);
}

async function handleBind(body) {
  const openid = normalizeOpenid(body.openid);
  const email = String(body.email || '').trim().toLowerCase();
  if (!openid) return { ok: false, error: 'missing_openid', message: '缺少 QQ 身份标识。' };
  const existingBind = await pool.query(
    'SELECT user_id FROM public.mojing_bot_binding WHERE openid = $1 LIMIT 1',
    [openid],
  );
  if (existingBind.rowCount) {
    return { ok: false, error: 'already_bound', message: '这个已经绑定过了，请联系管理员' };
  }
  if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254) {
    return { ok: false, error: 'invalid_email', message: '邮箱格式不正确，请发送：/绑定 你的注册邮箱' };
  }
  const r = await pool.query(
    'SELECT id, email, username, points, "bannedAt" FROM public."user" WHERE LOWER(email) = $1 LIMIT 1',
    [email],
  );
  if (!r.rowCount) {
    return { ok: false, error: 'email_not_found', message: '没有找到这个邮箱对应的墨荆账号，请确认是注册时使用的邮箱。' };
  }
  const u = r.rows[0];
  if (u.bannedAt) return { ok: false, error: 'banned', message: '该账号已被封禁，无法绑定。' };
  const otherBind = await pool.query(
    'SELECT openid FROM public.mojing_bot_binding WHERE user_id = $1 LIMIT 1',
    [u.id],
  );
  if (otherBind.rowCount) {
    return { ok: false, error: 'account_already_bound', message: '这个已经绑定过了，请联系管理员' };
  }
  await pool.query(
    `INSERT INTO public.mojing_bot_binding (openid, user_id) VALUES ($1, $2)
     ON CONFLICT (openid) DO UPDATE SET user_id = EXCLUDED.user_id, updated_at = now()`,
    [openid, u.id],
  );
  return { ok: true, user_id: u.id, email: u.email, username: u.username || '', points: Number(u.points) };
}

async function handleCheckin(body) {
  const openid = normalizeOpenid(body.openid);
  if (!openid) return { ok: false, error: 'missing_openid', message: '缺少 QQ 身份标识。' };
  const b = await pool.query(
    `SELECT b.user_id, u.email, u.username, u.points, u."bannedAt"
       FROM public.mojing_bot_binding b JOIN public."user" u ON u.id = b.user_id
      WHERE b.openid = $1 LIMIT 1`,
    [openid],
  );
  if (!b.rowCount) {
    return { ok: false, error: 'not_bound', message: '还没有绑定墨荆账号，请先发送：/绑定 你的注册邮箱' };
  }
  const row = b.rows[0];
  if (row.bannedAt) return { ok: false, error: 'banned', message: '该账号已被封禁。' };

  const baseAmount = checkinPoints();
  const weeklyBonus = weeklyBonusPoints();
  const today = todayShanghai();
  // 墨荆补丁：QQ 机器人签到与 App 签到分开计次（App 用 reference=日期，QQ 用 qq:日期）
  const ref = 'qq:' + today;
  const userId = row.user_id;
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const ur = await client.query('SELECT id, points FROM public."user" WHERE id = $1 FOR UPDATE', [userId]);
    if (!ur.rowCount) { await client.query('ROLLBACK'); return { ok: false, error: 'user_missing', message: '账号不存在。' }; }
    const cur = Number(ur.rows[0].points);
    const ex = await client.query(
      "SELECT id FROM public.point_transaction WHERE \"userId\" = $1 AND type = 'checkin' AND reference = $2 LIMIT 1",
      [userId, ref],
    );
    if (ex.rowCount) {
      await client.query('ROLLBACK');
      return { ok: false, error: 'already_checked_in', message: '今天已经签到过了，明天再来吧。', points: cur, date: today };
    }
    // 连续签到奖励：每连续签到满 7 天（第 7、14、21……天）当天额外奖励 weeklyBonus，其余日子不加，断签从第 1 天重新开始
    let streak = 1;
    const sr = await client.query(
      'SELECT streak, last_date FROM public.mojing_qq_checkin_streak WHERE user_id = $1 FOR UPDATE',
      [userId],
    );
    if (sr.rowCount) {
      const last = String(sr.rows[0].last_date || '');
      const prev = prevDate(today);
      if (last === today) streak = Math.max(1, Number(sr.rows[0].streak) || 1);
      else if (last === prev) streak = (Number(sr.rows[0].streak) || 0) + 1;
      else streak = 1;
    }
    const bonus = streak > 0 && streak % BONUS_EVERY_DAYS === 0 ? weeklyBonus : 0;
    const amount = Math.round((baseAmount + bonus) * 100) / 100;
    const next = Math.round((cur + amount) * 100) / 100;
    await client.query('UPDATE public."user" SET points = $1 WHERE id = $2', [next, userId]);
    await client.query(
      'INSERT INTO public.point_transaction ("userId", amount, type, reference, "balanceAfter", metadata) VALUES ($1,$2,$3,$4,$5,$6)',
      [userId, amount, 'checkin', ref, next, JSON.stringify({ date: today, source: 'qqbot', channel: 'qq', baseAmount, streak, bonus })],
    );
    await client.query(
      `INSERT INTO public.mojing_qq_checkin_streak (user_id, streak, last_date, updated_at)
       VALUES ($1, $2, $3, now())
       ON CONFLICT (user_id) DO UPDATE SET streak = EXCLUDED.streak, last_date = EXCLUDED.last_date, updated_at = now()`,
      [userId, streak, today],
    );
    await client.query('COMMIT');
    return { ok: true, amount, baseAmount, bonus, weeklyBonus, streak, points: next, date: today, email: row.email || '', username: row.username || '', pointsHelp: buildPointsHelp(baseAmount, weeklyBonus) };
  } catch (e) {
    try { await client.query('ROLLBACK'); } catch (_) {}
    if (e && e.code === '23505') {
      return { ok: false, error: 'already_checked_in', message: '今天已经签到过了，明天再来吧。', points: Number(row.points), date: today };
    }
    throw e;
  } finally {
    client.release();
  }
}

async function handlePoints(openidRaw) {
  const openid = normalizeOpenid(openidRaw);
  if (!openid) return { ok: false, error: 'missing_openid', message: '缺少 QQ 身份标识。' };
  const b = await pool.query(
    `SELECT u.email, u.username, u.points, u."bannedAt"
       FROM public.mojing_bot_binding b JOIN public."user" u ON u.id = b.user_id
      WHERE b.openid = $1 LIMIT 1`,
    [openid],
  );
  if (!b.rowCount) {
    return { ok: false, error: 'not_bound', message: '还没有绑定墨荆账号，请先发送：/绑定 你的注册邮箱' };
  }
  const row = b.rows[0];
  if (row.bannedAt) return { ok: false, error: 'banned', message: '该账号已被封禁。' };
  return { ok: true, email: row.email || '', username: row.username || '', points: Number(row.points), pointsHelp: buildPointsHelp(checkinPoints(), weeklyBonusPoints()) };
}

const server = http.createServer(async (req, res) => {
  try {
    if (!TOKEN) { send(res, 500, { ok: false, error: 'not_configured' }); return; }
    const auth = String(req.headers.authorization || '');
    if (auth !== `Bearer ${TOKEN}`) { send(res, 401, { ok: false, error: 'unauthorized' }); return; }
    const url = new URL(req.url || '/', 'http://127.0.0.1');
    const path = url.pathname.replace(/\/+$/, '') || '/';

    if (req.method === 'GET' && (path === '/health' || path === '/')) {
      send(res, 200, { ok: true, service: 'mojing-bot-api', time: new Date().toISOString() });
      return;
    }
    if (req.method === 'POST' && path === '/bind') {
      const body = await readJson(req);
      send(res, 200, await handleBind(body));
      return;
    }
    if (req.method === 'POST' && path === '/checkin') {
      const body = await readJson(req);
      send(res, 200, await handleCheckin(body));
      return;
    }
    if (req.method === 'GET' && path === '/points') {
      send(res, 200, await handlePoints(url.searchParams.get('openid') || ''));
      return;
    }
    if (req.method === 'GET' && path === '/announcement/latest') {
      try {
        const list = JSON.parse(fs.readFileSync(ANNOUNCE_FILE, 'utf8'));
        const item = Array.isArray(list) ? list.find((x) => x && x.active !== false) : null;
        send(res, 200, { ok: true, item: item || null });
      } catch (_) {
        send(res, 200, { ok: true, item: null });
      }
      return;
    }
    send(res, 404, { ok: false, error: 'not_found' });
  } catch (e) {
    console.error('[mojing-bot-api]', e && e.stack ? e.stack : e);
    send(res, 500, { ok: false, error: 'internal_error', message: '服务暂时不可用，请稍后再试。' });
  }
});

ensureSchema().then(() => {
  server.listen(PORT, '127.0.0.1', () => console.log(`[mojing-bot-api] listening on 127.0.0.1:${PORT}`));
}).catch((e) => {
  console.error('[mojing-bot-api] schema init failed:', e);
  process.exit(1);
});
