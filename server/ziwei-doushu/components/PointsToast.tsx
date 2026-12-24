'use client';

import { useEffect, useState } from 'react';

type Toast = { id: number; message: string; kind: 'error' | 'success' | 'info' };

/** 全局轻提示：积分不足、离线扣分、同步完成都走这里，避免各页面各写一套。 */
export default function PointsToast() {
  const [items, setItems] = useState<Toast[]>([]);

  useEffect(() => {
    const onToast = (event: Event) => {
      const detail = (event as CustomEvent<{ message?: string; kind?: Toast['kind'] }>).detail;
      const message = String(detail?.message || '').trim();
      if (!message) return;
      const item: Toast = { id: Date.now() + Math.random(), message, kind: detail?.kind || 'info' };
      setItems((prev) => [...prev.slice(-2), item]);
      window.setTimeout(() => {
        setItems((prev) => prev.filter((x) => x.id !== item.id));
      }, 3600);
    };
    window.addEventListener('zw:toast', onToast as EventListener);
    return () => window.removeEventListener('zw:toast', onToast as EventListener);
  }, []);

  if (!items.length) return null;

  return (
    <div
      aria-live="polite"
      style={{
        position: 'fixed',
        zIndex: 1300,
        left: '50%',
        top: 'max(14px, env(safe-area-inset-top))',
        transform: 'translateX(-50%)',
        display: 'flex',
        flexDirection: 'column',
        gap: 8,
        width: 'min(92vw, 440px)',
        pointerEvents: 'none',
      }}
    >
      {items.map((item) => (
        <div
          key={item.id}
          style={{
            padding: '10px 14px',
            borderRadius: 12,
            border: `1px solid ${item.kind === 'error' ? 'rgba(248,113,113,.5)' : item.kind === 'success' ? 'var(--ac-bdr)' : 'var(--border-medium)'}`,
            background: item.kind === 'error' ? 'rgba(60,18,22,.96)' : 'rgba(18,22,38,.96)',
            color: item.kind === 'error' ? '#fecaca' : item.kind === 'success' ? 'var(--ac)' : 'var(--tx-1)',
            boxShadow: '0 12px 30px rgba(0,0,0,.35)',
            fontSize: 12.5,
            lineHeight: 1.6,
            textAlign: 'center',
          }}
        >
          {item.message}
        </div>
      ))}
    </div>
  );
}
