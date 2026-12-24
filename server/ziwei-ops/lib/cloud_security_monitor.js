'use strict';
/**
 * 云上安全态势采集模块（只读，零外部 npm 依赖，零模型测活）。
 * 组成：
 *   1) 阿里云安全摘要（SAS Describe* 只读接口，GET，10 分钟缓存 + 手动刷新 60s 限频，防 API 刷频与误报告警）
 *   2) 快快云 CDN 边缘节点实时 TLS/缓存探针（HEAD 当前版本安装包 URL + 证书剩余天数）
 *   3) 本地加固台账（lib/security_baseline_ledger.json，记录已核实的系统加固事实与保留项原因）
 *
 * 凭据读取顺序：
 *   /etc/ziwei-ops/cloud-readonly.env（推荐，chmod 600，位于 /opt/ziwei-ops 之外不会被仓库同步）
 *   环境变量 ALIBABA_CLOUD_ACCESS_KEY_ID / ALIBABA_CLOUD_ACCESS_KEY_SECRET
 * 凭据不在返回值、日志与异常信息中输出。
 */
const fs = require('fs');
const path = require('path');
const https = require('https');
const crypto = require('crypto');

const SAS_HOST = 'sas.cn-shanghai.aliyuncs.com';
const SAS_VERSION = '2018-12-03';
const CACHE_TTL_MS = 10 * 60 * 1000;
const REFRESH_MIN_INTERVAL_MS = 60 * 1000;

function pct(s) {
  return encodeURIComponent(String(s))
    .replace(/\+/g, '%20')
    .replace(/\*/g, '%2A')
    .replace(/%7E/g, '~');
}

function readEnvFile(p) {
  const out = {};
  try {
    const txt = fs.readFileSync(p, 'utf8');
    for (const raw of txt.split('\n')) {
      const line = raw.trim();
      if (!line || line.startsWith('#')) continue;
      const eq = line.indexOf('=');
      if (eq <= 0) continue;
      const k = line.slice(0, eq).trim();
      let v = line.slice(eq + 1).trim();
      if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) v = v.slice(1, -1);
      out[k] = v;
    }
  } catch { /* ignore */ }
  return out;
}

function loadCreds() {
  const f = readEnvFile('/etc/ziwei-ops/cloud-readonly.env');
  const id = process.env.ALIBABA_CLOUD_ACCESS_KEY_ID || f.ALIBABA_CLOUD_ACCESS_KEY_ID || f.ALI_AK || '';
  const secret = process.env.ALIBABA_CLOUD_ACCESS_KEY_SECRET || f.ALIBABA_CLOUD_ACCESS_KEY_SECRET || f.ALI_SK || '';
  return { id, secret };
}

function sasGet(action, params, creds, timeoutMs = 8000) {
  return new Promise((resolve, reject) => {
    if (!creds.id || !creds.secret) return reject(new Error('missing readonly AK/SK'));
    const all = Object.assign({
      Format: 'JSON',
      Version: SAS_VERSION,
      AccessKeyId: creds.id,
      SignatureMethod: 'HMAC-SHA1',
      Timestamp: new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'),
      SignatureVersion: '1.0',
      SignatureNonce: crypto.randomUUID(),
      Action: action,
      RegionId: 'cn-chengdu',
      Lang: 'zh',
    }, params || {});
    const canon = Object.keys(all).sort().map((k) => pct(k) + '=' + pct(all[k])).join('&');
    const toSign = 'GET&%2F&' + pct(canon);
    const sig = crypto.createHmac('sha1', creds.secret + '&').update(toSign).digest('base64');
    const qs = canon + '&Signature=' + pct(sig);
    const req = https.request({
      host: SAS_HOST,
      path: '/?' + qs,
      method: 'GET',
      timeout: timeoutMs,
      rejectUnauthorized: true,
      headers: { 'User-Agent': 'mojing-ops-cloud-security/2.6.2' },
    }, (res) => {
      let body = '';
      res.setEncoding('utf8');
      res.on('data', (c) => { if (body.length < 1024 * 1024) body += c; });
      res.on('end', () => {
        try {
          const j = JSON.parse(body);
          if (res.statusCode >= 400 || (j && j.Code && j.Code !== 'OK' && j.Code !== 'Success')) return reject(new Error(String(j.Message || j.Code || ('HTTP ' + res.statusCode)).slice(0, 140)));
          resolve(j);
        } catch (e) { reject(new Error('invalid SAS response')); }
      });
    });
    req.on('timeout', () => { req.destroy(new Error('SAS request timeout')); });
    req.on('error', (e) => reject(new Error(String(e.message || e).slice(0, 120))));
    req.end();
  });
}

function probeCdn(urlStr, timeoutMs = 9000) {
  return new Promise((resolve) => {
    const out = { ok: false, url: urlStr };
    let req;
    try {
      req = https.request(urlStr, { method: 'HEAD', family: 4, timeout: timeoutMs, headers: { 'User-Agent': 'mojing-ops-cloud-security/2.6.2' } }, (res) => {
        const sock = res.socket;
        out.http = res.statusCode || 0;
        out.cacheStatus = res.headers['x-cache-status'] || '';
        out.node = res.headers['x-cdn-node'] || '';
        out.cfCacheStatus = res.headers['cf-cache-status'] || '';
        const csU = String(out.cacheStatus || '').toUpperCase();
        const cfU = String(out.cfCacheStatus || '').toUpperCase();
        out.effectiveCache = (csU === 'HIT' || csU === 'STALE') ? csU : ((cfU === 'HIT' || cfU === 'STALE') ? 'HIT(CF边缘)' : (csU || cfU || ''));
        try {
          out.tlsProtocol = sock && sock.getProtocol ? sock.getProtocol() : '';
          const cert = sock && sock.getPeerCertificate ? sock.getPeerCertificate() : null;
          if (cert && cert.valid_to) {
            const expMs = new Date(cert.valid_to).getTime();
            out.certValidTo = cert.valid_to;
            out.certDaysLeft = Math.floor((expMs - Date.now()) / 86400000);
          }
        } catch { /* ignore tls meta */ }
        out.ok = out.http >= 200 && out.http < 400;
        res.resume();
        res.on('end', () => resolve(out));
      });
    } catch (e) {
      out.error = String(e.message || e).slice(0, 120);
      return resolve(out);
    }
    req.on('timeout', () => { req.destroy(new Error('timeout')); });
    req.on('error', (e) => { out.error = String(e.message || e).slice(0, 120); resolve(out); });
    req.end();
  });
}

function createCloudSecurityMonitor({ rootDir }) {
  let cache = null;
  let cacheAt = 0;
  let lastLiveAt = 0;
  let inflight = null;

  function readLedger() {
    try {
      return JSON.parse(fs.readFileSync(path.join(rootDir, 'lib', 'security_baseline_ledger.json'), 'utf8'));
    } catch {
      return {};
    }
  }

  function readCurrentCdnPkgUrl() {
    try {
      const j = JSON.parse(fs.readFileSync('/opt/ziwei/ziwei-doushu/public/app-version.json', 'utf8'));
      const u = (j.platforms && j.platforms.android && j.platforms.android.arm64 && j.platforms.android.arm64.url) || j.apkUrlArm64 || j.apkUrl || '';
      if (u && String(u).startsWith('https://cdn.shushu.cyou/')) return { url: u, versionName: j.versionName || '' };
    } catch { /* ignore */ }
    return { url: 'https://cdn.shushu.cyou/', versionName: '' };
  }

  async function collectLive() {
    const creds = loadCreds();
    const ledger = readLedger();
    const pkg = readCurrentCdnPkgUrl();

    const [summary, susp, vulEmg, vulCve, vulApp, vulSca, cdnLive] = await Promise.all([
      sasGet('DescribeSummaryInfo', {}, creds).catch((e) => ({ _err: e.message })),
      sasGet('DescribeSuspEvents', { Status: '1', PageSize: 1, CurrentPage: 1 }, creds).catch((e) => ({ _err: e.message })),
      sasGet('DescribeVulList', { Type: 'emg', StatusList: '1', PageSize: 1, CurrentPage: 1 }, creds).catch(() => null),
      sasGet('DescribeVulList', { Type: 'cve', StatusList: '1', PageSize: 1, CurrentPage: 1 }, creds).catch(() => null),
      sasGet('DescribeVulList', { Type: 'app', StatusList: '1', PageSize: 1, CurrentPage: 1 }, creds).catch(() => null),
      sasGet('DescribeVulList', { Type: 'sca', StatusList: '1', PageSize: 1, CurrentPage: 1 }, creds).catch(() => null),
      probeCdn(pkg.url),
    ]);

    const vulParts = { emg: null, cve: null, app: null, sca: null };
    let unfixedTotal = 0;
    let vulKnown = 0;
    [['emg', vulEmg], ['cve', vulCve], ['app', vulApp], ['sca', vulSca]].forEach(([k, r]) => {
      if (r && typeof r.TotalCount === 'number') { vulParts[k] = r.TotalCount; unfixedTotal += r.TotalCount; vulKnown += 1; }
    });

    const aliyunOk = typeof summary.SecurityScore === 'number' && !summary._err;
    return {
      ts: Date.now(),
      cached: false,
      cacheTtlSec: CACHE_TTL_MS / 1000,
      aliyun: aliyunOk ? {
        ok: true,
        securityScore: summary.SecurityScore,
        aegisOnline: summary.AegisClientOnlineCount,
        aegisOffline: summary.AegisClientOfflineCount,
        pendingAlarms: typeof susp.TotalCount === 'number' ? susp.TotalCount : null,
        unfixedVulTotal: vulKnown ? unfixedTotal : null,
        unfixedVulBreakdown: vulParts,
        checkedAt: new Date().toISOString(),
      } : {
        ok: false,
        error: (summary && summary._err) || '阿里云安全分接口暂不可用（展示最近一次台账记录）',
        checkedAt: new Date().toISOString(),
      },
      aliyunLedger: ledger.aliyun || {},
      kkCdn: {
        live: Object.assign({ checkedPkgUrl: pkg.url, currentVersionName: pkg.versionName }, cdnLive),
        ledger: ledger.kkCdn || {},
      },
      updatedAtLedger: ledger.updatedAt || '',
    };
  }

  async function read(forceRefresh = false) {
    const now = Date.now();
    const freshEnough = cache && (now - cacheAt < CACHE_TTL_MS) && (!forceRefresh || now - lastLiveAt < REFRESH_MIN_INTERVAL_MS);
    if (freshEnough) {
      return Object.assign({}, cache, { cached: true, ageSec: Math.round((now - cacheAt) / 1000) });
    }
    if (inflight) return inflight;
    inflight = collectLive()
      .then((r) => {
        cache = r;
        cacheAt = Date.now();
        lastLiveAt = cacheAt;
        return Object.assign({}, r, { cached: false });
      })
      .catch((e) => {
        if (cache) return Object.assign({}, cache, { cached: true, stale: true, error: String(e.message || e).slice(0, 120) });
        return { ok: false, error: String(e.message || e).slice(0, 120), aliyun: { ok: false }, aliyunLedger: readLedger().aliyun || {}, kkCdn: { live: {}, ledger: readLedger().kkCdn || {} } };
      })
      .finally(() => { inflight = null; });
    return inflight;
  }

  return { read };
}

module.exports = { createCloudSecurityMonitor };
