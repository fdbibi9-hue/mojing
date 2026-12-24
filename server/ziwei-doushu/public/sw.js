/*
 * 术数研习 Service Worker —— 离线可用：
 *  - 静态资源 / 页面：缓存优先 / 网络优先回退缓存，离线能打开看过的页面
 *  - 排盘计算类 API（确定性结果）：联网时顺手缓存，离线时命中缓存复现同一结果
 *  - AI 解读 / v4 数据集 / 音乐：仅联网（交给浏览器，离线由页面提示联系开发商）
 */
const CACHE = 'shushu-v3-20261224-auth2210';

self.addEventListener('install', (e) => { self.skipWaiting(); });
self.addEventListener('activate', (e) => {
  e.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(names.filter((n) => n !== CACHE).map((n) => caches.delete(n)));
    await self.clients.claim();
  })());
});

const STATIC_RE = /\/_next\/static\/|\/.*\.css|\.png$|\.jpg$|\.svg$|\.ico$|\.woff2?$|\.webp$/;
// 确定性计算类 POST：结果只取决于入参，可安全按「URL+入参」缓存
const CALC_API_RE = /\/api\/(shushu\/calc|bazi|vedic|local-insight|bazi-reverse)$/;
// 必须联网的：AI 解读 / 合盘 / v4 / 音乐 / 模型清单
const NET_ONLY_RE = /\/api\/(interpret|bazi\/interpret|vedic\/interpret|shushu\/interpret|heming|v4|music|models|probe)/;

async function hashText(t) {
  const buf = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(t));
  return Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

self.addEventListener('fetch', (event) => {
  const req = event.request;
  const url = new URL(req.url);
  if (url.origin !== location.origin) return;

  // 1) 静态资源：缓存优先
  if (req.method === 'GET' && STATIC_RE.test(url.pathname)) {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      const hit = await cache.match(req);
      if (hit) return hit;
      try {
        const res = await fetch(req);
        if (res.ok) cache.put(req, res.clone());
        return res;
      } catch {
        return new Response('', { status: 504 });
      }
    })());
    return;
  }

  // 2) 页面导航：网络优先，离线回退缓存
  if (req.mode === 'navigate') {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      try {
        const res = await fetch(req);
        if (res.ok) cache.put(req, res.clone());
        return res;
      } catch {
        const hit = await cache.match(req) || await cache.match('/');
        if (hit) return hit;
        return new Response('<meta charset="utf-8"><body style="font-family:sans-serif;padding:40px">当前离线。AI 解读与 v4 数据集需要联网，请联系开发商。</body>', { headers: { 'Content-Type': 'text/html; charset=utf-8' }, status: 200 });
      }
    })());
    return;
  }

  // 3) 计算类 API（POST）：联网顺便缓存，离线复现
  if (req.method === 'POST' && CALC_API_RE.test(url.pathname)) {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      const body = await req.clone().text();
      const key = url.pathname + '::' + (await hashText(body));
      try {
        const res = await fetch(req);
        if (res.ok) {
          cache.put(new Request(key), res.clone());
          return res;
        }
        return res;
      } catch {
        const hit = await cache.match(new Request(key));
        if (hit) {
          const res = hit.clone();
          res.headers.set('x-from-cache', '1');
          return res;
        }
        return new Response(JSON.stringify({ error: '离线模式：本次排盘结果未缓存过。AI 解读与 v4 数据集需要联网，请联系开发商。', offline: true }), { status: 503, headers: { 'Content-Type': 'application/json; charset=utf-8' } });
      }
    })());
    return;
  }

  // 4) 其余（AI 解读 / v4 / 音乐等）：交给浏览器，离线由页面统一提示
});

/* manifest 由页面处理；icon 缓存 */
self.addEventListener('message', (e) => { /* 预留 */ });
