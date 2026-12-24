'use client';
/**
 * InterpretModeSwitch — 解读方式三选一（本地 / 快速 / 完整）。
 * 紫微 InsightPanel、八字/吠陀 ReadingChat 共用，保证三端口径一致：
 *   - 单一选中态，点一下就切换，不再有「本地/AI」隐藏开关；
 *   - 按钮做大（≥58px 高、整行三等分），手机上第一眼就能点中；
 *   - 选中项金底、金边、右上角亮点，状态一眼可辨；
 *   - 下方只保留一行当前模式的短说明，不再堆三行小字。
 */
import { useEffect, useState, type CSSProperties } from 'react';
import { formatPoints, rewards, type RewardPricing } from '@/lib/client/auth';
import { cacheRewardsSummary } from '@/lib/client/points';

export type InterpretMode = 'local' | 'fast' | 'full';

type Option = {
  key: InterpretMode;
  icon: string;
  label: string;
  hint: string;
  short: string;
  desc: string;
};

const OPTIONS: Option[] = [
  {
    key: 'local',
    icon: '⊙',
    label: '本地',
    hint: '即时',
    short: '只走站内模板：不调用模型、不带数据参考/古籍，毫秒出结果。',
    desc: '本地：只走站内模板，不请求模型；按本地解读档计价，深度有限。',
  },
  {
    key: 'fast',
    icon: '⚡',
    label: '快速',
    hint: '约20–40秒',
    short: '本次消耗 5 积分。只讲基础盘面要点：不注入数据参考/古籍，约 350～480 字，预计 20～40 秒内完成。',
    desc: '快速：只依据基础盘面事实给核心结论与 3 条短要点，不注入数据参考/古籍、不带历史对话；目标 30 秒内、最慢不超过约 40 秒。',
  },
  {
    key: 'full',
    icon: '◉',
    label: '完整',
    hint: '约1.5–2分',
    short: '本次消耗 10 积分。全量注入：数据参考 13 维 + 全部古籍/倪师资料，预计约 1 分半～2 分钟。',
    desc: '完整：注入数据参考全部 13 维 + 全部古籍/倪师资料做系统细读，深度最高，预计约 1.5～2 分钟。',
  },
];

export default function InterpretModeSwitch({
  value,
  onChange,
  disabled = false,
  allowLocal = true,
  allowFull = true,
  style,
  pricing: pricingProp,
  system = 'standard',
}: {
  value: InterpretMode;
  onChange: (mode: InterpretMode) => void;
  disabled?: boolean;
  /** 没有本地规则库的盘种（如面相手相）只显示 快速 / 完整 */
  allowLocal?: boolean;
  /** 没有随包数据参考的盘种只显示 本地 / 快速，不开放完整解读 */
  allowFull?: boolean;
  style?: CSSProperties;
  /** 父级已拿到定价时直接传入；不传则组件自己拉一次 /rewards。 */
  pricing?: Partial<RewardPricing>;
  /** 传 ziwei 用紫微价，传 heming 用紫微合盘价（合盘在紫微价基础上再涨 50%）。 */
  system?: 'standard' | 'ziwei' | 'heming';
}) {
  const fallback: RewardPricing = system === 'ziwei'
    ? { chart: 6.5, local: 1.3, quick: 13, full: 39 }
    : system === 'heming'
      ? { chart: 9.75, local: 1.95, quick: 19.5, full: 58.5 }
      : { chart: 5, local: 1, quick: 10, full: 30 };
  const [remotePricing, setRemotePricing] = useState<RewardPricing | null>(null);

  useEffect(() => {
    if (pricingProp) return;
    let alive = true;
    const apply = (s: { pricing: RewardPricing; ziweiPricing: RewardPricing; hemingPricing?: RewardPricing }) => {
      if (!alive) return;
      setRemotePricing(system === 'ziwei' ? s.ziweiPricing : system === 'heming' ? (s.hemingPricing || s.pricing) : s.pricing);
    };
    rewards()
      .then((s) => {
        if (!alive) return;
        cacheRewardsSummary(s);
        apply(s);
      })
      .catch(() => undefined);
    const onRewards = (event: Event) => {
      const detail = (event as CustomEvent<{ pricing: RewardPricing; ziweiPricing: RewardPricing; hemingPricing?: RewardPricing }>).detail;
      if (detail) apply(detail);
    };
    window.addEventListener('zw:rewards-updated', onRewards as EventListener);
    return () => {
      alive = false;
      window.removeEventListener('zw:rewards-updated', onRewards as EventListener);
    };
  }, [pricingProp, system]);

  const priceOf = (key: InterpretMode): number => {
    const priceKey = key === 'fast' ? 'quick' : key;
    const value = pricingProp?.[priceKey] ?? remotePricing?.[priceKey] ?? fallback[priceKey];
    return Number(value);
  };

  const options = OPTIONS
    .filter(o => (allowLocal || o.key !== 'local') && (allowFull || o.key !== 'full'))
    .map((o) => ({
    ...o,
    points: priceOf(o.key),
    baseHint: o.hint,
    hint: `${formatPoints(priceOf(o.key))} 分 · ${o.hint}`,
    short: `本次消耗 ${formatPoints(priceOf(o.key))} 积分。${o.short.replace(/^本次消耗\s*[\d.]+\s*积分。/, '')}`,
  }));
  const current = options.find(o => o.key === value) ?? options[0];

  return (
    <div style={style}>
      <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', gap: 10, marginBottom: 7 }}>
        <span style={{ fontSize: 10.5, letterSpacing: '0.18em', color: 'var(--tx-3)' }}>解读方式</span>
        <span style={{ fontSize: 10.5, letterSpacing: '0.04em', color: 'var(--ac)' }}>
          {current.label} · 本次消耗 {formatPoints(current.points)} 积分 · {current.baseHint}
        </span>
      </div>

      <div
        role="tablist"
        aria-label="解读方式"
        style={{ display: 'grid', gridTemplateColumns: `repeat(${options.length}, minmax(0, 1fr))`, gap: 7 }}
      >
        {options.map(o => {
          const on = o.key === value;
          return (
            <button
              key={o.key}
              type="button"
              role="tab"
              aria-selected={on}
              aria-label={`${o.label}解读，消耗 ${formatPoints(o.points)} 积分`}
              title={o.desc}
              disabled={disabled}
              onClick={() => onChange(o.key)}
              className="ds-press"
              style={{
                position: 'relative',
                minHeight: 58,
                padding: '9px 5px 8px',
                borderRadius: 14,
                border: `1px solid ${on ? 'var(--ac)' : 'var(--border-soft)'}`,
                background: on
                  ? 'linear-gradient(180deg, var(--ac-bg), transparent)'
                  : 'var(--bg-2)',
                color: on ? 'var(--ac)' : 'var(--tx-2)',
                display: 'flex',
                flexDirection: 'column',
                alignItems: 'center',
                justifyContent: 'center',
                gap: 4,
                cursor: disabled ? 'not-allowed' : 'pointer',
                opacity: disabled ? 0.5 : 1,
                transition: 'background .15s ease, border-color .15s ease, color .15s ease, transform .1s ease, box-shadow .15s ease',
                boxShadow: on ? '0 6px 18px rgba(0,0,0,0.10), inset 0 0 0 1px var(--ac-bdr)' : 'none',
                WebkitTapHighlightColor: 'transparent',
                touchAction: 'manipulation',
              }}
            >
              {on && (
                <span
                  aria-hidden
                  style={{
                    position: 'absolute', top: 7, right: 8,
                    width: 6, height: 6, borderRadius: '50%',
                    background: 'var(--ac)',
                    boxShadow: '0 0 0 3px var(--ac-bg)',
                  }}
                />
              )}
              <span style={{ fontSize: 16, fontWeight: 700, letterSpacing: '0.08em', lineHeight: 1.2, whiteSpace: 'nowrap' }}>
                <span aria-hidden style={{ marginRight: 4, fontSize: 14, fontWeight: 400 }}>{o.icon}</span>
                {o.label}
              </span>
              <span style={{
                fontSize: 10,
                fontWeight: 400,
                letterSpacing: '0.02em',
                lineHeight: 1.2,
                whiteSpace: 'nowrap',
                color: on ? 'var(--ac)' : 'var(--tx-3)',
                opacity: 0.92,
              }}>
                {o.hint}
              </span>
            </button>
          );
        })}
      </div>

      {current && (
        <div
          aria-live="polite"
          style={{ marginTop: 7, fontSize: 10.5, lineHeight: 1.65, letterSpacing: '0.02em', color: 'var(--tx-3)' }}
        >
          {current.short}
        </div>
      )}
      {!allowFull && (
        <div style={{ marginTop: 5, fontSize: 10.5, lineHeight: 1.65, letterSpacing: '0.02em', color: 'var(--tx-3)' }}>
          该盘暂无随包数据参考，完整解读暂不开放。
        </div>
      )}
    </div>
  );
}
