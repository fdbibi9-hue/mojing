/**
 * Web 热更新状态机（安卓壳 / 桌面壳共用）。
 *
 * 只有壳提供 ShushuPack.installBundle 时才真正下载；普通浏览器只提示刷新。
 * 状态：idle → checking → downloading → applying → uptodate / error
 * 原生层通过 window.__hotStatus(phase, pct, message) 回传进度。
 */

import { whenOpeningDone } from '@/lib/client/opening';

export type HotPhase = 'idle' | 'checking' | 'downloading' | 'applying' | 'uptodate' | 'error';

export type HotState = {
  phase: HotPhase;
  pct: number;
  message: string;
  version: string;
  at: number;
  /** 热更新跨度过大或热更包已被清理：必须去浏览器下载完整安装包 */
  fallback?: boolean;
  fallbackUrl?: string;
  fallbackReason?: string;
};

type PackBridge = {
  installBundle?: (url: string, version: string, sha256?: string) => void;
  installExtraPack?: () => void;
  getHotVersion?: () => string;
  isExtraPackReady?: () => boolean;
};

export const CURRENT_WEB_VERSION = '1.0.18';
export const HOT_MANIFEST_URL = '/api/app/web-latest';
export const DOWNLOAD_PAGE_URL = 'https://shushu.cyou/download.html';
const MINOR_GAP_LIMIT = 3;

let state: HotState = {
  phase: 'idle',
  pct: 0,
  message: '尚未检查更新',
  version: CURRENT_WEB_VERSION,
  at: 0,
  fallback: false,
};
let busy = false;
let initialized = false;
let timer: number | null = null;

const listeners = new Set<(s: HotState) => void>();

function publish(patch: Partial<HotState>) {
  state = { ...state, ...patch, at: Date.now() };
  listeners.forEach((fn) => {
    try { fn(state); } catch { /* ignore */ }
  });
  try {
    window.dispatchEvent(new CustomEvent('shushu-hot-state', { detail: state }));
  } catch { /* ignore */ }
  return state;
}

export function getHotState(): HotState {
  return state;
}

export function subscribeHotState(fn: (s: HotState) => void): () => void {
  listeners.add(fn);
  fn(state);
  return () => { listeners.delete(fn); };
}

function bridge(): PackBridge | undefined {
  if (typeof window === 'undefined') return undefined;
  return (window as unknown as { ShushuPack?: PackBridge }).ShushuPack;
}

export function versionValue(v: string): number[] {
  const raw = String(v || '').trim();
  const m = raw.match(/^(\d+)\.(\d+)\.(\d+)(?:\.(\d+))?(?:-hot(\d+))?$/);
  if (!m) return [0, 0, 0, 0, 0];
  return [Number(m[1]), Number(m[2]), Number(m[3]), Number(m[4] || 0), m[5] ? 100 + Number(m[5]) : 0];
}

export function isNewer(latest: string, current: string): boolean {
  const a = versionValue(latest);
  const b = versionValue(current);
  for (let i = 0; i < 5; i += 1) {
    if ((a[i] || 0) > (b[i] || 0)) return true;
    if ((a[i] || 0) < (b[i] || 0)) return false;
  }
  return false;
}

function needsFullReinstall(latest: string, current: string): boolean {
  const a = versionValue(latest);
  const b = versionValue(current);
  // 主版本变了，或次版本拉开 3 个以上：页面/原生桥接契约大概率已经变了。
  if (a[0] !== b[0]) return true;
  if (Math.abs(a[1] - b[1]) >= MINOR_GAP_LIMIT) return true;
  return false;
}

function fallbackState(reason: string, url = DOWNLOAD_PAGE_URL): Partial<HotState> {
  return {
    phase: 'error',
    pct: 0,
    message: '需要下载最新版安装包',
    fallback: true,
    fallbackUrl: url,
    fallbackReason: reason,
  };
}

export function openDownloadPage(url = DOWNLOAD_PAGE_URL): boolean {
  if (typeof window === 'undefined') return false;
  const native = (window as unknown as { ShushuNative?: { openExternal?: (u: string) => boolean } }).ShushuNative;
  if (native?.openExternal) {
    try { if (native.openExternal(url)) return true; } catch { /* ignore */ }
  }
  const nl = (window as unknown as { Neutralino?: { os?: { open?: (u: string) => void | Promise<void> } } }).Neutralino;
  if (nl?.os?.open) {
    try {
      const ret = nl.os.open(url);
      if (ret && typeof (ret as Promise<void>).catch === 'function') {
        (ret as Promise<void>).catch(() => { try { window.open(url, '_blank', 'noopener'); } catch { /* ignore */ } });
      }
      return true;
    } catch { /* ignore */ }
  }
  try { window.open(url, '_blank', 'noopener,noreferrer'); return true; } catch { return false; }
}

function clearWatchdog() {
  if (timer !== null) {
    window.clearTimeout(timer);
    timer = null;
  }
}

async function extraPackReady(pack: PackBridge): Promise<boolean> {
  try {
    if (typeof pack.isExtraPackReady === 'function') return !!pack.isExtraPackReady();
  } catch { /* fall through */ }
  try {
    const res = await fetch(`/music/shushu-local.mp3?probe=${Date.now()}`, { method: 'HEAD', cache: 'no-store' });
    return res.ok;
  } catch {
    return false;
  }
}

export async function checkHotUpdate(manual = false): Promise<HotState> {
  if (typeof window === 'undefined') return state;
  if (busy) return state;
  busy = true;
  clearWatchdog();
  publish({ phase: 'checking', pct: 0, message: '正在检查更新…', fallback: false, fallbackUrl: undefined, fallbackReason: undefined });

  try {
    const pack = bridge();
    if (!pack?.installBundle) {
      return publish({ phase: 'uptodate', pct: 100, message: '网页版 · 刷新页面即最新资源' });
    }
    if (typeof navigator !== 'undefined' && navigator.onLine === false) {
      return publish({ phase: 'error', pct: 0, message: '当前离线，联网后再检查更新' });
    }
    // 首装顺序：先完整下载离线资料包，再检查/下载 Web 热更新。
    if (!(await extraPackReady(pack))) {
      return publish({ phase: 'idle', pct: 0, message: '离线资料未就绪，下载完成后再检查更新' });
    }

    const res = await fetch(`${HOT_MANIFEST_URL}?t=${Date.now()}`, { cache: 'no-store' });
    if (!res.ok) throw new Error(`更新清单返回 ${res.status}`);
    const manifest = (await res.json()) as { version?: string; url?: string; sha256?: string; notes?: string };
    const latest = String(manifest.version || '');
    const url = String(manifest.url || '');
    if (!latest || !url) {
      return publish(fallbackState('热更新清单缺少版本或下载地址，旧热更包可能已被清理。'));
    }

    // 基线必须是「设备上实际装着的版本」，不能是编译进包的常量。
    // 否则一旦发出过版本号写高的坏包，该设备会永久认为已是最新，再也收不到修复。
    let installed = '';
    try { installed = String(pack.getHotVersion?.() || ''); } catch { /* ignore */ }
    const baseline = installed && versionValue(installed)[0] > 0 ? installed : CURRENT_WEB_VERSION;

    if (needsFullReinstall(latest, baseline)) {
      return publish(fallbackState(`最新资源 ${latest} 与当前 ${baseline} 跨度过大，热更新无法安全覆盖。`));
    }

    if (!isNewer(latest, baseline)) {
      return publish({ phase: 'uptodate', pct: 100, message: `已是最新版本 · ${baseline}`, version: baseline });
    }

    if (installed === latest) {
      return publish({ phase: 'uptodate', pct: 100, message: `已安装最新资源 · ${latest}`, version: latest });
    }

    // 热更包被清理时，原生下载器可能只报一个模糊错误；先探测一次，能提前落到“重装”弹窗。
    try {
      const probe = await fetch(url, { method: 'HEAD', cache: 'no-store' });
      if (probe.status === 404 || probe.status === 410) {
        return publish(fallbackState(`热更新包 ${latest} 已不存在（HTTP ${probe.status}），需要重新下载完整安装包。`));
      }
    } catch { /* 跨域/离线探测失败不阻断，交给原生下载器 */ }

    publish({ phase: 'downloading', pct: 0, message: `发现 ${latest}，正在下载更新…`, version: latest });
    try {
      pack.installBundle(url, latest, manifest.sha256 || '');
    } catch {
      return publish(fallbackState('热更新安装器无法启动，请下载最新版覆盖安装。'));
    }

    // 原生层没有回调时必须给用户一个可恢复的失败态，不能永远停在下载中。
    timer = window.setTimeout(() => {
      if (state.phase === 'downloading' || state.phase === 'applying') {
        publish({ phase: 'error', pct: 0, message: '更新超时，请检查网络后重试' });
      }
    }, 180000);
    return state;
  } catch (e) {
    const raw = e instanceof Error ? e.message : '';
    if (/\b(404|410)\b/.test(raw) || /清单缺少|热更新包.*(不存在|丢失)/.test(raw)) {
      return publish(fallbackState(`热更新清单不可用：${raw || '资源已被清理'}。`));
    }
    const msg = /fetch|network|load failed|failed to fetch/i.test(raw)
      ? '更新服务暂时不可用，请稍后重试'
      : (raw || '更新检查失败，请稍后重试');
    return publish({ phase: 'error', pct: 0, message: msg });
  } finally {
    busy = false;
  }
}

export function initHotUpdate() {
  if (typeof window === 'undefined' || initialized) return;
  initialized = true;

  const w = window as unknown as {
    __hotStatus?: (phase: string, pct?: number, message?: string) => void;
    __hotError?: (message?: string) => void;
    __shushuCheckHotUpdate?: (manual?: boolean) => Promise<HotState>;
  };

  w.__hotStatus = (phase: string, pct?: number, message?: string) => {
    const p = Math.max(0, Math.min(100, Number(pct) || 0));
    if (phase === 'downloading') {
      publish({ phase: 'downloading', pct: p, message: message || `正在下载更新 ${p}%` });
    } else if (phase === 'applying') {
      publish({ phase: 'applying', pct: 100, message: message || '正在应用更新并重载…' });
    } else if (phase === 'done' || phase === 'ready') {
      clearWatchdog();
      publish({ phase: 'uptodate', pct: 100, message: message || '更新已应用，正在重载…' });
    } else if (phase === 'error') {
      clearWatchdog();
      publish({ phase: 'error', pct: p, message: message || '更新失败' });
    }
  };
  w.__hotError = (message?: string) => {
    clearWatchdog();
    const raw = String(message || '');
    if (/404|410|not found|不存在|丢失|安装包.*(失败|损坏)|下载失败/i.test(raw)) {
      publish(fallbackState(`热更新包下载失败：${raw || '资源已被清理'}。`));
      return;
    }
    publish({ phase: 'error', pct: 0, message: raw || '更新失败，请稍后重试' });
  };
  w.__shushuCheckHotUpdate = (manual = true) => checkHotUpdate(manual);

  const onManual = () => { void checkHotUpdate(true); };
  window.addEventListener('shushu-check-web-update', onManual as EventListener);

  // 开屏播完（或被跳过）后只自动检查一次；本会话已看过开屏则立刻检查。
  whenOpeningDone(() => { void checkHotUpdate(false); }, 15000);
}
