/*
 * 电脑端（Neutralino）应用内热更新。
 *
 * 思路：
 *  1. 首次运行把 resources.neu 里的完整 Web 资源解压到可写目录 web-hot。
 *  2. 用 Neutralino.server.mount('/', web-hot) 让内置服务器优先从可写目录取文件。
 *  3. 启动后拉 /api/app/web-latest，下载 web-hot zip，解压覆盖 web-hot，刷新页面。
 *
 * 这样电脑端也只需要装一次 1.0.0.0 壳；以后页面/资料更新都在 APP 内完成。
 * 普通浏览器和安卓 WebView 没有 window.Neutralino，会直接跳过。
 */
(function () {
  'use strict';

  var CURRENT = '1.0.0.0-hot5';
  var MANIFEST = 'https://shushu.cyou/api/app/web-latest';
  var started = false;

  function isDesktop() {
    return typeof window.Neutralino !== 'undefined' && (window.NL_TOKEN || /shell=desktop/.test(location.search));
  }

  function sleep(ms) {
    return new Promise(function (r) { setTimeout(r, ms); });
  }

  function overlay(text) {
    var id = 'shushu-desktop-hot-tip';
    var el = document.getElementById(id);
    if (!el) {
      el = document.createElement('div');
      el.id = id;
      el.style.cssText = 'position:fixed;left:50%;bottom:28px;transform:translateX(-50%);z-index:2147483647;max-width:86vw;padding:12px 18px;border:1.5px solid rgba(189,205,220,.42);border-radius:16px;background:rgba(13,35,73,.94);color:#F2F7FA;font:13px/1.6 -apple-system,BlinkMacSystemFont,"Microsoft YaHei",sans-serif;box-shadow:0 18px 50px rgba(13,35,73,.36), inset 0 1px 0 rgba(255,255,255,.16);backdrop-filter:blur(20px);text-align:center;pointer-events:none;';
      (document.body || document.documentElement).appendChild(el);
    }
    el.textContent = text;
    el.style.display = 'block';
  }

  function hideOverlay(delay) {
    setTimeout(function () {
      var el = document.getElementById('shushu-desktop-hot-tip');
      if (el) el.style.display = 'none';
    }, delay || 0);
  }

  function versionValue(v) {
    var m = String(v || '').trim().match(/^(\d+)\.(\d+)\.(\d+)(?:-hot(\d+))?$/);
    if (!m) return [0, 0, 0, 0];
    return [Number(m[1]), Number(m[2]), Number(m[3]), m[4] ? 100 + Number(m[4]) : 0];
  }

  function isNewer(latest, current) {
    var a = versionValue(latest);
    var b = versionValue(current);
    for (var i = 0; i < 4; i += 1) {
      if (a[i] > b[i]) return true;
      if (a[i] < b[i]) return false;
    }
    return false;
  }

  async function exists(path) {
    try {
      var st = await Neutralino.filesystem.getStats(path);
      return !!(st && st.isFile);
    } catch (e) {
      return false;
    }
  }

  async function ensureDir(path) {
    try {
      await Neutralino.filesystem.createDirectory(path);
    } catch (e) {
      /* already exists */
    }
  }

  async function loadScript(src) {
    if (window.JSZip) return;
    await new Promise(function (resolve, reject) {
      var s = document.createElement('script');
      s.src = src;
      s.onload = resolve;
      s.onerror = function () { reject(new Error('JSZip 加载失败')); };
      document.head.appendChild(s);
    });
  }

  async function sha256(buf) {
    var digest = await crypto.subtle.digest('SHA-256', buf);
    return Array.prototype.map.call(new Uint8Array(digest), function (b) {
      return ('0' + b.toString(16)).slice(-2);
    }).join('');
  }

  async function download(url) {
    var res = await fetch(url, { cache: 'no-store' });
    if (!res.ok) throw new Error('下载失败 ' + res.status);
    var total = Number(res.headers.get('content-length') || 0);
    if (!res.body || !res.body.getReader) return await res.arrayBuffer();

    var reader = res.body.getReader();
    var chunks = [];
    var done = 0;
    while (true) {
      var step = await reader.read();
      if (step.done) break;
      chunks.push(step.value);
      done += step.value.length;
      if (total) overlay('正在下载电脑端更新 ' + Math.min(99, Math.round(done * 100 / total)) + '%');
    }
    var out = new Uint8Array(done);
    var pos = 0;
    chunks.forEach(function (c) { out.set(c, pos); pos += c.length; });
    return out.buffer;
  }

  // 开屏结束前不抢带宽；如果开屏组件不存在，12 秒兜底放行。
  async function waitForOpening() {
    if (window.__ZW_OPENING_DONE__) return;
    await new Promise(function (resolve) {
      var done = false;
      function go() {
        if (done) return;
        done = true;
        window.removeEventListener('shushu-opening-done', go);
        resolve();
      }
      window.addEventListener('shushu-opening-done', go);
      setTimeout(go, 12000);
    });
  }

  async function applyZip(buffer, dest, version) {
    await loadScript('/jszip.min.js');
    if (!window.JSZip) throw new Error('解压组件不可用');
    var zip = await window.JSZip.loadAsync(buffer);
    var names = Object.keys(zip.files);
    for (var i = 0; i < names.length; i += 1) {
      var name = names[i].replace(/\\/g, '/');
      var entry = zip.files[name];
      if (!entry || entry.dir) continue;
      if (name.indexOf('__MACOSX/') === 0 || name.charAt(0) === '.') continue;
      if (name.indexOf('..') >= 0) continue;
      var target = dest + '/' + name;
      var slash = target.lastIndexOf('/');
      if (slash > 0) await ensureDir(target.slice(0, slash));
      var data = await entry.async('uint8array');
      await Neutralino.filesystem.writeBinaryFile(target, data);
    }
    await Neutralino.filesystem.writeFile(dest + '/.hot-' + version, version);
  }


  // 4.3.5：不再拦截内部链接。桌面端与网页端统一走 Next 客户端路由，
  // 切页时音乐播放器不会被整页刷新打断；热更新完成后仍由 applyZip 主动 reload 一次。

  async function boot() {
    if (started) return;
    started = true;

    // 等 Neutralino 客户端库注入完成
    for (var i = 0; i < 80 && typeof window.Neutralino === 'undefined'; i += 1) {
      await sleep(50);
    }
    if (!isDesktop()) return;

    try {
      await Neutralino.init();
    } catch (e) {
      /* 已初始化 */
    }

    var dest = window.NL_PATH + '/web-hot';
    try {
      var dataHome = await Neutralino.os.getPath('data');
      if (dataHome) dest = dataHome + '/shushu-yanxi/web-hot';
    } catch (e) {
      /* 回退到程序目录 */
    }
    var baseReady = dest + '/index.html';

    try {
      var baseStamp = dest + '/.base-ready';
      var readyVersion = '';
      try { readyVersion = String(await Neutralino.filesystem.readFile(baseStamp) || '').trim(); } catch (e) {}
      if (!(await exists(baseReady)) || readyVersion !== CURRENT) {
        overlay('首次启动：正在准备电脑端本地资源…');
        var parent = dest.slice(0, dest.lastIndexOf('/'));
        if (parent) await ensureDir(parent);
        await ensureDir(dest);
        // resources.neu 里 Web 站点在 /resources 节点下，客户端库在 /js 节点下；
        // 分别解压到挂载根，避免解压成 web-hot/resources/index.html。
        await Neutralino.resources.extractDirectory('/resources', dest);
        await ensureDir(dest + '/js');
        await Neutralino.resources.extractDirectory('/js', dest + '/js');
        if (!(await exists(baseReady))) throw new Error('本地资源准备失败');
        await Neutralino.filesystem.writeFile(baseStamp, CURRENT);
      }

      // 挂载到根路径，让 /_next、/fonts 等绝对路径都优先读可写目录
      var mounts = {};
      try { mounts = await Neutralino.server.getMounts(); } catch (e) {}
      if (mounts && mounts['/'] && mounts['/'] !== dest) {
        try { await Neutralino.server.unmount('/'); } catch (e) {}
      }
      if (!mounts || mounts['/'] !== dest) {
        await Neutralino.server.mount('/', dest);
      }

      // 每次启动刷新一次，让页面从挂载目录加载。
      // 用 Navigation Timing 区分「启动」和「刚才 reload」，避免依赖可能残留的 sessionStorage。
      var navType = '';
      try { navType = performance.getEntriesByType('navigation')[0].type; } catch (e) {}
      var alreadyMounted = sessionStorage.getItem('__shushu_desktop_mounted') === '1';
      var shouldReload = navType === 'reload' ? false : (navType ? true : !alreadyMounted);
      if (shouldReload) {
        sessionStorage.setItem('__shushu_desktop_mounted', '1');
        location.reload();
        return;
      }
    } catch (e) {
      console.warn('[desktop-hot] 本地资源挂载失败，继续使用安装包内置资源', e);
      hideOverlay(2500);
      return;
    }

    // 等开屏播完再检查热更新，避免首屏动画期间下载抢带宽
    await waitForOpening();

    // 检查热更新
    try {
      var res = await fetch(MANIFEST + '?t=' + Date.now(), { cache: 'no-store' });
      if (!res.ok) return;
      var manifest = await res.json();
      var latest = String(manifest.version || '');
      var url = String(manifest.url || '');
      if (!latest || !url || !isNewer(latest, CURRENT)) return;
      if (await exists(dest + '/.hot-' + latest)) return;

      overlay('发现电脑端新资源 ' + latest + '，正在下载…');
      var buffer = await download(url);
      if (manifest.sha256) {
        var got = await sha256(buffer);
        if (String(manifest.sha256).toLowerCase() !== got.toLowerCase()) {
          throw new Error('资源校验失败');
        }
      }
      overlay('正在合并电脑端新资源…');
      await applyZip(buffer, dest, latest);
      overlay('电脑端资源已更新，正在重载…');
      setTimeout(function () { location.reload(); }, 500);
    } catch (e) {
      console.warn('[desktop-hot] 热更新失败', e);
      overlay('电脑端更新失败，继续使用当前版本');
      hideOverlay(3500);
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot, { once: true });
  } else {
    boot();
  }
})();
