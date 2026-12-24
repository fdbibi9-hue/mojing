'use client';
/**
 * /shushu/chart — 二级术数专属盘面页（排哪门显示哪门：六爻/梅花/奇门/塔罗/灵签…通用）。
 * 输入来源：?p=<base64url 分享参数>（小盘）或最近一次排盘（localStorage）。
 */
import { useEffect, useState } from 'react';
import Link from 'next/link';
import ShushuResultView from '@/components/ShushuResultView';
import ReadingChat from '@/components/ReadingChat';
import { METHOD_MAP } from '@/lib/shushu/core';
import { calcShushu } from '@/lib/shushu';
import { decodeCast, encodeCast, readLastCast } from '@/lib/cast-store';
import type { CalcResult, ShushuInput } from '@/lib/shushu/core';

const STORE_KEY = 'zwShushuLastCast';
type Cast = { input: ShushuInput; picks: { key: string; label: string }[]; label: string; ts: number };

export default function ShushuChartPage() {
  const [cast, setCast] = useState<Cast | null>(null);
  const [result, setResult] = useState<CalcResult | null>(null);
  const [shareUrl, setShareUrl] = useState('');
  const [shareable, setShareable] = useState(false);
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
        const decoded = decodeCast<ShushuInput>(p);
        if (decoded) { c = { input: decoded, picks: [], label: '分享的盘', ts: Date.now() }; isShare = true; }
      }
      if (!c) c = readLastCast<ShushuInput>(STORE_KEY);
      if (!c || !c.input) {
        if (alive) { setLoading(false); setErr('还没有排盘记录。'); }
        return;
      }
      try {
        // 离线重算：直接使用本地计算器，断网也能打开盘面
        const result = await calcShushu(c.input);
        if (!alive) return;
        setCast(c);
        setResult(result);
        const enc = encodeCast(c.input);
        if (enc.length <= 4000) { setShareable(true); if (isShare) setShareUrl(window.location.href); }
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
    const url = `${window.location.origin}/shushu/chart?p=${encodeCast(cast.input)}`;
    try { await navigator.clipboard.writeText(url); } catch { /* 剪贴板不可用也给出链接 */ }
    setShareUrl(url);
  };

  const def = cast ? METHOD_MAP[cast.input.method] : null;

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
      <div className="px-5 py-4 flex items-center justify-between" style={{ borderBottom: '1px solid var(--border-soft)' }}>
        <Link href="/shushu" style={{ fontSize: 13, color: 'var(--ac)', letterSpacing: '0.25em', textDecoration: 'none' }}>← 重新起盘</Link>
        <div style={{ fontSize: 13, color: 'var(--tx-3)', letterSpacing: '0.25em' }}>二级术数 · 盘面</div>
        <Link href="/" style={{ fontSize: 13, color: 'var(--ac)', letterSpacing: '0.2em', textDecoration: 'none' }}>首页 →</Link>
      </div>

      <div className="max-w-6xl mx-auto px-5 py-7">
        {loading && <div style={{ fontSize: 13, color: 'var(--tx-2)', padding: '40px 0', textAlign: 'center' }}>起盘中…</div>}
        {!loading && err && (
          <div style={{ textAlign: 'center', padding: '40px 0' }}>
            <div style={{ fontSize: 13, color: 'var(--ji)' }}>{err}</div>
            <Link href="/shushu" style={{ fontSize: 13, color: 'var(--ac)', textDecoration: 'none' }}>去选择术数起盘 →</Link>
          </div>
        )}
        {!loading && !err && cast && result && (
          <>
            <div className="flex flex-wrap items-center justify-between gap-2 mb-4">
              <div style={{ fontSize: 13, color: 'var(--tx-3)' }}>{cast.label || (def?.name ?? cast.input.method)}</div>
              {shareable ? (
                <button type="button" onClick={copyShare}
                  style={{ fontSize: 11.5, padding: '4px 12px', borderRadius: 999, cursor: 'pointer', border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)' }}>
                  {shareUrl ? '链接已复制 ✓' : '复制分享链接'}
                </button>
              ) : (
                <span style={{ fontSize: 11, color: 'var(--tx-3)' }}>含图片/答题数据的盘不支持分享链接</span>
              )}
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
            <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_minmax(0,380px)]" style={{ gap: 16, alignItems: 'start' }}>
              <ShushuResultView result={result} datetime={cast.input.datetime || ''} methodLabel={def?.name} />
              <ReadingChat
                key={String(cast.ts)}
                api="/api/shushu/interpret"
                input={cast.input as unknown as Record<string, unknown>}
                storageKey={cast.input.method === 'xiangtu' ? 'zwVisionModel' : 'zwShushuModel'}
                vision={cast.input.method === 'xiangtu'}
                localKind={cast.input.method === 'xiangtu' || cast.input.method === 'xiangshu' ? undefined : 'shushu'}
                localInput={cast.input.method === 'xiangtu' ? { ...(cast.input as unknown as Record<string, unknown>), image: undefined } : undefined}
                localResult={result as unknown as Record<string, unknown>}
                placeholder={cast.input.question ? `继续追问：${cast.input.question}` : '想就这个盘问什么？'}
                quick={['把这个盘讲得再具体一点', '这件事的关键阻力在哪？', '给我三条可执行建议']}
              />
            </div>
          </>
        )}
      </div>
    </div>
  );
}
