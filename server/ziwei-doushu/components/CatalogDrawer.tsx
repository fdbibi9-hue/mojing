'use client';

/**
 * CatalogDrawer — 左侧术数目录。
 * 顶部切换东玄 / 西玄，下面按 命 / 相 / 卜 分组；已接引擎直接进入，未接的显示状态。
 */
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useState } from 'react';
import { useBackClose } from './useBackClose';
import {
  PILLARS,
  STATUS_META,
  TRADITIONS,
  getSystems,
  type Pillar,
  type SystemEntry,
  type Tradition,
} from '@/lib/catalog';

function CatalogRow({ item, current, pathname, onClose }: { item: SystemEntry; current?: string; pathname: string; onClose: () => void }) {
  const meta = STATUS_META[item.status];
  const active = current === item.id || (!!item.route && item.route === pathname);
  const body = (
    <>
      <span style={{ minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{item.name}</span>
      <span style={{ marginLeft: 'auto', flexShrink: 0, fontSize: 9.5, letterSpacing: '0.08em', color: item.status === 'live' ? 'var(--ac)' : 'var(--tx-3)', opacity: item.status === 'live' ? 0.9 : 0.72 }}>
        {meta.label}
      </span>
    </>
  );
  if (item.status === 'live' && item.route) {
    return (
      <Link href={item.route} className="zsnav-item" data-active={active ? '1' : undefined} title={item.desc} onClick={onClose}
        style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
        {body}
      </Link>
    );
  }
  return (
    <div className="zsnav-item" title={`${item.desc} · ${meta.label}`}
      style={{ display: 'flex', alignItems: 'center', gap: 8, cursor: 'default', opacity: 0.58 }}>
      {body}
    </div>
  );
}

export default function CatalogDrawer({ current, onClose }: { current?: string; onClose: () => void }) {
  useBackClose(true, onClose);
  const pathname = usePathname() || '/';
  const [tradition, setTradition] = useState<Tradition>('east');
  const [pillar, setPillar] = useState<Pillar | 'all'>('all');
  const visiblePillars = pillar === 'all' ? PILLARS : PILLARS.filter((p) => p.id === pillar);

  return (
    <>
      <div className="zsnav-mask" onClick={onClose} aria-hidden="true" />
      <div className="zsnav-drawer" role="dialog" aria-label="术数目录">
        <div className="flex items-center justify-between mb-3" style={{ padding: '0 6px' }}>
          <span style={{ fontSize: 11, color: 'var(--tx-3)', letterSpacing: '0.25em' }}>术数目录</span>
          <button type="button" onClick={onClose} aria-label="关闭目录"
            style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', fontSize: 18, cursor: 'pointer', lineHeight: 1, padding: 4 }}>×</button>
        </div>

        {/* 东玄 / 西玄 */}
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 6, padding: '0 6px 12px' }}>
          {TRADITIONS.map((t) => {
            const on = t.id === tradition;
            return (
              <button key={t.id} type="button" onClick={() => { setTradition(t.id); setPillar('all'); }}
                aria-pressed={on}
                style={{
                  padding: '10px 8px', borderRadius: 10, cursor: 'pointer', textAlign: 'left',
                  border: `1px solid ${on ? 'var(--ac-bdr)' : 'var(--bdr)'}`,
                  background: on ? 'var(--ac-bg)' : 'transparent',
                  color: on ? 'var(--ac)' : 'var(--tx-2)',
                  transition: 'background .18s ease, border-color .18s ease, color .18s ease',
                }}>
                <span style={{ display: 'block', fontSize: 15, fontWeight: 700, letterSpacing: '0.12em' }}>{t.name}</span>
                <span style={{ display: 'block', fontSize: 9, letterSpacing: '0.12em', marginTop: 2, opacity: 0.65 }}>{t.en}</span>
              </button>
            );
          })}
        </div>

        {/* 命 / 相 / 卜 */}
        <div style={{ display: 'flex', gap: 5, padding: '0 6px 10px', borderBottom: '1px solid var(--bdr)' }}>
          {(['all', ...PILLARS.map((p) => p.id)] as const).map((id) => {
            const on = id === pillar;
            const label = id === 'all' ? '全部' : PILLARS.find((p) => p.id === id)?.name;
            return (
              <button key={id} type="button" onClick={() => setPillar(id)}
                style={{
                  flex: 1, padding: '6px 4px', borderRadius: 999, cursor: 'pointer',
                  border: `1px solid ${on ? 'var(--ac-bdr)' : 'var(--bdr)'}`,
                  background: on ? 'var(--ac-bg)' : 'transparent',
                  color: on ? 'var(--ac)' : 'var(--tx-3)',
                  fontSize: 11.5, letterSpacing: '0.14em',
                }}>{label}</button>
            );
          })}
        </div>

        <div style={{ padding: '4px 0 16px' }}>
          {visiblePillars.map((p) => {
            const list = getSystems(tradition, p.id);
            return (
              <section key={p.id} style={{ marginTop: 12 }}>
                <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, padding: '0 12px 5px' }}>
                  <span style={{ fontSize: 14, color: 'var(--ac)', letterSpacing: '0.18em', fontWeight: 700 }}>{p.name}</span>
                  <span style={{ fontSize: 9.5, color: 'var(--tx-3)', letterSpacing: '0.12em' }}>{p.en} · {list.length}</span>
                </div>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 1 }}>
                  {list.map((item) => <CatalogRow key={item.id} item={item} current={current} pathname={pathname} onClose={onClose} />)}
                </div>
              </section>
            );
          })}
        </div>

        <div style={{ borderTop: '1px solid var(--bdr)', padding: '10px 12px 2px', display: 'flex', flexDirection: 'column', gap: 2 }}>
          <Link href="/knowledge-bases" className="zsnav-item" onClick={onClose} style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <span>知识库</span><span style={{ marginLeft: 'auto', fontSize: 10, color: 'var(--tx-3)' }}>东玄 · 西玄</span>
          </Link>
          <Link href="/me" className="zsnav-item" onClick={onClose} style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <span>我的</span><span style={{ marginLeft: 'auto', fontSize: 10, color: 'var(--tx-3)' }}>积分 · 更新</span>
          </Link>
        </div>
      </div>
    </>
  );
}
