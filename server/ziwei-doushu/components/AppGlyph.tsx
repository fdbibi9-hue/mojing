'use client';

/**
 * 抽屉底部入口的统一线性图标。
 * 之前自定义接口入口直接复用了手相卡片图，既像术数入口又和“图标”文案对不上；
 * 这里用同一套 24×24 线稿图标，接口、画质、软件信息各用各的语义。
 */
export type AppGlyphName = 'api' | 'display' | 'info';

export default function AppGlyph({
  name,
  size = 18,
  className,
}: {
  name: AppGlyphName;
  size?: number;
  className?: string;
}) {
  const common = {
    width: size,
    height: size,
    viewBox: '0 0 24 24',
    fill: 'none',
    stroke: 'currentColor',
    strokeWidth: 1.7,
    strokeLinecap: 'round' as const,
    strokeLinejoin: 'round' as const,
    className,
    'aria-hidden': true,
    style: { display: 'block', flex: 'none' },
  };

  if (name === 'api') {
    return (
      <svg {...common}>
        <path d="M8.2 7.5 4.4 12l3.8 4.5" />
        <path d="M15.8 7.5 19.6 12l-3.8 4.5" />
        <path d="M13.4 5.6 10.6 18.4" />
      </svg>
    );
  }

  if (name === 'display') {
    return (
      <svg {...common}>
        <path d="M4 7h7.2" />
        <path d="M16.2 7H20" />
        <circle cx="14" cy="7" r="2.2" />
        <path d="M4 12h3.2" />
        <path d="M11.8 12H20" />
        <circle cx="9.5" cy="12" r="2.2" />
        <path d="M4 17h9.2" />
        <path d="M18.2 17H20" />
        <circle cx="16" cy="17" r="2.2" />
      </svg>
    );
  }

  return (
    <svg {...common}>
      <circle cx="12" cy="12" r="8.2" />
      <path d="M12 10.8v5.4" />
      <circle cx="12" cy="7.8" r="0.9" fill="currentColor" stroke="none" />
    </svg>
  );
}
