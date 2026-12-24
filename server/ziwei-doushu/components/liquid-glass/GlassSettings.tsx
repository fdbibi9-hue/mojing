'use client';

/** Liquid-glass appearance controls. Settings stay on this device only. */
import { useEffect, useState } from 'react';
import { useBackClose } from '../useBackClose';

type GlassSettingsValue = {
  opacity: number;
  dispersion: number;
  elasticity: number;
  radius: number;
};

type Props = { open: boolean; onClose: () => void };

const STORAGE_KEY = 'mojing-liquid-glass-v1';
const DEFAULTS: GlassSettingsValue = { opacity: 0.85, dispersion: 0.60, elasticity: 0.70, radius: 24 };

const CONTROLS: { key: keyof GlassSettingsValue; label: string; min: number; max: number; step: number; unit?: string }[] = [
  { key: 'opacity', label: '玻璃不透明度', min: 0.50, max: 1, step: 0.01 },
  { key: 'dispersion', label: '色散强度', min: 0, max: 1, step: 0.01 },
  { key: 'elasticity', label: '弹性强度', min: 0, max: 1, step: 0.01 },
  { key: 'radius', label: '统一圆角', min: 8, max: 36, step: 1, unit: 'px' },
];

function bounded(value: unknown, fallback: number, min: number, max: number): number {
  const n = Number(value);
  return Number.isFinite(n) ? Math.min(max, Math.max(min, n)) : fallback;
}

export default function GlassSettings({ open, onClose }: Props) {
  useBackClose(open, onClose);
  const [value, setValue] = useState<GlassSettingsValue>(DEFAULTS);
  const [loaded, setLoaded] = useState(false);

  useEffect(() => {
    try {
      const saved = JSON.parse(localStorage.getItem(STORAGE_KEY) || 'null') as Partial<GlassSettingsValue> | null;
      if (saved) {
        setValue({
          opacity: bounded(saved.opacity, DEFAULTS.opacity, 0.50, 1),
          dispersion: bounded(saved.dispersion, DEFAULTS.dispersion, 0, 1),
          elasticity: bounded(saved.elasticity, DEFAULTS.elasticity, 0, 1),
          radius: bounded(saved.radius, DEFAULTS.radius, 8, 36),
        });
      }
    } catch { /* use defaults */ }
    setLoaded(true);
  }, []);

  useEffect(() => {
    if (!loaded) return;
    const root = document.documentElement;
    root.style.setProperty('--lg-opacity', value.opacity.toFixed(2));
    root.style.setProperty('--lg-dispersion', value.dispersion.toFixed(2));
    root.style.setProperty('--lg-elasticity', value.elasticity.toFixed(2));
    root.style.setProperty('--lg-radius', `${value.radius}px`);
    try { localStorage.setItem(STORAGE_KEY, JSON.stringify(value)); } catch { /* private mode */ }
  }, [loaded, value]);

  if (!open) return null;

  return (
    <>
      <div className="zsnav-mask" style={{ zIndex: 120 }} onClick={onClose} aria-hidden="true" />
      <section
        role="dialog"
        aria-modal="true"
        aria-label="液态玻璃外观设置"
        className="zw-side-panel"
        style={{ zIndex: 121 }}
      >
        <div className="flex items-start justify-between gap-3">
          <div>
            <div style={{ fontSize: 15, letterSpacing: '0.12em', color: 'var(--tx-1)' }}>液态玻璃 · 外观</div>
            <div style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 5 }}>墨金玻璃、色散、弹性与统一圆角；仅保存在本机。</div>
          </div>
          <button type="button" onClick={onClose} aria-label="关闭外观设置" style={{ color: 'var(--tx-2)', fontSize: 20 }}>×</button>
        </div>

        <div style={{ display: 'grid', gap: 18, marginTop: 24 }}>
          {CONTROLS.map((control) => {
            const current = value[control.key];
            return (
              <label key={control.key} style={{ display: 'grid', gap: 8 }}>
                <span style={{ display: 'flex', justifyContent: 'space-between', gap: 12, color: 'var(--tx-2)', fontSize: 12 }}>
                  <span>{control.label}</span>
                  <output>{control.unit ? `${current}${control.unit}` : current.toFixed(2)}</output>
                </span>
                <input
                  type="range"
                  aria-label={control.label}
                  min={control.min}
                  max={control.max}
                  step={control.step}
                  value={current}
                  onChange={(event) => setValue((old) => ({ ...old, [control.key]: Number(event.target.value) }))}
                  style={{ width: '100%', accentColor: 'var(--lg-gold)' }}
                />
              </label>
            );
          })}
        </div>

        <button
          type="button"
          onClick={() => setValue(DEFAULTS)}
          style={{ marginTop: 24, padding: '10px 14px', borderRadius: 10, border: '1px solid var(--bdr)', color: 'var(--tx-1)', background: 'var(--bg-2)' }}
        >
          恢复默认（85% / 60% / 70% / 24px）
        </button>
      </section>
    </>
  );
}
