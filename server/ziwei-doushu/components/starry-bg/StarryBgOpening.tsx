'use client';
/**
 * StarryBgOpening — 星月夜开场（简化版，直接显示+可点击）
 */
import { useState, useEffect } from 'react';

const STARS = Array.from({ length: 30 }, () => ({
  x: Math.random() * 100,
  y: Math.random() * 70,
  size: 1 + Math.random() * 2,
  delay: Math.random() * 3,
}));

export default function StarryBgOpening({ onDone }: { onDone: () => void }) {
  const [visible, setVisible] = useState(true);

  const handleEnter = () => {
    setVisible(false);
    onDone();
  };

  // 3秒后自动消失（不依赖点击）
  useEffect(() => {
    const t = setTimeout(() => {
      setVisible(false);
      onDone();
    }, 3000);
    return () => clearTimeout(t);
  }, []);

  if (!visible) return null;

  return (
    <div
      style={{
        position: 'fixed', inset: 0, zIndex: 9999,
        display: 'flex', flexDirection: 'column',
        alignItems: 'center', justifyContent: 'center',
        background: 'linear-gradient(180deg, #0a1838 0%, #0d2858 30%, #1a3a6a 60%, #2a4a7a 100%)',
        pointerEvents: 'none',
      }}
    >
      {/* 月亮 */}
      <div style={{
        position: 'absolute', top: '8%', right: '12%',
        width: 'clamp(60px,10vw,100px)', height: 'clamp(60px,10vw,100px)',
        filter: 'drop-shadow(0 0 8px rgba(248,232,160,0.4)) drop-shadow(0 0 20px rgba(248,232,160,0.2))',
        pointerEvents: 'none',
      }}>
        <svg viewBox="0 0 1080 1080" style={{ width: '100%', height: '100%' }}>
          <path d="M846.983 669.053C768.952 669.062 692.348 648.132 625.164 608.445C557.979 568.758 502.675 511.769 465.021 443.424C427.367 375.079 408.744 297.882 411.094 219.886C413.444 141.891 436.68 65.9545 478.38 0C377.324 11.9221 281.666 52.0587 202.358 115.815C123.051 179.571 63.2984 264.371 29.9414 360.506C-3.41559 456.64 -9.02895 560.225 13.7439 659.401C36.5168 758.578 86.7556 849.338 158.709 921.291C230.662 993.245 321.422 1043.48 420.599 1066.26C519.775 1089.03 623.36 1083.42 719.495 1050.06C815.629 1016.7 900.429 956.949 964.185 877.642C1027.94 798.334 1068.08 702.677 1080 601.62C1010.32 645.795 929.487 669.187 846.983 669.053Z" fill="#B9A425" stroke="#E8D44A" strokeWidth="25" paintOrder="stroke fill" opacity="0.9" />
        </svg>
      </div>

      {/* 星光 */}
      {STARS.map((s, i) => (
        <div key={i} style={{
          position: 'absolute', left: `${s.x}%`, top: `${s.y}%`,
          width: s.size, height: s.size, borderRadius: '50%',
          background: '#fff6d8', boxShadow: '0 0 4px 1px rgba(255,246,216,0.6)',
          pointerEvents: 'none',
        }} />
      ))}

      {/* 内容（直接显示，不依赖 hover） */}
      <div style={{ textAlign: 'center', zIndex: 1, position: 'relative', pointerEvents: 'auto' }}>
        <h1 style={{
          fontFamily: "'ZW WenKai','ZW Sans SC',serif",
          fontSize: 'clamp(40px, 8vw, 80px)', fontWeight: 200,
          color: '#f5ecda', letterSpacing: '0.15em',
          textShadow: '0 0 20px rgba(0,0,0,0.8), 0 0 40px rgba(0,0,0,0.4)',
          margin: '0 0 12px',
        }}>墨荆</h1>
        <p style={{
          fontSize: 'clamp(14px, 3vw, 20px)', fontWeight: 300,
          color: '#d9d0bc', letterSpacing: '0.2em',
          textShadow: '0 0 16px rgba(0,0,0,0.6)',
          margin: '0 0 32px',
        }}>以紫微为门 · 旁通八字与吠陀</p>
        <a
          href="#"
          onClick={(e) => { e.preventDefault(); handleEnter(); }}
          style={{
            fontSize: 'clamp(15px, 3vw, 18px)', fontWeight: 400,
            color: '#f5ecda', borderRadius: 100, cursor: 'pointer',
            padding: '14px 40px', letterSpacing: '0.15em',
            background: 'rgba(200,180,120,0.10)',
            border: '0.5px solid rgba(255,255,255,0.18)',
            display: 'inline-block', textDecoration: 'none',
            touchAction: 'manipulation',
          }}
        >
          进入
        </a>
        <p style={{
          fontSize: 'clamp(10px, 2vw, 13px)', fontWeight: 300,
          color: 'rgba(245,236,218,0.4)', letterSpacing: '0.1em',
          margin: '20px 0 0',
          textShadow: '0 0 12px rgba(0,0,0,0.6)',
        }}>盘由代码算 · 解由 AI 读</p>
      </div>
    </div>
  );
}
