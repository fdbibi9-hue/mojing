'use client';

/**
 * 首页二级术数卡片的统一线稿图标。
 * 以前只有「面相手相（图片）」有图，其余卡片都是一枚汉字印章；
 * 现在每张卡片都用同一套 24×24 线稿，汉字只在没有匹配图标时兜底。
 */
export default function MethodGlyph({
  href,
  fallback,
  size = 24,
}: {
  href: string;
  fallback?: string;
  size?: number;
}) {
  const common = {
    width: size,
    height: size,
    viewBox: '0 0 24 24',
    fill: 'none',
    stroke: 'currentColor',
    strokeWidth: 1.5,
    strokeLinecap: 'round' as const,
    strokeLinejoin: 'round' as const,
    'aria-hidden': true,
    style: { display: 'block' as const },
  };

  const glyph = (() => {
    switch (href) {
      case '/':
        return (
          <>
            <circle cx="12" cy="12" r="8.2" />
            <path d="m12 7.5 1.4 3.1L16.5 12l-3.1 1.4L12 16.5l-1.4-3.1L7.5 12l3.1-1.4Z" />
          </>
        );
      case '/chart':
        return (
          <>
            <path d="M12 3.2 13.7 9l5.8 1.7-5.8 1.7L12 18.2l-1.7-5.8L4.5 10.7 10.3 9Z" />
            <circle cx="18.4" cy="18.4" r="1.1" />
          </>
        );
      case '/bazi':
        return (
          <>
            <path d="M5 18V9M9.7 18V5.5M14.3 18v-6.5M19 18V8" />
            <path d="M3.8 18h16.4" />
          </>
        );
      case '/vedic':
        return (
          <>
            <circle cx="12" cy="12" r="7.8" />
            <circle cx="12" cy="12" r="1.1" fill="currentColor" stroke="none" />
            <circle cx="12" cy="5.7" r="1" fill="currentColor" stroke="none" />
            <circle cx="18.3" cy="14.7" r="1" fill="currentColor" stroke="none" />
            <circle cx="5.7" cy="14.7" r="1" fill="currentColor" stroke="none" />
          </>
        );
      case '/bazi-reverse':
        return (
          <>
            <path d="M5.5 4h13M5.5 20h13" />
            <path d="M7 4c0 5.2 10 5.2 10 0M7 20c0-5.2 10-5.2 10 0" />
          </>
        );
      case '/heming':
        return (
          <>
            <circle cx="9" cy="12" r="6.2" />
            <circle cx="15" cy="12" r="6.2" />
            <path d="M12 6.3v11.4" opacity=".5" />
          </>
        );
      case '/knowledge-bases':
        return (
          <>
            <path d="M4.5 6.5c2.6-1.1 5.2-1.1 7.5.5 2.3-1.6 4.9-1.6 7.5-.5v11c-2.6-1.1-5.2-1.1-7.5.5-2.3-1.6-4.9-1.6-7.5-.5Z" />
            <path d="M12 7v10.5" />
          </>
        );
      case '/liuyao':
        return (
          <>
            <path d="M5 5.5h14M5 9.5h5.2M13.8 9.5H19M5 13.5h14M5 17.5h5.2M13.8 17.5H19" />
          </>
        );
      case '/meihua':
        return (
          <>
            <circle cx="12" cy="6.2" r="2.5" />
            <circle cx="17.5" cy="10.2" r="2.5" />
            <circle cx="15.4" cy="16.5" r="2.5" />
            <circle cx="8.6" cy="16.5" r="2.5" />
            <circle cx="6.5" cy="10.2" r="2.5" />
            <circle cx="12" cy="12.2" r="1" fill="currentColor" stroke="none" />
          </>
        );
      case '/qimen':
        return (
          <>
            <rect x="4.2" y="4.2" width="15.6" height="15.6" rx="1.5" />
            <path d="M12 4.2v15.6M4.2 12h15.6" opacity=".55" />
            <circle cx="12" cy="12" r="1.4" fill="currentColor" stroke="none" />
          </>
        );
      case '/daliuren':
        return (
          <>
            <rect x="4.2" y="4.2" width="6.4" height="6.4" rx="1" />
            <rect x="13.4" y="4.2" width="6.4" height="6.4" rx="1" />
            <rect x="4.2" y="13.4" width="6.4" height="6.4" rx="1" />
            <rect x="13.4" y="13.4" width="6.4" height="6.4" rx="1" />
          </>
        );
      case '/jinkou':
        return (
          <>
            <path d="m12 3.5 8 8.5-8 8.5-8-8.5Z" />
            <circle cx="12" cy="12" r="1.3" fill="currentColor" stroke="none" />
          </>
        );
      case '/taiyi':
        return (
          <>
            <circle cx="12" cy="12" r="4.2" />
            <path d="M12 3.5v2.2M12 18.3v2.2M3.5 12h2.2M18.3 12h2.2M6 6l1.5 1.5M16.5 16.5 18 18M18 6l-1.5 1.5M7.5 16.5 6 18" />
          </>
        );
      case '/xiaoliuren':
        return (
          <>
            {[0, 60, 120, 180, 240, 300].map((deg) => {
              const r = 6.7;
              const rad = (deg * Math.PI) / 180;
              return <circle key={deg} cx={12 + r * Math.sin(rad)} cy={12 - r * Math.cos(rad)} r="1.2" fill="currentColor" stroke="none" />;
            })}
          </>
        );
      case '/tarot':
        return (
          <>
            <rect x="6.2" y="3.8" width="11.6" height="16.4" rx="1.4" />
            <path d="m12 7.4 1.1 2.6 2.7 1.1-2.7 1.1-1.1 2.6-1.1-2.6-2.7-1.1 2.7-1.1Z" />
          </>
        );
      case '/lenormand':
        return (
          <>
            <rect x="4" y="6" width="10" height="14" rx="1.2" opacity=".55" />
            <rect x="10" y="3.5" width="10" height="14" rx="1.2" />
            <path d="M13.5 8.5h3M15 7v3M13.5 13h3" />
          </>
        );
      case '/lingqian':
        return (
          <>
            <path d="M4.5 6.5h9l5 5-7.5 7.5-6.5-6.5Z" />
            <circle cx="9" cy="9.5" r="1.1" />
          </>
        );
      case '/huangli':
        return (
          <>
            <rect x="4.2" y="5.5" width="15.6" height="14.5" rx="1.5" />
            <path d="M4.2 9.5h15.6M8 3.8v3.2M16 3.8v3.2" />
            <path d="M8 13h2M14 13h2M8 16.5h2M14 16.5h2" />
          </>
        );
      case '/bazhai':
        return (
          <>
            <path d="m3.8 11 8.2-7 8.2 7" />
            <path d="M6.3 9.8v9.5h11.4V9.8" />
            <path d="M10 19.3v-5.2h4v5.2" />
          </>
        );
      case '/xuankong':
        return (
          <>
            <rect x="4.2" y="4.2" width="15.6" height="15.6" rx="1.5" />
            <path d="M9.4 4.2v15.6M14.6 4.2v15.6M4.2 9.4h15.6M4.2 14.6h15.6" opacity=".6" />
            <circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none" />
          </>
        );
      case '/wuyun':
        return (
          <>
            <path d="M3.5 9c3-3 6 3 9 0s5.5-1.5 8 0" />
            <path d="M3.5 14c3-3 6 3 9 0s5.5-1.5 8 0" opacity=".65" />
          </>
        );
      case '/astrology':
        return (
          <>
            <circle cx="12" cy="12" r="5" />
            <ellipse cx="12" cy="12" rx="9.2" ry="3.2" transform="rotate(-22 12 12)" />
          </>
        );
      case '/qizheng':
        return (
          <>
            <circle cx="12" cy="12" r="2.6" />
            <circle cx="12" cy="12" r="7.8" opacity=".5" />
            <circle cx="12" cy="4.2" r="1" fill="currentColor" stroke="none" />
            <circle cx="18.8" cy="16" r="1" fill="currentColor" stroke="none" />
            <circle cx="5.2" cy="16" r="1" fill="currentColor" stroke="none" />
          </>
        );
      case '/dream':
        return (
          <>
            <path d="M15.6 4.3a7.5 7.5 0 1 0 4.1 10.4 6.2 6.2 0 0 1-4.1-10.4Z" />
            <path d="M17.5 4v3M16 5.5h3" />
          </>
        );
      case '/mbti':
        return (
          <>
            <rect x="4.2" y="4.2" width="6.2" height="6.2" rx="1" />
            <rect x="13.6" y="4.2" width="6.2" height="6.2" rx="1" />
            <rect x="4.2" y="13.6" width="6.2" height="6.2" rx="1" />
            <rect x="13.6" y="13.6" width="6.2" height="6.2" rx="1" />
          </>
        );
      case '/huangji':
        return (
          <>
            <circle cx="12" cy="12" r="8.4" />
            <circle cx="12" cy="12" r="5.2" opacity=".65" />
            <circle cx="12" cy="12" r="2" />
          </>
        );
      case '/xiangtu':
        return (
          <>
            <rect x="3.6" y="4.8" width="16.8" height="14.4" rx="2" />
            <circle cx="8.2" cy="9.2" r="1.3" />
            <path d="m5.5 16.2 3.8-3.6 2.6 2.2 2.1-1.9 3.5 3.3" />
            <path d="M14.5 11.2v2.1c0 1.4-1 2.4-2.2 2.4s-2.2-1-2.2-2.4v-2.5" />
            <path d="M12.3 10.8v2.2M13.6 11v2" />
          </>
        );
      case '/xiangshu':
        return (
          <>
            <path d="M8 4.8c2.6-1.5 5.4-1.5 8 0v6.6c0 4.2-1.7 6.9-4 8.2-2.3-1.3-4-4-4-8.2Z" />
            <path d="M9.3 10.5c.8-.5 1.7-.5 2.5 0M12.2 10.5c.8-.5 1.7-.5 2.5 0M10.5 14.2c1 .7 2 .7 3 0" />
          </>
        );
      default:
        return null;
    }
  })();

  if (!glyph) {
    return <span aria-hidden>{fallback || '·'}</span>;
  }
  return <svg {...common}>{glyph}</svg>;
}
