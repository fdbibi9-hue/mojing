#!/usr/bin/env node
'use strict';
/**
 * /api/lite/status 轻量只读服务（零依赖，Node.js 22+）。
 * 匿名 GET 请求在本地应答，其余请求原样反向代理到 Next.js。
 * 本服务只读取文件，绝不写文件。
 */

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const HOST = '127.0.0.1';
const PORT = 3012;
const STATUS_PATH = '/api/lite/status';
const DEFAULT_UPSTREAM = 'http://127.0.0.1:3000';
const DEFAULT_STORE = '/opt/ziwei/ziwei-doushu/data/lite-guest-usage.json';
const DEFAULT_MANIFEST = path.join(__dirname, 'manifest.json');

const KEEP_ALIVE_MS = 65_000;
const SITE_KEY_REFRESH_MS = 60_000;
const SITE_KEY_TIMEOUT_MS = 5_000;
const MANIFEST_CHECK_MS = 1_000;
// 文件系统时间戳粒度较粗：刚写入的文件在此窗口内每次都重新读取内容比对。
const RACY_WINDOW_MS = 50;

const PROBE_HOST = 'shushu.cyou';
const PROBE_COOKIE = 'mj_lite_guest=6c6974652d70726f62652d6669786564';

const LITE_GUEST_COOKIE = 'mj_lite_guest';
const LITE_GUEST_LIMIT = 1;
const COOKIE_MAX_AGE = 365 * 24 * 3600;

const NEXT_VARY = 'rsc, next-router-state-tree, next-router-prefetch, next-router-segment-prefetch';
const CORS_HEADERS_ALLOW = 'content-type,x-api-key,authorization,x-requested-with,x-auth-token,x-request-id,x-client-version,x-app-version,x-platform,x-ziwei-client';

const HOP_BY_HOP = new Set([
  'connection', 'keep-alive', 'proxy-connection', 'proxy-authenticate',
  'proxy-authorization', 'te', 'trailer', 'transfer-encoding', 'upgrade',
]);

// ---------- 与原实现一致的逻辑 ----------

// auth.ts: liteToken
function liteToken(headers) {
  const x = (headers['x-auth-token'] || '').trim();
  if (x) return x;
  const a = (headers['authorization'] || '').replace(/^Bearer\s+/i, '').trim();
  return a;
}

// guest-quota.ts
function normalizeIp(ip) {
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

function hash(v) {
  return crypto.createHash('sha256').update('mojing-lite:' + v).digest('hex').slice(0, 32);
}

function clientIpOf(headers) {
  const cf = (headers['cf-connecting-ip'] || '').trim();
  const real = (headers['x-real-ip'] || '').trim();
  const xff = (headers['x-forwarded-for'] || '').split(',')[0].trim();
  const ip = (cf || real || xff || 'unknown').replace(/[^0-9a-fA-F:.]/g, '').slice(0, 64) || 'unknown';
  return normalizeIp(ip);
}

function readCookie(headers, name) {
  const raw = headers['cookie'] || '';
  for (const part of raw.split(';')) {
    const i = part.indexOf('=');
    if (i < 0) continue;
    if (part.slice(0, i).trim() === name) return decodeURIComponent(part.slice(i + 1).trim());
  }
  return '';
}

function guestIdentity(headers) {
  const existing = readCookie(headers, LITE_GUEST_COOKIE);
  const valid = /^[a-f0-9]{32}$/.test(existing);
  return {
    cookieId: valid ? existing : crypto.randomBytes(16).toString('hex'),
    isNew: !valid,
    ip: clientIpOf(headers),
  };
}

function guestCookieHeader(id) {
  if (!id.isNew) return null;
  return `${LITE_GUEST_COOKIE}=${id.cookieId}; Path=/; Max-Age=${COOKIE_MAX_AGE}; HttpOnly; Secure; SameSite=Lax`;
}

// middleware.ts
const APP_ORIGINS = new Set([
  'appassets.local',
  'appassets.androidplatform.net',
  'shushu.cyou',
  'www.shushu.cyou',
  'faka.shushu.cyou',
]);

function isAllowedOrigin(origin) {
  if (!origin) return false;
  try {
    const u = new URL(origin);
    const host = u.hostname.toLowerCase();
    if (APP_ORIGINS.has(host)) return true;
    if (host === '127.0.0.1' || host === 'localhost' || host === '[::1]') return true;
  } catch {
    return false;
  }
  return false;
}

// route.ts
function buildBody(used, turnstileSiteKey) {
  return Buffer.from(JSON.stringify({
    loggedIn: false,
    groups: [],
    groupLabels: [],
    modelCount: 0,
    guestUsed: used,
    guestRemaining: used ? 0 : 1,
    turnstileSiteKey,
  }));
}

// ---------- 配置 ----------

function envFirst(names) {
  for (const n of names) {
    const v = process.env[n];
    if (v && v.trim()) return v.trim();
  }
  return '';
}

function parseUpstream(value) {
  const s = String(value || DEFAULT_UPSTREAM).trim();
  const u = new URL(/^\d+$/.test(s) ? `http://127.0.0.1:${s}` : (s.includes('://') ? s : `http://${s}`));
  if (u.protocol !== 'http:') throw new Error(`上游地址只支持 http: ${s}`);
  return { host: u.hostname.replace(/^\[|\]$/g, ''), port: Number(u.port || 80) };
}

function configFromEnv() {
  return {
    port: Number(envFirst(['LITE_PORT']) || PORT),
    storeFile: process.env.LITE_GUEST_STORE || DEFAULT_STORE,
    upstream: envFirst([
      'LITE_UPSTREAM', 'LITE_UPSTREAM_URL', 'LITE_UPSTREAM_ORIGIN', 'UPSTREAM_URL', 'UPSTREAM',
      'UPSTREAM_ORIGIN', 'NEXT_UPSTREAM', 'NEXT_UPSTREAM_URL', 'LITE_NEXT_URL', 'NEXT_URL',
    ]) || DEFAULT_UPSTREAM,
    manifestFile: envFirst([
      'LITE_MANIFEST', 'LITE_MANIFEST_PATH', 'LITE_MANIFEST_FILE', 'MANIFEST_PATH',
      'MANIFEST_FILE', 'MANIFEST', 'LITE_MANIFEST_JSON',
    ]) || DEFAULT_MANIFEST,
  };
}

// ---------- 访客用量存储（只读） ----------

const isPlainObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const EMPTY_STORE = { cookies: new Set(), ips: new Set() };

function usedKeys(bag) {
  const used = new Set();
  if (bag === undefined || bag === null) return used;
  if (!isPlainObject(bag)) throw new Error('用量数据格式错误');
  for (const k of Object.keys(bag)) {
    if ((bag[k] || 0) >= LITE_GUEST_LIMIT) used.add(k);
  }
  return used;
}

function parseStore(raw) {
  const parsed = JSON.parse(raw.toString('utf8'));
  if (!isPlainObject(parsed)) throw new Error('用量数据格式错误');
  return { cookies: usedKeys(parsed.cookies), ips: usedKeys(parsed.ips) };
}

function sameStat(a, b) {
  return a.ino === b.ino && a.mtimeNs === b.mtimeNs && a.size === b.size
    && a.ctimeNs === b.ctimeNs && a.dev === b.dev;
}

function createStoreReader(file, log) {
  let cached = null; // { stat, store, raw, racyUntil }
  let failing = false;

  const fail = (err) => {
    if (!failing) log(`读取用量文件失败，回退到上游: ${err.code || err.name}`);
    failing = true;
    return null;
  };
  const ok = (store) => {
    if (failing) log('用量文件恢复可读');
    failing = false;
    return store;
  };

  // 返回用量集合；null 表示应回退到上游。
  return function readStore() {
    let stat;
    try {
      stat = fs.statSync(file, { bigint: true });
    } catch (err) {
      cached = null;
      return err.code === 'ENOENT' ? ok(EMPTY_STORE) : fail(err);
    }
    if (!stat.isFile()) {
      cached = null;
      return fail({ code: 'ENOTFILE' });
    }

    const hit = cached && sameStat(cached.stat, stat);
    if (hit && !cached.raw) return cached.store;

    const now = Date.now();
    let raw;
    try {
      raw = fs.readFileSync(file);
    } catch (err) {
      cached = null;
      return err.code === 'ENOENT' ? ok(EMPTY_STORE) : fail(err);
    }

    if (hit && raw.equals(cached.raw)) {
      if (now > cached.racyUntil) cached.raw = null;
      return cached.store;
    }

    let store;
    try {
      store = ok(parseStore(raw));
    } catch (err) {
      store = fail(err);
    }
    // 以读取前的 stat 作为缓存键；读取期间若被替换，下一次请求会重新加载。
    const changedAt = Number((stat.ctimeNs > stat.mtimeNs ? stat.ctimeNs : stat.mtimeNs) / 1_000_000n);
    const racy = Math.abs(now - changedAt) <= RACY_WINDOW_MS;
    cached = { stat, store, raw: racy ? raw : null, racyUntil: now + RACY_WINDOW_MS };
    return store;
  };
}

// ---------- 版本清单 ----------

function parseManifest(text, baseDir) {
  const doc = JSON.parse(text);
  const src = isPlainObject(doc) && doc.files !== undefined ? doc.files : doc;
  const entries = [];
  const add = (file, digest) => {
    if (typeof file !== 'string' || !file || typeof digest !== 'string' || !/^[a-f0-9]{64}$/i.test(digest)) {
      throw new Error('manifest 条目无效');
    }
    entries.push([path.resolve(baseDir, file), digest.toLowerCase()]);
  };
  const pick = (e) => (isPlainObject(e) ? (e.sha256 || e.hash) : e);
  if (Array.isArray(src)) {
    for (const e of src) add(e && (e.path || e.file), pick(e));
  } else if (isPlainObject(src)) {
    for (const [file, e] of Object.entries(src)) add(file, pick(e));
  }
  if (!entries.length) throw new Error('manifest 为空');
  return entries;
}

async function verifyManifest(manifestFile) {
  try {
    const abs = path.resolve(manifestFile);
    const entries = parseManifest(await fs.promises.readFile(abs, 'utf8'), path.dirname(abs));
    const results = await Promise.all(entries.map(async ([file, digest]) => {
      try {
        const buf = await fs.promises.readFile(file);
        return crypto.createHash('sha256').update(buf).digest('hex') === digest ? null : `${file} 已变化`;
      } catch (err) {
        return `${file} 无法读取 (${err.code || err.name})`;
      }
    }));
    return results.find(Boolean) || null;
  } catch (err) {
    return `manifest 无效 (${err.code || err.message})`;
  }
}

// ---------- 服务 ----------

function forwardHeaders(raw) {
  const out = [];
  for (let i = 0; i < raw.length; i += 2) {
    if (!HOP_BY_HOP.has(raw[i].toLowerCase())) out.push(raw[i], raw[i + 1]);
  }
  return out;
}

function requestHeaders(req) {
  const out = Object.create(null);
  for (const k of Object.keys(req.headers)) {
    if (!HOP_BY_HOP.has(k)) out[k] = req.headers[k];
  }
  if (req.headers['transfer-encoding'] !== undefined) out['transfer-encoding'] = 'chunked';
  return out;
}

function createLiteServer(opts = {}) {
  const cfg = { ...configFromEnv(), ...opts };
  const upstream = parseUpstream(cfg.upstream);
  const checkMs = cfg.manifestCheckMs ?? MANIFEST_CHECK_MS;
  const refreshMs = cfg.refreshMs ?? SITE_KEY_REFRESH_MS;
  const log = cfg.log || ((msg) => console.log(`[lite] ${new Date().toISOString()} ${msg}`));
  const readStore = createStoreReader(cfg.storeFile, log);

  // 空闲连接早于 Next.js 默认的 5 秒 keep-alive 超时释放，避免复用已被关闭的连接。
  const agent = new http.Agent({ keepAlive: true, maxFreeSockets: 64, timeout: 4_000 });

  let bodies = null; // { free, used }
  let siteKey = null;
  let refreshing = null;
  let refreshFailing = false;
  let manifestOk = false;
  let manifestState = undefined;
  let checkedAt = -Infinity;
  let checking = null;
  let timer = null;
  let closed = false;

  function fetchSiteKey() {
    return new Promise((resolve, reject) => {
      const req = http.request({
        host: upstream.host,
        port: upstream.port,
        method: 'GET',
        path: STATUS_PATH,
        agent,
        headers: { Host: PROBE_HOST, Cookie: PROBE_COOKIE, Accept: 'application/json' },
      }, (res) => {
        const chunks = [];
        let size = 0;
        res.on('data', (c) => {
          size += c.length;
          if (size > 64 * 1024) req.destroy(new Error('响应过大'));
          else chunks.push(c);
        });
        res.on('error', reject);
        res.on('close', () => { if (!res.complete) reject(new Error('响应中断')); });
        res.on('end', () => {
          try {
            if (res.statusCode !== 200) throw new Error(`HTTP ${res.statusCode}`);
            const data = JSON.parse(Buffer.concat(chunks).toString('utf8'));
            if (!isPlainObject(data) || typeof data.turnstileSiteKey !== 'string') {
              throw new Error('缺少 turnstileSiteKey');
            }
            resolve(data.turnstileSiteKey);
          } catch (err) {
            reject(err);
          }
        });
      });
      const deadline = setTimeout(() => req.destroy(new Error('超时')), SITE_KEY_TIMEOUT_MS);
      req.on('close', () => clearTimeout(deadline));
      req.on('error', reject);
      req.end();
    });
  }

  function refreshSiteKey() {
    if (refreshing) return refreshing;
    refreshing = fetchSiteKey().then((key) => {
      if (key !== siteKey || !bodies) {
        siteKey = key;
        bodies = { free: buildBody(false, key), used: buildBody(true, key) };
      }
      if (refreshFailing) log('turnstileSiteKey 获取已恢复');
      refreshFailing = false;
    }, (err) => {
      if (!refreshFailing) log(`获取 turnstileSiteKey 失败: ${err.code || err.message}`);
      refreshFailing = true;
    }).finally(() => { refreshing = null; });
    return refreshing;
  }

  function checkManifest() {
    if (checking) return checking;
    checking = verifyManifest(cfg.manifestFile).then(async (problem) => {
      const recovered = manifestState !== undefined && !manifestOk && !problem;
      if (problem !== manifestState) {
        log(problem ? `版本检查未通过，全部回退到上游: ${problem}` : '版本检查通过');
      }
      manifestState = problem;
      if (recovered) {
        bodies = null;
        if (refreshing) await refreshing;
        bodies = null;
        await refreshSiteKey();
      }
      manifestOk = !problem;
      checkedAt = performance.now();
    }).finally(() => { checking = null; });
    return checking;
  }

  function proxy(req, res) {
    if (res.destroyed) return;
    const headers = requestHeaders(req);
    let up;
    const onError = () => {
      if (res.headersSent || res.destroyed) {
        res.destroy();
        return;
      }
      res.writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' });
      res.end('Bad Gateway');
    };
    try {
      up = http.request({
        host: upstream.host, port: upstream.port, method: req.method, path: req.url, headers, agent,
      });
    } catch {
      onError();
      return;
    }
    up.on('error', onError);
    up.on('response', (upRes) => {
      res.writeHead(upRes.statusCode, upRes.statusMessage, forwardHeaders(upRes.rawHeaders));
      upRes.on('error', () => res.destroy());
      upRes.on('close', () => { if (!upRes.complete) res.destroy(); });
      upRes.pipe(res);
    });
    res.on('close', () => { if (!res.writableFinished) up.destroy(); });
    req.pipe(up);
  }

  function serve(req, res) {
    if (!manifestOk || !bodies) return proxy(req, res);
    const store = readStore();
    if (!store) return proxy(req, res);

    let id;
    try {
      id = guestIdentity(req.headers);
    } catch {
      return proxy(req, res); // Cookie 编码非法，交给原服务处理
    }

    const used = (store.cookies.size > 0 && store.cookies.has(hash('c:' + id.cookieId)))
      || (store.ips.size > 0 && store.ips.has(hash('i:' + id.ip)));
    const body = used ? bodies.used : bodies.free;

    const headers = [];
    const origin = req.headers['origin'] || '';
    if (isAllowedOrigin(origin)) {
      headers.push(
        'access-control-allow-credentials', 'true',
        'access-control-allow-headers', CORS_HEADERS_ALLOW,
        'access-control-allow-methods', 'GET,POST,PUT,PATCH,DELETE,OPTIONS',
        'access-control-allow-origin', origin,
        'access-control-allow-private-network', 'true',
        'access-control-max-age', '86400',
        'vary', 'Origin',
      );
    }
    headers.push(
      'vary', NEXT_VARY,
      'x-robots-tag', 'noindex, nofollow',
      'cache-control', 'no-store',
      'content-type', 'application/json; charset=utf-8',
      'content-length', String(body.length),
    );
    const cookie = guestCookieHeader(id);
    if (cookie) headers.push('set-cookie', cookie);

    res.writeHead(200, headers);
    res.end(body);
  }

  function safeServe(req, res) {
    try {
      serve(req, res);
    } catch {
      if (res.headersSent) res.destroy();
      else proxy(req, res);
    }
  }

  const server = http.createServer((req, res) => {
    const h = req.headers;
    if (req.method !== 'GET' || req.url !== STATUS_PATH || liteToken(h)
      || h['transfer-encoding'] !== undefined || (h['content-length'] || '0') !== '0') {
      proxy(req, res);
      return;
    }
    if (!checking && performance.now() - checkedAt < checkMs) safeServe(req, res);
    else checkManifest().then(() => safeServe(req, res));
  });
  server.keepAliveTimeout = KEEP_ALIVE_MS;
  server.headersTimeout = KEEP_ALIVE_MS + 1_000;

  server.on('close', () => {
    closed = true;
    clearInterval(timer);
    agent.destroy();
  });

  async function start(port = cfg.port) {
    await Promise.all([checkManifest(), refreshSiteKey()]);
    if (!closed) {
      timer = setInterval(refreshSiteKey, refreshMs);
      timer.unref();
    }
    await new Promise((resolve, reject) => {
      server.once('error', reject);
      server.listen(port, HOST, () => {
        server.off('error', reject);
        resolve();
      });
    });
    return server;
  }

  return { server, start };
}

if (require.main === module) {
  const { server, start } = createLiteServer();
  start().then(() => {
    console.log(`[lite] ${new Date().toISOString()} 监听 http://${HOST}:${server.address().port}`);
  }, (err) => {
    console.error(`[lite] 启动失败: ${err.message}`);
    process.exit(1);
  });
  for (const sig of ['SIGTERM', 'SIGINT']) {
    process.on(sig, () => {
      server.close(() => process.exit(0));
      server.closeIdleConnections();
      setTimeout(() => process.exit(0), 5_000).unref();
    });
  }
}

module.exports = { createLiteServer, normalizeIp, clientIpOf, liteToken, isAllowedOrigin };
