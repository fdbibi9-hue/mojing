'use client';

/** 弹性滚轮数字：每个字符独立入场，用于积分余额等克制的数据展示。 */
export default function RollingNumber({ value }: { value: string | number }) {
  const chars = Array.from(String(value));
  return (
    <span className="moon-roll" aria-label={String(value)}>
      {chars.map((char, index) => (
        <span key={`${index}-${char}`} className="moon-roll__d" aria-hidden>{char}</span>
      ))}
    </span>
  );
}
