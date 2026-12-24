'use client';

/**
 * PlacePicker — Uiverse Editorial Ink 风格出生地选择。
 *
 * 触发按钮 → 全屏纸感弹层：
 *  - 默认展示省份；
 *  - 选省后展示城市；
 *  - 顶部搜索可跨省匹配城市；
 *  - 选中城市后回传省 / 市 / 经度。
 */
import { useEffect, useMemo, useState } from 'react';
import { createPortal } from 'react-dom';
import { PROVINCES, type CityInfo } from '@/lib/ziwei/cities';

interface PlacePickerProps {
  province: string;
  city: string;
  longitude: number;
  onChange: (province: string, city: string, longitude: number) => void;
  /** 触发按钮/弹层标题，默认用于出生地 */
  label?: string;
  /** 弹层上方小字，默认 BIRTHPLACE · 真太阳时 */
  eyebrow?: string;
}

interface Hit { province: string; city: CityInfo }

export default function PlacePicker({
  province, city, longitude, onChange,
  label = '出生地', eyebrow = 'BIRTHPLACE · 真太阳时',
}: PlacePickerProps) {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');
  const [activeProvince, setActiveProvince] = useState(province || '');
  const [mounted, setMounted] = useState(false);

  useEffect(() => setMounted(true), []);

  useEffect(() => {
    if (!open) return;
    setActiveProvince(province || '');
    setQuery('');
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') setOpen(false); };
    document.addEventListener('keydown', onKey);
    return () => {
      document.body.style.overflow = prev;
      document.removeEventListener('keydown', onKey);
    };
  }, [open, province]);

  const currentProvince = PROVINCES.find(p => p.name === activeProvince);
  const hits = useMemo<Hit[]>(() => {
    const q = query.trim();
    if (!q) return [];
    const out: Hit[] = [];
    for (const p of PROVINCES) {
      for (const c of p.cities) {
        if (c.name.includes(q) || p.name.includes(q)) out.push({ province: p.name, city: c });
        if (out.length >= 80) return out;
      }
    }
    return out;
  }, [query]);

  const chooseCity = (p: string, c: CityInfo) => {
    onChange(p, c.name, c.longitude);
    setOpen(false);
  };

  const placeholder = `选择${label}`;
  const triggerText = city || province || placeholder;

  return (
    <>
      <button type="button" className="ui-place-trigger" onClick={() => setOpen(true)}>
        <span className="ui-place-trigger__icon" aria-hidden>◎</span>
        <span className="ui-place-trigger__main">
          <span className={`ui-place-trigger__value ${triggerText === placeholder ? 'is-placeholder' : ''}`.trim()}>{triggerText}</span>
          <span className="ui-place-trigger__meta">
            {province ? `${province}${city && city !== province ? ` · ${city}` : ''} · ${longitude.toFixed(1)}°E` : `用于真太阳时校正 · 可搜索省市`}
          </span>
        </span>
        <span className="ui-place-trigger__action">选择</span>
      </button>

      {open && mounted && createPortal(
        <div className="ui-place-mask" role="presentation" onMouseDown={e => { if (e.target === e.currentTarget) setOpen(false); }}>
          <div className="ui-place-sheet" role="dialog" aria-modal="true" aria-label="选择出生地点">
            <div className="ui-place-sheet__head">
              <div>
                <div className="ui-place-sheet__eyebrow">{eyebrow}</div>
                <div className="ui-place-sheet__title">选择{label}</div>
              </div>
              <button type="button" className="ui-place-sheet__close" onClick={() => setOpen(false)} aria-label="关闭">×</button>
            </div>

            <div className="ui-place-search">
              <span aria-hidden>⌕</span>
              <input
                value={query}
                onChange={e => setQuery(e.target.value)}
                placeholder="搜索省 / 市，例如：杭州、成都、海淀"
                aria-label="搜索出生地"
                autoFocus
              />
              {query && <button type="button" onClick={() => setQuery('')} aria-label="清空搜索">×</button>}
            </div>

            <div className="ui-place-sheet__body">
              {query ? (
                hits.length ? (
                  <div className="ui-place-list">
                    {hits.map(h => (
                      <button
                        key={`${h.province}-${h.city.name}`}
                        type="button"
                        className="ui-place-city"
                        onClick={() => chooseCity(h.province, h.city)}
                      >
                        <span>{h.city.name}</span>
                        <span className="ui-place-city__meta">{h.province} · {h.city.longitude.toFixed(1)}°E</span>
                      </button>
                    ))}
                  </div>
                ) : (
                  <div className="ui-place-empty">没有找到匹配的省市，试试更短的关键词。</div>
                )
              ) : (
                <>
                  <div className="ui-place-crumbs">
                    <button type="button" className={!activeProvince ? 'is-active' : ''} onClick={() => setActiveProvince('')}>
                      全部省份
                    </button>
                    {currentProvince && <span>/ {currentProvince.name}</span>}
                  </div>
                  {currentProvince ? (
                    <div className="ui-place-cities">
                      {currentProvince.cities.map(c => (
                        <button
                          key={c.name}
                          type="button"
                          className={`ui-place-city ${city === c.name && province === currentProvince.name ? 'is-active' : ''}`}
                          onClick={() => chooseCity(currentProvince.name, c)}
                        >
                          <span>{c.name}</span>
                          <span className="ui-place-city__meta">{c.longitude.toFixed(1)}°E</span>
                        </button>
                      ))}
                    </div>
                  ) : (
                    <div className="ui-place-provinces">
                      {PROVINCES.map(p => (
                        <button key={p.name} type="button" className="ui-place-province" onClick={() => setActiveProvince(p.name)}>
                          <span>{p.name}</span>
                          <span className="ui-place-province__count">{p.cities.length}</span>
                        </button>
                      ))}
                    </div>
                  )}
                </>
              )}
            </div>

            <div className="ui-place-sheet__foot">
              <span>不选出生地时按北京时间排盘；选择后按经度校正真太阳时。</span>
              <button type="button" onClick={() => { onChange('', '', 120); setOpen(false); }}>清除</button>
            </div>
          </div>
        </div>,
        document.body,
      )}
    </>
  );
}
