'use client';

/** /catalog — 东玄 / 西玄 · 命 / 相 / 卜 的完整目录。 */
import Link from 'next/link';
import { useEffect, useMemo, useState } from 'react';
import SiteHeader from '@/components/SiteHeader';
import AtlFoot from '@/components/AtlFoot';
import {
  PILLARS,
  STATUS_META,
  TRADITIONS,
  getSystems,
  type Pillar,
  type SystemEntry,
  type Tradition,
} from '@/lib/catalog';

function CatRow({ item, index }: { item: SystemEntry; index: number }) {
  const meta = STATUS_META[item.status];
  const live = item.status === 'live' && !!item.route;
  const body = (
    <>
      <span className="atl-cat-row__no">{String(index + 1).padStart(2, '0')}</span>
      <span className="atl-cat-row__mark" aria-hidden>{item.name.slice(0, 1)}</span>
      <span className="atl-cat-row__body">
        <span className="atl-cat-row__title">
          <b>{item.name}</b>
          <small>{item.group}</small>
        </span>
        <span className="atl-cat-row__desc">{item.desc}</span>
      </span>
      <span className="atl-cat-row__side">
        <em data-live={live ? '1' : '0'}>{meta.label}</em>
        {live && <small>进入 →</small>}
      </span>
    </>
  );

  if (live && item.route) {
    return <Link href={item.route} className="atl-cat-row is-live">{body}</Link>;
  }
  return <div className="atl-cat-row is-disabled">{body}</div>;
}

export default function CatalogPage() {
  const [tradition, setTradition] = useState<Tradition>('east');
  const [pillar, setPillar] = useState<Pillar | 'all'>('all');

  useEffect(() => {
    const p = new URLSearchParams(window.location.search);
    const t = p.get('tradition');
    const s = p.get('pillar');
    if (t === 'east' || t === 'west') setTradition(t);
    if (s === 'ming' || s === 'xiang' || s === 'bu') setPillar(s);
  }, []);

  const list = useMemo(
    () => getSystems(tradition, pillar === 'all' ? undefined : pillar),
    [tradition, pillar],
  );

  const liveCount = list.filter((x) => x.status === 'live').length;

  return (
    <div className="atl-page atl-inner atl-catalog-page">
      <SiteHeader label="术数目录" />
      <main className="atl-shell">
        <div className="atl-page-head atl-cat-head">
          <div>
            <div className="atl-kicker">03 / CATALOG</div>
            <h1>术数目录</h1>
          </div>
          <p>
            东玄与西玄各分命、相、卜。当前目录 {list.length} 门，{liveCount} 门可直接排盘；未完成的只登记，不伪造功能。
          </p>
        </div>

        <div className="atl-cat-bar" aria-label="目录概览">
          <div className="atl-cat-count">
            <b>{String(list.length).padStart(2, '0')}</b>
            <span>门 · 当前列表</span>
          </div>
          <div className="atl-cat-count">
            <b>{String(liveCount).padStart(2, '0')}</b>
            <span>门 · 可直接排盘</span>
          </div>
          <div className="atl-cat-bar__note">
            <span>EAST / WEST</span>
            <b>命 · 相 · 卜</b>
          </div>
        </div>

        <div className="atl-cat-traditions">
          {TRADITIONS.map((t) => {
            const on = t.id === tradition;
            const count = getSystems(t.id).length;
            return (
              <button
                key={t.id}
                type="button"
                onClick={() => { setTradition(t.id); setPillar('all'); }}
                aria-pressed={on}
                className={`atl-cat-tradition${on ? ' is-on' : ''}`}
              >
                <span className="atl-cat-tradition__mark" aria-hidden>{t.id === 'east' ? '玄' : '秘'}</span>
                <span className="atl-cat-tradition__body">
                  <b>{t.name}</b>
                  <small>{t.id === 'east' ? 'EASTERN TRADITION' : 'WESTERN TRADITION'}</small>
                  <span>{t.note}</span>
                </span>
                <span className="atl-cat-tradition__count">{String(count).padStart(2, '0')}<small>门</small></span>
              </button>
            );
          })}
        </div>

        <div className="atl-filters atl-cat-filters" role="group" aria-label="按命相卜筛选">
          {(['all', ...PILLARS.map((p) => p.id)] as const).map((id) => {
            const on = id === pillar;
            const label = id === 'all' ? '全部' : PILLARS.find((p) => p.id === id)?.name;
            return (
              <button
                key={id}
                type="button"
                onClick={() => setPillar(id)}
                aria-pressed={on}
                className={`${on ? 'is-on' : ''}`}
              >
                {label}
              </button>
            );
          })}
        </div>

        <div className="atl-cat-list">
          {list.map((item, i) => <CatRow key={item.id} item={item} index={i} />)}
        </div>

        <p className="atl-cat-footnote">
          已接引擎直接进入；正在开发、暂不开放与资料收集中的条目只登记目录。所有内容仅供传统文化研究与娱乐参考。
        </p>

        <AtlFoot />
      </main>
    </div>
  );
}
