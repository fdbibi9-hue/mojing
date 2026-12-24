/**
 * 排盘结果暂存（localStorage）：主页面排盘成功后保存，专属盘面页读取复现。
 * 保存失败（如超大图片盘超出配额）返回 false，由主页面原地兜底展示。
 */
export type LastCast = {
  input: unknown;
  picks: { key: string; label: string }[];
  label: string;
  ts: number;
};

export function saveLastCast(key: string, cast: LastCast): boolean {
  try {
    localStorage.setItem(key, JSON.stringify(cast));
    return true;
  } catch {
    return false;
  }
}

export function readLastCast<T = unknown>(key: string): (LastCast & { input: T }) | null {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return null;
    const obj = JSON.parse(raw) as LastCast & { input: T };
    if (!obj || typeof obj !== 'object' || !('input' in obj)) return null;
    return obj;
  } catch {
    return null;
  }
}

/** 把排盘输入编码成可放进 URL 的 base64url（支持中文） */
export function encodeCast(obj: unknown): string {
  const json = JSON.stringify(obj);
  return btoa(unescape(encodeURIComponent(json)))
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
}

/** encodeCast 的逆操作；失败返回 null */
export function decodeCast<T = unknown>(s: string): T | null {
  try {
    const b64 = s.replace(/-/g, '+').replace(/_/g, '/');
    const pad = b64.length % 4 ? b64 + '='.repeat(4 - (b64.length % 4)) : b64;
    const json = decodeURIComponent(escape(atob(pad)));
    return JSON.parse(json) as T;
  } catch {
    return null;
  }
}


/** 读取最近排盘历史（新→旧）。损坏或为空时返回 []。 */
export function readCastHistory<T = unknown>(key: string, limit = 12): (LastCast & { input: T })[] {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return [];
    const arr = JSON.parse(raw);
    if (!Array.isArray(arr)) return [];
    return arr
      .filter((x): x is LastCast & { input: T } => !!x && typeof x === 'object' && 'input' in x)
      .slice(0, Math.max(1, limit));
  } catch {
    return [];
  }
}

/** 追加一条排盘历史，只保留最近 limit 条；返回新列表。 */
export function appendCastHistory(key: string, cast: LastCast, limit = 12): LastCast[] {
  const prev = readCastHistory(key, limit);
  const next = [cast, ...prev].slice(0, Math.max(1, limit));
  try { localStorage.setItem(key, JSON.stringify(next)); } catch { /* ignore quota */ }
  return next;
}
