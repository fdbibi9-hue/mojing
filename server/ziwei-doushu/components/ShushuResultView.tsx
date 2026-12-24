'use client';
/**
 * 术数盘面视图：结果标题 + 盘面区块（kv/grid/table/chips/lines/text）。
 * 各术数单页原地出盘共用；不再有聚合选择页或 /shushu/chart 跳转。
 */
import type { Block, CalcResult } from '@/lib/shushu/core';

function renderBlock(b: Block, i: number) {
  const title = b.title ? (
    <div style={{ fontSize: 12, color: 'var(--tx-3)', margin: '0 0 6px', letterSpacing: '0.08em', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}><span>{b.title}</span>{b.type === 'table' && b.head.length >= 6 && <span style={{ fontSize: 10, opacity: 0.7, letterSpacing: '0.06em', whiteSpace: 'nowrap' }}>左右滑动 →</span>}</div>
  ) : null;

  if (b.type === 'kv') {
    return (
      <div key={i} style={{ marginBottom: 16 }}>
        {title}
        <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
          {b.items.map((it) => (
            <div key={it.k} style={{ border: '1px solid var(--border-soft)', borderRadius: 12, padding: '8px 10px', background: 'var(--bg-card)' }}>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)' }}>{it.k}</div>
              <div style={{ fontSize: 12.5, color: 'var(--tx-0)', marginTop: 2, lineHeight: 1.6 }}>{it.v}</div>
            </div>
          ))}
        </div>
      </div>
    );
  }
  if (b.type === 'grid') {
    return (
      <div key={i} style={{ marginBottom: 16 }}>
        {title}
        <div className="grid gap-2 shushu-result-grid" data-cols={Math.min(b.cols || 3, 5)}
          style={{ gridTemplateColumns: `repeat(${Math.min(b.cols || 3, 5)}, minmax(0, 1fr))` }}>
          {b.cells.map((c, k) => (
            <div key={k} style={{
              border: `1px solid ${c.accent ? 'var(--ac-bdr)' : 'var(--bdr)'}`,
              background: c.accent ? 'var(--ac-bg)' : 'var(--bg-card)',
              borderRadius: 12, padding: '10px 8px', textAlign: 'center',
            }}>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)' }}>{c.head}</div>
              <div style={{ fontSize: 14, color: c.accent ? 'var(--ac)' : 'var(--tx-0)', margin: '3px 0', lineHeight: 1.4 }}>{c.main}</div>
              {c.sub && <div style={{ fontSize: 10, color: 'var(--tx-3)', lineHeight: 1.5 }}>{c.sub}</div>}
            </div>
          ))}
        </div>
      </div>
    );
  }
  if (b.type === 'table') {
    return (
      <div key={i} style={{ marginBottom: 16 }}>
        {title}
        <div className="overflow-x-auto">
          <table style={{ width: '100%', minWidth: b.head.length >= 6 ? 560 : undefined, borderCollapse: 'collapse', fontSize: 12 }}>
            <thead>
              <tr style={{ color: 'var(--tx-3)', fontSize: 11, letterSpacing: '0.04em' }}>
                {b.head.map((h) => <th key={h} style={{ textAlign: 'left', padding: '5px 5px', whiteSpace: 'nowrap' }}>{h}</th>)}
              </tr>
            </thead>
            <tbody>
              {b.rows.map((r, k) => (
                <tr key={k} style={{ borderTop: '1px solid var(--border-soft)' }}>
                  {r.map((c, j) => <td key={j} style={{ padding: '7px 6px', color: j === 0 ? 'var(--tx-0)' : 'var(--tx-2)', whiteSpace: 'nowrap' }}>{c}</td>)}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }
  if (b.type === 'chips') {
    return (
      <div key={i} style={{ marginBottom: 16 }}>
        {title}
        <div className="flex flex-wrap gap-1.5">
          {b.items.map((x) => (
            <span key={x} style={{ fontSize: 11, padding: '3px 9px', borderRadius: 999, border: '1px solid var(--border-medium)', color: 'var(--tx-2)' }}>{x}</span>
          ))}
        </div>
      </div>
    );
  }
  if (b.type === 'lines') {
    return (
      <div key={i} style={{ marginBottom: 16 }}>
        {title}
        <div style={{ fontSize: 12.5, color: 'var(--tx-2)', lineHeight: 1.9 }}>
          {b.lines.map((l, k) => <div key={k}>{l}</div>)}
        </div>
      </div>
    );
  }
  return (
    <div key={i} style={{ marginBottom: 16 }}>
      {title}
      <div style={{ fontSize: 12.5, color: 'var(--tx-2)', lineHeight: 1.9, whiteSpace: 'pre-wrap' }}>{b.text}</div>
    </div>
  );
}

export default function ShushuResultView({ result, datetime, methodLabel }: { result: CalcResult; datetime: string; methodLabel?: string }) {
  return (
    <div style={{ background: 'var(--bg-1)', border: '1px solid var(--border-medium)', borderRadius: 16, padding: 18 }}>
      <div style={{ marginBottom: 16 }}>
        <div style={{ fontSize: 12, color: 'var(--tx-3)', letterSpacing: '0.08em', marginBottom: 5 }}>
          {methodLabel || result.method} · {datetime.replace('T', ' ')}
        </div>
        <div style={{ fontSize: 20, color: 'var(--tx-0)', letterSpacing: '0.06em' }}>{result.title}</div>
        {result.subtitle && (
          <div style={{ fontSize: 12, color: 'var(--tx-3)', marginTop: 5, letterSpacing: '0.02em', lineHeight: 1.7 }}>{result.subtitle}</div>
        )}
      </div>
      {result.blocks.map(renderBlock)}
    </div>
  );
}
