'use client';
/**
 * /vedic/chart — 吠陀专属盘面页（像紫微 /chart：盘面 + AI 解读同屏）。
 * 输入来源：?p=<base64url 分享参数> 或最近一次排盘（localStorage）。
 */
import { useEffect, useState } from 'react';
import Link from 'next/link';
import VedicChartView from '@/components/VedicChartView';
import ReadingChat from '@/components/ReadingChat';
import { decodeCast, encodeCast, readLastCast } from '@/lib/cast-store';
import type { VedicChart, VedicInput } from '@/lib/vedic';
import { calcVedicLocal } from '@/lib/vedic-local';

const STORE_KEY = 'zwVedicLastCast';
type Cast = { input: VedicInput; picks: { key: string; label: string }[]; label: string; ts: number };

export default function VedicChartPage() {
  const [cast, setCast] = useState<Cast | null>(null);
  const [chart, setChart] = useState<VedicChart | null>(null);
  const [shareUrl, setShareUrl] = useState('');
  const [loading, setLoading] = useState(true);
  const [err, setErr] = useState('');

  useEffect(() => {
    let alive = true;
    (async () => {
      const sp = new URLSearchParams(window.location.search);
      const p = sp.get('p');
      let c: Cast | null = null;
      let isShare = false;
      if (p) {
        const decoded = decodeCast<VedicInput>(p);
        if (decoded) { c = { input: decoded, picks: [], label: '分享的吠陀盘', ts: Date.now() }; isShare = true; }
      }
      if (!c) c = readLastCast<VedicInput>(STORE_KEY);
      if (!c || !c.input) {
        if (alive) { setLoading(false); setErr('还没有排盘记录。'); }
        return;
      }
      try {
        const chart = calcVedicLocal(c.input);
        if (!alive) return;
        setCast(c);
        setChart(chart);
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
    const url = `${window.location.origin}/vedic/chart?p=${encodeCast(cast.input)}`;
    try { await navigator.clipboard.writeText(url); } catch { /* 剪贴板不可用也给出链接 */ }
    setShareUrl(url);
  };

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
      <div className="px-5 py-4 flex items-center justify-between" style={{ borderBottom: '1px solid var(--border-soft)' }}>
        <Link href="/vedic" style={{ fontSize: 13, color: 'var(--ac)', letterSpacing: '0.25em', textDecoration: 'none' }}>← 重新排盘</Link>
        <div style={{ fontSize: 13, color: 'var(--tx-3)', letterSpacing: '0.25em' }}>吠陀 · 盘面</div>
        <Link href="/" style={{ fontSize: 13, color: 'var(--ac)', letterSpacing: '0.2em', textDecoration: 'none' }}>首页 →</Link>
      </div>

      <div className="max-w-6xl mx-auto px-5 py-7">
        {loading && <div style={{ fontSize: 13, color: 'var(--tx-2)', padding: '40px 0', textAlign: 'center' }}>排盘中…</div>}
        {!loading && err && (
          <div style={{ textAlign: 'center', padding: '40px 0' }}>
            <div style={{ fontSize: 13, color: 'var(--ji)' }}>{err}</div>
            <Link href="/vedic" style={{ fontSize: 13, color: 'var(--ac)', textDecoration: 'none' }}>去填写出生信息 →</Link>
          </div>
        )}
        {!loading && !err && cast && chart && (
          <>
            <div className="flex flex-wrap items-center justify-between gap-2 mb-4">
              <div style={{ fontSize: 13, color: 'var(--tx-3)' }}>{cast.label || '吠陀盘'}</div>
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
                <VedicChartView chart={chart} />
              </div>
              <div className="min-w-0">
                <ReadingChat
                  key={String(cast.ts)}
                  api="/api/vedic/interpret"
                  input={cast.input as unknown as Record<string, unknown>}
                  localKind="vedic"
                  localChart={chart as unknown as Record<string, unknown>}
                  storageKey="zwVedicModel"
                  placeholder="想问什么？例如：我的上升和月亮宿说明什么？"
                  quick={['做一个完整的吠陀解读', '我的事业方向在哪里？', '当前大运的主题是什么？', '感情与关系模式怎么样？']}
                />
              </div>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
