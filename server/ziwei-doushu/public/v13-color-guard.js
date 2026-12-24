/* V13 · 残留夜海蓝统一校正（运行时兜底，覆盖内联与旧版规则） */
(function () {
  if (window.__V13_COLOR_GUARD__) return;
  window.__V13_COLOR_GUARD__ = 1;
  var W = '233,221,199';
  var G = '200,169,106';
  var busy = false;

  function parse(c) {
    var m = String(c || '').match(/rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?\)/);
    if (!m) return null;
    return { r: +m[1], g: +m[2], b: +m[3], a: m[4] === undefined ? 1 : +m[4] };
  }
  function isBlue(c) {
    var p = parse(c);
    if (!p || p.a <= 0.04) return false;
    if (p.b > p.r + 16 && p.b > p.g + 6 && p.b > 65) return true;
    /* 极深的夜海蓝底（如条款遮罩 #080C18） */
    return p.b > p.r + 9 && p.b > p.g + 3 && p.b > 20;
  }
  function set(el, prop, val) {
    try { el.style.setProperty(prop, val, 'important'); } catch (e) {}
  }
  function textWarm(el, s) {
    var c = parse(s.color); if (!c || !isBlue(s.color)) return;
    var fs = parseFloat(s.fontSize) || 12;
    var a = c.a;
    if (fs < 30 && (el.innerText || '').trim()) a = Math.max(a, 0.56);
    set(el, 'color', 'rgba(' + W + ',' + a.toFixed(2) + ')');
    set(el, '-webkit-text-fill-color', 'rgba(' + W + ',' + a.toFixed(2) + ')');
  }
  function borderWarm(el, s) {
    ['Top', 'Right', 'Bottom', 'Left'].forEach(function (side) {
      var key = 'border' + side + 'Color';
      var w = parseFloat(s['border' + side + 'Width']) || 0;
      var c = parse(s[key]);
      if (w > 0 && c && isBlue(s[key])) {
        var a = Math.max(c.a, 0.14);
        set(el, 'border-' + side.toLowerCase() + '-color', 'rgba(' + G + ',' + a.toFixed(2) + ')');
      }
    });
  }
  function bgWarm(el, s) {
    var c = parse(s.backgroundColor);
    if (!c || !isBlue(s.backgroundColor)) return;
    if (c.a >= 0.5) set(el, 'background-color', '#1B140C');
    else set(el, 'background-color', 'rgba(' + G + ',' + Math.min(0.14, Math.max(0.05, c.a)).toFixed(2) + ')');
  }
  function scan() {
    if (busy) return;
    busy = true;
    try {
      var nodes = document.querySelectorAll('body *');
      for (var i = 0; i < nodes.length; i++) {
        var el = nodes[i];
        if (el.closest('svg')) continue;
        var s = getComputedStyle(el);
        if (s.display === 'none' || s.visibility === 'hidden') continue;
        textWarm(el, s);
        borderWarm(el, s);
        bgWarm(el, s);
      }
    } catch (e) {}
    try {
      document.querySelectorAll('.moon-kline-picker').forEach(function (p) {
        var n = p.querySelectorAll(':scope > button').length;
        p.classList.toggle('is-single', n === 1);
      });
    } catch (e) {}
    busy = false;
  }
  var timer = null;
  function schedule() {
    if (timer) return;
    timer = setTimeout(function () { timer = null; scan(); }, 220);
  }

  function enforceDeepInk() {
    try {
      if (localStorage.getItem('ziwei-theme') !== 'dark') localStorage.setItem('ziwei-theme', 'dark');
      var raw = localStorage.getItem('zwLiquidGlass');
      if (raw) {
        var cfg = JSON.parse(raw);
        if (cfg && cfg.theme !== 'dark') {
          cfg.theme = 'dark';
          localStorage.setItem('zwLiquidGlass', JSON.stringify(cfg));
        }
      }
    } catch (e) {}
    try {
      var h = document.documentElement;
      try {
        if (window.ZW_LIQUID_GLASS && window.ZW_LIQUID_GLASS.theme !== 'dark') {
          if (typeof window.setLiquidGlassConfig === 'function') window.setLiquidGlassConfig({ theme: 'dark' });
          else window.ZW_LIQUID_GLASS.theme = 'dark';
        }
      } catch (e) {}
      if (h.getAttribute('data-theme') !== 'dark') h.setAttribute('data-theme', 'dark');
      if (h.getAttribute('data-lg-theme') !== 'dark') h.setAttribute('data-lg-theme', 'dark');
      h.style.colorScheme = 'dark';
    } catch (e) {}
  }

  function boot() {
    enforceDeepInk();
    scan();
    setTimeout(scan, 500);
    setTimeout(scan, 1600);
    new MutationObserver(schedule).observe(document.body, { childList: true, subtree: true });
    try {
      new MutationObserver(enforceDeepInk).observe(document.documentElement, {
        attributes: true, attributeFilter: ['data-theme', 'data-lg-theme']
      });
    } catch (e) {}
    setTimeout(enforceDeepInk, 80);
    setTimeout(enforceDeepInk, 420);
    setTimeout(enforceDeepInk, 1200);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();
})();
