/**
 * 解读请求的积分延迟结算包装（2026-12-29）。
 * 路由把扣费之后的处理逻辑放进 withDeferredAiPoints：
 *  - 开始时只校验登录与余额；
 *  - 返回的流式响应在流结束或客户端断开时结算；非流式响应（参数错误等）立即结算，与原先「开始即扣」一致；
 *  - 结算时若命中「指定的付费模型因临时停用被换用其他模型」判定，则本次不扣积分。
 */
import { beginDeferredAiPoints, type AiSystem, type AiTier } from './points-guard';
import { newWaiverState, runWithWaiverState, shouldWaivePoints, type WaiverState } from '@/lib/ai/points-waiver';

function waiverReason(st: WaiverState): string {
  if (st.preferredCooledSkipped) return '指定的付费模型 ' + st.preferredId + ' 处于临时停用层，已改用其他模型';
  return '指定的付费模型 ' + st.preferredId + ' 本次调用失败并进入临时停用层，已换用其他模型';
}

export async function withDeferredAiPoints(
  req: Request,
  tier: AiTier,
  system: AiSystem,
  handler: () => Promise<Response>,
): Promise<Response> {
  const ticket = await beginDeferredAiPoints(req, tier, system);
  if (ticket.blocked) return ticket.blocked;
  const state = newWaiverState();
  let res: Response;
  try {
    res = await runWithWaiverState(state, handler);
  } catch (e) {
    await ticket.settle(false);
    throw e;
  }
  const settle = () => {
    const waived = shouldWaivePoints(state);
    return ticket.settle(waived, waived ? waiverReason(state) : undefined);
  };
  const ct = res.headers.get('content-type') || '';
  if (!res.body || !ct.includes('text/event-stream')) {
    await settle();
    return res;
  }
  const reader = res.body.getReader();
  const wrapped = runWithWaiverState(state, () => new ReadableStream<Uint8Array>({
    async pull(ctrl) {
      try {
        const { done, value } = await reader.read();
        if (done) {
          await settle();
          ctrl.close();
          return;
        }
        ctrl.enqueue(value);
      } catch (e) {
        await settle();
        try { ctrl.error(e); } catch { /* ignore */ }
      }
    },
    async cancel(reason) {
      try { await reader.cancel(reason); } catch { /* ignore */ }
      await settle();
    },
  }));
  return new Response(wrapped, { status: res.status, headers: res.headers });
}
