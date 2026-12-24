'use client';
/**
 * /bazi/chart — 八字专属盘面页（像紫微 /chart：盘面 + AI 解读同屏）。
 * 输入来源：?p=<base64url 分享参数> 或最近一次排盘（localStorage）。
 */
import { useEffect, useState } from 'react';
import Link from 'next/link';
import BaziChartView from '@/components/BaziChartView';
import ReadingChat from '@/components/ReadingChat';
import { decodeCast, encodeCast, readLastCast } from '@/lib/cast-store';
import { buildBaziChart, type BaziChart, type BaziInput } from '@/lib/bazi/calc';

const STORE_KEY = 'zwBaziLastCast';
type Cast = { input: BaziInput; picks: { key: string; label: string }[]; label: string; ts: number };

export default function BaziChartPage() {
  const [cast, setCast] = useState<Cast | null>(null);
  const [chart, setChart] = useState<BaziChart | null>(null);
  const [shareUrl, setShareUrl] = useState('');
  const [loading, setLoading] = useState(true);
  const [err, setErr] = useState('');

  useEffect(() => {
    let alive = true;
    (async () => {
      const sp = new URLSearchParams((window as unknown as { __ZW_INIT_SEARCH__?: string }).__ZW_INIT_SEARCH__ || window.location.search);
      const p = sp.get('p');
      let c: Cast | null = null;
      let isShare = false;
      if (p) {
        const decoded = decodeCast<BaziInput>(p);
        if (decoded) { c = { input: decoded, picks: [], label: '分享的八字盘', ts: Date.now() }; isShare = true; }
      }
      if (!c) c = readLastCast<BaziInput>(STORE_KEY);
      if (!c || !c.input) {
        if (alive) { setLoading(false); setErr('还没有排盘记录。'); }
        return;
      }
      try {
        const data = { chart: buildBaziChart(c.input) };
        if (!alive) return;
        setCast(c);
        setChart(data.chart);
        if (isShare) setShareUrl(window.location.href);
      } catch (e) {
        if (alive) setErr(e instanceof Error ? e.message : String(e));
      } finally {
        if (alive) setLoading(false);
      }
    })();
    return () => { alive = false; };
  }, []);

  const copyShare = async () => {
    if (!cast) return;
    const url = `${window.location.origin}/bazi/chart?p=${encodeCast(cast.input)}`;
    try { await navigator.clipboard.writeText(url); } catch { /* 剪贴板不可用也给出链接 */ }
    setShareUrl(url);
  };

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
      <div className="px-5 py-4 flex items-center justify-between" style={{ borderBottom: '1px solid var(--border-soft)' }}>
        <Link href="/bazi" style={{ fontSize: 13, color: 'var(--ac)', letterSpacing: '0.25em', textDecoration: 'none' }}>← 重新排盘</Link>
        <div style={{ fontSize: 13, color: 'var(--tx-3)', letterSpacing: '0.25em' }}>八字 · 盘面</div>
        <Link href="/" style={{ fontSize: 13, color: 'var(--ac)', letterSpacing: '0.2em', textDecoration: 'none' }}>首页 →</Link>
      </div>

      <div className="max-w-6xl mx-auto px-5 py-7">
        {loading && <div style={{ fontSize: 13, color: 'var(--tx-2)', padding: '40px 0', textAlign: 'center' }}>排盘中…</div>}
        {!loading && err && (
          <div style={{ textAlign: 'center', padding: '40px 0' }}>
            <div style={{ fontSize: 13, color: 'var(--ji)' }}>{err}</div>
            <Link href="/bazi" style={{ fontSize: 13, color: 'var(--ac)', textDecoration: 'none' }}>去填写出生信息 →</Link>
          </div>
        )}
        {!loading && !err && cast && chart && (
          <>
            <div className="flex flex-wrap items-center justify-between gap-2 mb-4">
              <div style={{ fontSize: 13, color: 'var(--tx-3)' }}>{cast.label || '八字盘'}</div>
              <button type="button" onClick={copyShare}
                style={{ fontSize: 11.5, padding: '4px 12px', borderRadius: 999, cursor: 'pointer', border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)' }}>
                {shareUrl ? '链接已复制 ✓' : '复制分享链接'}
              </button>
            </div>
            {cast.picks.length > 0 && (
              <div className="flex flex-wrap gap-1.5 mb-3">
                {cast.picks.map((s) => (
                  <span key={s.key} style={{ fontSize: 11, padding: '3px 9px', borderRadius: 999, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)' }}>
                    智能 · {s.key}：{s.label}
                  </span>
                ))}
              </div>
            )}
            <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_minmax(0,460px)] xl:grid-cols-[minmax(0,1fr)_minmax(0,520px)]" style={{ gap: 16, alignItems: 'start' }}>
              <div className="min-w-0">
                <BaziChartView chart={chart} />
              </div>
              <div className="min-w-0">
                <ReadingChat
                  key={String(cast.ts)}
                  api="/api/bazi/interpret"
                  input={cast.input as unknown as Record<string, unknown>}
                  localKind="bazi"
                  storageKey="zwBaziModel"
                  placeholder="想问什么？例如：我这步大运适合换工作吗？"
                  quick={['做一个完整的八字解读', '我的用神和喜忌是什么？', '未来三年事业要注意什么？', '感情与婚姻怎么样？']}
                />
              </div>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
