'use client';
/**
 * 数据参考 同盘原文 + 互相印证面板
 *
 * 挂在命盘页右栏，与 AI 解读并列（Tab 切换）。打开时按本盘 birthInfo 检索
 * 数据参考（674,976 盘 × 13 维）的同盘解读，并把「命宫主星 / 五行局 / 身宫 / 大限」
 * 四项结构性事实与排盘引擎逐项比对，给出印证结论。
 *
 * 数据参考许可 CC BY 4.0，须保留来源标注（页脚已标注）。
 */
import { useEffect, useState } from 'react';
import type { ZiweiChart } from '@/lib/ziwei/types';
import { parseV4Facts, verifyV4, verdictSummary, type VerifyRow } from '@/lib/v4/verify';
import { getV4Cache, saveV4Cache, type V4CachePayload } from '@/lib/client/v4-cache';
import { lookupV4Local, type V4Progress } from '@/lib/client/v4-local';

export interface V4Resp {
  found: boolean;
  k?: string;
  y?: number;
  m?: number;
  d?: number;
  h?: number;
  g?: string;
  ms?: string | null;
  t?: Record<string, number> | null;
  c?: Record<string, string>;
  topics?: [string, string][];
  source?: { attribution?: string; license?: string; generatedAt?: string };
  error?: string;
}

type State =
  | { status: 'idle' }
  | { status: 'loading'; message?: string }
  | { status: 'ok'; data: V4Resp; rows: VerifyRow[]; totalChars: number }
  | { status: 'missing'; message: string };

/** 同一年同一张盘只拉一次；换盘再来命中缓存 */
const memCache = new Map<string, V4Resp>();
const YEAR_MIN = 1950;
const YEAR_MAX = 2026;

const VERDICT_STYLE: Record<VerifyRow['verdict'], { color: string; icon: string; text: string }> = {
  match:    { color: '#3f8f63', icon: '✓', text: '一致' },
  partial:  { color: '#b8862b', icon: '≈', text: '部分' },
  mismatch: { color: '#c0564b', icon: '✗', text: '不符' },
  unknown:  { color: 'var(--tx-3)', icon: '—', text: '无数据' },
};

/** 结果区（独立组件，便于服务端渲染冒烟测试） */
export function V4Result({ data, rows, totalChars }: { data: V4Resp; rows: VerifyRow[]; totalChars: number }) {
  const summary = verdictSummary(rows);
  return (
    <div className="p-3 space-y-3">
      {/* 互相印证 */}
      <section>
        <div className="flex items-baseline justify-between mb-2">
          <h3 className="text-[12px] tracking-widest" style={{ color: 'var(--tx-2)' }}>互相印证</h3>
          <span className="text-[11px]" style={{ color: 'var(--tx-3)' }}>
            {summary.text}
            {summary.unknown > 0 ? ` · ${summary.unknown} 项数据参考未写` : ''}
          </span>
        </div>

        <div className="rounded-lg overflow-hidden" style={{ border: '1px solid var(--bdr)' }}>
          {rows.map((r, i) => {
            const v = VERDICT_STYLE[r.verdict];
            return (
              <div
                key={r.key}
                className="px-3 py-2.5"
                style={{ borderTop: i === 0 ? 'none' : '1px solid var(--bdr)', background: 'var(--bg-0)' }}
              >
                <div className="flex items-center justify-between gap-2">
                  <span className="text-[12px] font-medium" style={{ color: 'var(--tx-1)' }}>{r.label}</span>
                  <span className="text-[11px] whitespace-nowrap" style={{ color: v.color }}>
                    {v.icon} {v.text}
                  </span>
                </div>
                <div className="grid grid-cols-2 gap-2 mt-1.5">
                  <div>
                    <div className="text-[10px] tracking-wider" style={{ color: 'var(--tx-3)' }}>本盘引擎</div>
                    <div className="text-[12px] leading-snug mt-0.5" style={{ color: 'var(--tx-1)' }}>{r.engine}</div>
                  </div>
                  <div>
                    <div className="text-[10px] tracking-wider" style={{ color: 'var(--tx-3)' }}>数据参考</div>
                    <div className="text-[12px] leading-snug mt-0.5" style={{ color: 'var(--tx-1)' }}>{r.dataset}</div>
                  </div>
                </div>
                {r.note && (
                  <div className="text-[11px] mt-1 leading-relaxed" style={{ color: 'var(--tx-3)' }}>{r.note}</div>
                )}
              </div>
            );
          })}
        </div>

        <p className="text-[11px] mt-2 leading-relaxed" style={{ color: 'var(--tx-3)' }}>
          只比对结构性事实（主星 / 五行局 / 身宫 / 大限）。数据参考亮度口径为「现代修正 v2」，
          与本盘《斗数全书》亮度可能有细微差异，故不比对亮度。
        </p>
      </section>

      {/* 13 维原文 */}
      <section>
        <div className="flex items-baseline justify-between mb-2">
          <h3 className="text-[12px] tracking-widest" style={{ color: 'var(--tx-2)' }}>同盘原文 · 13 维</h3>
          <span className="text-[11px]" style={{ color: 'var(--tx-3)' }}>
            共 {totalChars.toLocaleString()} 字
          </span>
        </div>

        {(data.topics ?? []).map(([topicKey, label]) => {
          const raw = data.c?.[topicKey] || '';
          const text = raw.replace(/^\s*\*\*【[^】]*】\*\*\s*/, '').trim();
          return (
            <details key={topicKey} open={topicKey === 'overview'} className="rounded-lg mb-1.5" style={{ border: '1px solid var(--bdr)', background: 'var(--bg-0)' }}>
              <summary className="cursor-pointer px-3 py-2 text-[12px] flex items-center justify-between" style={{ color: 'var(--tx-1)', listStyle: 'none' }}>
                <span style={{ color: 'var(--ac)' }}>{label}</span>
                <span className="text-[10px]" style={{ color: 'var(--tx-3)' }}>{text.length} 字</span>
              </summary>
              <div className="px-3 pb-3 text-[13px] leading-[1.85] whitespace-pre-wrap" style={{ color: 'var(--tx-2)' }}>
                {text}
              </div>
            </details>
          );
        })}
      </section>

      {/* 来源标注（CC BY 4.0） */}
      <div className="rounded-lg p-2.5 text-[11px] leading-relaxed" style={{ background: 'var(--bg-1)', color: 'var(--tx-3)' }}>
        <span style={{ color: 'var(--ac-dim)' }}>数据来源 · CC BY 4.0 · </span>
        紫微斗数数据参考（674,976 盘 × 13 维），
        <a href="https://github.com/Renhuai123/ziwei-doushu" target="_blank" rel="noreferrer" style={{ color: 'var(--ac)' }}>
          Renhuai123/ziwei-doushu
        </a>
        ，作者王多鱼AI。数据由排盘引擎 + 断语库确定性生成，非 AI。
      </div>
    </div>
  );
}

export default function V4Panel({ chart, active }: { chart: ZiweiChart; active: boolean }) {
  const info = chart.birthInfo;
  const key = `${info.year}-${String(info.month).padStart(2, '0')}-${String(info.day).padStart(2, '0')}-${info.hour}-${info.gender}`;

  const [state, setState] = useState<State>({ status: 'idle' });
  const [nonce, setNonce] = useState(0);

  useEffect(() => {
    if (!active) return;
    if (state.status === 'ok' && state.data.k === key) return;

    const cached = memCache.get(key);
    if (cached) {
      const facts = parseV4Facts(cached);
      const rows = verifyV4(chart, facts);
      const totalChars = Object.values(cached.t ?? {}).reduce((s, n) => s + n, 0);
      setState({ status: 'ok', data: cached, rows, totalChars });
      return;
    }

    if (info.year < YEAR_MIN || info.year > YEAR_MAX) {
      setState({ status: 'missing', message: `该出生年份不在数据参考范围内（${YEAR_MIN}–${YEAR_MAX}）` });
      return;
    }

    let cancelled = false;
    setState({ status: 'loading', message: `正在向服务器取数…` });

    const progressText = (_p: V4Progress): string => '正在向服务器取数…';

    (async () => {
      // 先读本机已保存记录：断网也能看，且不重复解压。
      const cached = await getV4Cache(key);
      if (cancelled) return;
      if (cached?.data?.c) {
        const data = cached.data as V4Resp;
        memCache.set(key, data);
        const facts = parseV4Facts(data);
        const rows = verifyV4(chart, facts);
        const totalChars = Object.values(data.t ?? {}).reduce((s, n) => s + n, 0);
        setState({ status: 'ok', data, rows, totalChars });
        return;
      }

      try {
        const result = await lookupV4Local(
          info.year,
          info.month,
          info.day,
          info.hour,
          info.gender,
          (p) => {
            if (!cancelled) setState({ status: 'loading', message: progressText(p) });
          },
        );
        if (cancelled) return;
        const json = result.data as V4Resp;
        if (!json.found || !json.c || !json.k) {
          setState({ status: 'missing', message: json.error || '该日期不在数据参考中' });
          return;
        }
        memCache.set(key, json);
        // 客户端解压后只保留当前盘记录；积分面板可删除整年或全部缓存。
        void saveV4Cache(json as unknown as V4CachePayload);
        const facts = parseV4Facts(json);
        const rows = verifyV4(chart, facts);
        const totalChars = Object.values(json.t ?? {}).reduce((s, n) => s + n, 0);
        setState({ status: 'ok', data: json, rows, totalChars });
      } catch (e) {
        if (cancelled) return;
        setState({ status: 'missing', message: e instanceof Error ? e.message : String(e) });
      }
    })();

    return () => { cancelled = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [active, key, nonce]);

  const summary = state.status === 'ok' ? verdictSummary(state.rows) : null;

  return (
    <div
      className="flex flex-col h-[88dvh] min-h-[560px] lg:h-[calc(100dvh_-_64px)] lg:min-h-[820px] rounded-xl overflow-hidden"
      style={{ background: 'var(--bg-card)', border: '1px solid var(--bdr)', boxShadow: 'var(--sh-sm)' }}
    >
      {/* ── 头部 ── */}
      <div className="flex-shrink-0 px-3 py-2.5 flex items-center gap-2" style={{ borderBottom: '1px solid var(--bdr)' }}>
        <span className="text-[12px] tracking-widest" style={{ color: 'var(--ac)' }}>✦ 数据参考</span>
        <code className="text-[11px] truncate flex-1" style={{ color: 'var(--tx-3)' }}>{key}</code>
        {summary && (
          <span
            className="text-[11px] px-2 py-0.5 rounded-full whitespace-nowrap"
            style={{
              color: summary.mismatch > 0 ? '#c0564b' : summary.total > 0 ? '#3f8f63' : 'var(--tx-3)',
              border: `1px solid ${summary.mismatch > 0 ? 'rgba(192,86,75,0.45)' : summary.total > 0 ? 'rgba(63,143,99,0.45)' : 'var(--bdr)'}`,
              background: summary.mismatch > 0 ? 'rgba(192,86,75,0.08)' : summary.total > 0 ? 'rgba(63,143,99,0.08)' : 'transparent',
            }}
          >
            {summary.text}
          </span>
        )}
      </div>

      {/* ── 主体 ── */}
      <div className="flex-1 overflow-y-auto min-h-0 relative">
        {state.status === 'idle' && (
          <div className="h-full flex flex-col items-center justify-center text-center px-6">
            <div className="text-[32px] mb-2" style={{ color: 'var(--ac)', opacity: 0.12 }}>◎</div>
            <p className="text-[12px]" style={{ color: 'var(--tx-3)' }}>切换到本页时自动检索同盘数据</p>
          </div>
        )}

        {state.status === 'loading' && (
          <div className="h-full flex flex-col items-center justify-center text-center px-6">
            <div className="w-5 h-5 rounded-full animate-spin mb-3" style={{ border: '2px solid var(--bdr-med)', borderTopColor: 'var(--ac)' }} />
            <p className="text-[12px] leading-relaxed" style={{ color: 'var(--tx-3)' }}>
              {state.message || `正在向服务器取数…`}
              <br />
              数据在服务器按需返回；本地排盘、本地解读可离线使用。
            </p>
          </div>
        )}

        {state.status === 'missing' && (
          <div className="p-4">
            <div
              className="rounded-lg p-3 text-[12px] leading-relaxed"
              style={{ border: '1px solid rgba(192,86,75,0.35)', background: 'rgba(192,86,75,0.06)', color: '#c0564b' }}
            >
              {state.message}
            </div>
            <button
              type="button"
              onClick={() => { memCache.delete(key); setNonce(n => n + 1); }}
              className="mt-3 px-3 py-1.5 rounded-lg text-[12px]"
              style={{ border: '1px solid var(--bdr-med)', background: 'var(--bg-0)', color: 'var(--tx-2)' }}
            >
              重试
            </button>
          </div>
        )}

        {state.status === 'ok' && (
          <V4Result data={state.data} rows={state.rows} totalChars={state.totalChars} />
        )}
      </div>
    </div>
  );
}
