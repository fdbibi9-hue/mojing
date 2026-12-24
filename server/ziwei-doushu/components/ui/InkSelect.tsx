'use client';

/**
 * InkSelect — Uiverse Editorial Ink 风格下拉选择器。
 *
 * 替代原生 <select>：纸感触发器 + 金色发丝边 + 浮层列表。
 * 选项多（24 小时 / 60 分钟）时内部滚动，不撑破表单。
 */
import { useEffect, useId, useRef, useState } from 'react';

export interface InkOption {
  value: string;
  label: string;
  hint?: string;
}

interface InkSelectProps {
  value: string;
  onChange: (value: string) => void;
  options: InkOption[];
  placeholder?: string;
  disabled?: boolean;
  ariaLabel: string;
  className?: string;
  menuMaxHeight?: number;
  invalid?: boolean;
}

export default function InkSelect({
  value,
  onChange,
  options,
  placeholder = '请选择',
  disabled = false,
  ariaLabel,
  className = '',
  menuMaxHeight = 280,
  invalid = false,
}: InkSelectProps) {
  const [open, setOpen] = useState(false);
  const [placement, setPlacement] = useState<'down' | 'up'>('down');
  const [menuHeight, setMenuHeight] = useState(menuMaxHeight);
  const rootRef = useRef<HTMLDivElement | null>(null);
  const triggerRef = useRef<HTMLButtonElement | null>(null);
  const innerRef = useRef<HTMLDivElement | null>(null);
  const activeRef = useRef<HTMLButtonElement | null>(null);
  const listId = useId();
  const selected = options.find(o => o.value === value);

  useEffect(() => {
    if (!open) return;
    const onPointerDown = (e: PointerEvent) => {
      if (!rootRef.current?.contains(e.target as Node)) setOpen(false);
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setOpen(false);
    };
    document.addEventListener('pointerdown', onPointerDown);
    document.addEventListener('keydown', onKeyDown);
    return () => {
      document.removeEventListener('pointerdown', onPointerDown);
      document.removeEventListener('keydown', onKeyDown);
    };
  }, [open]);

  // 浮层向上/向下自适应：靠近屏幕底部时向上展开，并把高度限制在可视区内。
  useEffect(() => {
    if (!open) return;
    const update = () => {
      const trigger = triggerRef.current;
      if (!trigger) return;
      const rect = trigger.getBoundingClientRect();
      const gap = 8;
      const edge = 12;
      const below = window.innerHeight - rect.bottom - gap - edge;
      const above = rect.top - gap - edge;
      const openUp = below < Math.min(220, menuMaxHeight) && above > below;
      const room = Math.max(120, openUp ? above : below);
      setPlacement(openUp ? 'up' : 'down');
      setMenuHeight(Math.min(menuMaxHeight, room));
    };
    update();
    const raf = window.requestAnimationFrame(() => {
      const inner = innerRef.current;
      const active = activeRef.current;
      if (!inner || !active) return;
      // 打开时把当前选中项滚到浮层中间，23 时 / 59 分不会再藏在底部。
      const target = active.offsetTop - Math.max(0, (inner.clientHeight - active.offsetHeight) / 2);
      inner.scrollTop = Math.max(0, target);
    });
    window.addEventListener('resize', update);
    return () => {
      window.cancelAnimationFrame(raf);
      window.removeEventListener('resize', update);
    };
  }, [open, menuMaxHeight, options.length]);

  return (
    <div ref={rootRef} className={`ui-select ${open ? 'is-open' : ''} ${invalid ? 'is-invalid' : ''} ${className}`.trim()}>
      <button
        ref={triggerRef}
        type="button"
        className="ui-select__trigger"
        aria-label={ariaLabel}
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={listId}
        disabled={disabled}
        onClick={() => !disabled && setOpen(v => !v)}
      >
        <span className={`ui-select__value ${selected ? '' : 'is-placeholder'}`.trim()}>
          {selected?.label || placeholder}
        </span>
        <span className="ui-select__chevron" aria-hidden>⌄</span>
      </button>

      {open && (
        <div
          id={listId}
          className="ui-select__menu"
          role="listbox"
          aria-label={ariaLabel}
          style={{
            maxHeight: menuHeight,
            ...(placement === 'up'
              ? { top: 'auto', bottom: 'calc(100% + 8px)' }
              : { top: 'calc(100% + 8px)', bottom: 'auto' }),
          }}
        >
          <div ref={innerRef} className="ui-select__menu-inner">
            {options.map(o => {
              const active = o.value === value;
              return (
                <button
                  ref={active ? activeRef : undefined}
                  key={o.value}
                  type="button"
                  role="option"
                  aria-selected={active}
                  className={`ui-select__option ${active ? 'is-active' : ''}`}
                  onClick={() => { onChange(o.value); setOpen(false); }}
                >
                  <span className="ui-select__option-label">{o.label}</span>
                  {o.hint && <span className="ui-select__option-hint">{o.hint}</span>}
                  {active && <span className="ui-select__tick" aria-hidden>✓</span>}
                </button>
              );
            })}
          </div>
        </div>
      )}
    </div>
  );
}
