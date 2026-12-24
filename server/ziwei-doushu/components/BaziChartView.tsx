'use client';
/**
 * 八字盘面视图：概览（四柱/日主/五行/神煞）+ 大运流年。
 * /bazi（原地兜底）与 /bazi/chart（专属盘面页）共用。
 */
import type { BaziChart } from '@/lib/bazi/calc';

const ELEM_COLOR: Record<string, string> = { 木: '#2D7A4A', 火: '#A83228', 土: '#8A7018', 金: '#8A8A82', 水: '#1A56A8' };

export default function BaziChartView({ chart }: { chart: BaziChart }) {
  return (
    <>
      <div className="ui-card ui-card--ink" style={{ padding: 18 }}>
        <div className="flex flex-wrap items-baseline justify-between gap-3">
          <div style={{ fontSize: 13, color: 'var(--tx-3)' }}>
            {chart.usedTime.clockTime} · {chart.input.cityLabel} · {chart.input.gender === 'male' ? '男' : '女'}
          </div>
          <div style={{ fontSize: 12, color: 'var(--tx-3)' }}>{chart.lunarText} · 属{chart.shengXiao}</div>
        </div>
        <div style={{ fontSize: 12, color: 'var(--ac)', marginTop: 6 }}>
          排盘用真太阳时 {chart.usedTime.solarTime}（{chart.usedTime.note}）
        </div>

        <div className="grid grid-cols-4 gap-2 mt-5">
          {chart.pillars.map((p) => (
            <div key={p.label} style={{ textAlign: 'center', border: '1px solid var(--border-soft)', borderRadius: 12, padding: '10px 6px', background: 'var(--bg-card)' }}>
              <div style={{ fontSize: 11, color: 'var(--tx-3)', letterSpacing: '0.2em' }}>{p.label}柱</div>
              <div style={{ fontSize: 26, color: 'var(--tx-0)', margin: '6px 0 2px', letterSpacing: '0.08em' }}>{p.ganzhi}</div>
              <div style={{ fontSize: 11, color: 'var(--tx-2)' }}>{p.shiShenGan}</div>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 4 }}>
                {p.hideGan.map((g, i) => `${g}${p.hideGanShiShen[i] ? `·${p.hideGanShiShen[i]}` : ''}`).join(' ')}
              </div>
              <div style={{ fontSize: 10, color: 'var(--tx-3)', marginTop: 4 }}>{p.naYin}</div>
              <div style={{ fontSize: 10, color: 'var(--tx-3)' }}>空亡 {p.xunKong}</div>
            </div>
          ))}
        </div>

        <div className="grid md:grid-cols-2 gap-4 mt-5">
          <div>
            <div style={{ fontSize: 12, color: 'var(--tx-3)', letterSpacing: '0.08em', marginBottom: 6 }}>日主与旺衰</div>
            <div style={{ fontSize: 22, color: ELEM_COLOR[chart.dayMaster.element] || 'var(--tx-0)', fontWeight: 700 }}>
              {chart.dayMaster.gan}{chart.dayMaster.element}
              <span style={{ fontSize: 12, color: 'var(--tx-3)', marginLeft: 8 }}>{chart.dayMaster.yinYang} · {chart.dayMaster.level} · {chart.dayMaster.strengthScore}%</span>
            </div>
            <div style={{ fontSize: 11.5, color: 'var(--tx-2)', lineHeight: 1.8, marginTop: 6 }}>
              {chart.dayMaster.reasons.map((r) => <div key={r}>· {r}</div>)}
            </div>
          </div>
          <div>
            <div style={{ fontSize: 12, color: 'var(--tx-3)', letterSpacing: '0.08em', marginBottom: 6 }}>五行占比</div>
            {Object.entries(chart.wuXing.percent).map(([k, v]) => (
              <div key={k} className="flex items-center gap-2" style={{ marginBottom: 4 }}>
                <span style={{ width: 18, fontSize: 12, color: ELEM_COLOR[k] }}>{k}</span>
                <div style={{ flex: 1, height: 7, background: 'var(--bg-2)', borderRadius: 4, overflow: 'hidden' }}>
                  <div style={{ width: `${Math.min(100, v)}%`, height: '100%', background: ELEM_COLOR[k], opacity: 0.75 }} />
                </div>
                <span style={{ width: 44, textAlign: 'right', fontSize: 11, color: 'var(--tx-3)' }}>{v}%</span>
              </div>
            ))}
            <div style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 4 }}>
              最旺 {chart.wuXing.strongest} · 最弱 {chart.wuXing.weakest}
              {chart.wuXing.missing.length ? ` · 缺/极弱 ${chart.wuXing.missing.join('、')}` : ''}
            </div>
          </div>
        </div>

        {(chart.relations.length > 0 || chart.shenSha.length > 0) && (
          <div className="flex flex-wrap gap-2 mt-4">
            {chart.relations.map((r) => (
              <span key={r.detail} style={{ fontSize: 11, padding: '3px 9px', borderRadius: 999, border: '1px solid var(--border-medium)', color: 'var(--tx-2)' }}>
                {r.detail}
              </span>
            ))}
            {chart.shenSha.map((s) => (
              <span key={s.name} title={s.note} style={{ fontSize: 11, padding: '3px 9px', borderRadius: 999, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)' }}>
                {s.name}·{s.pillars.join('')}
              </span>
            ))}
          </div>
        )}
      </div>

      <div className="ui-card ui-card--ink" style={{ padding: 18 }}>
        <div className="flex items-baseline justify-between mb-3">
          <div style={{ fontSize: 12, color: 'var(--tx-3)' }}>大运（{chart.luck.forward ? '顺行' : '逆行'}，{chart.luck.startAge} 岁起运）</div>
          <div style={{ fontSize: 11.5, color: 'var(--tx-3)' }}>起运 {chart.luck.startDate}</div>
        </div>
        <div className="flex gap-2 overflow-x-auto pb-1">
          {chart.luck.daYun.map((dy) => (
            <div key={dy.ganZhi + dy.startYear} style={{
              flexShrink: 0, minWidth: 78, textAlign: 'center', padding: '8px 6px', borderRadius: 10,
              border: `1px solid ${dy.current ? 'var(--ac)' : 'var(--bdr)'}`,
              background: dy.current ? 'var(--ac-bg)' : 'var(--bg-card)',
            }}>
              <div style={{ fontSize: 16, color: dy.current ? 'var(--ac)' : 'var(--tx-0)' }}>{dy.ganZhi}</div>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 2 }}>{dy.startAge}-{dy.endAge} 岁</div>
              <div style={{ fontSize: 10, color: 'var(--tx-3)' }}>{dy.startYear}</div>
              <div style={{ fontSize: 10.5, color: 'var(--tx-2)', marginTop: 2 }}>{dy.shiShen}</div>
            </div>
          ))}
        </div>

        <div style={{ fontSize: 12, color: 'var(--tx-3)', margin: '14px 0 6px' }}>未来十年流年</div>
        <div className="grid grid-cols-5 md:grid-cols-10 gap-1.5">
          {chart.luck.liuNian.map((l) => (
            <div key={l.year} style={{ textAlign: 'center', padding: '5px 2px', borderRadius: 8, border: '1px solid var(--border-soft)', background: 'var(--bg-card)' }}>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)' }}>{l.year}</div>
              <div style={{ fontSize: 13, color: 'var(--tx-0)' }}>{l.ganZhi}</div>
              <div style={{ fontSize: 9.5, color: 'var(--tx-3)' }}>{l.shiShen}</div>
            </div>
          ))}
        </div>

        <div style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 10 }}>
          胎元 {chart.extra.taiYuan} · 命宫 {chart.extra.mingGong} · 身宫 {chart.extra.shenGong}
        </div>
      </div>
    </>
  );
}
