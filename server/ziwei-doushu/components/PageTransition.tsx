'use client';
/**
 * PageTransition — 全站路由过渡。
 *
 * 4.3.5：去掉按 pathname 强制 key 重挂载，避免切页时音乐播放器被整棵页面树重建。
 * 月衡版：只做 0.2 秒原位缩放；点击卡片时把点击中心写入 CSS 变量，
 * 新页面从卡片所在位置展开，返回时沿用同一条视觉轴，不做全屏弹窗。
 */
import { useEffect, useRef } from 'react';
import { usePathname } from 'next/navigation';

export default function PageTransition({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const ref = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    el.classList.remove('page-morph-in');
    // 强制回流，保证同一路由连续跳转也能重新触发 0.2s 缩放。
    void el.offsetWidth;
    el.classList.add('page-morph-in');
    const timer = window.setTimeout(() => el.classList.remove('page-morph-in'), 240);
    return () => window.clearTimeout(timer);
  }, [pathname]);

  useEffect(() => {
    const onClick = (event: MouseEvent) => {
      const target = event.target as Element | null;
      if (!target) return;
      const anchor = target.closest('a[href]') as HTMLAnchorElement | null;
      if (!anchor) return;
      const href = anchor.getAttribute('href') || '';
      if (!href || href.startsWith('#') || href.startsWith('http') || href.startsWith('mailto:') || href.startsWith('tel:')) return;
      const rect = anchor.getBoundingClientRect();
      const root = document.documentElement;
      root.style.setProperty('--morph-x', `${Math.round(rect.left + rect.width / 2)}px`);
      root.style.setProperty('--morph-y', `${Math.round(rect.top + rect.height / 2)}px`);
    };
    document.addEventListener('click', onClick, true);
    return () => document.removeEventListener('click', onClick, true);
  }, []);

  return (
    <>
      <div aria-hidden className="page-scroll-progress" />
      <div ref={ref} className="pagefade">{children}</div>
    </>
  );
}
