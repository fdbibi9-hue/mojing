'use client';
import { motion } from 'framer-motion';
import { useState } from 'react';
import { useTheme } from '@/components/ThemeProvider';
import { timeAgo, type HistoryEntry } from '@/lib/ziwei/history';

interface HistoryListProps {
  items: HistoryEntry[];
  /** 'stack' = 表单页的完整列表；'row' = 命盘页顶部的快速切换条 */
  variant?: 'stack' | 'row';
  activeId?: string | null;
  onOpen: (entry: HistoryEntry) => void;
  onEdit?: (entry: HistoryEntry) => void;
  onRemove?: (id: string) => void;
  onClear?: () => void;
}

/**
 * 最近排盘列表 —— 排过的盘下次一键打开。
 * 空列表不渲染任何占位，避免首次访问时页面出现空白卡片。
 */
/** 超长文案省略：省略号留在中段、保留结尾最有辨识度的片段（如「· 子时 · 男」） */
function elideLabel(t: string, max = 20): string {
  if (t.length <= max) return t;
  const tail = Math.min(8, Math.max(3, Math.floor(t.length / 4)));
  return t.slice(0, Math.max(1, max - tail - 1)) + '…' + t.slice(-tail);
}

export default function HistoryList({
  items, variant = 'stack', activeId, onOpen, onEdit, onRemove, onClear,
}: HistoryListProps) {
  const { theme } = useTheme();
  const [confirmId, setConfirmId] = useState<string | null>(null);   // 待删除确认的条目
  const [confirmClear, setConfirmClear] = useState(false);          // 待清空确认
  const isDark = theme === 'dark';

  const cardBg = isDark ? 'rgba(255,255,255,0.04)' : 'rgba(255,252,240,0.7)';
  const cardBorder = isDark ? 'rgba(255,255,255,0.12)' : 'rgba(200,160,60,0.22)';
  const titleClr = isDark ? 'rgba(220,200,150,0.95)' : 'rgba(120,80,10,0.8)';
  const mainClr = isDark ? 'rgba(225,232,245,0.92)' : 'rgba(60,47,16,0.9)';
  const subClr = isDark ? 'rgba(160,175,200,0.7)' : 'rgba(120,100,60,0.6)';
  const hoverBg = isDark ? 'rgba(255,255,255,0.08)' : 'rgba(200,160,60,0.1)';
  const activeBg = isDark ? 'rgba(120,160,220,0.16)' : 'rgba(200,160,60,0.16)';

  if (items.length === 0) return null;

  // ── 横向快速切换条（命盘页顶部）──
  if (variant === 'row') {
    return (
      <div
        role="region"
        aria-label="最近排盘"
        style={{
          display: 'flex', alignItems: 'center', gap: 8,
          overflowX: 'auto', paddingBottom: 4,
          WebkitOverflowScrolling: 'touch',
        }}
      >
        <span style={{ fontSize: 13, letterSpacing: '0.2em', color: subClr, flexShrink: 0 }}>最近排盘</span>
        {items.map(entry => {
          const active = entry.id === activeId;
          return (
            <motion.button
              key={entry.id}
              type="button"
              onClick={() => onOpen(entry)}
              title={entry.label}
              aria-current={active ? 'true' : undefined}
              style={{
                flexShrink: 0, cursor: 'pointer', textAlign: 'left',
                padding: '6px 12px', borderRadius: 999, fontSize: 14, lineHeight: 1.4,
                maxWidth: 260, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap',
                background: active ? activeBg : cardBg,
                border: `1px solid ${active ? (isDark ? 'rgba(150,190,240,0.5)' : 'rgba(180,130,30,0.5)') : cardBorder}`,
                color: active ? titleClr : mainClr,
                transition: 'background 0.25s ease, border-color 0.25s ease',
              }}
            >
              {elideLabel(entry.label)}
            </motion.button>
          );
        })}
      </div>
    );
  }

  // ── 完整列表（表单页）──
  return (
    <section
      aria-label="最近排盘"
      style={{
        marginTop: 28, padding: '16px 16px 8px',
        background: cardBg, border: `1px solid var(--border-soft)`, borderRadius: 14,
      }}
    >
      <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', gap: 8, marginBottom: 10 }}>
        <h2 style={{ flex: 1, minWidth: 0, fontSize: 15, fontWeight: 600, letterSpacing: '0.14em', color: titleClr, margin: 0 }}>
          最近排盘
          <span style={{ marginLeft: 8, fontSize: 13, fontWeight: 400, color: subClr }}>
            {items.length} 条 · 点击直接打开
          </span>
        </h2>
        {onClear && (
          <button
            type="button"
            onClick={() => setConfirmClear(true)}
            style={{
              flexShrink: 0, background: 'transparent', border: 'none', cursor: 'pointer',
              fontSize: 13, color: subClr, padding: '2px 4px', letterSpacing: '0.08em',
            }}
          >
            清空
          </button>
        )}
      </div>

      <ul style={{ listStyle: 'none', margin: 0, padding: 0 }}>
        {items.map((entry, i) => (
          <li
            key={entry.id}
            className="history-item"
            style={{
              display: 'grid', gridTemplateColumns: 'minmax(0,1fr) auto',
              alignItems: 'center', columnGap: 8, rowGap: 2, position: 'relative',
              padding: '9px 6px', borderTop: i === 0 ? 'none' : `1px solid ${cardBorder}`,
            }}
          >
            {confirmId === entry.id && (
              <div
                role="dialog"
                aria-label="确认删除"
                style={{
                  position: 'absolute', right: 0, top: 'calc(100% + 6px)', zIndex: 60,
                  background: 'var(--bg-1)', border: '1px solid var(--border-medium)', borderRadius: 12,
                  boxShadow: '0 12px 36px rgba(0,0,0,0.28)', padding: '12px 14px',
                  display: 'flex', flexDirection: 'column', gap: 10, minWidth: 220,
                }}
              >
                <div style={{ display: 'flex', gap: 10, alignItems: 'flex-start' }}>
                  <span aria-hidden style={{
                    width: 22, height: 22, borderRadius: '50%', flexShrink: 0,
                    display: 'flex', alignItems: 'center', justifyContent: 'center',
                    background: 'rgba(168,50,40,0.12)', color: 'rgb(168,50,40)', fontSize: 13, fontWeight: 700,
                  }}>!</span>
                  <div style={{ fontSize: 12.5, color: 'var(--tx-1)', lineHeight: 1.7 }}>
                    删除这份排盘记录？删除后不可恢复。
                  </div>
                </div>
                <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
                  <button type="button" onClick={() => setConfirmId(null)}
                    style={{ padding: '6px 14px', borderRadius: 999, fontSize: 12, cursor: 'pointer',
                      background: 'transparent', border: '1px solid var(--bdr)', color: 'var(--tx-2)' }}>
                    取消
                  </button>
                  <button type="button" onClick={() => { onRemove?.(entry.id); setConfirmId(null); }}
                    style={{ padding: '6px 14px', borderRadius: 999, fontSize: 12, cursor: 'pointer',
                      background: 'rgb(168,50,40)', border: 'none', color: '#fff', fontWeight: 600 }}>
                    确认删除
                  </button>
                </div>
              </div>
            )}
            <button
              type="button"
              className="history-item__main"
              onClick={() => onOpen(entry)}
              title={entry.label}
              aria-current={entry.id === activeId ? 'true' : undefined}
              style={{
                width: '100%', minWidth: 0, textAlign: 'left', cursor: 'pointer',
                background: entry.id === activeId ? activeBg : 'transparent',
                border: 'none', borderRadius: 8, padding: '4px 8px',
                display: 'flex', flexDirection: 'column', gap: 3,
                transition: 'background 0.2s ease',
              }}
              onMouseEnter={e => { e.currentTarget.style.background = entry.id === activeId ? activeBg : hoverBg; }}
              onMouseLeave={e => { e.currentTarget.style.background = entry.id === activeId ? activeBg : 'transparent'; }}
            >
              <span className="history-item__label" style={{
                display: 'block', maxWidth: '100%', fontSize: 15, color: mainClr,
                overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap',
              }}>
                {entry.label}
              </span>
              <span style={{ fontSize: 13, color: subClr }}>
                {timeAgo(entry.usedAt)}
                {entry.times > 1 ? ` · 排过 ${entry.times} 次` : ''}
              </span>
            </button>

            <div className="history-item__actions" style={{ display: 'flex', alignItems: 'center', gap: 6, flexShrink: 0 }}>
            {onEdit && (
              <button
                type="button"
                onClick={() => onEdit(entry)}
                aria-label={`用这份资料重新编辑：${entry.label}`}
                style={{
                  flexShrink: 0, cursor: 'pointer', fontSize: 12.5, lineHeight: 1.2,
                  padding: '5px 8px', borderRadius: 999, background: 'transparent',
                  border: `1px solid var(--border-soft)`, color: subClr, whiteSpace: 'nowrap',
                }}
              >
                编辑
              </button>
            )}
            {onRemove && (
              <button
                type="button"
                onClick={() => setConfirmId(entry.id)}
                aria-label={`删除这条记录：${entry.label}`}
                style={{
                  flexShrink: 0, cursor: 'pointer', fontSize: 14, lineHeight: 1,
                  width: 22, height: 22, borderRadius: 999, padding: 0,
                  background: 'transparent', border: 'none', color: subClr,
                }}
              >
                ×
              </button>
            )}
            </div>
          </li>
        ))}
      </ul>
      {confirmClear && (
        <div
          role="dialog"
          aria-label="确认清空"
          style={{
            marginTop: 10, background: 'var(--bg-1)', border: '1px solid var(--border-medium)',
            borderRadius: 12, boxShadow: '0 12px 36px rgba(0,0,0,0.28)', padding: '12px 14px',
            display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12,
          }}
        >
          <div style={{ display: 'flex', gap: 10, alignItems: 'center' }}>
            <span aria-hidden style={{
              width: 22, height: 22, borderRadius: '50%', flexShrink: 0,
              display: 'flex', alignItems: 'center', justifyContent: 'center',
              background: 'rgba(168,50,40,0.12)', color: 'rgb(168,50,40)', fontSize: 13, fontWeight: 700,
            }}>!</span>
            <div style={{ fontSize: 12.5, color: 'var(--tx-1)' }}>清空全部排盘记录？删除后不可恢复。</div>
          </div>
          <div style={{ display: 'flex', gap: 8 }}>
            <button type="button" onClick={() => setConfirmClear(false)}
              style={{ padding: '6px 14px', borderRadius: 999, fontSize: 12, cursor: 'pointer',
                background: 'transparent', border: '1px solid var(--bdr)', color: 'var(--tx-2)' }}>
              取消
            </button>
            <button type="button" onClick={() => { onClear?.(); setConfirmClear(false); }}
              style={{ padding: '6px 14px', borderRadius: 999, fontSize: 12, cursor: 'pointer',
                background: 'rgb(168,50,40)', border: 'none', color: '#fff', fontWeight: 600 }}>
              确认清空
            </button>
          </div>
        </div>
      )}
    </section>
  );
}
