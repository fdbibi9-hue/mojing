/**
 * AI 解读 API 运行态只读监测模块（运维面板 v2.5.0 分层解耦模块）
 *
 * 职责边界：
 * - 只把主站本机回环只读状态接口返回的内存快照整理成面板展示结构；
 * - 本身不持有任何上游 URL / 密钥，绝不发起模型推理请求，无任何测活行为；
 * - 冷却 / 限流解除操作也仅清除主站进程内存标记，不触发任何模型测试。
 */
function createAiRuntimeMonitor(deps) {
  const ttlMs = (deps && deps.ttlMs) || 15000;
  let cache = { ts: 0, data: null };

  function buildModel(data) {
    const hasV3 = !!(data && data.architecture && data.rateLimit);
    const list = Array.isArray(data && data.disabled) ? data.disabled : [];
    return {
      ok: !!(data && !data.error && !data.errorInfo),
      error: (data && (data.error || null)) || null,
      probeFree: true,
      hasV3,
      architecture: (data && data.architecture) || null,
      rateLimit: (data && data.rateLimit) || null,
      cooldown: {
        count: list.length,
        nextResetAt: (data && data.nextResetAt) || null,
        resetPolicy: (data && data.resetPolicy) || '每天 09:00（北京时间）清空临时冷却层，仅来自真实请求',
        layers: (data && data.layers) || null,
        items: list.slice(0, 50).map((x) => ({ id: x.id, reason: x.reason, remainSec: x.remainSec })),
      },
      cached: false,
      ts: Date.now(),
    };
  }

  async function read(force = false) {
    if (!force && cache.data && Date.now() - cache.ts < ttlMs) {
      return { ...cache.data, cached: true };
    }
    const raw = await deps.getSnapshot();
    const data = buildModel(raw);
    cache = { ts: Date.now(), data };
    return data;
  }

  async function clearRateLimit() {
    if (typeof deps.clearScope !== 'function') return { ok: false, error: '未配置清理接口' };
    const r = await deps.clearScope('rate');
    cache = { ts: 0, data: null };
    const fresh = await read(true);
    return { ok: true, clearResult: r && r.ok === true, snapshot: fresh };
  }

  return { read, clearRateLimit };
}

module.exports = { createAiRuntimeMonitor };
