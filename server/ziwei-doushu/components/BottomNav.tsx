'use client';

/**
 * 底部主导航：主页 / 术数 / 知识库 / 综合 / 我的。
 * 五栏固定、顺序不可变；只在主界面出现，排盘与解读页保持全屏。
 *
 * 月衡版：拖动时滑块跟手，松手落在最近栏并立即跳转；不做回弹动画。
 * 指针捕获 + window 捕获阶段监听，兼容部分 WebView 的丢 capture 问题。
 */
import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { useEffect, useRef, useState, type KeyboardEvent, type PointerEvent as ReactPointerEvent, type TouchEvent as ReactTouchEvent } from 'react';

const ITEMS = [
  { href: '/', label: '主页', icon: 'home' },
  { href: '/catalog', label: '术数', icon: 'compass' },
  { href: '/knowledge', label: '知识库', icon: 'book' },
  { href: '/comprehensive', label: '综合', icon: 'grid' },
  { href: '/me', label: '我的', icon: 'user' },
];
const NAV_GAP = 3;

function NavIcon({ name }: { name: string }) {
  const common = { width: 16, height: 16, viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 1.6, strokeLinecap: 'round' as const, strokeLinejoin: 'round' as const, 'aria-hidden': true };
  if (name === 'home') return <svg {...common}><path d="M3.5 10.5 12 3.8l8.5 6.7V20a.8.8 0 0 1-.8.8h-4.9v-5.7H9.2v5.7H4.3a.8.8 0 0 1-.8-.8z" /></svg>;
  if (name === 'book') return <svg {...common}><path d="M4 5.2A2.2 2.2 0 0 1 6.2 3H20v16.2H6.4A2.4 2.4 0 0 0 4 21.6z" /><path d="M4 19.2h16" /></svg>;
  if (name === 'compass') return <svg {...common}><circle cx="12" cy="12" r="8.2" /><path d="m14.9 9.1-1.7 4.1-4.1 1.7 1.7-4.1z" /><path d="M12 3.8v1.4M12 18.8v1.4M3.8 12h1.4M18.8 12h1.4" /></svg>;
  if (name === 'grid') return <svg {...common}><rect x="4" y="4" width="6.6" height="6.6" rx="1.4" /><rect x="13.4" y="4" width="6.6" height="6.6" rx="1.4" /><rect x="4" y="13.4" width="6.6" height="6.6" rx="1.4" /><rect x="13.4" y="13.4" width="6.6" height="6.6" rx="1.4" /></svg>;
  return <svg {...common}><circle cx="12" cy="8" r="3.6" /><path d="M4.8 20.5c.5-3.7 3.3-5.9 7.2-5.9s6.7 2.2 7.2 5.9" /></svg>;
}

export default function BottomNav() {
  const rawPathname = usePathname() || '/';
  // APK/桌面壳可能以 /index.html 作为入口；把静态入口归一成首页，
  // 否则 show 判定为 false，底部四按钮会被 hydration 整个移除。
  const pathname = rawPathname === '/index.html' || rawPathname === '/index' ? '/' : rawPathname;
  const router = useRouter();
  const touch = useRef<{ x: number; y: number } | null>(null);
  const navRef = useRef<HTMLElement | null>(null);
  const trackRef = useRef<HTMLDivElement | null>(null);
  const thumbRef = useRef<HTMLButtonElement | null>(null);
  const activeRef = useRef(0);
  const drag = useRef<{
    pointerId: number;
    startX: number;
    startOffset: number;
    stride: number;
    lastIndex: number;
    moved: boolean;
    cleanup?: () => void;
  } | null>(null);
  const [dragging, setDragging] = useState(false);
  const [dragIndex, setDragIndex] = useState(0);
  const suppressClickRef = useRef(false);
  const pendingIndexRef = useRef<number | null>(null);
  const pendingUntilRef = useRef(0);
  const edgeBumpRef = useRef(false);

  const show = pathname === '/' || pathname.startsWith('/catalog') || pathname.startsWith('/knowledge') || pathname.startsWith('/knowledge-bases') || pathname.startsWith('/knowledge-datasets') || pathname.startsWith('/comprehensive') || pathname.startsWith('/points') || pathname === '/me' || pathname.startsWith('/me/');

  const activeIndex = Math.max(0, ITEMS.findIndex((item) => {
    if (item.href === '/') return pathname === '/';
    if (item.href === '/catalog') return pathname === '/catalog' || pathname.startsWith('/catalog/');
    if (item.href === '/knowledge') return pathname.startsWith('/knowledge');
    if (item.href === '/comprehensive') return pathname.startsWith('/comprehensive');
    if (item.href === '/me') return pathname.startsWith('/me') || pathname.startsWith('/points');
    return pathname.startsWith(item.href);
  }));
  activeRef.current = activeIndex;

  useEffect(() => () => { drag.current?.cleanup?.(); }, []);

  // 音乐播放器不订阅路由，靠这个 CSS 变量自动让出底部导航的高度。
  useEffect(() => {
    const root = document.documentElement;
    root.style.setProperty('--shushu-nav-offset', show ? '94px' : '14px');
    return () => { root.style.setProperty('--shushu-nav-offset', '14px'); };
  }, [show]);

  useEffect(() => {
    // 手指松手后已经指向目标栏：路由跳转期间不要让旧 activeIndex 把滑块拉回去。
    if (pendingIndexRef.current !== null) {
      if (activeIndex === pendingIndexRef.current) {
        pendingIndexRef.current = null;
      } else if (Date.now() < pendingUntilRef.current) {
        return;
      } else {
        pendingIndexRef.current = null;
      }
    }
    activeRef.current = activeIndex;
    setDragIndex(activeIndex);
    const thumb = thumbRef.current;
    if (!thumb || dragging) return;
    const m = measure();
    if (!m) return;
    thumb.style.transform = `translateX(${activeIndex * m.stride}px)`;
  }, [activeIndex, dragging, show]);

  if (!show) return null;

  const measure = () => {
    const track = trackRef.current;
    const thumb = thumbRef.current;
    if (!track || !thumb) return null;
    const trackWidth = track.getBoundingClientRect().width;
    const fallback = Math.max(0, (trackWidth - (ITEMS.length - 1) * NAV_GAP) / ITEMS.length);
    const thumbWidth = thumb.getBoundingClientRect().width || fallback;
    return { stride: thumbWidth + NAV_GAP, max: thumbWidth + NAV_GAP };
  };

  const applyOffset = (offset: number) => {
    const thumb = thumbRef.current;
    const m = measure();
    if (!thumb || !m) return 0;
    const max = (ITEMS.length - 1) * m.stride;
    const clamped = Math.min(max, Math.max(0, offset));
    // 水滴表面张力：跟手时沿运动方向略微拉长、压扁，松手恢复。
    thumb.style.transform = `translateX(${clamped}px) scaleX(1.055) scaleY(.945)`;
    if ((offset < -2 || offset > max + 2) && !edgeBumpRef.current) {
      edgeBumpRef.current = true;
      const nav = navRef.current;
      if (nav) {
        nav.classList.remove('is-edge-bump');
        void nav.offsetWidth;
        nav.classList.add('is-edge-bump');
        window.setTimeout(() => nav.classList.remove('is-edge-bump'), 420);
      }
      window.setTimeout(() => { edgeBumpRef.current = false; }, 460);
    }
    const near = Math.min(ITEMS.length - 1, Math.max(0, Math.round(clamped / m.stride)));
    if (near !== drag.current?.lastIndex) {
      if (drag.current) drag.current.lastIndex = near;
      setDragIndex(near);
    }
    return clamped;
  };

  /** 从任意一个按钮（或导航条空白）按住开始拖：玻璃滑块立刻跟到手指下。 */
  const beginDrag = (e: ReactPointerEvent<HTMLElement>, startIndex: number) => {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    const m = measure();
    if (!m) return;
    const startOffset = startIndex * m.stride;
    drag.current = {
      pointerId: e.pointerId,
      startX: e.clientX,
      startOffset,
      stride: m.stride,
      lastIndex: startIndex,
      moved: false,
    };
    setDragging(true);
    setDragIndex(startIndex);

    const onMove = (ev: PointerEvent) => {
      const current = drag.current;
      if (!current || current.pointerId !== ev.pointerId) return;
      const dx = ev.clientX - current.startX;
      if (Math.abs(dx) > 6) { current.moved = true; suppressClickRef.current = true; }
      if (!current.moved) return;
      ev.preventDefault();
      applyOffset(current.startOffset + dx);
    };
    const onUp = (ev: PointerEvent) => {
      const current = drag.current;
      if (!current || current.pointerId !== ev.pointerId) return;
      finishDrag(true);
    };
    const onCancel = (ev: PointerEvent) => {
      const current = drag.current;
      if (!current || current.pointerId !== ev.pointerId) return;
      finishDrag(false);
    };
    const cleanup = () => {
      window.removeEventListener('pointermove', onMove, true);
      window.removeEventListener('pointerup', onUp, true);
      window.removeEventListener('pointercancel', onCancel, true);
    };
    drag.current.cleanup = cleanup;
    // 不依赖 setPointerCapture：部分 WebView 在按钮上会丢 capture，
    // 手指滑出胶囊后就收不到 move；window 捕获阶段监听最稳。
    window.addEventListener('pointermove', onMove, true);
    window.addEventListener('pointerup', onUp, true);
    window.addEventListener('pointercancel', onCancel, true);
    try { (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId); } catch { /* ignore */ }
  };


  const finishDrag = (commit: boolean) => {
    const d = drag.current;
    if (!d) return;
    d.cleanup?.();
    drag.current = null;
    setDragging(false);
    if (d.moved) window.setTimeout(() => { suppressClickRef.current = false; }, 620);
    const target = commit && d.moved
      ? Math.min(ITEMS.length - 1, Math.max(0, d.lastIndex))
      : activeRef.current;
    const m = measure();
    if (m && thumbRef.current) {
      // 松手就停在最近的栏位，不回到起始 tab；路由跳转与滑块动画同时发生。
      thumbRef.current.style.transform = `translateX(${target * m.stride}px)`;
    }
    setDragIndex(target);
    if (target !== activeRef.current) {
      pendingIndexRef.current = target;
      pendingUntilRef.current = Date.now() + 1200;
      activeRef.current = target;
      suppressClickRef.current = true;
      router.push(ITEMS[target].href);
    }
  };



  const onThumbDown = (e: ReactPointerEvent<HTMLButtonElement>) => {
    e.preventDefault();
    e.stopPropagation();
    beginDrag(e, activeRef.current);
  };

  const onTrackDown = (e: ReactPointerEvent<HTMLDivElement>) => {
    if ((e.target as HTMLElement).closest('.imp-bottomnav__item')) return;
    beginDrag(e, activeRef.current);
  };

  const onThumbKeyDown = (e: KeyboardEvent<HTMLButtonElement>) => {
    let next = activeRef.current;
    if (e.key === 'ArrowLeft') next = Math.max(0, activeRef.current - 1);
    else if (e.key === 'ArrowRight') next = Math.min(ITEMS.length - 1, activeRef.current + 1);
    else if (e.key === 'Home') next = 0;
    else if (e.key === 'End') next = ITEMS.length - 1;
    else return;
    e.preventDefault();
    if (next !== activeRef.current) router.push(ITEMS[next].href);
  };

  // 导航条空白处的左右滑动：保留旧交互，不抢 thumb 的拖动。
  const onTouchStart = (e: ReactTouchEvent<HTMLElement>) => {
    if (drag.current) return;
    const t = e.touches[0];
    touch.current = { x: t.clientX, y: t.clientY };
  };

  const onTouchEnd = (e: ReactTouchEvent<HTMLElement>) => {
    if (drag.current) return;
    const start = touch.current;
    touch.current = null;
    if (!start) return;
    const t = e.changedTouches[0];
    const dx = t.clientX - start.x;
    const dy = t.clientY - start.y;
    if (Math.abs(dx) < 42 || Math.abs(dx) < Math.abs(dy) * 1.35) return;
    const next = activeIndex + (dx < 0 ? 1 : -1);
    if (next >= 0 && next < ITEMS.length) router.push(ITEMS[next].href);
  };

  return (
    <nav
      ref={navRef}
      aria-label="主导航"
      className={`imp-bottomnav liquid-glass imp-bottomnav--slide${dragging ? ' is-dragging' : ''}`}
      onTouchStart={onTouchStart}
      onTouchEnd={onTouchEnd}
      onClickCapture={(e) => {
        if (suppressClickRef.current) {
          e.preventDefault();
          e.stopPropagation();
          suppressClickRef.current = false;
        }
      }}
      data-drag-index={dragIndex}
      style={{ '--nav-index': activeIndex } as React.CSSProperties}
    >
      <div className="imp-bottomnav__inner" ref={trackRef} onPointerDown={onTrackDown}>
        <button
          ref={thumbRef}
          type="button"
          className="imp-bottomnav__thumb"
          aria-label="按住拖动切换页面"
          aria-valuemin={0}
          aria-valuemax={ITEMS.length - 1}
          aria-valuenow={dragIndex}
          aria-valuetext={ITEMS[dragIndex]?.label}
          role="slider"
          tabIndex={0}
          onPointerDown={onThumbDown}
          onKeyDown={onThumbKeyDown}
        />
        {ITEMS.map((item, index) => {
          const active = item.href === '/'
            ? pathname === '/'
            : item.href === '/catalog'
              ? pathname === '/catalog' || pathname.startsWith('/catalog/')
              : item.href === '/knowledge'
                ? pathname.startsWith('/knowledge')
                : item.href === '/comprehensive'
                  ? pathname.startsWith('/comprehensive')
                  : item.href === '/me'
                    ? pathname.startsWith('/me') || pathname.startsWith('/points')
                    : pathname.startsWith(item.href);
          const target = dragging && dragIndex === index;
          return (
            <Link
              key={item.href}
              href={item.href}
              draggable={false}
              onDragStart={(e) => e.preventDefault()}
              aria-current={active ? 'page' : undefined}
              onPointerDown={(e) => { e.stopPropagation(); beginDrag(e, activeRef.current); }}
              onClick={(e) => {
                if (suppressClickRef.current) {
                  e.preventDefault();
                  e.stopPropagation();
                  suppressClickRef.current = false;
                }
              }}
              className={`imp-bottomnav__item${active ? ' is-active' : ''}${target ? ' is-drag-target' : ''}`}
            >
              <NavIcon name={item.icon} />
              <span>{item.label}</span>
            </Link>
          );
        })}
      </div>
    </nav>
  );
}
