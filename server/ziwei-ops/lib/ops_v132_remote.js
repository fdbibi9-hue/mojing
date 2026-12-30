'use strict';

const fs = require('fs');

const APP_REMOTE_CONFIG_FILE = '/opt/ziwei/ziwei-doushu/data/app-remote-config.json';

function clampNum(v, min, max, label) {
  const n = Number(v);
  if (!Number.isFinite(n) || n < min || n > max) {
    throw new Error(`${label} 须在 ${min} ~ ${max} 之间`);
  }
  return Math.round(n * 1000) / 1000;
}

function readJsonSafe(filePath) {
  const raw = fs.readFileSync(filePath, 'utf8');
  const parsed = JSON.parse(raw);
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new Error('远程配置文件格式异常');
  }
  return parsed;
}

function normalizeHintsMap(obj) {
  if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return {};
  const out = {};
  for (const [k, v] of Object.entries(obj)) {
    const key = String(k || '').trim();
    if (!key || key.length > 80) continue;
    if (typeof v === 'string') {
      out[key] = v;
    } else if (v && typeof v === 'object' && !Array.isArray(v)) {
      const nested = {};
      for (const [nk, nv] of Object.entries(v)) {
        if (typeof nv === 'string' || typeof nv === 'number' || typeof nv === 'boolean') {
          nested[String(nk)] = nv;
        }
      }
      out[key] = nested;
    }
  }
  return out;
}

function validateGlassFx(input, existing) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    throw new Error('glassFx 配置必须是对象');
  }
  const base = (existing && typeof existing === 'object' && !Array.isArray(existing)) ? { ...existing } : {};

  const levelsRaw = Array.isArray(input.levels)
    ? input.levels
    : (Array.isArray(base.levels) ? base.levels : [0, 20, 35, 50, 65, 80, 100]);
  const levels = [...new Set(levelsRaw.map((x) => {
    const n = Number(x);
    if (!Number.isInteger(n) || n < 0 || n > 100) {
      throw new Error('特效档位 levels 必须是 0~100 的整数');
    }
    return n;
  }))].sort((a, b) => a - b);
  if (levels.length === 0 || levels.length > 10) {
    throw new Error('特效档位数量须在 1~10 个之间');
  }

  const defaultLevel = input.defaultLevel != null ? Number(input.defaultLevel) : (Number(base.defaultLevel) || levels[0]);
  if (!Number.isInteger(defaultLevel) || !levels.includes(defaultLevel)) {
    throw new Error(`默认档位 ${defaultLevel} 必须在已定义档位 [${levels.join(', ')}] 之中`);
  }

  const merged = {
    ...base,
    enabled: input.enabled != null ? Boolean(input.enabled) : (base.enabled !== false),
    defaultLevel,
    levels,
    allowAutoRecommend: input.allowAutoRecommend != null ? Boolean(input.allowAutoRecommend) : (base.allowAutoRecommend !== false),
    allowAutoDowngrade: input.allowAutoDowngrade != null ? Boolean(input.allowAutoDowngrade) : (base.allowAutoDowngrade !== false),
  };

  // Optional FPS / drop-frame thresholds (tolerant to field naming across app versions)
  for (const field of ['dropFrameThreshold', 'fpsThreshold', 'downgradeFpsThreshold', 'minFps']) {
    if (input[field] !== undefined && input[field] !== null && input[field] !== '') {
      merged[field] = clampNum(input[field], 10, 120, field);
    }
  }
  if (input.downgradeWindowSec !== undefined && input.downgradeWindowSec !== null && input.downgradeWindowSec !== '') {
    merged.downgradeWindowSec = clampNum(input.downgradeWindowSec, 1, 120, '降档监测窗口(秒)');
  }
  if (input.autoStepDown !== undefined && input.autoStepDown !== null) {
    merged.autoStepDown = Boolean(input.autoStepDown);
  }

  // Optional per-theme per-level params validation
  if (input.params !== undefined) {
    if (!input.params || typeof input.params !== 'object' || Array.isArray(input.params)) {
      throw new Error('glassFx.params 格式无效');
    }
    const nextParams = (base.params && typeof base.params === 'object') ? JSON.parse(JSON.stringify(base.params)) : {};
    for (const themeKey of Object.keys(input.params)) {
      const themeObj = input.params[themeKey];
      if (!themeObj || typeof themeObj !== 'object' || Array.isArray(themeObj)) continue;
      if (!nextParams[themeKey] || typeof nextParams[themeKey] !== 'object') nextParams[themeKey] = {};
      for (const lvlKey of Object.keys(themeObj)) {
        const p = themeObj[lvlKey];
        if (!p || typeof p !== 'object' || Array.isArray(p)) continue;
        const cur = (nextParams[themeKey][lvlKey] && typeof nextParams[themeKey][lvlKey] === 'object')
          ? { ...nextParams[themeKey][lvlKey] }
          : {};
        if (p.bgOpacity != null) cur.bgOpacity = clampNum(p.bgOpacity, 0, 1, `${themeKey}[${lvlKey}].bgOpacity`);
        if (p.blurSigma != null) cur.blurSigma = clampNum(p.blurSigma, 0, 60, `${themeKey}[${lvlKey}].blurSigma`);
        if (p.highlight != null) cur.highlight = clampNum(p.highlight, 0, 1, `${themeKey}[${lvlKey}].highlight`);
        if (p.innerShadow != null) cur.innerShadow = clampNum(p.innerShadow, 0, 1, `${themeKey}[${lvlKey}].innerShadow`);
        if (p.floatShadow != null) cur.floatShadow = clampNum(p.floatShadow, 0, 1, `${themeKey}[${lvlKey}].floatShadow`);
        if (p.ambient != null) cur.ambient = clampNum(p.ambient, 0, 1, `${themeKey}[${lvlKey}].ambient`);
        if (p.scrollRange != null) cur.scrollRange = clampNum(p.scrollRange, 0, 2, `${themeKey}[${lvlKey}].scrollRange`);
        nextParams[themeKey][lvlKey] = cur;
      }
    }
    merged.params = nextParams;
  }

  return merged;
}

module.exports = function createOpsV132Remote({ run, writeFileAtomic, configSnapshot, apiBlocklist }) {
  let statusCache = { ts: 0, data: null };

  function readPublicPricing(doc) {
    if (!doc.pricing) return null;
    const pricing = { ...doc.pricing };
    const rules = { ...(pricing.pointRules || {}) };
    try {
      const actual = JSON.parse(fs.readFileSync(process.env.REWARDS_SETTINGS_FILE || '/opt/shushu-auth/rewards-settings.json', 'utf8'));
      for (const k of ['chart','local','quick','full','discount','ziweiSurcharge','hemingSurcharge','checkin','defaultPoints','referralBonus','musicSearchCost']) {
        if (typeof actual[k] === 'number' && Number.isFinite(actual[k])) rules[k] = actual[k];
      }
      rules.verifiedQuick = Math.round(rules.quick * rules.discount * 100) / 100;
      rules.verifiedFull = Math.round(rules.full * rules.discount * 100) / 100;
    } catch {}
    pricing.pointRules = rules;
    return pricing;
  }

  function readAppRemoteConfig() {
    const doc = readJsonSafe(APP_REMOTE_CONFIG_FILE);
    const stat = fs.statSync(APP_REMOTE_CONFIG_FILE);
    const hintKey = doc.beginnerHints ? 'beginnerHints'
      : (doc.onboardingHints ? 'onboardingHints'
        : (doc.noviceHints ? 'noviceHints' : 'onboardingHints'));
    return {
      ok: true,
      file: APP_REMOTE_CONFIG_FILE,
      updatedAt: stat.mtime.toISOString(),
      schema: doc.schema || 1,
      glassFx: (doc.glassFx && typeof doc.glassFx === 'object') ? doc.glassFx : {},
      hintFieldKey: hintKey,
      hints: normalizeHintsMap(doc[hintKey]),
      copy: normalizeHintsMap(doc.copy),
      reminders: normalizeHintsMap(doc.reminders),
      availableKeys: Object.keys(doc),
      purchasePackages: doc.purchasePackages || [],
      modelGroupPackages: doc.modelGroupPackages || [],
      pricing: readPublicPricing(doc),
    };
  }

  function saveAppRemoteConfig(body) {
    if (!body || typeof body !== 'object' || Array.isArray(body)) {
      throw new Error('请求体无效');
    }
    // Re-read fresh file right before writing so concurrent tasks' fields are never overwritten
    const doc = readJsonSafe(APP_REMOTE_CONFIG_FILE);
    const changed = [];

    if (body.glassFx !== undefined) {
      doc.glassFx = validateGlassFx(body.glassFx, doc.glassFx);
      changed.push('glassFx');
    }

    const hintKey = (typeof body.hintFieldKey === 'string' && /^[a-zA-Z0-9_]{2,40}$/.test(body.hintFieldKey))
      ? body.hintFieldKey
      : (doc.beginnerHints ? 'beginnerHints' : 'onboardingHints');

    if (body.hints !== undefined) {
      if (!body.hints || typeof body.hints !== 'object' || Array.isArray(body.hints)) {
        throw new Error('新手提示文案 hints 必须是对象');
      }
      const nextHints = (doc[hintKey] && typeof doc[hintKey] === 'object' && !Array.isArray(doc[hintKey]))
        ? { ...doc[hintKey] }
        : {};
      for (const [k, v] of Object.entries(body.hints)) {
        const key = String(k || '').trim();
        if (!key || key.length > 80) throw new Error(`提示键名不合法：${key}`);
        if (v === null) {
          delete nextHints[key];
          continue;
        }
        const text = String(v).trim();
        if (text.length > 600) throw new Error(`提示文案「${key}」超过 600 字上限`);
        nextHints[key] = text;
      }
      doc[hintKey] = nextHints;
      changed.push(hintKey);
    }

    if (body.copy !== undefined) {
      if (!body.copy || typeof body.copy !== 'object' || Array.isArray(body.copy)) {
        throw new Error('copy 文案必须是对象');
      }
      const nextCopy = (doc.copy && typeof doc.copy === 'object' && !Array.isArray(doc.copy))
        ? { ...doc.copy }
        : {};
      for (const [k, v] of Object.entries(body.copy)) {
        const key = String(k || '').trim();
        if (!key || key.length > 80) continue;
        const text = String(v ?? '').trim();
        if (text.length > 600) throw new Error(`文案「${key}」超过 600 字上限`);
        nextCopy[key] = text;
      }
      doc.copy = nextCopy;
      changed.push('copy');
    }

    if (body.reminders !== undefined) {
      if (!body.reminders || typeof body.reminders !== 'object' || Array.isArray(body.reminders)) {
        throw new Error('reminders 提醒文案必须是对象');
      }
      const nextRem = (doc.reminders && typeof doc.reminders === 'object' && !Array.isArray(doc.reminders))
        ? JSON.parse(JSON.stringify(doc.reminders))
        : {};
      for (const [k, v] of Object.entries(body.reminders)) {
        const key = String(k || '').trim();
        if (!key || key.length > 80) continue;
        if (v && typeof v === 'object' && !Array.isArray(v)) {
          const item = (nextRem[key] && typeof nextRem[key] === 'object') ? { ...nextRem[key] } : {};
          if (v.title != null) item.title = String(v.title).trim().slice(0, 120);
          if (v.text != null) item.text = String(v.text).trim().slice(0, 600);
          nextRem[key] = item;
        } else if (typeof v === 'string') {
          nextRem[key] = v.trim().slice(0, 600);
        }
      }
      doc.reminders = nextRem;
      changed.push('reminders');
    }

    if (!changed.length) {
      throw new Error('没有检测到需要保存的配置变更');
    }

    try {
      if (typeof configSnapshot === 'function') {
        configSnapshot(`运维 App 热更新 (${changed.join(',')})`);
      }
    } catch {}

    writeFileAtomic(APP_REMOTE_CONFIG_FILE, JSON.stringify(doc, null, 2) + '\n', 0o644);
    const stat = fs.statSync(APP_REMOTE_CONFIG_FILE);
    return {
      ok: true,
      changed,
      updatedAt: stat.mtime.toISOString(),
      glassFx: doc.glassFx,
      hintFieldKey: hintKey,
      hints: normalizeHintsMap(doc[hintKey]),
      copy: normalizeHintsMap(doc.copy),
      reminders: normalizeHintsMap(doc.reminders),
    };
  }

  async function probeUrl(key, name, url) {
    const t0 = Date.now();
    const r = await run('curl', ['-sS', '-o', '/dev/null', '-w', '%{http_code}', '--max-time', '8', url], { timeout: 10000 })
      .catch(() => ({ out: '000' }));
    const code = Number(String(r.out || '').trim()) || 0;
    return {
      key,
      name,
      url,
      code,
      ms: Date.now() - t0,
      ok: code >= 200 && code < 400,
    };
  }

  async function readKbStatus() {
    try {
      const r = await run('curl', ['-sS', '--max-time', '6', 'http://127.0.0.1:3000/api/knowledge/dataset'], { timeout: 8000 });
      const data = JSON.parse(String(r.out || '{}'));
      const datasets = Array.isArray(data.datasets)
        ? data.datasets
        : (Array.isArray(data.items) ? data.items : (Array.isArray(data.entries) ? data.entries : []));
      const categorySet = new Set();
      const byCategory = {};
      let articleCount = 0;
      if (Array.isArray(data.categories)) {
        for (const c of data.categories) {
          const cname = typeof c === 'string' ? c : (c && (c.name || c.title || c.id) ? String(c.name || c.title || c.id) : '');
          if (cname) categorySet.add(cname);
        }
      }
      for (const item of datasets) {
        if (!item || typeof item !== 'object') continue;
        const cat = String(item.category || item.group || '未分类').trim() || '未分类';
        categorySet.add(cat);
        byCategory[cat] = (byCategory[cat] || 0) + 1;
        if (typeof item.count === 'number') articleCount += item.count;
        else if (Array.isArray(item.items)) articleCount += item.items.length;
        else if (Array.isArray(item.entries)) articleCount += item.entries.length;
        else articleCount += 1;
      }
      const totalItems = Number(data.total) || datasets.length;
      return {
        ok: true,
        categoryCount: categorySet.size,
        datasetCount: totalItems,
        entryCount: Math.max(totalItems, articleCount),
        categories: [...categorySet],
        byCategory,
        source: '/api/knowledge/dataset',
      };
    } catch (e) {
      return {
        ok: false,
        categoryCount: 0,
        datasetCount: 0,
        entryCount: 0,
        categories: [],
        byCategory: {},
        error: String((e && e.message) || e).slice(0, 160),
      };
    }
  }

  async function readFlutterLatest() {
    try {
      const r = await run('curl', ['-sS', '--max-time', '6', 'http://127.0.0.1:3000/api/app/flutter-latest'], { timeout: 8000 });
      const data = JSON.parse(String(r.out || '{}'));
      return {
        ok: Boolean(data && (data.codeVersion || data.version)),
        codeVersion: String(data.codeVersion || data.version || ''),
        versionCode: Number(data.versionCode || 0) || 0,
        resourceVersion: String(data.resourceVersion || ''),
        apkSizeArm64: String(data.apkSizeArm64 || data.apkSize || ''),
        apkUrlArm64: String(data.apkUrlArm64 || data.apkUrl || ''),
        downloadPage: String(data.downloadPage || 'https://shushu.cyou/download.html'),
        notes: String(data.notes || ''),
      };
    } catch (e) {
      return {
        ok: false,
        codeVersion: '',
        versionCode: 0,
        resourceVersion: '',
        error: String((e && e.message) || e).slice(0, 160),
      };
    }
  }

  async function getMojingStatus(forceRefresh) {
    const now = Date.now();
    if (!forceRefresh && statusCache.data && (now - statusCache.ts) < 20000) {
      return { ...statusCache.data, cached: true };
    }
    const [kb, release, home, download, lite, blocklist] = await Promise.all([
      readKbStatus(),
      readFlutterLatest(),
      probeUrl('home', '官网首页', 'https://shushu.cyou/'),
      probeUrl('download', '下载页', 'https://shushu.cyou/download.html'),
      probeUrl('lite', '在线简易版 (/lite)', 'https://shushu.cyou/lite'),
      typeof apiBlocklist === 'function' ? apiBlocklist().catch(() => null) : Promise.resolve(null),
    ]);

    const sites = [home, download, lite];
    const result = {
      ok: true,
      checkedAt: new Date().toISOString(),
      cached: false,
      knowledgeBase: kb,
      release,
      sites,
      sitesOk: sites.every((s) => s.ok),
      fail2ban: blocklist ? {
        active: Boolean(blocklist.fail2banActive),
        currentBanned: Number(blocklist.fail2banCurrentBanned || 0),
        totalBanned: Number(blocklist.fail2banTotalBanned || 0),
        jailCount: Array.isArray(blocklist.jails) ? blocklist.jails.length : 0,
      } : null,
    };
    statusCache = { ts: now, data: result };
    return result;
  }

  return {
    readAppRemoteConfig,
    saveAppRemoteConfig,
    getMojingStatus,
  };
};
