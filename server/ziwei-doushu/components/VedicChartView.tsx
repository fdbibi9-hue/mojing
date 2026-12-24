'use client';
/**
 * 吠陀星盘视图：上升/月亮宿/当前大运 + 九曜落宫 + 十二宫 + 大运序列。
 * /vedic（原地兜底）与 /vedic/chart（专属盘面页）共用。
 */
import type { VedicChart } from '@/lib/vedic';

export default function VedicChartView({ chart }: { chart: VedicChart }) {
  const today = new Date().toISOString().slice(0, 10);
  const currentMd = chart.dasha.sequence.find((x) => x.start <= today && today <= x.end);
  return (
    <>
      <div className="ui-card ui-card--ink" style={{ padding: 18 }}>
        <div className="flex flex-wrap items-baseline justify-between gap-2">
          <div style={{ fontSize: 13, color: 'var(--tx-3)' }}>{chart.input.local}（{chart.input.tz}）</div>
          <div style={{ fontSize: 11.5, color: 'var(--tx-3)' }}>岁差基准 True Chitra · ayanamsa {chart.ayanamsa.toFixed(3)}°</div>
        </div>

        <div className="grid md:grid-cols-3 gap-3 mt-4">
          <div style={{ border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', borderRadius: 12, padding: 12 }}>
            <div style={{ fontSize: 11, color: 'var(--tx-3)', letterSpacing: '0.2em' }}>上升 LAGNA</div>
            <div style={{ fontSize: 24, color: 'var(--ac)', margin: '4px 0' }}>{chart.lagna.sign} {chart.lagna.degStr}</div>
            <div style={{ fontSize: 11.5, color: 'var(--tx-2)' }}>{chart.lagna.nakshatra}宿 第 {chart.lagna.pada} 分 · 命主星 {chart.lagna.lord}</div>
          </div>
          <div style={{ border: '1px solid var(--border-soft)', background: 'var(--bg-card)', borderRadius: 12, padding: 12 }}>
            <div style={{ fontSize: 11, color: 'var(--tx-3)', letterSpacing: '0.2em' }}>月亮宿</div>
            <div style={{ fontSize: 20, color: 'var(--tx-0)', margin: '6px 0' }}>{chart.dasha.moonNakshatra}</div>
            <div style={{ fontSize: 11.5, color: 'var(--tx-2)' }}>宿主 {chart.dasha.moonNakshatraLord} · 出生余额 {chart.dasha.balanceYears} 年</div>
          </div>
          <div style={{ border: '1px solid var(--border-soft)', background: 'var(--bg-card)', borderRadius: 12, padding: 12 }}>
            <div style={{ fontSize: 11, color: 'var(--tx-3)', letterSpacing: '0.2em' }}>当前大运</div>
            <div style={{ fontSize: 20, color: 'var(--tx-0)', margin: '6px 0' }}>{currentMd ? currentMd.lord : '—'}</div>
            <div style={{ fontSize: 11.5, color: 'var(--tx-2)' }}>
              {currentMd ? `${currentMd.start} → ${currentMd.end}` : '超出所列范围'}
            </div>
          </div>
        </div>

        <div style={{ fontSize: 12, color: 'var(--tx-3)', letterSpacing: '0.08em', margin: '16px 0 6px' }}>九曜落宫</div>
        <div className="overflow-x-auto">
          <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: 12 }}>
            <thead>
              <tr style={{ color: 'var(--tx-3)', fontSize: 11 }}>
                <th style={{ textAlign: 'left', padding: '5px 4px' }}>星曜</th>
                <th style={{ textAlign: 'left', padding: '5px 4px' }}>星座 / 度数</th>
                <th style={{ textAlign: 'center', padding: '5px 4px' }}>宫</th>
                <th style={{ textAlign: 'left', padding: '5px 4px' }}>宿 / 分</th>
                <th style={{ textAlign: 'left', padding: '5px 4px' }}>状态</th>
              </tr>
            </thead>
            <tbody>
              {chart.planets.map((p) => (
                <tr key={p.name} style={{ borderTop: '1px solid var(--border-soft)' }}>
                  <td style={{ padding: '6px 4px', color: 'var(--tx-0)' }}>{p.name}</td>
                  <td style={{ padding: '6px 4px', color: 'var(--tx-1)' }}>{p.sign} {p.degStr}</td>
                  <td style={{ padding: '6px 4px', textAlign: 'center', color: 'var(--tx-2)' }}>{p.house}</td>
                  <td style={{ padding: '6px 4px', color: 'var(--tx-2)' }}>{p.nakshatra} · {p.pada}</td>
                  <td style={{ padding: '6px 4px', color: 'var(--tx-3)' }}>
                    {[p.retrograde ? '逆行' : '', p.dignity, p.combust ? '燃烧' : ''].filter(Boolean).join(' / ') || '—'}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        <div style={{ fontSize: 12, color: 'var(--tx-3)', margin: '14px 0 6px' }}>十二宫（整宫制）</div>
        <div className="grid grid-cols-2 md:grid-cols-4 gap-1.5">
          {chart.houses.map((h) => (
            <div key={h.house} style={{ border: '1px solid var(--border-soft)', background: 'var(--bg-card)', borderRadius: 8, padding: '6px 8px' }}>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)' }}>{h.house} 宫 · 宫主 {h.lord}</div>
              <div style={{ fontSize: 13, color: 'var(--tx-0)' }}>{h.sign}</div>
              <div style={{ fontSize: 10.5, color: 'var(--tx-2)', minHeight: 15 }}>{h.occupants.join('、') || '空宫'}</div>
            </div>
          ))}
        </div>

        {chart.yogas.length > 0 && (
          <div className="flex flex-wrap gap-2 mt-4">
            {chart.yogas.map((yy) => (
              <span key={yy.name} title={yy.detail} style={{ fontSize: 11, padding: '3px 9px', borderRadius: 999, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)' }}>
                {yy.name}
              </span>
            ))}
          </div>
        )}
      </div>

      <div className="ui-card ui-card--ink" style={{ padding: 18 }}>
        <div style={{ fontSize: 12, color: 'var(--tx-3)', marginBottom: 8 }}>Vimshottari 大运</div>
        <div className="flex flex-col gap-2">
          {chart.dasha.sequence.map((md) => {
            const isCur = currentMd?.lord === md.lord && currentMd?.start === md.start;
            return (
              <div key={md.lord + md.start} style={{
                border: `1px solid ${isCur ? 'var(--ac)' : 'var(--bdr)'}`,
                background: isCur ? 'var(--ac-bg)' : 'var(--bg-card)',
                borderRadius: 10, padding: '8px 10px',
              }}>
                <div className="flex items-baseline justify-between gap-2">
                  <span style={{ fontSize: 14, color: isCur ? 'var(--ac)' : 'var(--tx-0)' }}>{md.lord} 大运</span>
                  <span style={{ fontSize: 11, color: 'var(--tx-3)' }}>{md.start} → {md.end}（{md.years} 年）</span>
                </div>
                <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 3, lineHeight: 1.7 }}>
                  {md.sub.map((s) => `${s.lord} ${s.start.slice(0, 7)}`).join(' · ')}
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </>
  );
}
