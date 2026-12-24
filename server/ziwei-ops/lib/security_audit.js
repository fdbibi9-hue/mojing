'use strict';
/**
 * 安全基线采集模块（只读）：SSH 配置 / UFW / Fail2ban / 近 24h SSH 失败统计。
 * 依赖注入 run/fs，便于测试与复用。
 */
function createSecurityAudit({ run, fs }) {
async function collect() {
  const out = { ts: Date.now(), ok: false, ssh: {}, firewall: {}, fail2ban: {}, authFail24h: 0, topAuthIps: [] };
  const sr = await run('bash', ['-lc', "timeout 6 sshd -T 2>/dev/null | awk '/^(passwordauthentication|permitrootlogin|pubkeyauthentication|kbdinteractiveauthentication) /{print}'"], { timeout: 8000 });
  const kv = {};
  for (const line of String(sr.out || '').split('\n')) {
    const parts = line.trim().split(/\s+/);
    if (parts.length >= 2) kv[parts[0].toLowerCase()] = parts.slice(1).join(' ');
  }
  const pw = String(kv.passwordauthentication || '').toLowerCase();
  const pk = String(kv.pubkeyauthentication || '').toLowerCase();
  const root = String(kv.permitrootlogin || '').toLowerCase();
  out.ssh = {
    passwordAuthentication: pw || 'unknown',
    pubkeyAuthentication: pk || 'unknown',
    permitRootLogin: root || 'unknown',
    keyOnly: pw === 'no' && pk === 'yes' && ['without-password', 'prohibit-password', 'no'].includes(root),
  };
  const ufwBin = await fs.promises.access('/usr/sbin/ufw').then(() => '/usr/sbin/ufw').catch(() => 'ufw');
  const ur = await run(ufwBin, ['status'], { timeout: 6000 });
  const utxt = String(ur.out || '');
  const ulines = utxt.split('\n');
  out.firewall = {
    active: /Status:\s*active/i.test(utxt),
    allow: ulines.filter((l) => /\bALLOW\b/.test(l)).length,
    deny: ulines.filter((l) => /\bDENY\b/.test(l)).length,
  };
  const fr = await run('fail2ban-client', ['status', 'sshd'], { timeout: 6000 });
  const ftxt = String(fr.out || '');
  const num = (re) => { const m = re.exec(ftxt); return m ? Number(m[1]) : null; };
  out.fail2ban = {
    available: !fr.err && ftxt.includes('Status for the jail'),
    currentlyFailed: num(/Currently failed:\s*(\d+)/),
    totalFailed: num(/Total failed:\s*(\d+)/),
    currentlyBanned: num(/Currently banned:\s*(\d+)/),
    totalBanned: num(/Total banned:\s*(\d+)/),
  };
  const jr = await run('journalctl', ['-u', 'ssh', '-u', 'sshd', '--since', '-24h', '--no-pager', '--output=cat'], { timeout: 9000 });
  const ips = new Map();
  let fails = 0;
  for (const line of String(jr.out || '').split('\n')) {
    if (!/(Failed password|Invalid user|authentication failure|Connection closed by authenticating user)/i.test(line)) continue;
    fails += 1;
    const m = /(\d{1,3}(?:\.\d{1,3}){3})/.exec(line);
    if (m) ips.set(m[1], (ips.get(m[1]) || 0) + 1);
  }
  out.authFail24h = fails;
  out.topAuthIps = [...ips.entries()].sort((a, b) => b[1] - a[1]).slice(0, 5).map(([ip, count]) => ({ ip, count }));
  out.ok = !!(out.ssh.keyOnly && out.firewall.active && (!out.fail2ban.available || (out.fail2ban.currentlyBanned || 0) === 0));
  return out;
}

// ── 域名与 DDNS（只读）─────────────────────────────────────

  return { collect };
}
module.exports = { createSecurityAudit };
