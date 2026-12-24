'use client';

import { useMemo, useState } from 'react';
import type { CSSProperties } from 'react';
import Link from 'next/link';
import {
  NI_HAIXIA_BIO,
  SANJI_CATEGORIES,
  TIANJI_MODULES, HEXAGRAMS, FENGSHUI_ENTRIES, TIANJI_EPISODES, TIANJI_QUOTES, TIANJI_STATS,
  RENJI_MODULES, ACU_EXPERIENCES, TRANS_NEEDLING, HANTANG_FORMULAS, CLASSIC_FORMULAS, RENJI_STATS,
  DIJI_MODULES, DIJI_STATS,
} from '@/lib/nihai';
import type { NiModule } from '@/lib/nihai';

type TabKey = 'tianji' | 'diji' | 'renji';

const gold = 'rgba(184,146,42,';
const card: CSSProperties = {
  background: 'var(--bg-card)',
  border: `1px solid ${gold}0.2)`,
  borderRadius: '14px',
  boxShadow: `0 2px 8px ${gold}0.06)`,
};

const searchInput: CSSProperties = {
  background: 'var(--bg-page)',
  border: `1px solid ${gold}0.3)`,
  borderRadius: '8px',
  padding: '7px 12px',
  color: 'var(--tx-0)',
  fontSize: '14px',
  outline: 'none',
  width: '100%',
};

/** 通用：搜索 + 分段展示（默认前 N 条，可展开全部） */
function SearchableList<T>({
  items, toKey, filter, render, pageSize = 12, emptyText = '无匹配条目',
}: {
  items: T[];
  toKey: (item: T, i: number) => string;
  filter: (item: T, q: string) => boolean;
  render: (item: T) => React.ReactNode;
  pageSize?: number;
  emptyText?: string;
}) {
  const [q, setQ] = useState('');
  const [expanded, setExpanded] = useState(false);
  const query = q.trim().toLowerCase();
  const filtered = useMemo(
    () => (query ? items.filter(it => filter(it, query)) : items),
    [items, query, filter],
  );
  const shown = expanded || query ? filtered : filtered.slice(0, pageSize);
  return (
    <div>
      <input
        type="search"
        value={q}
        onChange={e => setQ(e.target.value)}
        placeholder={`搜索 ${items.length} 条…`}
        style={searchInput}
        className="mb-3"
      />
      {filtered.length === 0 && (
        <p className="text-[13px] py-3" style={{ color: 'var(--tx-3)' }}>{emptyText}</p>
      )}
      <div className="space-y-2">
        {shown.map((it, i) => (
          <div key={toKey(it, i)}>{render(it)}</div>
        ))}
      </div>
      {!query && filtered.length > pageSize && (
        <button
          type="button"
          onClick={() => setExpanded(v => !v)}
          className="mt-3 text-[13px] px-3 py-1.5 rounded-full transition-opacity hover:opacity-75"
          style={{ color: 'var(--ac)', border: `1px solid ${gold}0.3)` }}
        >
          {expanded ? '收起' : `显示全部 ${filtered.length} 条`}
        </button>
      )}
      {query && filtered.length > 0 && (
        <p className="mt-2 text-[12px]" style={{ color: 'var(--tx-3)' }}>匹配 {filtered.length} 条</p>
      )}
    </div>
  );
}

/** 模块卡：标题 + 描述，章节可展开 */
function ModuleCard({ m }: { m: NiModule }) {
  const [open, setOpen] = useState(false);
  const statusText = m.status === 'active' ? '' : m.status === 'preview' ? '（预览）' : '（筹备中）';
  return (
    <div style={card} className="px-4 py-3">
      <button type="button" onClick={() => setOpen(v => !v)} className="w-full text-left">
        <div className="flex items-center gap-2 flex-wrap">
          <span className="text-[18px]" style={{ color: 'var(--ac)' }}>{m.icon}</span>
          <span className="text-[15px] font-bold" style={{ color: 'var(--tx-0)' }}>{m.name}</span>
          <span className="text-[12px]" style={{ color: 'var(--tx-3)' }}>{m.subtitle}{statusText}</span>
          <span className="ml-auto text-[12px]" style={{ color: 'var(--ac)', opacity: 0.7 }}>
            {m.chapters.length} 章 {open ? '▾' : '▸'}
          </span>
        </div>
        <p className="text-[13px] mt-1.5 leading-relaxed" style={{ color: 'var(--tx-3)' }}>{m.description}</p>
        <div className="flex flex-wrap gap-1.5 mt-2">
          {m.keywords.slice(0, 8).map(k => (
            <span key={k} className="text-[11px] px-1.5 py-0.5 rounded-full" style={{ color: 'var(--ac)', opacity: 0.8, border: `1px solid ${gold}0.25)` }}>
              {k}
            </span>
          ))}
        </div>
      </button>
      {open && (
        <div className="mt-3 pt-3 space-y-3" style={{ borderTop: `1px solid ${gold}0.15)` }}>
          {m.details.map((d, i) => (
            <p key={i} className="text-[13px] leading-relaxed" style={{ color: 'var(--tx-2)' }}>{d}</p>
          ))}
          {m.references.length > 0 && (
            <p className="text-[12px]" style={{ color: 'var(--tx-3)' }}>参考：{m.references.join('、')}</p>
          )}
          {m.chapters.map(ch => (
            <div key={ch.id} className="px-3 py-2 rounded-lg" style={{ background: 'var(--bg-page)' }}>
              <div className="text-[13px] font-medium" style={{ color: 'var(--tx-0)' }}>
                {ch.order}. {ch.title}
                {ch.subtitle && <span className="ml-2 font-normal" style={{ color: 'var(--tx-3)' }}>{ch.subtitle}</span>}
              </div>
              <p className="text-[12px] mt-1 leading-relaxed" style={{ color: 'var(--tx-3)' }}>{ch.description}</p>
              <ul className="mt-1.5 space-y-1">
                {ch.keyPoints.map((kp, i) => (
                  <li key={i} className="text-[12px] leading-relaxed" style={{ color: 'var(--tx-2)' }}>
                    <span style={{ color: 'var(--ac)' }}>· </span>{kp}
                  </li>
                ))}
              </ul>
              {ch.quotes && ch.quotes.length > 0 && (
                <div className="mt-1.5 space-y-1">
                  {ch.quotes.map((qq, i) => (
                    <p key={i} className="text-[12px] italic leading-relaxed" style={{ color: 'var(--ac)', opacity: 0.85 }}>
                      「{qq}」
                    </p>
                  ))}
                </div>
              )}
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

/** 小节标题 */
function SectionTitle({ children, count }: { children: React.ReactNode; count?: number }) {
  return (
    <div className="flex items-baseline gap-2 mb-3 mt-8">
      <div style={{ height: '1px', width: '20px', background: `linear-gradient(to right, ${gold}0.4), transparent)` }} />
      <h2 className="text-[15px] font-bold tracking-[0.15em]" style={{ color: 'var(--tx-0)' }}>{children}</h2>
      {count !== undefined && <span className="text-[12px]" style={{ color: 'var(--tx-3)' }}>（{count}）</span>}
    </div>
  );
}

export default function NihaiViewer() {
  const [tab, setTab] = useState<TabKey>('tianji');

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
      {/* 顶栏 */}
      <div
        className="px-6 py-4 flex items-center justify-between sticky top-0 z-10"
        style={{ borderBottom: `1px solid ${gold}0.15)`, background: 'var(--bg-page)' }}
      >
        <Link href="/" style={{ fontSize: '14px', color: 'var(--ac)', letterSpacing: '0.3em', textDecoration: 'none' }}>
          ← 返回首页
        </Link>
        <div style={{ fontSize: '14px', color: 'var(--tx-3)', letterSpacing: '0.3em' }}>
          倪师三纪 · SAN JI
        </div>
        <Link href="/chart" style={{ fontSize: '14px', color: 'var(--ac)', letterSpacing: '0.2em', textDecoration: 'none' }}>
          起盘 →
        </Link>
      </div>

      {/* Hero：倪师简介 */}
      <div className="text-center px-6 pt-12 pb-8">
        <div className="flex items-center justify-center gap-3 mb-4">
          <div style={{ height: '1px', width: '48px', background: `linear-gradient(to right, transparent, ${gold}0.4))` }} />
          <span style={{ fontSize: '13px', color: 'var(--ac)', letterSpacing: '0.4em' }}>天纪 · 地纪 · 人纪</span>
          <div style={{ height: '1px', width: '48px', background: `linear-gradient(to left, transparent, ${gold}0.4))` }} />
        </div>
        <h1 style={{ fontSize: 'clamp(28px, 4vw, 42px)', fontWeight: 700, color: 'var(--tx-0)', letterSpacing: '0.12em', marginBottom: '10px' }}>
          倪海厦 · 三纪知识库
        </h1>
        <p className="max-w-2xl mx-auto text-[14px] leading-relaxed" style={{ color: 'var(--tx-3)' }}>
          {NI_HAIXIA_BIO.titles[0]}（{NI_HAIXIA_BIO.birth.slice(0, 4)}–{NI_HAIXIA_BIO.death.slice(0, 4)}）。
          天纪上知天文，地纪下知地理，人纪中知人事——本站解读体系即出自《天纪》紫微斗数部分。
        </p>
        <div className="flex flex-wrap gap-2 justify-center mt-5">
          {NI_HAIXIA_BIO.corePhilosophy.slice(0, 5).map(p => (
            <span key={p} className="text-[12px] px-2.5 py-1 rounded-full" style={{ color: 'var(--ac)', opacity: 0.85, border: `1px solid ${gold}0.25)` }}>
              {p}
            </span>
          ))}
        </div>
      </div>

      {/* 三纪 Tab */}
      <div className="px-6 sticky top-[57px] z-10" style={{ background: 'var(--bg-page)' }}>
        <div className="max-w-4xl mx-auto flex gap-2 justify-center flex-wrap py-3">
          {SANJI_CATEGORIES.map(cat => {
            const on = tab === cat.key;
            return (
              <button
                key={cat.key}
                type="button"
                onClick={() => setTab(cat.key)}
                className="px-5 py-2 rounded-full text-[14px] tracking-[0.15em] transition-all"
                style={{
                  color: on ? 'var(--bg-page)' : cat.color,
                  background: on ? cat.color : 'transparent',
                  border: `1px solid ${cat.color}${on ? '' : '55)'}`,
                  fontWeight: on ? 700 : 400,
                }}
              >
                {cat.icon} {cat.name} · {cat.meaning}
              </button>
            );
          })}
        </div>
      </div>

      <div className="max-w-4xl mx-auto px-6 pb-16">
        {/* ── 天纪 ── */}
        {tab === 'tianji' && (
          <div>
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 my-4">
              {[
                ['课程模块', TIANJI_STATS.totalModules],
                ['章节要点', TIANJI_STATS.totalChapters],
                ['易经卦象', TIANJI_STATS.totalHexagrams],
                ['语录', TIANJI_STATS.totalQuotes],
              ].map(([label, n]) => (
                <div key={label as string} style={card} className="px-3 py-2 text-center">
                  <div className="text-[20px] font-bold" style={{ color: 'var(--ac)' }}>{n}</div>
                  <div className="text-[12px]" style={{ color: 'var(--tx-3)' }}>{label}</div>
                </div>
              ))}
            </div>
            <p className="text-[12px] leading-relaxed" style={{ color: 'var(--tx-3)' }}>
              1994 年录制，{TIANJI_STATS.videoEpisodes} 集 × 2 小时（前一小时命学、后一小时易经），四大学派：{TIANJI_STATS.schools.join('、')}。讲义：《天机道》《人间道》《地脉道》。
            </p>

            <SectionTitle count={TIANJI_MODULES.length}>课程模块</SectionTitle>
            <div className="space-y-3">
              {TIANJI_MODULES.map(m => <ModuleCard key={m.id} m={m} />)}
            </div>

            <SectionTitle count={TIANJI_QUOTES.length}>倪师语录</SectionTitle>
            <div className="space-y-2">
              {TIANJI_QUOTES.map((qq, i) => (
                <div key={i} className="px-4 py-2.5 rounded-lg" style={card}>
                  <p className="text-[13px] leading-relaxed" style={{ color: 'var(--tx-1)' }}>「{qq.text}」</p>
                  <p className="text-[11px] mt-1" style={{ color: 'var(--tx-3)' }}>{qq.topic}</p>
                </div>
              ))}
            </div>

            <SectionTitle count={TIANJI_EPISODES.length}>天纪 24 集目录</SectionTitle>
            <div className="space-y-2">
              {TIANJI_EPISODES.map(ep => (
                <div key={ep.dvd} className="px-4 py-2.5 rounded-lg" style={card}>
                  <div className="text-[13px] font-medium" style={{ color: 'var(--tx-0)' }}>
                    <span style={{ color: 'var(--ac)' }}>DVD {ep.dvd}</span>　{ep.firstHalf} ／ {ep.secondHalf}
                  </div>
                  <p className="text-[12px] mt-1" style={{ color: 'var(--tx-3)' }}>{ep.highlights.join(' · ')}</p>
                </div>
              ))}
            </div>

            <SectionTitle count={HEXAGRAMS.length}>易经六十四卦</SectionTitle>
            <SearchableList
              items={HEXAGRAMS}
              toKey={h => `hex-${h.number}`}
              filter={(h, q) => `${h.number}${h.name}${h.composition}${h.meaning}${h.niInterpretation}${h.divination}`.toLowerCase().includes(q)}
              render={h => (
                <div className="px-4 py-2.5 rounded-lg" style={card}>
                  <div className="text-[13px] font-medium" style={{ color: 'var(--tx-0)' }}>
                    <span style={{ color: 'var(--ac)' }}>第{h.number}卦</span>　{h.composition} · {h.name}
                    <span className="ml-2 text-[12px] font-normal" style={{ color: 'var(--tx-3)' }}>（上{h.upper}下{h.lower}）</span>
                  </div>
                  <p className="text-[12px] mt-1 leading-relaxed" style={{ color: 'var(--tx-2)' }}>{h.meaning}</p>
                  <p className="text-[12px] mt-0.5 leading-relaxed" style={{ color: 'var(--ac)', opacity: 0.85 }}>倪解：{h.niInterpretation}</p>
                  <p className="text-[12px] mt-0.5 leading-relaxed" style={{ color: 'var(--tx-3)' }}>断事：{h.divination}</p>
                </div>
              )}
            />

            <SectionTitle count={FENGSHUI_ENTRIES.length}>堪舆条目</SectionTitle>
            <div className="space-y-2">
              {FENGSHUI_ENTRIES.map(e => (
                <div key={e.id} className="px-4 py-2.5 rounded-lg" style={card}>
                  <div className="text-[13px] font-medium" style={{ color: 'var(--tx-0)' }}>{e.title}</div>
                  <p className="text-[12px] mt-1 leading-relaxed" style={{ color: 'var(--tx-3)' }}>{e.description}</p>
                  <ul className="mt-1 space-y-0.5">
                    {e.keyPoints.map((kp, i) => (
                      <li key={i} className="text-[12px] leading-relaxed" style={{ color: 'var(--tx-2)' }}>
                        <span style={{ color: 'var(--ac)' }}>· </span>{kp}
                      </li>
                    ))}
                  </ul>
                </div>
              ))}
            </div>
          </div>
        )}

        {/* ── 地纪 ── */}
        {tab === 'diji' && (
          <div>
            <div className="my-4 px-4 py-3 rounded-lg text-[13px] leading-relaxed"
              style={{ background: 'rgba(107,138,94,0.08)', border: '1px solid rgba(107,138,94,0.3)', color: 'var(--tx-2)' }}>
              {DIJI_STATS.note}。{DIJI_STATS.status}——天纪课程中的堪舆学部分与后学整理遗稿是现存主要材料。
            </div>
            <SectionTitle count={DIJI_MODULES.length}>地纪模块</SectionTitle>
            <div className="space-y-3">
              {DIJI_MODULES.map(m => <ModuleCard key={m.id} m={m} />)}
            </div>
          </div>
        )}

        {/* ── 人纪 ── */}
        {tab === 'renji' && (
          <div>
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 my-4">
              {[
                ['针灸经验穴', RENJI_STATS.acuExperienceCount ?? ACU_EXPERIENCES.length],
                ['透刺法', TRANS_NEEDLING.length],
                ['汉唐方剂', HANTANG_FORMULAS.length],
                ['经典经方', CLASSIC_FORMULAS.length],
              ].map(([label, n]) => (
                <div key={label as string} style={card} className="px-3 py-2 text-center">
                  <div className="text-[20px] font-bold" style={{ color: 'var(--ac)' }}>{n}</div>
                  <div className="text-[12px]" style={{ color: 'var(--tx-3)' }}>{label}</div>
                </div>
              ))}
            </div>
            <p className="text-[12px] leading-relaxed" style={{ color: 'var(--tx-3)' }}>
              2004–2005 年教学，学习次第：针灸大成 → 黄帝内经 → 神农本草经 → 伤寒论 → 金匮要略（150+ 集）。
            </p>

            <SectionTitle count={RENJI_MODULES.length}>课程模块</SectionTitle>
            <div className="space-y-3">
              {RENJI_MODULES.map(m => <ModuleCard key={m.id} m={m} />)}
            </div>

            <SectionTitle count={ACU_EXPERIENCES.length}>针灸经验穴位</SectionTitle>
            <SearchableList
              items={ACU_EXPERIENCES}
              toKey={a => `acu-${a.id}`}
              filter={(a, q) => `${a.condition}${a.acupoints}${a.category}${a.note ?? ''}`.toLowerCase().includes(q)}
              render={a => (
                <div className="px-4 py-2.5 rounded-lg" style={card}>
                  <div className="flex items-baseline gap-2 flex-wrap">
                    <span className="text-[13px] font-medium" style={{ color: 'var(--tx-0)' }}>{a.condition}</span>
                    <span className="text-[11px] px-1.5 rounded-full" style={{ color: 'var(--ac)', border: `1px solid ${gold}0.25)` }}>{a.category}</span>
                  </div>
                  <p className="text-[13px] mt-1 leading-relaxed" style={{ color: 'var(--ac)', opacity: 0.9 }}>{a.acupoints}</p>
                  {a.note && <p className="text-[12px] mt-0.5" style={{ color: 'var(--tx-3)' }}>{a.note}</p>}
                </div>
              )}
            />

            <SectionTitle count={TRANS_NEEDLING.length}>透针透穴法</SectionTitle>
            <SearchableList
              items={TRANS_NEEDLING}
              toKey={t => `tn-${t.id}`}
              filter={(t, q) => `${t.combo}${t.indication}${t.supporting ?? ''}${t.source}`.toLowerCase().includes(q)}
              pageSize={10}
              render={t => (
                <div className="px-4 py-2.5 rounded-lg" style={card}>
                  <div className="text-[13px] font-medium" style={{ color: 'var(--ac)' }}>{t.combo}</div>
                  <p className="text-[12px] mt-0.5" style={{ color: 'var(--tx-2)' }}>主治：{t.indication}{t.supporting ? `　配穴：${t.supporting}` : ''}</p>
                  <p className="text-[11px] mt-0.5" style={{ color: 'var(--tx-3)' }}>出处：{t.source}</p>
                </div>
              )}
            />

            <SectionTitle count={HANTANG_FORMULAS.length}>汉唐方剂</SectionTitle>
            <SearchableList
              items={HANTANG_FORMULAS}
              toKey={f => `ht-${f.id}`}
              filter={(f, q) => `${f.name}${f.indication}${f.theory ?? ''}${f.ingredients ?? ''}`.toLowerCase().includes(q)}
              render={f => (
                <div className="px-4 py-2.5 rounded-lg" style={card}>
                  <div className="text-[13px] font-medium" style={{ color: 'var(--tx-0)' }}>
                    <span style={{ color: 'var(--ac)' }}>HT-{f.id}</span>　{f.name}
                  </div>
                  <p className="text-[12px] mt-0.5 leading-relaxed" style={{ color: 'var(--tx-2)' }}>主治：{f.indication}</p>
                  {f.theory && <p className="text-[12px] mt-0.5 leading-relaxed" style={{ color: 'var(--tx-3)' }}>方义：{f.theory}</p>}
                  {f.ingredients && <p className="text-[12px] mt-0.5" style={{ color: 'var(--tx-3)' }}>组成（公开部分）：{f.ingredients}</p>}
                </div>
              )}
            />

            <SectionTitle count={CLASSIC_FORMULAS.length}>经典经方</SectionTitle>
            <SearchableList
              items={CLASSIC_FORMULAS}
              toKey={f => `cf-${f.id}`}
              filter={(f, q) => `${f.name}${f.source}${f.composition}${f.indication}${f.niUsage ?? ''}`.toLowerCase().includes(q)}
              render={f => (
                <div className="px-4 py-2.5 rounded-lg" style={card}>
                  <div className="text-[13px] font-medium" style={{ color: 'var(--tx-0)' }}>
                    {f.name} <span className="text-[12px] font-normal" style={{ color: 'var(--tx-3)' }}>（《{f.source}》）</span>
                  </div>
                  <p className="text-[12px] mt-0.5 leading-relaxed" style={{ color: 'var(--tx-2)' }}>组成：{f.composition}</p>
                  <p className="text-[12px] mt-0.5 leading-relaxed" style={{ color: 'var(--tx-3)' }}>主治：{f.indication}</p>
                  {f.niUsage && <p className="text-[12px] mt-0.5 leading-relaxed" style={{ color: 'var(--ac)', opacity: 0.85 }}>倪师用法：{f.niUsage}</p>}
                </div>
              )}
            />
          </div>
        )}

        {/* 授权页脚 */}
        <div className="mt-12 pt-6 text-center text-[12px] leading-relaxed" style={{ borderTop: `1px solid ${gold}0.15)`, color: 'var(--tx-3)' }}>
          <p>
            内容整理自倪海厦先生公开课程笔记与讲义。倪师原话及讲义内容采用
            <Link href="https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh" style={{ color: 'var(--ac)', textDecoration: 'none' }}> CC BY-NC-SA 4.0 </Link>
            授权——仅供学习交流，<strong style={{ color: 'var(--ac)' }}>禁止商业用途</strong>。
          </p>
          <p className="mt-1">
            本站命理解读引擎基于《天纪》三合派紫微斗数体系，
            <Link href="/chart" style={{ color: 'var(--ac)', textDecoration: 'none' }}>去起盘 →</Link>
            　
            <Link href="/knowledge" style={{ color: 'var(--ac)', textDecoration: 'none' }}>紫微知识库</Link>
            　
            <Link href="/v4" style={{ color: 'var(--ac)', textDecoration: 'none' }}>数据参考</Link>
          </p>
        </div>
      </div>
    </div>
  );
}
