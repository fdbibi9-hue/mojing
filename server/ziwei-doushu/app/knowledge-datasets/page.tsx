'use client';

/**
 * /knowledge-datasets — 术数专题资料浏览。
 *
 * 五套资料：八字、梅花、皇极、塔罗、面相手相。
 * 在线时走主服务器的受控只读接口；离线壳回落到资料包中的同一份 JSON。
 * 页面只做检索与原文展示，不在这里做排盘或命理推断。
 */
import Link from 'next/link';
import { useEffect, useMemo, useState } from 'react';
import SiteHeader from '@/components/SiteHeader';
import BottomNav from '@/components/BottomNav';
import { DATASET_SETS, getDatasetMeta, isDatasetId, type DatasetId } from '@/lib/knowledge-datasets';

type RawCore = { title?: string; source?: string; text?: string };
type RawChunk = { id?: string; title?: string; source?: string; text?: string; page_start?: number; page_end?: number };
type RawCard = { id?: string; name?: string; book_name?: string; text?: string };
type RawDataset = { source?: string; core?: RawCore[]; chunks?: RawChunk[]; cards?: RawCard[] };

type Item = {
  key: string;
  title: string;
  source: string;
  text: string;
  tag: string;
  page?: string;
};

function pageLabel(start?: number, end?: number): string | undefined {
  if (!start) return undefined;
  if (end && end !== start) return `第 ${start}–${end} 页`;
  return `第 ${start} 页`;
}

function normalizeDataset(raw: RawDataset): Item[] {
  const out: Item[] = [];
  (raw.core || []).forEach((entry, i) => {
    if (!entry?.text) return;
    out.push({
      key: `core-${i}`,
      title: entry.title || '总纲',
      source: entry.source || raw.source || '资料库',
      text: entry.text,
      tag: '总纲',
    });
  });
  (raw.cards || []).forEach((card, i) => {
    if (!card?.text) return;
    out.push({
      key: `card-${card.id || i}`,
      title: card.name || card.id || `第 ${i + 1} 张`,
      source: card.book_name || raw.source || '牌义资料',
      text: card.text,
      tag: '牌义',
    });
  });
  (raw.chunks || []).forEach((chunk, i) => {
    if (!chunk?.text) return;
    out.push({
      key: `chunk-${chunk.id || i}`,
      title: chunk.title || '原文',
      source: chunk.source || raw.source || '资料库',
      text: chunk.text,
      tag: '原文',
      page: pageLabel(chunk.page_start, chunk.page_end),
    });
  });
  return out;
}

function shortSource(source: string, max = 52): string {
  if (source.length <= max) return source;
  return `${source.slice(0, max)}…`;
}

export default function KnowledgeDatasetsPage() {
  const [setId, setSetId] = useState<DatasetId>('bazi');
  const [raw, setRaw] = useState<RawDataset | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [reload, setReload] = useState(0);
  const [q, setQ] = useState('');
  const [limit, setLimit] = useState(30);
  const [openKeys, setOpenKeys] = useState<Set<string>>(new Set());

  const meta = getDatasetMeta(setId) || DATASET_SETS[0];

  // 首次进入时从地址栏取 set；静态离线壳没有服务端 searchParams，只能在客户端读。
  useEffect(() => {
    try {
      const requested = new URLSearchParams(window.location.search).get('set');
      if (requested && isDatasetId(requested)) setSetId(requested);
    } catch { /* ignore */ }
  }, []);

  useEffect(() => {
    let alive = true;
    setLoading(true);
    setError('');
    setRaw(null);
    setQ('');
    setLimit(30);
    setOpenKeys(new Set());

    (async () => {
      let data: RawDataset | null = null;
      // 1) 在线：主服务器受控接口（服务端读数据目录，不把数据节点暴露给客户端）
      try {
        const res = await fetch(`/api/knowledge/dataset?name=${encodeURIComponent(meta.id)}`, { cache: 'no-store' });
        if (res.ok) {
          const json = await res.json();
          if (json && (json.chunks || json.cards || json.core)) data = json;
        }
      } catch { /* 离线壳没有该接口，继续回落 */ }

      // 2) 离线：资料包中的同一份 JSON
      if (!data) {
        try {
          const res = await fetch(`/datasets/shushu/${meta.id}.json`, { cache: 'force-cache' });
          if (res.ok) data = await res.json();
        } catch { /* ignore */ }
      }

      if (!alive) return;
      if (data) {
        setRaw(data);
      } else {
        setError('资料还没有连接上。若这是新安装的客户端，请先在「我的」里完成资料包下载。');
      }
      setLoading(false);
    })();

    return () => { alive = false; };
  }, [meta.id, reload]);

  const items = useMemo(() => (raw ? normalizeDataset(raw) : []), [raw]);

  const filtered = useMemo(() => {
    const key = q.trim().toLowerCase();
    if (!key) return items;
    return items.filter((item) => `${item.title} ${item.source} ${item.text}`.toLowerCase().includes(key));
  }, [items, q]);

  const shown = filtered.slice(0, limit);

  const choose = (id: DatasetId) => {
    setSetId(id);
    try {
      window.history.replaceState(null, '', `/knowledge-datasets?set=${id}`);
    } catch { /* ignore */ }
  };

  const toggle = (key: string) => {
    setOpenKeys((prev) => {
      const next = new Set(prev);
      if (next.has(key)) next.delete(key);
      else next.add(key);
      return next;
    });
  };

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh', paddingBottom: 120 }}>
      <SiteHeader label="术数专题资料" current="knowledge" />
      <main className="max-w-3xl mx-auto px-5 py-7">
        <Link href="/knowledge-bases" style={{ fontSize: 11.5, color: 'var(--ac)', textDecoration: 'none', letterSpacing: '0.08em' }}>
          ← 返回知识库
        </Link>

        <section style={{
          marginTop: 14,
          padding: '19px 17px',
          borderRadius: 20,
          border: '1px solid var(--bdr)',
          background: 'linear-gradient(135deg, var(--ac-bg), var(--bg-1) 62%)',
          position: 'relative',
          overflow: 'hidden',
        }}>
          <div style={{ position: 'absolute', right: -22, top: -30, fontSize: 118, lineHeight: 1, color: 'var(--ac)', opacity: 0.06, fontWeight: 700 }}>{meta.icon}</div>
          <div style={{ fontSize: 10, letterSpacing: '0.36em', color: 'var(--ac)', marginBottom: 7 }}>KNOWLEDGE · {meta.en}</div>
          <h1 style={{ fontSize: 25, lineHeight: 1.3, letterSpacing: '0.1em', color: 'var(--tx-0)', fontWeight: 700, position: 'relative' }}>{meta.name}</h1>
          <p style={{ fontSize: 12.3, lineHeight: 1.85, color: 'var(--tx-2)', marginTop: 8, position: 'relative' }}>{meta.desc}</p>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5, marginTop: 11 }}>
            {meta.tags.map((tag) => (
              <span key={tag} style={{ fontSize: 9.5, padding: '3px 8px', borderRadius: 999, border: '1px solid var(--ac-bdr)', color: 'var(--ac)', background: 'var(--ac-bg)' }}>{tag}</span>
            ))}
          </div>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, marginTop: 13, position: 'relative' }}>
            <span style={{ fontSize: 10.5, lineHeight: 1.5, color: 'var(--tx-3)', minWidth: 0 }}>来源：{shortSource(meta.source)}</span>
            <Link href={meta.route} style={{ flexShrink: 0, fontSize: 11, color: 'var(--ac)', textDecoration: 'none', padding: '5px 10px', borderRadius: 999, border: '1px solid var(--ac-bdr)', background: 'var(--bg-1)' }}>
              {meta.routeLabel} →
            </Link>
          </div>
        </section>

        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, padding: '14px 0 4px' }} aria-label="切换资料集">
          {DATASET_SETS.map((set) => {
            const on = set.id === setId;
            return (
              <button key={set.id} type="button" onClick={() => choose(set.id)} aria-pressed={on}
                style={{ flexShrink: 0, padding: '7px 11px', borderRadius: 999, border: `1px solid ${on ? 'var(--ac-bdr)' : 'var(--bdr)'}`, background: on ? 'var(--ac-bg)' : 'var(--bg-1)', color: on ? 'var(--ac)' : 'var(--tx-3)', fontSize: 11.5, cursor: 'pointer', letterSpacing: '0.04em' }}>
                {set.icon} · {set.name.replace('资料', '').replace('古籍', '')}
              </button>
            );
          })}
        </div>

        <div style={{ marginTop: 12, marginBottom: 10 }}>
          <div style={{ position: 'relative' }}>
            <input value={q} onChange={(e) => { setQ(e.target.value); setLimit(30); }} placeholder="搜篇名、宫位、牌名或原文关键词…"
              aria-label="搜索资料"
              style={{ width: '100%', height: 44, borderRadius: 13, border: '1px solid var(--bdr)', background: 'var(--bg-1)', color: 'var(--tx-0)', padding: '0 38px 0 13px', fontSize: 13, outline: 'none' }} />
            {q && (
              <button type="button" onClick={() => setQ('')} aria-label="清空搜索"
                style={{ position: 'absolute', right: 8, top: 9, width: 26, height: 26, borderRadius: 99, border: 'none', background: 'transparent', color: 'var(--tx-3)', cursor: 'pointer', fontSize: 17 }}>×</button>
            )}
          </div>
          <div style={{ display: 'flex', justifyContent: 'space-between', gap: 10, marginTop: 7, fontSize: 10.5, color: 'var(--tx-3)' }}>
            <span>{raw ? `共 ${items.length} 条 · 当前 ${filtered.length} 条` : loading ? '正在读取资料…' : '—'}</span>
            <span>{q.trim() ? '按关键词筛选' : '按原文顺序'}</span>
          </div>
        </div>

        {loading && (
          <div style={{ border: '1px solid var(--bdr)', borderRadius: 16, background: 'var(--bg-1)', padding: '38px 18px', textAlign: 'center' }}>
            <div className="spin-ring" style={{ margin: '0 auto 12px' }} />
            <div style={{ fontSize: 12, color: 'var(--tx-3)' }}>正在连接资料库…</div>
          </div>
        )}

        {!loading && error && (
          <div style={{ border: '1px solid var(--bdr)', borderRadius: 16, background: 'var(--bg-1)', padding: '26px 18px', textAlign: 'center' }}>
            <div style={{ fontSize: 12.5, lineHeight: 1.9, color: 'var(--tx-2)' }}>{error}</div>
            <div style={{ display: 'flex', gap: 8, justifyContent: 'center', marginTop: 14 }}>
              <button type="button" onClick={() => setReload((v) => v + 1)}
                style={{ padding: '7px 14px', borderRadius: 999, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)', fontSize: 11.5, cursor: 'pointer' }}>重试</button>
              <Link href="/me" style={{ padding: '7px 14px', borderRadius: 999, border: '1px solid var(--bdr)', color: 'var(--tx-2)', fontSize: 11.5, textDecoration: 'none' }}>去「我的」</Link>
            </div>
          </div>
        )}

        {!loading && !error && (
          <div style={{ border: '1px solid var(--bdr)', borderRadius: 16, overflow: 'hidden', background: 'var(--bg-1)' }}>
            {shown.length === 0 && (
              <div style={{ padding: '30px 16px', textAlign: 'center', fontSize: 12, color: 'var(--tx-3)' }}>没有匹配条目，换个关键词试试。</div>
            )}
            {shown.map((item) => {
              const open = openKeys.has(item.key);
              const long = item.text.length > 260;
              return (
                <article key={item.key} style={{ padding: '13px 14px', borderBottom: '1px solid var(--bdr)' }}>
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
                    <span style={{ fontSize: 9.5, letterSpacing: '0.08em', color: 'var(--ac)', border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', borderRadius: 999, padding: '2px 7px', flexShrink: 0 }}>{item.tag}</span>
                    <span style={{ fontSize: 9.5, color: 'var(--tx-3)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', textAlign: 'right' }}>{item.source}{item.page ? ` · ${item.page}` : ''}</span>
                  </div>
                  <h2 style={{ fontSize: 14.5, lineHeight: 1.5, color: 'var(--tx-0)', fontWeight: 700, marginTop: 6, letterSpacing: '0.03em' }}>{item.title}</h2>
                  <p style={{ fontSize: 12.3, lineHeight: 1.95, color: 'var(--tx-2)', marginTop: 5, whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>
                    {open || !long ? item.text : `${item.text.slice(0, 260)}…`}
                  </p>
                  {long && (
                    <button type="button" onClick={() => toggle(item.key)} aria-expanded={open}
                      style={{ marginTop: 6, padding: 0, border: 'none', background: 'transparent', color: 'var(--ac)', fontSize: 11, cursor: 'pointer', letterSpacing: '0.04em' }}>
                      {open ? '收起原文 ↑' : '展开原文 ↓'}
                    </button>
                  )}
                </article>
              );
            })}
            {filtered.length > shown.length && (
              <button type="button" onClick={() => setLimit((n) => n + 30)}
                style={{ display: 'block', width: '100%', padding: '14px 16px', border: 'none', background: 'var(--bg-1)', color: 'var(--ac)', fontSize: 12, cursor: 'pointer', letterSpacing: '0.08em' }}>
                继续加载 · 还有 {filtered.length - shown.length} 条 ↓
              </button>
            )}
          </div>
        )}

        <p style={{ fontSize: 10.5, lineHeight: 1.85, color: 'var(--tx-3)', marginTop: 15, textAlign: 'center' }}>
          资料由主服务器受控只读接口提供，原始文件与日志在数据节点；客户端不直接暴露数据节点。
        </p>
      </main>
      <BottomNav />
    </div>
  );
}
