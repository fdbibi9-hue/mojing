/*!
 * 墨荆 · 老机型兼容启动层（ES5，必须在任何 React/Next chunk 之前执行）
 * 目标：Android 7+ / Chrome/WebView 64+，同时给更低版本兜底。
 * 只做能力补齐与降级标记，不改业务数据。
 */
(function () {
  'use strict';

  var w = window;
  var d = document.documentElement;
  var ua = navigator.userAgent || '';
  var chromeMatch = /Chrome\/(\d+)/.exec(ua);
  var chrome = chromeMatch ? parseInt(chromeMatch[1], 10) : 0;
  var android = /Android/i.test(ua);
  var force = /[?&]legacy=1/.test(location.search) || /[?&]compat=1/.test(location.search);
  var legacy = force || (android && chrome > 0 && chrome < 80) || (android && chrome === 0);

  w.__ZW_WEBVIEW__ = chrome;
  w.__ZW_LEGACY__ = !!legacy;

  if (legacy) {
    d.setAttribute('data-legacy', '1');
    d.setAttribute('data-perf', 'minimal');
    d.setAttribute('data-fps', '30');
    d.setAttribute('data-soc-blur', '0');
    try {
      d.style.setProperty('--soc-max-fps', '30');
      d.style.setProperty('--soc-star-scale', '0');
    } catch (e) { /* ignore */ }
  }

  /* ── 基础 polyfill：只补缺失的，不覆盖浏览器原生实现 ───────── */
  function def(obj, key, value) {
    if (!obj || obj[key] !== undefined) return;
    try {
      Object.defineProperty(obj, key, { value: value, configurable: true, writable: true });
    } catch (e) {
      try { obj[key] = value; } catch (e2) { /* ignore */ }
    }
  }

  if (!w.globalThis) w.globalThis = w;

  if (!Array.prototype.at) {
    def(Array.prototype, 'at', function at(n) {
      var len = this.length >>> 0;
      var k = Math.trunc(Number(n)) || 0;
      if (k < 0) k += len;
      return k < 0 || k >= len ? undefined : this[k];
    });
  }
  if (!String.prototype.at) {
    def(String.prototype, 'at', function at(n) {
      var s = String(this);
      var k = Math.trunc(Number(n)) || 0;
      if (k < 0) k += s.length;
      return k < 0 || k >= s.length ? undefined : s.charAt(k);
    });
  }
  if (!String.prototype.replaceAll) {
    def(String.prototype, 'replaceAll', function replaceAll(search, replacement) {
      var s = String(this);
      if (search instanceof RegExp) {
        if (!search.global) throw new TypeError('replaceAll must be called with a global RegExp');
        return s.replace(search, replacement);
      }
      return s.split(String(search)).join(String(replacement));
    });
  }
  if (!String.prototype.matchAll) {
    def(String.prototype, 'matchAll', function matchAll(regexp) {
      var re = regexp instanceof RegExp ? regexp : new RegExp(regexp, 'g');
      if (!re.global) throw new TypeError('matchAll must be called with a global RegExp');
      var str = String(this);
      var out = [];
      var m;
      re.lastIndex = 0;
      while ((m = re.exec(str)) !== null) {
        out.push(m);
        if (m[0] === '') re.lastIndex += 1;
      }
      return out[Symbol.iterator] ? out[Symbol.iterator]() : out;
    });
  }
  if (!Object.fromEntries) {
    def(Object, 'fromEntries', function fromEntries(entries) {
      var out = {};
      var list = entries || [];
      for (var i = 0; i < list.length; i += 1) {
        var pair = list[i] || [];
        out[pair[0]] = pair[1];
      }
      return out;
    });
  }
  if (!Object.hasOwn) {
    def(Object, 'hasOwn', function hasOwn(obj, key) {
      return Object.prototype.hasOwnProperty.call(Object(obj), key);
    });
  }
  if (!Array.prototype.findLast) {
    def(Array.prototype, 'findLast', function findLast(fn, thisArg) {
      for (var i = this.length - 1; i >= 0; i -= 1) {
        if (fn.call(thisArg, this[i], i, this)) return this[i];
      }
      return undefined;
    });
  }
  if (!Array.prototype.findLastIndex) {
    def(Array.prototype, 'findLastIndex', function findLastIndex(fn, thisArg) {
      for (var i = this.length - 1; i >= 0; i -= 1) {
        if (fn.call(thisArg, this[i], i, this)) return i;
      }
      return -1;
    });
  }
  if (!Element.prototype.replaceChildren) {
    def(Element.prototype, 'replaceChildren', function replaceChildren() {
      while (this.firstChild) this.removeChild(this.firstChild);
      for (var i = 0; i < arguments.length; i += 1) {
        var node = arguments[i];
        this.appendChild(node instanceof Node ? node : document.createTextNode(String(node)));
      }
    });
  }
  if (w.NodeList && !NodeList.prototype.forEach) {
    def(NodeList.prototype, 'forEach', Array.prototype.forEach);
  }
  if (!w.queueMicrotask) {
    w.queueMicrotask = function queueMicrotask(fn) {
      Promise.resolve().then(fn).catch(function (err) {
        setTimeout(function () { throw err; }, 0);
      });
    };
  }
  if (!w.requestIdleCallback) {
    w.requestIdleCallback = function requestIdleCallback(fn) {
      return setTimeout(function () {
        fn({ didTimeout: false, timeRemaining: function () { return 8; } });
      }, 16);
    };
    w.cancelIdleCallback = function cancelIdleCallback(id) { clearTimeout(id); };
  }
  if (!w.WeakRef) {
    w.WeakRef = function WeakRef(target) { this._v = target; };
    w.WeakRef.prototype.deref = function deref() { return this._v; };
  }
  if (!w.FinalizationRegistry) {
    w.FinalizationRegistry = function FinalizationRegistry() {};
    w.FinalizationRegistry.prototype.register = function register() {};
    w.FinalizationRegistry.prototype.unregister = function unregister() {};
  }
  if (!w.ResizeObserver) {
    w.ResizeObserver = function ResizeObserver(cb) {
      this._cb = cb;
      this._targets = [];
    };
    w.ResizeObserver.prototype.observe = function observe(el) {
      this._targets.push(el);
      var self = this;
      setTimeout(function () {
        try {
          self._cb([{ target: el, contentRect: el.getBoundingClientRect() }], self);
        } catch (e) { /* ignore */ }
      }, 0);
    };
    w.ResizeObserver.prototype.unobserve = function unobserve() {};
    w.ResizeObserver.prototype.disconnect = function disconnect() { this._targets = []; };
  }
  if (!w.IntersectionObserver) {
    w.IntersectionObserver = function IntersectionObserver(cb) { this._cb = cb; };
    w.IntersectionObserver.prototype.observe = function observe(el) {
      var self = this;
      setTimeout(function () {
        try {
          self._cb([{ target: el, isIntersecting: true, intersectionRatio: 1 }], self);
        } catch (e) { /* ignore */ }
      }, 0);
    };
    w.IntersectionObserver.prototype.unobserve = function unobserve() {};
    w.IntersectionObserver.prototype.disconnect = function disconnect() {};
    w.IntersectionObserver.prototype.takeRecords = function takeRecords() { return []; };
  }
  if (!w.structuredClone) {
    w.structuredClone = function structuredClone(value) {
      try { return JSON.parse(JSON.stringify(value)); } catch (e) { return value; }
    };
  }
  if (w.URL && !URL.canParse) {
    URL.canParse = function canParse(url, base) {
      try { new URL(url, base); return true; } catch (e) { return false; }
    };
  }
  if (w.crypto && !crypto.randomUUID) {
    try {
      crypto.randomUUID = function randomUUID() {
        var bytes = new Uint8Array(16);
        if (crypto.getRandomValues) crypto.getRandomValues(bytes);
        else for (var i = 0; i < 16; i += 1) bytes[i] = Math.floor(Math.random() * 256);
        bytes[6] = (bytes[6] & 0x0f) | 0x40;
        bytes[8] = (bytes[8] & 0x3f) | 0x80;
        var hex = [];
        for (var j = 0; j < 16; j += 1) hex.push((bytes[j] + 0x100).toString(16).slice(1));
        return hex.slice(0, 4).join('') + '-' + hex.slice(4, 6).join('') + '-' + hex.slice(6, 8).join('') + '-' + hex.slice(8, 10).join('') + '-' + hex.slice(10).join('');
      };
    } catch (e) { /* ignore */ }
  }
  if (w.AbortSignal && !AbortSignal.timeout) {
    AbortSignal.timeout = function timeout(ms) {
      var ctrl = new AbortController();
      setTimeout(function () { ctrl.abort(); }, ms);
      return ctrl.signal;
    };
  }
  if (w.AbortSignal && !AbortSignal.any) {
    AbortSignal.any = function any(signals) {
      var ctrl = new AbortController();
      (signals || []).forEach(function (s) {
        if (!s) return;
        if (s.aborted) ctrl.abort();
        else s.addEventListener('abort', function () { ctrl.abort(); }, { once: true });
      });
      return ctrl.signal;
    };
  }

  /* ── 启动看门狗：脚本完全没接管时给出可操作提示，而不是空白/假加载 ── */
  w.__ZW_BOOT_OK__ = false;
  function showStalled() {
    if (!legacy) return;
    if (w.__ZW_BOOT_OK__ || d.getAttribute('data-hydrated') === '1') return;
    var root = document.querySelector('.atl-page, .moon-shell, .pagefade');
    if (!root) return;
    if (document.getElementById('zw-legacy-stalled')) return;
    var box = document.createElement('div');
    box.id = 'zw-legacy-stalled';
    box.setAttribute('role', 'alert');
    box.style.cssText = 'position:fixed;z-index:2147483647;left:12px;right:12px;top:12px;padding:12px 14px;border:1px solid rgba(200,169,106,.55);border-radius:14px;background:#1b1309;color:#f5e7c8;font:13px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;box-shadow:0 10px 30px rgba(0,0,0,.45)';
    box.innerHTML = '<b>页面脚本未正常启动</b><br>本机浏览器内核较旧，已切换兼容模式。若按钮仍无反应，请点右侧刷新。';
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.textContent = '刷新';
    btn.style.cssText = 'float:right;margin-left:10px;padding:6px 14px;border:0;border-radius:999px;background:#c8a96a;color:#1a1209;font-weight:700';
    btn.onclick = function () { location.reload(); };
    box.appendChild(btn);
    document.body.appendChild(box);
  }
  setTimeout(showStalled, 9000);

  /* React 晚到也算正常：脚本接管后自动撤掉误报横幅 */
  var zwBootClear = setInterval(function () {
    if (!(w.__ZW_BOOT_OK__ || d.getAttribute(data-hydrated) === 1)) return;
    var box = document.getElementById(zw-legacy-stalled);
    if (box && box.parentNode) box.parentNode.removeChild(box);
    clearInterval(zwBootClear);
  }, 600);
  setTimeout(function () { clearInterval(zwBootClear); }, 30000);
})();

