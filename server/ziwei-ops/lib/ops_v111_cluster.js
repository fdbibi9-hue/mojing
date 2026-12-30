'use strict';

const fs = require('fs');
const os = require('os');

const DATA_SSH = ['-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10', '-i', '/root/.ssh/id_ed25519_data_node', 'root@10.0.0.20'];
const CDN_RSYNC_SSH = 'ssh -i /root/.ssh/id_ed25519_data_node -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=15';

function fmtBytes(n) {
  n = Number(n) || 0;
  if (n < 1024) return n + ' B';
  if (n < 1024 * 1024) return (n / 1024).toFixed(1) + ' KB';
  if (n < 1024 * 1024 * 1024) return (n / (1024 * 1024)).toFixed(1) + ' MB';
  return (n / (1024 * 1024 * 1024)).toFixed(2) + ' GB';
}

function readMem() {
  try {
    const txt = fs.readFileSync('/proc/meminfo', 'utf8');
    const get = (k) => { const m = new RegExp('^' + k + ':\\s+(\\d+)', 'm').exec(txt); return m ? Number(m[1]) : 0; };
    const total = get('MemTotal');
    const avail = get('MemAvailable');
    const st = get('SwapTotal');
    const sf = get('SwapFree');
    return {
      memPct: total ? Math.round(((total - avail) / total) * 1000) / 10 : 0,
      swapPct: st ? Math.round(((st - sf) / st) * 1000) / 10 : 0,
    };
  } catch { return { memPct: 0, swapPct: 0 }; }
}

function parseDf(out) {
  const lines = String(out || '').trim().split('\n');
  const row = lines[1] ? lines[1].trim().split(/\s+/) : [];
  if (row.length < 5) return null;
  return { size: row[1], used: row[2], avail: row[3], usePct: row[4] };
}

module.exports = function createOpsV111Cluster({ run, json, apiDataNode }) {
  let cache = { ts: 0, data: null };
  const jobs = { sync: { running: false, last: null }, archive: { running: false, last: null } };

  async function probeHttp(url, headers) {
    const t0 = Date.now();
    const args = ['-sS', '-o', '/dev/null', '-w', '%{http_code}', '--max-time', '8'];
    for (const h of headers || []) args.push('-H', h);
    args.push(url);
    const r = await run('curl', args, { timeout: 10000 }).catch(() => ({ out: '000' }));
    const code = Number(String(r.out || '').trim()) || 0;
    return { code, ms: Date.now() - t0, ok: code > 0 && code < 500 };
  }

  async function mainNode() {
    const [df, pgLocal, pgTunnel, svc] = await Promise.all([
      run('df', ['-hP', '/'], { timeout: 5000 }).catch(() => ({ out: '' })),
      run('systemctl', ['is-active', 'postgresql'], { timeout: 5000 }).catch(() => ({ out: '' })),
      run('bash', ['-c', 'timeout 4 bash -c "</dev/tcp/127.0.0.1/15432" && echo ok || echo fail'], { timeout: 6000 }).catch(() => ({ out: 'fail' })),
      run('systemctl', ['is-active', 'ziwei', 'shushu-auth', 'ziwei-ops', 'nginx', 'shushu-db-tunnel', 'mojing-faka-db-tunnel'], { timeout: 6000 }).catch(() => ({ out: '' })),
    ]);
    const names = ['墨荆主站服务', '账号与积分服务', '运维面板服务', '网站网关服务', '主库内网隧道', '发卡库内网隧道'];
    const states = String(svc.out || '').trim().split('\n');
    const services = names.map((label, i) => ({ label, ok: (states[i] || '').trim() === 'active', state: (states[i] || '').trim() === 'active' ? '运行中' : '异常' }));
    const disk = parseDf(df.out);
    const mem = readMem();
    const tunnelOk = String(pgTunnel.out || '').includes('ok');
    const localPg = String(pgLocal.out || '').trim();
    const ok = services.slice(0, 4).every((s) => s.ok) && tunnelOk;
    return {
      id: 'main',
      name: '阿里云主服',
      role: '动态核心',
      host: '10.0.0.10',
      ok,
      statusText: ok ? '在线 · 动态接口正常' : '部分服务异常',
      hostname: os.hostname(),
      disk,
      diskText: disk ? ('磁盘已用 ' + disk.usePct + ' · 剩余 ' + disk.avail) : '磁盘未知',
      memPct: mem.memPct,
      swapPct: mem.swapPct,
      memText: '内存 ' + mem.memPct + '% · 交换分区 ' + mem.swapPct + '%',
      uptimeSec: Math.round(os.uptime()),
      services,
      localPostgres: localPg === 'active' ? '运行中' : '已停用',
      authDbTunnel: tunnelOk ? '正常 · 经 127.0.0.1:15432 连接数据服认证库' : '异常 · 认证库隧道不可达',
      authDbTunnelOk: tunnelOk,
    };
  }

  async function dataNode() {
    const script = [
      'echo HOST=$(hostname)',
      'echo DF=$(df -hP / | awk "NR==2{print \\$2\\"|\\"\\$3\\"|\\"\\$4\\"|\\"\\$5}")',
      'echo PG=$(docker inspect -f "{{.State.Status}}" shushu-pg 2>/dev/null || echo missing)',
      'echo MY=$(docker inspect -f "{{.State.Status}}" shushu-mysql 2>/dev/null || echo missing)',
      'for d in main cdn data; do echo "LOG_$d=$(ls -1 /opt/shushu-logs/$d/*.tar.gz 2>/dev/null | wc -l)|$(du -sb /opt/shushu-logs/$d 2>/dev/null | cut -f1)|$(ls -1t /opt/shushu-logs/$d/*.tar.gz 2>/dev/null | head -n1 | xargs -r stat -c %Y)|$(ls -1t /opt/shushu-logs/$d/*.tar.gz 2>/dev/null | head -n1 | xargs -r stat -c %s)"; done',
    ].join('; ');
    const t0 = Date.now();
    const [sshRes, classics, node] = await Promise.all([
      run('ssh', [...DATA_SSH, script], { timeout: 20000 }).catch((e) => ({ err: e, out: '' })),
      probeHttp('http://10.0.0.20:8088/'),
      apiDataNode ? apiDataNode(false).catch(() => null) : Promise.resolve(null),
    ]);
    const kv = {};
    for (const line of String(sshRes.out || '').split('\n')) {
      const i = line.indexOf('=');
      if (i > 0) kv[line.slice(0, i).trim()] = line.slice(i + 1).trim();
    }
    const reachable = !!kv.HOST;
    const dfp = String(kv.DF || '').split('|');
    const disk = dfp.length >= 4 ? { size: dfp[0], used: dfp[1], avail: dfp[2], usePct: dfp[3] } : null;
    const logs = {};
    let latestTs = 0;
    let totalBytes = 0;
    let totalFiles = 0;
    for (const d of ['main', 'cdn', 'data']) {
      const p = String(kv['LOG_' + d] || '').split('|');
      const files = Number(p[0]) || 0;
      const bytes = Number(p[1]) || 0;
      const ts = (Number(p[2]) || 0) * 1000;
      logs[d] = { files, bytes, bytesText: fmtBytes(bytes), latestAt: ts ? new Date(ts).toISOString() : null, latestBytes: Number(p[3]) || 0 };
      totalFiles += files;
      totalBytes += bytes;
      if (ts > latestTs) latestTs = ts;
    }
    const pgOk = kv.PG === 'running';
    const myOk = kv.MY === 'running';
    const classicsOk = classics.ok;
    const ok = reachable && pgOk && myOk && classicsOk;
    const latencyMs = node && node.ok && node.latencyMs != null ? Number(node.latencyMs) : (Date.now() - t0);
    return {
      id: 'data',
      name: '内网数据服',
      role: '数据库 + 日志 + 典籍',
      host: '10.0.0.20',
      ok,
      reachable,
      latencyMs,
      statusText: ok ? ('在线 · 延迟 ' + latencyMs + ' ms') : (reachable ? '在线 · 部分组件异常' : '不可达'),
      disk,
      diskText: disk ? ('磁盘已用 ' + disk.usePct + ' · 剩余 ' + disk.avail) : '磁盘未知',
      postgres: { ok: pgOk, label: '认证数据库 PostgreSQL', state: pgOk ? '运行中' : (kv.PG || '未知') },
      mysql: { ok: myOk, label: '支付数据库 MySQL', state: myOk ? '运行中' : (kv.MY || '未知') },
      classics: { ok: classicsOk, label: '典籍数据服务 8088', state: classicsOk ? '运行中' : '异常', httpStatus: classics.code, ms: classics.ms },
      logs: {
        groups: logs,
        totalFiles,
        totalBytes,
        totalBytesText: fmtBytes(totalBytes),
        latestAt: latestTs ? new Date(latestTs).toISOString() : null,
        latestText: latestTs ? new Date(latestTs + 8 * 3600 * 1000).toISOString().replace('T', ' ').slice(0, 16) : '暂无归档',
      },
    };
  }

  async function cdnNode() {
    const list = async (dir) => {
      const r = await run('rsync', ['--list-only', '-e', CDN_RSYNC_SSH, 'root@198.51.100.20:' + dir], { timeout: 30000 }).catch(() => ({ err: true, out: '' }));
      if (r.err) return null;
      let files = 0;
      let bytes = 0;
      for (const line of String(r.out || '').split('\n')) {
        const m = /^-[rwx-]{9}\s+([\d,]+)\s/.exec(line.trim());
        if (m) { files += 1; bytes += Number(m[1].replace(/,/g, '')) || 0; }
      }
      return { files, bytes, bytesText: fmtBytes(bytes) };
    };
    const [health, dl, files, stat] = await Promise.all([
      probeHttp('https://cdn.shushu.cyou/cdn-health'),
      probeHttp('https://cdn.shushu.cyou/download.html'),
      list('/srv/mojing-files/'),
      list('/srv/mojing-static/'),
    ]);
    const directOk = health.ok && health.code === 200;
    const ok = directOk && dl.ok;
    return {
      id: 'cdn',
      name: '快快节点',
      role: '静态页 + 下载本地直出',
      host: 'cdn.shushu.cyou',
      ok,
      latencyMs: health.ms,
      statusText: ok ? ('在线 · ' + health.ms + ' ms · 本地直出') : '本地直出异常',
      localDirect: directOk,
      downloadPageOk: dl.ok,
      files: files || { files: 0, bytes: 0, bytesText: '—' },
      staticFiles: stat || { files: 0, bytes: 0, bytesText: '—' },
      filesText: files ? (files.files + ' 个文件 · ' + files.bytesText) : '读取失败',
      staticText: stat ? (stat.files + ' 个文件 · ' + stat.bytesText) : '读取失败',
      cloudflareSplit: ok ? '正常 · 静态路径分流至快快，动态接口回源主服' : '待核对',
      cloudflareSplitOk: ok,
    };
  }

  async function status(refresh) {
    if (!refresh && cache.data && Date.now() - cache.ts < 20000) return cache.data;
    const [main, data, cdn] = await Promise.all([mainNode(), dataNode(), cdnNode()]);
    const nodes = [main, data, cdn];
    const okCount = nodes.filter((n) => n.ok).length;
    const out = {
      ts: Date.now(),
      ok: okCount === 3,
      okCount,
      summary: '三机在线 ' + okCount + '/3',
      main, data, cdn,
      jobs: { syncCdn: jobs.sync, archiveLogs: jobs.archive },
    };
    cache = { ts: Date.now(), data: out };
    return out;
  }

  function summarize(text, maxLines) {
    return String(text || '').split('\n').map((l) => l.trim()).filter(Boolean)
      .filter((l) => !/(password|passwd|token|cookie|secret|pin=)/i.test(l))
      .slice(-(maxLines || 8)).join('\n').slice(0, 1200);
  }

  async function runJob(kind, script, label) {
    const job = jobs[kind];
    if (job.running) return { ok: false, running: true, message: label + '正在执行中，请稍候再试' };
    job.running = true;
    const t0 = Date.now();
    try {
      const r = await run('bash', [script], { timeout: 600000 });
      const ok = !r.err;
      const secs = Math.round((Date.now() - t0) / 100) / 10;
      job.last = {
        ok,
        at: new Date().toISOString(),
        seconds: secs,
        message: ok ? (label + '完成 · 用时 ' + secs + ' 秒') : (label + '失败'),
        detail: summarize((r.out || '') + '\n' + (ok ? '' : (r.errOut || ''))),
      };
      cache = { ts: 0, data: null };
      return { ...job.last };
    } finally {
      job.running = false;
    }
  }

  async function handle(req, res, p) {
    if (p === '/api/cluster/status' && req.method === 'GET') {
      return json(res, 200, await status(false));
    }
    if (p === '/api/ops/sync-cdn' && req.method === 'POST') {
      const r = await runJob('sync', '/usr/local/sbin/sync-static-to-cdn.sh', '同步静态页与安装包到快快');
      return json(res, r.running ? 409 : (r.ok ? 200 : 500), r);
    }
    if (p === '/api/ops/archive-logs' && req.method === 'POST') {
      const r = await runJob('archive', '/usr/local/sbin/mojing-log-archive.sh', '三机日志归档');
      return json(res, r.running ? 409 : (r.ok ? 200 : 500), r);
    }
    return null;
  }

  return { handle, status };
};
