/* V13 · 人生 K 线内容增强（不依赖 React 源码，直接读组件 fiber 数据） */
(function () {
  if (window.__K13_ENRICH__) return;
  window.__K13_ENRICH__ = 1;

  var UP = '#2E9E6B';
  var DOWN = '#C1483B';
  var GOLD = '#C8A96A';
  var MONTHS = 0;

  function f1(n) { return (Math.round(Number(n) * 10) / 10).toFixed(1); }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c];
    });
  }
  function mean(a) { return a.reduce(function (x, y) { return x + y; }, 0) / Math.max(1, a.length); }

  function getData() {
    var panel = document.querySelector('.zw-kline-full__panel');
    if (!panel) return null;
    var key = Object.keys(panel).find(function (k) { return k.indexOf('__reactFiber$') === 0; });
    if (!key) return null;
    var f = panel[key];
    while (f && !(f.memoizedProps && f.memoizedProps.chart)) f = f.return;
    if (!f) return null;
    var h = f.memoizedState;
    for (var guard = 0; h && guard < 8; guard++, h = h.next) {
      var s = h.memoizedState;
      if (s && s[0] && s[0].points && s[0].points.length) return s[0];
      if (s && s.points && s.points.length) return s;
    }
    return null;
  }

  function stagesOf(points) {
    var out = [];
    points.forEach(function (p, i) {
      var last = out[out.length - 1];
      if (!last || last.tag !== p.tag) {
        out.push({ tag: p.tag, start: i, end: i, values: [p.close] });
      } else {
        last.end = i; last.values.push(p.close);
      }
    });
    out.forEach(function (s) {
      s.from = points[s.start].year; s.to = points[s.end].year;
      s.ageFrom = points[s.start].age; s.ageTo = points[s.end].age;
      s.avg = mean(s.values);
      s.best = Math.max.apply(null, s.values);
      s.worst = Math.min.apply(null, s.values);
    });
    return out;
  }

  function inject() {
    var panel = document.querySelector('.zw-kline-full__panel');
    if (!panel) return false;
    if (panel.querySelector('.k13')) return true;
    var data = getData();
    if (!data) return false;

    var points = data.points;
    var stages = stagesOf(points);
    var closes = points.map(function (p) { return p.close; });
    var avg = data.avg;
    var baseIdx = points.findIndex(function (p) { return p.year === new Date().getFullYear(); });
    var idx = baseIdx >= 0 ? baseIdx : 0;
    var showAll = false;
    var methodOpen = false;

    function stageAt(i) {
      for (var j = 0; j < stages.length; j++) if (i >= stages[j].start && i <= stages[j].end) return stages[j];
      return stages[0];
    }
    function percentile(v) {
      var n = 0; closes.forEach(function (x) { if (x <= v) n++; });
      return Math.round(n / closes.length * 100);
    }

    var root = document.createElement('div');
    root.className = 'k13';

    var kpis = ''
      + '<div class="k13-kpi"><span>百年均分</span><b>' + f1(avg) + '</b><small>基准 50</small></div>'
      + '<div class="k13-kpi"><span>上行年份</span><b>' + (data.upYears || 0) + '<i>/100</i></b><small>' + Math.round((data.upYears || 0)) + '% 的年份收阳</small></div>'
      + '<div class="k13-kpi"><span>峰值</span><b>' + (data.peak ? data.peak.year : '—') + '</b><small>' + (data.peak ? data.peak.age + ' 岁 · 高 ' + f1(data.peak.high) : '') + '</small></div>'
      + '<div class="k13-kpi"><span>谷底</span><b>' + (data.valley ? data.valley.year : '—') + '</b><small>' + (data.valley ? data.valley.age + ' 岁 · 低 ' + f1(data.valley.low) : '') + '</small></div>';

    var stageHtml = stages.map(function (s, i) {
      var trend = s.values[s.values.length - 1] - s.values[0];
      return '<button type="button" class="k13-stage" data-i="' + s.start + '" data-stage="' + i + '">'
        + '<span class="k13-stage__tag">' + esc(s.tag) + '</span>'
        + '<span class="k13-stage__year">' + s.from + '–' + s.to + ' · ' + s.ageFrom + '–' + s.ageTo + '岁</span>'
        + '<span class="k13-stage__score">均 ' + f1(s.avg) + '</span>'
        + '<span class="k13-stage__trend ' + (trend >= 0 ? 'is-up' : 'is-down') + '">' + (trend >= 0 ? '↑' : '↓') + ' ' + f1(Math.abs(trend)) + '</span>'
        + '</button>';
    }).join('');

    var decadeHtml = '';
    for (var d = 0; d < 10; d++) {
      var arr = points.slice(d * 10, d * 10 + 10).map(function (p) { return p.close; });
      if (!arr.length) continue;
      var da = mean(arr);
      var h = Math.max(8, Math.min(100, (da - 20) / 70 * 100));
      decadeHtml += '<div class="k13-decade">'
        + '<div class="k13-decade__barwrap"><div class="k13-decade__bar ' + (da >= avg ? 'is-good' : 'is-low') + '" style="height:' + h.toFixed(1) + '%"></div></div>'
        + '<b>' + f1(da) + '</b><span>' + points[d * 10].year + 's</span></div>';
    }

    root.innerHTML = ''
      + '<div class="k13-head"><div><span class="k13-kicker">CENTENNIAL READING</span><h3>百年命势总览</h3></div><p>把 100 根年度蜡烛拆成四组读数：均分、上行比例、峰谷位置与阶段节奏。</p></div>'
      + '<div class="k13-kpis">' + kpis + '</div>'
      + '<div class="k13-summary">' + esc(data.summary || '') + '</div>'
      + '<div class="k13-head k13-head--sub"><div><span class="k13-kicker">CURRENT YEAR</span><h3>流年读数</h3></div><p>点击上方蜡烛，或在下方明细里选一年；读数会跟着换。</p></div>'
      + '<div class="k13-selected"></div>'
      + '<div class="k13-head k13-head--sub"><div><span class="k13-kicker">TEN-YEAR STAGES</span><h3>大限阶段</h3></div><p>同一阶段名连续出现的年份归为一限，横向滑动可看完整各限。</p></div>'
      + '<div class="k13-stages">' + stageHtml + '</div>'
      + '<div class="k13-insight"></div>'
      + '<div class="k13-head k13-head--sub"><div><span class="k13-kicker">DECADE PULSE</span><h3>十年均分</h3></div><p>每根柱是这十年的平均收盘分；金色高于百年均分，铜红低于均分。</p></div>'
      + '<div class="k13-decades">' + decadeHtml + '</div>'
      + '<div class="k13-head k13-head--sub"><div><span class="k13-kicker">YEAR LEDGER</span><h3>流年明细</h3></div><p>默认看当前年前后三年；手机上只列收盘与涨跌，完整 OHLC 见上方读数。</p></div>'
      + '<div class="k13-tablehead"><button type="button" class="k13-more">展开全部 100 年</button><span>展开可查 100 年</span></div>'
      + '<div class="k13-tablewrap"></div>'
      + '<details class="k13-method"><summary>读图方法 · 分数怎么来的</summary>'
      + '<ul>'
      + '<li><b>蜡烛实体</b>：开盘到收盘。收盘高于开盘为阳线，表示这一年整体走强；反之为阴线。</li>'
      + '<li><b>上下影线</b>：当年达到过的高点与低点，影线越长，年内起伏越大。</li>'
      + '<li><b>金色 MA10</b>：十年移动均线，用来看趋势方向，不要拿单年高低当结论。</li>'
      + '<li><b>阶段标签</b>：紫微大限、八字大运或吠陀大运的段落名，决定这一年的底色。</li>'
      + '<li><b>分数口径</b>：以年度大限宫得分与流年命宫得分加权，50 为中线；它是文化算法演示，不是投资、医疗或人生决策建议。</li>'
      + '</ul></details>';

    panel.appendChild(root);

    var selBox = root.querySelector('.k13-selected');
    var insightBox = root.querySelector('.k13-insight');
    var tableWrap = root.querySelector('.k13-tablewrap');
    var moreBtn = root.querySelector('.k13-more');
    var svg = panel.querySelector('.zw-kline-full__chart svg');
    if (svg) { try { svg.setAttribute('preserveAspectRatio', 'none'); } catch (e) {} }

    function renderSelected() {
      var cur = points[idx];
      var prev = points[idx - 1];
      var st = stageAt(idx);
      var delta = prev ? cur.close - prev.close : cur.close - cur.open;
      var ma5arr = closes.slice(Math.max(0, idx - 4), idx + 1);
      var ma5 = mean(ma5arr);
      var pct = percentile(cur.close);
      var tone = cur.close >= cur.open ? UP : DOWN;
      var vsAvg = cur.close - avg;
      var note = (cur.note || '').split(' · ');
      var ganZhi = note.length > 1 ? note[note.length - 1] : '';
      var palace = note.length > 1 ? note.slice(0, -1).join(' · ') : (cur.note || '');
      var stageVs = st.avg - avg;
      selBox.innerHTML = ''
        + '<div class="k13-sel">'
        + '<div class="k13-sel__score" style="--v:' + Math.max(0, Math.min(100, cur.close)).toFixed(1) + ';--tone:' + tone + '">'
        + '<div class="k13-sel__ring"><strong>' + f1(cur.close) + '</strong><span>流年得分</span></div>'
        + '</div>'
        + '<div class="k13-sel__main">'
        + '<div class="k13-sel__title"><b>' + cur.year + '</b><span>' + cur.age + ' 岁</span><i>' + esc(cur.tag) + '</i><em class="' + (cur.close >= avg ? 'is-good' : 'is-low') + '">' + (cur.close >= avg ? '高于百年均分' : '低于百年均分') + '</em></div>'
        + '<div class="k13-ohlc">'
        + '<span><i>开</i><b>' + f1(cur.open) + '</b></span>'
        + '<span><i>高</i><b>' + f1(cur.high) + '</b></span>'
        + '<span><i>低</i><b>' + f1(cur.low) + '</b></span>'
        + '<span><i>收</i><b style="color:' + tone + '">' + f1(cur.close) + '</b></span>'
        + '<span><i>同比</i><b style="color:' + (delta >= 0 ? UP : DOWN) + '">' + (delta >= 0 ? '+' : '') + f1(delta) + '</b></span>'
        + '</div>'
        + '<div class="k13-sel__meta"><span>五年均 <b>' + f1(ma5) + '</b></span><span>百年分位 <b>' + pct + '%</b></span><span>较均分 <b style="color:' + (vsAvg >= 0 ? UP : DOWN) + '">' + (vsAvg >= 0 ? '+' : '') + f1(vsAvg) + '</b></span>' + (ganZhi ? '<span>' + esc(ganZhi) + '</span>' : '') + '</div>'
        + '<div class="k13-sel__note">' + esc(palace) + '</div>'
        + '</div></div>';
      insightBox.innerHTML = ''
        + '<div class="k13-insight__inner">'
        + '<span class="k13-insight__no">阶段解读</span>'
        + '<p>此刻在 <b>' + esc(st.tag) + '</b>（' + st.from + '–' + st.to + '，' + st.ageFrom + '–' + st.ageTo + ' 岁）。这十年均分 <b>' + f1(st.avg) + '</b>，' + (stageVs >= 0 ? '高于' : '低于') + '百年均分 ' + f1(Math.abs(stageVs)) + ' 分；本段最高 ' + f1(st.best) + '，最低 ' + f1(st.worst) + '。</p>'
        + '<p class="k13-insight__soft">阶段只说明“这十年的底色”，具体到某一年，仍要看当年蜡烛与 MA10 的位置。</p>'
        + '</div>';
    }

    function renderTable() {
      var rows = [];
      var from = 0, to = points.length - 1;
      if (!showAll) { from = Math.max(0, idx - 3); to = Math.min(points.length - 1, idx + 3); }
      for (var i = from; i <= to; i++) {
        var p = points[i];
        var d = i > 0 ? p.close - points[i - 1].close : p.close - p.open;
        rows.push('<tr class="' + (i === idx ? 'is-cur' : '') + '" data-i="' + i + '">'
          + '<td>' + p.year + '</td><td>' + p.age + '</td><td>' + esc(p.tag) + '</td>'
          + '<td>' + f1(p.open) + '</td><td>' + f1(p.high) + '</td><td>' + f1(p.low) + '</td>'
          + '<td class="' + (p.close >= p.open ? 'is-up' : 'is-down') + '">' + f1(p.close) + '</td>'
          + '<td class="' + (d >= 0 ? 'is-up' : 'is-down') + '">' + (d >= 0 ? '+' : '') + f1(d) + '</td>'
          + '</tr>');
      }
      tableWrap.innerHTML = '<table class="k13-table"><thead><tr><th>年份</th><th>年龄</th><th>阶段</th><th>开</th><th>高</th><th>低</th><th>收</th><th>涨跌</th></tr></thead><tbody>' + rows.join('') + '</tbody></table>';
      Array.prototype.forEach.call(tableWrap.querySelectorAll('tr[data-i]'), function (tr) {
        tr.addEventListener('click', function () { selectIndex(Number(tr.getAttribute('data-i')), true); });
      });
    }

    function selectIndex(i, syncChart) {
      idx = Math.max(0, Math.min(points.length - 1, i));
      renderSelected(); renderTable();
      if (syncChart && svg) {
        var rect = svg.getBoundingClientRect();
        var vx = 42 + (idx + 0.5) * ((1000 - 84) / 100);
        var cx = rect.left + (vx / 1000) * rect.width;
        try { svg.dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: cx, clientY: rect.top + rect.height / 2 })); } catch (e) {}
      }
    }

    function indexFromSvg(e) {
      if (!svg) return idx;
      var rect = svg.getBoundingClientRect();
      var vx = ((e.clientX - rect.left) / Math.max(1, rect.width)) * 1000;
      return Math.max(0, Math.min(points.length - 1, Math.floor((vx - 42) / ((1000 - 84) / 100))));
    }

    if (svg) {
      var lastMove = 0;
      svg.addEventListener('click', function (e) { selectIndex(indexFromSvg(e), false); }, true);
      svg.addEventListener('pointermove', function (e) {
        var now = Date.now(); if (now - lastMove < 90) return; lastMove = now;
        selectIndex(indexFromSvg(e), false);
      }, { passive: true });
    }

    Array.prototype.forEach.call(root.querySelectorAll('.k13-stage'), function (btn) {
      btn.addEventListener('click', function () {
        var i = Number(btn.getAttribute('data-i'));
        selectIndex(i, true);
        root.querySelector('.k13-selected').scrollIntoView({ behavior: 'smooth', block: 'center' });
      });
    });

    moreBtn.addEventListener('click', function () {
      showAll = !showAll;
      moreBtn.textContent = showAll ? '收起，只看前后三年' : '展开全部 100 年';
      renderTable();
    });

    renderSelected();
    renderTable();
    return true;
  }

  function boot() {
    if (inject()) return;
    var tries = 0;
    var timer = setInterval(function () {
      tries++;
      if (inject() || tries > 60) clearInterval(timer);
    }, 180);
  }

  var observer = new MutationObserver(function () {
    if (document.querySelector('.zw-kline-full__panel') && !document.querySelector('.k13')) {
      setTimeout(inject, 80);
    }
  });
  observer.observe(document.body, { childList: true, subtree: true });

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();
})();
