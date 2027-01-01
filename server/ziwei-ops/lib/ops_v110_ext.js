'use strict';

const fs = require('fs');
const path = require('path');
const os = require('os');

module.exports = function createOpsV110Ext({
  dataDir,
  run,
  proxyAdmin,
  fakaCoupons,
  apiDataNode,
  apiModelProbe,
  publicModelPool,
  apiList,
  json,
  readJsonBody,
  currentSession,
}) {
  const GRANTS_FILE = path.join(dataDir, 'coupon-grants.json');
  const ANNOUNCE_FILE = path.join(dataDir, 'announcements.json');

  function readJsonFile(file, fallback) {
    try {
      return JSON.parse(fs.readFileSync(file, 'utf8'));
    } catch {
      return fallback;
    }
  }

  function writeJsonFile(file, obj) {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, JSON.stringify(obj, null, 2), { mode: 0o600 });
  }

  function parseMemInfo() {
    try {
      const raw = fs.readFileSync('/proc/meminfo', 'utf8');
      const map = {};
      for (const line of raw.split('\n')) {
        const m = /^(\w+):\s+(\d+)/.exec(line);
        if (m) map[m[1]] = Number(m[2]) * 1024;
      }
      const memTotal = map.MemTotal || os.totalmem();
      const memAvail = map.MemAvailable || os.freemem();
      const memUsed = Math.max(0, memTotal - memAvail);
      const swapTotal = map.SwapTotal || 0;
      const swapFree = map.SwapFree || 0;
      const swapUsed = Math.max(0, swapTotal - swapFree);
      return {
        memTotal,
        memUsed,
        memPct: memTotal > 0 ? Math.round((memUsed / memTotal) * 1000) / 10 : 0,
        swapTotal,
        swapUsed,
        swapPct: swapTotal > 0 ? Math.round((swapUsed / swapTotal) * 1000) / 10 : 0,
      };
    } catch {
      const total = os.totalmem();
      const used = Math.max(0, total - os.freemem());
      return {
        memTotal: total,
        memUsed: used,
        memPct: total > 0 ? Math.round((used / total) * 1000) / 10 : 0,
        swapTotal: 0,
        swapUsed: 0,
        swapPct: 0,
      };
    }
  }

  async function handleSystemDetails() {
    const mem = parseMemInfo();
    const [dfRes, psRes, ssRes, nodeRes, musicRes] = await Promise.all([
      run('df', ['-hP', '-x', 'tmpfs', '-x', 'devtmpfs', '-x', 'overlay'], { timeout: 5000 }).catch(() => ({ out: '' })),
      run('ps', ['-eo', 'pid,comm,%cpu,%mem', '--sort=-%cpu'], { timeout: 5000 }).catch(() => ({ out: '' })),
      run('ss', ['-tlnp'], { timeout: 5000 }).catch(() => ({ out: '' })),
      apiDataNode(true).catch((e) => ({ ok: false, error: String((e && e.message) || e) })),
      run('curl', ['-sS', '--max-time', '6', '-H', 'Origin: https://shushu.cyou', '-H', 'Referer: https://shushu.cyou/', '-w', '\n%{http_code}', 'http://127.0.0.1:3000/api/music/default'], { timeout: 8000 }).catch(() => ({ out: '000' })),
    ]);

    const disks = String(dfRes.out || '').trim().split('\n').slice(1).map((line) => {
      const parts = line.trim().split(/\s+/);
      if (parts.length < 6) return null;
      return {
        fs: parts[0],
        size: parts[1],
        used: parts[2],
        avail: parts[3],
        usePct: parts[4],
        mount: parts.slice(5).join(' '),
      };
    }).filter(Boolean);

    const processes = String(psRes.out || '').trim().split('\n').slice(1, 11).map((line) => {
      const parts = line.trim().split(/\s+/);
      if (parts.length < 4) return null;
      return {
        pid: Number(parts[0]) || 0,
        name: parts[1],
        cpu: Number(parts[2]) || 0,
        mem: Number(parts[3]) || 0,
      };
    }).filter(Boolean);

    const ports = String(ssRes.out || '').trim().split('\n').slice(1).map((line) => {
      const parts = line.trim().split(/\s+/);
      if (parts.length < 5) return null;
      const procMatch = /"([^"]+)"/.exec(line);
      return {
        local: parts[3],
        process: procMatch ? procMatch[1] : '',
      };
    }).filter(Boolean);

    const musicRaw = String(musicRes.out || '').trim();
    const musicNl = musicRaw.lastIndexOf('\n');
    const musicHttp = Number((musicNl >= 0 ? musicRaw.slice(musicNl + 1) : musicRaw).trim()) || 0;
    let musicBody = {};
    try { musicBody = JSON.parse(musicNl >= 0 ? musicRaw.slice(0, musicNl) : '{}') || {}; } catch { musicBody = {}; }
    const musicLevel = String(musicBody.level || '');
    const musicVipOk = musicHttp >= 200 && musicHttp < 300 && !!musicBody.url;
    const musicLevelText = ({ exhigh: '极高音质', lossless: '无损音质', hires: '高解析音质', higher: '较高音质', standard: '标准音质' })[musicLevel] || (musicLevel ? musicLevel : '');
    return {
      hostname: os.hostname(),
      cpus: os.cpus().length,
      loadavg: os.loadavg().map((n) => Math.round(n * 100) / 100),
      uptimeSec: Math.round(os.uptime()),
      memory: mem,
      disks,
      processes,
      ports,
      dataNode: nodeRes,
      musicService: {
        ok: musicVipOk,
        httpStatus: musicHttp,
        level: musicLevel,
        ms: null,
        label: musicVipOk ? ('在线 · 会员音源正常' + (musicLevelText ? ' · ' + musicLevelText : '')) : (musicHttp === 403 ? '接口拒绝访问' : '会员音源暂不可用'),
      },
      musicVip: {
        ok: musicVipOk,
        httpStatus: musicHttp,
        level: musicLevel,
        label: musicVipOk ? ('在线 · 会员音源正常' + (musicLevelText ? ' · ' + musicLevelText : '')) : '会员音源暂不可用',
      },
    };
  }

  async function handle(req, res, p, u) {
    // 1. Promo Redemption Codes (backed by real shushu-auth /admin/redemption-codes)
    if (p === '/api/promo/codes' && req.method === 'GET') {
      const limit = Number(u.searchParams.get('limit')) || 100;
      const statusFilter = String(u.searchParams.get('status') || 'all');
      const q = String(u.searchParams.get('q') || '').trim().toLowerCase();
      const r = await proxyAdmin('/admin/redemption-codes?limit=' + Math.min(200, Math.max(1, limit)));
      if (r.status >= 400) return json(res, r.status, r.data);
      const all = Array.isArray(r.data && r.data.items) ? r.data.items : [];
      const activeCount = all.filter((x) => x.active).length;
      const totalUses = all.reduce((acc, x) => acc + (Number(x.usedCount) || 0), 0);
      const items = all.filter((x) => {
        if (statusFilter === 'active' && !x.active) return false;
        if (statusFilter === 'inactive' && x.active) return false;
        if (q && !String(x.code || '').toLowerCase().includes(q) && !String(x.note || '').toLowerCase().includes(q)) return false;
        return true;
      });
      return json(res, 200, {
        items,
        stats: {
          total: all.length,
          active: activeCount,
          inactive: all.length - activeCount,
          totalUses,
        },
      });
    }

    if (p === '/api/promo/codes/create' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const points = Number(body.points) || 100;
      const count = Math.max(1, Math.min(50, Number(body.count) || 1));
      const maxUses = Math.max(1, Math.min(10000, Number(body.maxUses) || 1));
      const prefix = String(body.prefix || '').trim().slice(0, 12);
      const noteParts = [];
      if (prefix) noteParts.push('[' + prefix + ']');
      if (body.vipDays && Number(body.vipDays) > 0) noteParts.push('VIP ' + Number(body.vipDays) + '天');
      if (body.note) noteParts.push(String(body.note).trim());
      const vipDays = Math.max(0, Math.min(3650, Number(body.vipDays) || 0));
      const vipLevel = Number(body.vipLevel) === 2 ? 2 : 1;
      const payload = {
        points,
        count,
        maxUses,
        note: noteParts.join(' ').slice(0, 120),
      };
      if (vipDays > 0) {
        payload.vipDays = vipDays;
        payload.vipLevel = vipLevel;
      }
      if (body.expiresDays && Number(body.expiresDays) > 0) {
        payload.expiresAt = new Date(Date.now() + Number(body.expiresDays) * 86400000).toISOString();
      } else if (body.expiresAt) {
        payload.expiresAt = String(body.expiresAt);
      }
      const r = await proxyAdmin('/admin/redemption-codes', 'POST', payload);
      if (r.status >= 400) return json(res, r.status, r.data);
      const created = Array.isArray(r.data)
        ? r.data
        : (Array.isArray(r.data && r.data.items)
            ? r.data.items
            : (Array.isArray(r.data && r.data.codes) ? r.data.codes : (r.data && r.data.code ? [r.data] : [])));
      const codes = created.map((x) => (typeof x === 'string' ? x : String(x.code || ''))).filter(Boolean);
      return json(res, 200, { ok: true, count: codes.length || count, codes, items: created, raw: r.data });
    }

    if (p === '/api/promo/codes/revoke' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body || !body.id) return json(res, 400, { error: 'missing id' });
      const id = Number(body.id);
      if (!Number.isInteger(id) || id <= 0) return json(res, 400, { error: 'bad id' });
      const method = body.hardDelete ? 'DELETE' : 'PATCH';
      const r = await proxyAdmin('/admin/redemption-codes/' + id, method, body.hardDelete ? undefined : { active: false });
      return json(res, r.status, r.status < 400 ? { ok: true, id, data: r.data } : r.data);
    }

    // 2. Promo Coupons (backed by real acg_faka.acg_coupon via fakaCoupons + grant ledger)
    if (p === '/api/promo/coupons' && req.method === 'GET') {
      try {
        const d = await fakaCoupons.list({
          q: u.searchParams.get('q') || '',
          status: u.searchParams.get('status'),
          limit: u.searchParams.get('limit') || 100,
        });
        const grants = readJsonFile(GRANTS_FILE, []);
        return json(res, 200, { ...d, grants: grants.slice(0, 80) });
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '读取优惠券失败' });
      }
    }

    if (p === '/api/promo/coupons/create' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      try {
        const actor = (currentSession(req) || {}).u || 'ops';
        const input = { ...body };
        if (!input.expireTime && Number(input.expireDays) > 0) {
          const dt = new Date(Date.now() + Number(input.expireDays) * 86400000);
          const pad = (n) => String(n).padStart(2, '0');
          input.expireTime = dt.getFullYear() + '-' + pad(dt.getMonth() + 1) + '-' + pad(dt.getDate()) + ' ' + pad(dt.getHours()) + ':' + pad(dt.getMinutes()) + ':' + pad(dt.getSeconds());
        }
        const created = await fakaCoupons.create(input, actor);
        return json(res, 200, { ok: true, ...created });
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '创建优惠券失败' });
      }
    }

    if (p === '/api/promo/coupons/grant' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const target = String(body.target || body.email || body.userId || '').trim();
      if (!target) return json(res, 400, { error: '请填写目标用户 ID 或邮箱' });
      try {
        const actor = (currentSession(req) || {}).u || 'ops';
        const uRes = await proxyAdmin('/admin/users?limit=20&q=' + encodeURIComponent(target));
        const users = Array.isArray(uRes.data && uRes.data.items) ? uRes.data.items : [];
        const matched = users.find((x) => String(x.id) === target || String(x.email || '').toLowerCase() === target.toLowerCase()) || users[0];
        if (!matched) return json(res, 404, { error: '未找到匹配的用户：' + target });

        const noteText = ('定向发放给 ' + (matched.email || ('#' + matched.id)) + (body.note ? (' · ' + String(body.note).trim()) : '')).slice(0, 120);
        const couponInput = {
          mode: body.mode != null ? Number(body.mode) : 0,
          money: Number(body.money) || 5,
          num: 1,
          life: Number(body.life) || 1,
          prefix: String(body.prefix || 'VIP').slice(0, 8),
          note: noteText,
        };
        if (Number(body.expireDays) > 0) {
          const dt = new Date(Date.now() + Number(body.expireDays) * 86400000);
          const pad = (n) => String(n).padStart(2, '0');
          couponInput.expireTime = dt.getFullYear() + '-' + pad(dt.getMonth() + 1) + '-' + pad(dt.getDate()) + ' ' + pad(dt.getHours()) + ':' + pad(dt.getMinutes()) + ':' + pad(dt.getSeconds());
        }
        const created = await fakaCoupons.create(couponInput, actor);
        const code = (created.codes && created.codes[0]) || '';

        // Optional bonus points direct credit
        let bonusCredited = 0;
        if (Number(body.bonusPoints) > 0) {
          const pts = Math.round(Number(body.bonusPoints));
          await proxyAdmin('/admin/users/' + matched.id + '/points', 'POST', {
            amount: pts,
            delta: pts,
            note: '优惠券发放附赠积分 (' + code + ')',
            reason: '优惠券发放附赠积分',
          });
          bonusCredited = pts;
        }

        const record = {
          at: new Date().toISOString(),
          actor,
          userId: matched.id,
          email: matched.email || '',
          code,
          mode: couponInput.mode,
          money: couponInput.money,
          bonusPoints: bonusCredited,
          note: String(body.note || '').trim(),
        };
        const grants = readJsonFile(GRANTS_FILE, []);
        grants.unshift(record);
        writeJsonFile(GRANTS_FILE, grants.slice(0, 200));

        return json(res, 200, { ok: true, grant: record });
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '定向发放失败' });
      }
    }

    if (p === '/api/promo/coupons/revoke' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body) return json(res, 400, { error: 'bad json' });
      const ids = Array.isArray(body.ids) ? body.ids : (body.id ? [Number(body.id)] : []);
      if (!ids.length) return json(res, 400, { error: 'missing ids' });
      try {
        const result = body.hardDelete
          ? await fakaCoupons.remove({ ids })
          : await fakaCoupons.lock({ ids });
        return json(res, 200, { ok: true, ...result });
      } catch (e) {
        return json(res, e.status || 500, { error: e.message || '作废优惠券失败' });
      }
    }

    // 3. System Details (CPU/Mem/Swap/Disks/Top Processes/Ports/DataNode/Music)
    if (p === '/api/system/details' && req.method === 'GET') {
      return json(res, 200, await handleSystemDetails());
    }

    // 4. Announcements (GET / POST)
    if (p === '/api/announcements' && req.method === 'GET') {
      const items = readJsonFile(ANNOUNCE_FILE, []);
      return json(res, 200, { items });
    }
    if (p === '/api/announcements' && req.method === 'POST') {
      const body = await readJsonBody(req);
      if (!body || !String(body.title || '').trim()) return json(res, 400, { error: '请输入公告标题' });
      const actor = (currentSession(req) || {}).u || 'ops';
      const items = readJsonFile(ANNOUNCE_FILE, []);
      const rec = {
        id: Date.now(),
        title: String(body.title).trim().slice(0, 120),
        body: String(body.body || '').trim().slice(0, 2000),
        level: ['info', 'warn', 'critical'].includes(body.level) ? body.level : 'info',
        active: body.active !== false,
        publishedBy: actor,
        updatedAt: new Date().toISOString(),
      };
      items.unshift(rec);
      writeJsonFile(ANNOUNCE_FILE, items.slice(0, 50));
      return json(res, 200, { ok: true, item: rec, items: items.slice(0, 50) });
    }

    // 5. Trigger Manual Safe Backup
    if (p === '/api/backups/trigger' && req.method === 'POST') {
      const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
      const dest = '/opt/ziwei/backup/manual-ops-' + stamp;
      fs.mkdirSync(dest, { recursive: true });
      await run('cp', ['-a', dataDir, path.join(dest, 'ops-data')], { timeout: 15000 });
      await run('cp', ['-a', '/opt/ziwei/ziwei-doushu/public/app-version.json', path.join(dest, 'app-version.json')], { timeout: 5000 }).catch(() => {});
      return json(res, 200, { ok: true, path: dest, createdAt: new Date().toISOString() });
    }

    // 6. Batch Model Probe (all whitelisted models with 4-way concurrency)
    if (p === '/api/model-pool/probe-all' && req.method === 'POST') {
      const pool = publicModelPool();
      const apis = apiList();
      const idSet = new Set();
      for (const a of (Array.isArray(apis) ? apis : [])) {
        if (a && typeof a.id === 'string' && a.id.includes('|')) idSet.add(a.id.trim());
      }
      const flat = (x) => (Array.isArray(x) ? x.flat(Infinity) : []).filter((s) => typeof s === 'string' && s.includes('|'));
      for (const id of [...flat(pool.smartQueue), ...flat(pool.text), ...flat(pool.vision)]) idSet.add(id.trim());
      const ids = Array.from(idSet);
      const results = {};
      let idx = 0;
      const worker = async () => {
        while (idx < ids.length) {
          const id = ids[idx++];
          const cut = id.lastIndexOf('|');
          const model = id.slice(0, cut);
          const provider = id.slice(cut + 1);
          try {
            results[id] = await apiModelProbe({ id, provider, model });
          } catch (e) {
            results[id] = { ok: false, message: String((e && e.message) || e).slice(0, 120) };
          }
        }
      };
      await Promise.all([worker(), worker(), worker(), worker()]);
      const okCount = Object.values(results).filter((r) => r && r.ok).length;
      return json(res, 200, { ok: true, total: ids.length, okCount, results });
    }

    return null;
  }

  return { handle };
};
