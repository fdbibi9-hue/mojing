/*
 * 离线壳 Next RSC 路由修正。
 *
 * APK / Windows / 静态离线站没有 Next 服务端，不能把
 * `/bazi-reverse/?_rsc=...` 直接映射到 `bazi-reverse/index.html`：
 * Next 客户端路由拿到 HTML 会判定 RSC 失败，退化成整页刷新。
 * 整页刷新会销毁正在播放的 <audio>，表现为“换界面音乐重放”。
 *
 * 这个 Service Worker 只拦 RSC 请求，把路径改到同目录的 `.rsc` 文件：
 *   /            → /index.rsc
 *   /bazi-reverse → /bazi-reverse.rsc
 * 不缓存页面、不改变普通请求，避免影响离线更新。
 */
self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  const url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== self.location.origin) return;
  if (!url.searchParams.has('_rsc')) return;

  let path = url.pathname.replace(/\/+$/, '');
  if (!path) path = '/index';
  const rscUrl = path + '.rsc';

  event.respondWith((async () => {
    try {
      const res = await fetch(rscUrl, {
        method: 'GET',
        headers: req.headers,
        cache: 'no-store',
      });
      if (!res.ok) return res;
      const body = await res.arrayBuffer();
      return new Response(body, {
        status: res.status,
        statusText: res.statusText,
        headers: {
          'content-type': 'text/x-component; charset=utf-8',
          'cache-control': 'no-store',
        },
      });
    } catch {
      return new Response('', { status: 504 });
    }
  })());
});
