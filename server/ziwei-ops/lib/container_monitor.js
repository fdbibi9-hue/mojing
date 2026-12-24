'use strict';
/**
 * Docker 容器状态采集模块（只读）
 * 依赖注入 run/fs；命令优先使用绝对路径，失败自动重试一次，避免面板启动高峰误报 0 容器。
 */
function createContainerMonitor({ run, fs }) {
  const delay = (ms) => new Promise((r) => setTimeout(r, ms));
  async function dockerBin() {
    if (fs) {
      const ok = await fs.promises.access('/usr/bin/docker').then(() => true).catch(() => false);
      if (ok) return '/usr/bin/docker';
    }
    return 'docker';
  }
  async function collect() {
    const bin = await dockerBin();
    let idsRun = await run(bin, ['ps', '-aq'], { timeout: 15000 });
    if (idsRun.err) { await delay(800); idsRun = await run(bin, ['ps', '-aq'], { timeout: 15000 }); }
    const ids = String(idsRun.out || '').trim().split(/\s+/).filter((x) => /^[0-9a-f]{12,64}$/i.test(x));
    if (!ids.length) return { ts: Date.now(), items: [], error: idsRun.err ? String(idsRun.errOut || idsRun.err.message || '').slice(0, 160) : '' };
    let ins = await run(bin, ['inspect', ...ids], { timeout: 15000 });
    if (ins.err) { await delay(800); ins = await run(bin, ['inspect', ...ids], { timeout: 15000 }); }
    let raw = [];
    try { raw = JSON.parse(String(ins.out || '[]')); } catch { raw = []; }
    const items = (Array.isArray(raw) ? raw : []).map((c) => ({
      name: String((c && c.Name) || '').replace(/^\//, ''),
      status: String((c && c.State && c.State.Status) || 'unknown'),
      restarts: Number(c && c.RestartCount) || 0,
      image: String((c && c.Config && c.Config.Image) || ''),
      health: String((c && c.State && c.State.Health && c.State.Health.Status) || ''),
      startedAt: String((c && c.State && c.State.StartedAt) || ''),
    })).filter((c) => c.name);
    const rank = (n) => /^faka-/.test(n) ? 0 : /mysql|postgres|redis|ziwei/.test(n) ? 1 : 2;
    items.sort((a, b) => (rank(a.name) - rank(b.name)) || a.name.localeCompare(b.name));
    return { ts: Date.now(), items, error: ins.err ? String(ins.errOut || ins.err.message || '').slice(0, 160) : '' };
  }
  return { collect };
}
module.exports = { createContainerMonitor };
