'use client';

/**
 * 离线壳（APK 内置页面）与在线 API 之间的桥。
 *
 * 背景：APK 把页面放在 https://appassets.local 下，页面里的相对请求
 * `/api/...` 如果没有改写，就会打到 appassets.local，WebView 直接报
 * `Failed to fetch`，表现就是“下载页不见了 / 登录不了”。
 *
 * 之前只在 layout 的 inline script 里改写，React 19 在部分静态导出/水合场景
 * 下不会执行 dangerouslySetInnerHTML 注入的脚本，导致桥没有装上。这里用
 * 客户端组件在模块加载期安装一次，并在 effect 里补装，保证登录请求一定走
 * 线上域名。
 */
const FALLBACK_BASE = process.env.NEXT_PUBLIC_API_BASE || 'http://203.0.113.10/zw-api';

type OfflineWindow = Window & {
  __ZW_OFFLINE__?: boolean;
  __ZW_API_BASE__?: string;
  __ZW_FETCH_BRIDGE__?: boolean;
  Capacitor?: unknown;
};

function isOfflineShell(): boolean {
  if (typeof window === 'undefined') return false;
  const host = window.location.hostname;
  return (
    /[?&]offline=1/.test(window.location.search) ||
    host === 'appassets.local' ||
    host === 'appassets.androidplatform.net'
  );
}

function installOfflineBridge() {
  if (typeof window === 'undefined') return;
  if (!isOfflineShell()) return;

  const w = window as OfflineWindow;
  const base = String(w.__ZW_API_BASE__ || FALLBACK_BASE).replace(/\/+$/, '');
  w.__ZW_OFFLINE__ = true;
  w.__ZW_API_BASE__ = base;

  if (w.__ZW_FETCH_BRIDGE__) return;
  w.__ZW_FETCH_BRIDGE__ = true;

  const originalFetch = window.fetch.bind(window);
  const baseOrigin = (() => {
    try {
      return new URL(base).origin;
    } catch {
      return 'http://203.0.113.10/zw-api';
    }
  })();

  window.fetch = function bridgedFetch(input: RequestInfo | URL, init?: RequestInit) {
    try {
      const raw =
        typeof input === 'string'
          ? input
          : input instanceof URL
            ? input.href
            : input instanceof Request
              ? input.url
              : '';
      const url = new URL(raw, window.location.href);
      if (url.pathname.startsWith('/api/') && url.origin !== baseOrigin) {
        const target = base + url.pathname + url.search;
        if (typeof input === 'string' || input instanceof URL) {
          input = target;
        } else if (input instanceof Request) {
          input = new Request(target, input);
        }
      }
    } catch {
      /* 保底：改写失败就按原请求走，不影响其它网络请求 */
    }
    return originalFetch(input, init);
  } as typeof window.fetch;

  // 兼容少量仍用 XHR 的旧代码；正常业务走 fetch，这里是保险。
  try {
    const proto = XMLHttpRequest.prototype;
    const originalOpen = proto.open;
    proto.open = function bridgedOpen(
      this: XMLHttpRequest,
      method: string,
      url: string | URL,
      async?: boolean,
      username?: string | null,
      password?: string | null,
    ) {
      try {
        const u = new URL(String(url), window.location.href);
        if (u.pathname.startsWith('/api/') && u.origin !== baseOrigin) {
          url = base + u.pathname + u.search;
        }
      } catch {
        /* ignore */
      }
      return originalOpen.call(this, method, url as string, async ?? true, username, password);
    } as typeof proto.open;
  } catch {
    /* ignore */
  }
}

installOfflineBridge();

export default function OfflineBridge() {
  // 水合后再补一次：某些 ROM 的 WebView 会在首屏 hydration 时重建 fetch。
  if (typeof window !== 'undefined') installOfflineBridge();
  return null;
}
