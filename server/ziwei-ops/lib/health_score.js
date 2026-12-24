'use strict';
/**
 * 综合体检评分（纯业务规则层）
 * 输入各只读采集结果，输出 0-100 评分与逐项 checks，不执行任何 IO。
 */
const CRITICAL_SERVICES = ['ziwei', 'ziwei-ops', 'shushu-auth', 'nginx', 'fail2ban', 'mojing-faka-db-tunnel', 'mojing-ddns.timer'];

function scoreHealth({ overview: ov, security: sec, dataNode: node, netInfo: net, domain, backups, containers, cdn } = {}, now = Date.now()) {
  const checks = [];
  let score = 100;
  const add = (id, label, ok, weight, detail) => {
    checks.push({ id, label, ok: !!ok, weight, detail: String(detail || '') });
    if (!ok) score -= weight;
  };
  if (ov) {
    const down = (ov.services || []).filter((s) => CRITICAL_SERVICES.includes(s.name) && s.active !== 'active').map((s) => s.name);
    add('services', '核心服务在线', down.length === 0, 25, down.length ? '异常：' + down.join('、') : '全部核心服务运行中');
    const memUsedPct = ov.mem && ov.mem.memTotalKb ? Math.round((1 - ov.mem.memAvailableKb / ov.mem.memTotalKb) * 100) : 0;
    add('memory', '内存水位', memUsedPct < 88, 8, `已用 ${memUsedPct}%`);
    const diskPct = ov.diskTotalGb ? Math.round((1 - ov.diskAvailGb / ov.diskTotalGb) * 100) : 0;
    add('disk', '磁盘水位', diskPct < 88, 12, `已用 ${diskPct}% · 剩余 ${ov.diskAvailGb} GB`);
  } else {
    add('services', '核心服务在线', false, 25, '未能读取主服务器概览');
  }
  if (containers) {
    const items = containers.items || [];
    const bad = items.filter((c) => /^(faka-|shushu-|ziwei-)/.test(c.name) && c.status !== 'running');
    if (containers.error || !items.length) {
      add('containers', '业务容器运行', false, 4, containers.error ? `Docker 读取失败：${containers.error}` : '未读取到运行中的容器');
    } else {
      add('containers', '业务容器运行', bad.length === 0, 4, bad.length ? '未运行：' + bad.map((c) => c.name).join('、') : `${items.length} 个容器状态正常`);
    }
  } else {
    add('containers', '业务容器运行', false, 4, '未能读取 Docker 状态');
  }
  add('datanode', '数据节点私网可达', !!(node && node.ok), 10, node && node.ok ? `延迟 ${node.latencyMs != null ? node.latencyMs : '—'} ms` : ((node && node.error) || '不可达'));
  if (cdn) {
    add('cdn', 'CDN 边缘节点', !!(cdn.ok && cdn.switchOk), 8, cdn.ok && cdn.switchOk
      ? `${cdn.node || 'kk-js-cdn-01'} · 缓存命中 ${cdn.hitCount}/${cdn.packageTotal} · ${cdn.latencyMs != null ? cdn.latencyMs : '—'} ms`
      : (cdn.error || 'CDN 探测异常'));
  } else {
    add('cdn', 'CDN 边缘节点', false, 8, '未能探测');
  }
  if (net && net.cert) {
    const days = Number(net.cert.daysLeft);
    add('tls', 'HTTPS 证书有效期', days >= 14, 8, `剩余 ${days} 天`);
  } else {
    add('tls', 'HTTPS 证书有效期', false, 8, '未能读取证书');
  }
  if (sec) {
    add('ssh', 'SSH 仅密钥登录', !!(sec.ssh && sec.ssh.keyOnly), 10, sec.ssh && sec.ssh.keyOnly ? '密码登录已禁用' : '请检查 sshd 配置');
    add('firewall', '防火墙与 Fail2ban', !!(sec.firewall && sec.firewall.active && (!sec.fail2ban || !sec.fail2ban.available || (sec.fail2ban.currentlyBanned || 0) === 0)), 8, sec.firewall && sec.firewall.active ? `UFW 运行中 · 已拒绝 ${sec.firewall.deny} 条` : 'UFW 未启用');
  } else {
    add('ssh', 'SSH 仅密钥登录', false, 10, '未能读取安全基线');
    add('firewall', '防火墙与 Fail2ban', false, 8, '未能读取安全基线');
  }
  add('ddns', 'DDNS 同步', !!(domain && domain.ok), 4, domain && domain.ok ? `IP ${(domain.ddns && domain.ddns.ip) || '—'} · 每 5 分钟检查` : '存在失败或缺失记录');
  if (backups) {
    const latest = backups.items && backups.items[0];
    const fresh = !!(latest && (now - new Date(latest.mtime).getTime()) < 14 * 86400000);
    add('backup', '备份点可用', fresh, 3, latest ? `最近 ${String(latest.mtime).slice(0, 10)}` : '暂无备份点');
  } else {
    add('backup', '备份点可用', false, 3, '未能读取备份点');
  }
  score = Math.max(0, Math.min(100, score));
  return { ts: Date.now(), score, grade: score >= 90 ? '优秀' : score >= 75 ? '良好' : score >= 60 ? '需关注' : '风险', checks };
}
module.exports = { scoreHealth, CRITICAL_SERVICES };
