/**
 * 客户端请求头与错误文案。
 *
 * 已移除“自带自定义 AI 接口”模块：所有 AI 请求只走站内模型池，
 * 客户端不再保存任何第三方接口地址或密钥。
 */
import { aiAuthHeaders, aiAuthHeadersAsync } from './auth';

/** AI 请求头：自有账户 token + 单次幂等 id。 */
export function authHeaders(): Record<string, string> {
  return aiAuthHeaders();
}

/** AI 请求前调用：必要时自动刷新 access token。 */
export async function authHeadersAsync(): Promise<Record<string, string>> {
  return aiAuthHeadersAsync();
}

/** 统一错误文案：区分登录、积分、网络和普通上游错误。 */
export function errText(e: unknown): string {
  const raw = e instanceof Error ? e.message : String(e);
  if (/login_required|login_expired|unauthorized|401/i.test(raw)) {
    return '快速和完整解读需要先登录。点右上角「登录」，登录后再试；排盘与本地解读也按积分计费。';
  }
  if (/insufficient_points|积分不足|402/i.test(raw)) {
    return '积分不足。可以在「我的账户」每日签到，或邀请好友注册获得积分。';
  }
  let offline = false;
  try { offline = navigator.onLine === false; } catch { /* ignore */ }
  if (offline || /Failed to fetch|NetworkError|Load failed|network/i.test(raw)) {
    return '无法连接服务器：AI 解读与 数据参考需要联网（当前可能处于离线状态）。请检查网络后重试。';
  }
  return raw;
}
