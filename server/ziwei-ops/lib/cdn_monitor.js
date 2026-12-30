'use strict';
/**
 * CDN 边缘节点只读监测模块（服务层）
 * 依赖注入 fs/path/fetch/run，不直接读写面板全局状态；只做公网 HTTP 探测，不 SSH 节点。
 */
function createCdnMonitor({ fs, path, fetch: fetchFn, run, manifestPath, downloadHtmlPath, base = 'https://cdn.shushu.cyou', defaultNode = 'kk-js-cdn-01', cacheTtlMs = 60000 }) {
  const fetch = fetchFn || globalThis.fetch;
  let cache = { ts: 0, data: null };
  // 成功时去掉空的 error 字段：原生运维 App 只要看到顶层 error 字段就判定请求失败。
  const stripEmptyError = (d) => { if (d && d.ok && !d.error) { const { error, ...rest } = d; return rest; } return d; };
function manifestPackageUrls(m) {
  const out = [];
  const add = (u) => { if (typeof u === 'string' && /^https?:\/\//.test(u) && !out.includes(u)) out.push(u); };
  if (!m || typeof m !== 'object') return out;
  add(m.apkUrl); add(m.apkUrlArm64); add(m.apkUrlArm32);
  for (const p of Object.values(m.platforms || {})) {
    if (!p || typeof p !== 'object') continue;
    for (const v of Object.values(p)) {
      if (v && typeof v === 'object' && typeof v.url === 'string') add(v.url);
    }
  }
  return out;
}
async function probe(force = false) {
  if (!force && cache.data && Date.now() - cache.ts < cacheTtlMs) {
    return { ...stripEmptyError(cache.data), cached: true };
  }
  const started = Date.now();
  const ua = { 'user-agent': 'MojingOps/1.0.0 (+https://shushu.cyou)' };
  const baseHost = (() => { try { return new URL(base).hostname; } catch { return 'cdn.shushu.cyou'; } })();
  const escRe = (x) => x.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  let manifest = null;
  try { manifest = JSON.parse(await fs.promises.readFile(manifestPath, 'utf8')); } catch { /* ignore */ }
  let html = '';
  try { html = await fs.promises.readFile(downloadHtmlPath, 'utf8'); } catch { /* ignore */ }
  const localCdnLinks = (html.match(new RegExp(`https://${escRe(baseHost)}/files/`, 'g')) || []).length;
  const localOldLinks = (html.match(/https:\/\/shushu\.cyou\/files\//g) || []).length;
  const pageTag = (/页面\s*([0-9.]+)/.exec(html) || [])[1] || '';
  const manifestRaw = manifest ? JSON.stringify(manifest) : '';
  const verCdnLinks = (manifestRaw.match(new RegExp(`https://${escRe(baseHost)}/files/`, 'g')) || []).length;
  const verOldLinks = (manifestRaw.match(/https:\/\/shushu\.cyou\/files\//g) || []).length;

  const getText = async (url, max = 200000) => {
    const t0 = Date.now();
    let last = null;
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        const ctl = new AbortController();
        const timer = setTimeout(() => ctl.abort(), 12000);
        try {
          const r = await fetch(url, { redirect: 'follow', cache: 'no-store', signal: ctl.signal, headers: ua });
          const text = await r.text();
          last = { url, ok: r.ok, code: r.status, ms: Date.now() - t0, text: text.slice(0, max) };
          if (r.ok) return last;
        } finally { clearTimeout(timer); }
      } catch (e) {
        last = { url, ok: false, code: '000', ms: Date.now() - t0, text: '', error: String(e.message || e).slice(0, 120) };
      }
      if (attempt === 0) await new Promise((res) => setTimeout(res, 500));
    }
    return last || { url, ok: false, code: '000', ms: Date.now() - t0, text: '', error: 'probe failed' };
  };
  const makePkgInfo = (name, url, ok, code, ms, cache, cfCache, node, bytes, error) => {
    const nodeHit = cache === 'HIT' || cache === 'STALE';
    const cfHit = cfCache === 'HIT' || cfCache === 'STALE';
    const hit = !!(ok && (nodeHit || cfHit));
    return {
      name, url, ok, code, ms, cache, cfCache, node, bytes,
      nodeHit, cfHit, hit,
      hitSource: nodeHit ? 'origin' : (cfHit ? 'cloudflare' : ''),
      effectiveCache: nodeHit ? cache : (cfHit ? 'HIT(CF边缘)' : (cache || cfCache || '')),
      ...(error ? { error } : {}),
    };
  };
  const parseRawHeaders = (raw) => {
    let status = 0; const h = {};
    for (const line of String(raw || '').split(/\r?\n/)) {
      const m = /^HTTP\/\S+\s+(\d+)/.exec(line.trim());
      if (m) { status = Number(m[1]); for (const k of Object.keys(h)) delete h[k]; continue; }
      const i = line.indexOf(':');
      if (i > 0) h[line.slice(0, i).trim().toLowerCase()] = line.slice(i + 1).trim();
    }
    return { status, h };
  };
  const headPkg = async (url) => {
    const t0 = Date.now();
    const name = (() => { try { return decodeURIComponent(path.basename(new URL(url).pathname)); } catch { return url; } })();
    // 优先 curl -4 强制 IPv4：避免 Node fetch(undici) 在 IPv6 路由抖动时反复挂起导致误报探测失败
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        const cr = await run('curl', ['-4', '-sS', '-I', '--connect-timeout', '5', '--max-time', '10', '-A', ua['user-agent'], url], { timeout: 12000 });
        const { status, h } = parseRawHeaders(cr.out || '');
        if (status) {
          return makePkgInfo(name, url, status >= 200 && status < 400, status, Date.now() - t0,
            String(h['x-cache-status'] || '').toUpperCase(), String(h['cf-cache-status'] || '').toUpperCase(),
            h['x-cdn-node'] || '', Number(h['content-length'] || 0) || null);
        }
      } catch { /* 继续重试或走 fetch 兜底 */ }
      if (attempt === 0) await new Promise((res) => setTimeout(res, 300));
    }
    try {
      const ctl = new AbortController();
      const timer = setTimeout(() => ctl.abort(), 8000);
      try {
        const r = await fetch(url, { method: 'HEAD', redirect: 'follow', cache: 'no-store', signal: ctl.signal, headers: ua });
        return makePkgInfo(name, url, r.ok, r.status, Date.now() - t0,
          String(r.headers.get('x-cache-status') || '').toUpperCase(), String(r.headers.get('cf-cache-status') || '').toUpperCase(),
          r.headers.get('x-cdn-node') || '', Number(r.headers.get('content-length') || 0) || null);
      } finally { clearTimeout(timer); }
    } catch (e) {
      return makePkgInfo(name, url, false, '000', Date.now() - t0, '', '', '', null, String(e.message || e).slice(0, 120));
    }
  };

  const certHost = (() => { try { return new URL(base).hostname; } catch { return 'cdn.shushu.cyou'; } })();
  const certCmd = `echo | timeout 8 openssl s_client -connect ${certHost}:443 -servername ${certHost} 2>/dev/null | openssl x509 -noout -enddate -subject 2>/dev/null`;
  const pkgUrls = manifestPackageUrls(manifest);
  const [health, dl, ver, pkgs, cr] = await Promise.all([
    getText(`${base}/cdn-health`, 64),
    getText(`${base}/download.html`, 400000),
    getText(`${base}/app-version.json`, 100000),
    Promise.all(pkgUrls.map(headPkg)),
    run('bash', ['-lc', certCmd], { timeout: 10000 }).catch(() => ({ out: '' })),
  ]);
  let cert = null;
  const mEnd = /notAfter=(.+)/.exec(String(cr.out || ''));
  if (mEnd) {
    const end = new Date(mEnd[1].trim());
    if (!Number.isNaN(end.getTime())) cert = { notAfter: end.toISOString(), daysLeft: Math.ceil((end.getTime() - Date.now()) / 86400000) };
  }
  const healthOk = health.ok && String(health.text || '').trim() === 'ok';
  const dlCdnLinks = ((dl.text || '').match(new RegExp(`https://${escRe(baseHost)}/files/`, 'g')) || []).length;
  const dlOldLinks = ((dl.text || '').match(/https:\/\/shushu\.cyou\/files\//g) || []).length;
  const dlPageTag = (/页面\s*([0-9.]+)/.exec(dl.text || '') || [])[1] || '';
  let remoteManifest = null;
  try { remoteManifest = JSON.parse(ver.text || ''); } catch { /* ignore */ }
  const remoteRaw = JSON.stringify(remoteManifest || {});
  const remoteCdnLinks = (remoteRaw.match(new RegExp(`https://${escRe(baseHost)}/files/`, 'g')) || []).length;
  const remoteOldLinks = (remoteRaw.match(/https:\/\/shushu\.cyou\/files\//g) || []).length;
  const hitCount = pkgs.filter((p) => p.hit).length;
  const nodeHitCount = pkgs.filter((p) => p.nodeHit).length;
  const cfOnlyHitCount = pkgs.filter((p) => p.hit && !p.nodeHit && p.cfHit).length;
  const cacheDetail = `${hitCount}/${pkgs.length} 已缓存（节点直连命中 ${nodeHitCount} · CF 边缘命中 ${cfOnlyHitCount}）`;
  const nodeName = (pkgs.find((p) => p.node) || {}).node || '';
  const switchOk = localCdnLinks > 0 && verCdnLinks > 0 && verOldLinks === 0 && dlCdnLinks > 0 && remoteCdnLinks > 0 && remoteOldLinks === 0;
  const ok = healthOk && dl.ok && ver.ok && pkgUrls.length > 0 && pkgs.every((p) => p.ok) && switchOk;
  let error = '';
  if (!ok) {
    if (!healthOk) error = '健康检查失败';
    else if (!dl.ok) error = '下载页不可达';
    else if (!ver.ok) error = '版本清单不可达';
    else if (!pkgs.every((p) => p.ok)) error = '安装包探测失败 ' + pkgs.filter((p) => !p.ok).map((p) => p.name).join('、');
    else if (!switchOk) error = '下载链接未全部指向 CDN';
  }
  const data = {
    ts: Date.now(), ok, error, host: baseHost, node: nodeName || defaultNode,
    latencyMs: health.ms != null ? health.ms : Math.max(0, Date.now() - started),
    statusText: ok ? ('在线 · ' + (health.ms != null ? health.ms : 0) + ' ms · 本地直出') : (error || '检测异常'),
    localDirect: true,
    health: { ok: healthOk, code: health.code, ms: health.ms },
    download: { ok: dl.ok, code: dl.code, ms: dl.ms, pageTag: dlPageTag, cdnLinks: dlCdnLinks, oldLinks: dlOldLinks, localPageTag: pageTag, localCdnLinks, localOldLinks },
    version: { ok: ver.ok, code: ver.code, ms: ver.ms, versionName: remoteManifest && remoteManifest.versionName ? remoteManifest.versionName : (manifest && manifest.versionName) || '', cdnLinks: remoteCdnLinks, oldLinks: remoteOldLinks },
    packages: pkgs, packageTotal: pkgs.length, hitCount, nodeHitCount, cfOnlyHitCount, cacheDetail, switchOk, cert,
  };
  cache = { ts: data.ok ? Date.now() : Date.now() - cacheTtlMs + 5000, data };
  // 原生运维 App 把响应顶层只要存在 error 字段（哪怕是空字符串）就当作请求失败，
  // 导致探测正常时「快快 CDN 边缘节点」也显示「检测异常」。成功时不输出 error 字段。
  return stripEmptyError(data);
}


  return { probe, manifestPackageUrls, clearCache() { cache = { ts: 0, data: null }; } };
}
module.exports = { createCdnMonitor };
