/* 离线壳 API 桥：APK 页面在 appassets.local，必须把 /api 请求转到线上域名。 */
(function () {
  try {
    var host = window.location.hostname;
    var offline =
      /[?&]offline=1/.test(window.location.search) ||
      host === 'appassets.local' ||
      host === 'appassets.androidplatform.net';
    if (!offline) return;

    var base = String(window.__ZW_API_BASE__ || 'https://shushu.cyou').replace(/\/+$/, '');
    window.__ZW_OFFLINE__ = true;
    window.__ZW_API_BASE__ = base;
    if (window.__ZW_FETCH_BRIDGE__) return;
    window.__ZW_FETCH_BRIDGE__ = true;

    var baseOrigin = 'https://shushu.cyou';
    try { baseOrigin = new URL(base).origin; } catch (e) {}

    var nativeFetch = window.fetch.bind(window);
    window.fetch = function (input, init) {
      try {
        var raw = typeof input === 'string' ? input : input instanceof URL ? input.href : input instanceof Request ? input.url : '';
        var u = new URL(raw, window.location.href);
        if (u.pathname.indexOf('/api/') === 0 && u.origin !== baseOrigin) {
          var target = base + u.pathname + u.search;
          if (typeof input === 'string' || input instanceof URL) input = target;
          else if (input instanceof Request) input = new Request(target, input);
        }
      } catch (e) {}
      return nativeFetch(input, init);
    };

    try {
      var proto = XMLHttpRequest.prototype;
      var nativeOpen = proto.open;
      proto.open = function (method, url, async, user, pass) {
        try {
          var u = new URL(String(url), window.location.href);
          if (u.pathname.indexOf('/api/') === 0 && u.origin !== baseOrigin) {
            url = base + u.pathname + u.search;
          }
        } catch (e) {}
        return nativeOpen.call(this, method, url, async == null ? true : async, user, pass);
      };
    } catch (e) {}
  } catch (e) {}
})();
