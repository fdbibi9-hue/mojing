'use client';
/**
 * AI 解读记录抽屉：只读取本地 localStorage。
 * 点条目先看详情；只有同一张盘才允许载入并继续追问，避免把别人的盘面混进来。
 */
import { useEffect, useState } from 'react';
import {
  formatRecordTime,
  type InsightRecord,
} from '@/lib/ai/insight-records';

const GOLD = 'var(--ac)';
const TX1 = 'var(--tx-1)';
const TX2 = 'var(--tx-2)';
const TX3 = 'var(--tx-3)';
const BDR = 'var(--bdr)';
const BDR_SOFT = 'var(--border-soft)';
const BG0 = 'var(--bg-0)';
const BG1 = 'var(--bg-1)';
const BG2 = 'var(--bg-2)';
const AC_BG = 'var(--ac-bg)';
const AC_BDR = 'var(--ac-bdr)';

export function InsightHistoryButton({
  count,
  onClick,
  disabled,
}: {
  count: number;
  onClick: () => void;
  disabled?: boolean;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      aria-label={`AI 解读记录，${count} 条，存于本机`}
      title="AI 解读记录（只存本机）"
      className="relative w-6 h-6 flex-shrink-0 flex items-center justify-center rounded-md transition-colors disabled:opacity-30 disabled:cursor-not-allowed"
      style={{ background: BG2, border: 'none', color: TX2 }}
    >
      <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
        <path d="M3 12a9 9 0 1 0 3-6.7" />
        <path d="M3 4v5h5" />
        <path d="M12 7v5l3.5 2" />
      </svg>
      {count > 0 && (
        <span
          aria-hidden
          style={{
            position: 'absolute', top: -4, right: -5, minWidth: 13, height: 13, padding: '0 3px',
            borderRadius: 999, background: GOLD, color: '#fff', fontSize: 8.5, lineHeight: '13px',
            fontWeight: 700, textAlign: 'center', border: `1.5px solid ${BG0}`,
          }}
        >
          {count > 99 ? '99+' : count}
        </span>
      )}
    </button>
  );
}

function btnStyle(primary = false): React.CSSProperties {
  return primary
    ? { border: 'none', background: GOLD, color: '#fff', borderRadius: 9, padding: '8px 14px', fontSize: 12.5, fontWeight: 600, cursor: 'pointer' }
    : { border: `1px solid ${BDR}`, background: 'transparent', color: TX2, borderRadius: 9, padding: '7px 12px', fontSize: 12, cursor: 'pointer' };
}

export default function InsightHistoryDrawer({
  open,
  records,
  currentChartKey,
  scopeLabel,
  onClose,
  onLoad,
  onDelete,
  onClear,
}: {
  open: boolean;
  records: InsightRecord[];
  currentChartKey: string;
  scopeLabel: string;
  onClose: () => void;
  onLoad: (record: InsightRecord) => void;
  onDelete: (id: string) => void;
  onClear: () => void;
}) {
  const [selected, setSelected] = useState<InsightRecord | null>(null);
  const [confirmClear, setConfirmClear] = useState(false);

  useEffect(() => {
    if (!open) {
      setSelected(null);
      setConfirmClear(false);
    }
  }, [open]);

  useEffect(() => {
    if (selected && !records.some((r) => r.id === selected.id)) setSelected(null);
  }, [records, selected]);

  if (!open) return null;

  const isCurrent = selected?.chartKey === currentChartKey;
  const visibleMessages = selected?.messages.filter((m) => !m.hidden && m.content.trim()) || [];

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="AI 解读记录"
      style={{
        position: 'absolute', inset: 0, zIndex: 50, background: BG0,
        display: 'flex', flexDirection: 'column', minHeight: 0,
      }}
    >
      {/* 顶栏 */}
      <div style={{ flexShrink: 0, padding: '11px 14px', borderBottom: `1px solid ${BDR}`, background: BG1 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          {selected ? (
            <button type="button" onClick={() => setSelected(null)} style={{ ...btnStyle(), padding: '4px 8px', border: 'none', background: BG2, color: TX2 }} aria-label="返回记录列表">
              ← 返回
            </button>
          ) : (
            <span aria-hidden style={{ width: 24, height: 24, borderRadius: '50%', display: 'flex', alignItems: 'center', justifyContent: 'center', background: AC_BG, border: `1px solid ${AC_BDR}`, color: GOLD, fontSize: 12 }}>✦</span>
          )}
          <div style={{ minWidth: 0, flex: 1 }}>
            <div style={{ fontSize: 13, fontWeight: 700, color: GOLD, letterSpacing: '0.14em' }}>
              {selected ? '记录详情' : 'AI 解读记录'}
            </div>
            <div style={{ fontSize: 10, color: TX3, marginTop: 2 }}>
              {selected ? selected.scopeLabel : `${scopeLabel} · 共 ${records.length} 条 · 只存本机`}
            </div>
          </div>
          {!selected && records.length > 0 && (
            <button
              type="button"
              onClick={() => setConfirmClear(true)}
              style={{ ...btnStyle(), border: 'none', background: 'transparent', color: TX3, padding: '3px 4px' }}
            >
              清空
            </button>
          )}
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭记录"
            style={{ width: 26, height: 26, borderRadius: 8, border: 'none', background: BG2, color: TX2, cursor: 'pointer', fontSize: 15, lineHeight: 1, flexShrink: 0 }}
          >
            ×
          </button>
        </div>
        {confirmClear && !selected && (
          <div style={{ marginTop: 9, padding: '8px 10px', borderRadius: 9, background: 'rgba(168,50,40,0.06)', border: '1px solid rgba(168,50,40,0.18)', fontSize: 11.5, color: TX1, display: 'flex', alignItems: 'center', gap: 8 }}>
            <span style={{ flex: 1 }}>清空「{scopeLabel}」的全部本地记录？不可恢复。</span>
            <button type="button" onClick={() => setConfirmClear(false)} style={{ ...btnStyle(), padding: '4px 8px' }}>取消</button>
            <button type="button" onClick={() => { onClear(); setConfirmClear(false); }} style={{ ...btnStyle(true), padding: '4px 9px', background: 'rgb(168,50,40)' }}>清空</button>
          </div>
        )}
      </div>

      {/* 详情 */}
      {selected ? (
        <>
          <div style={{ flexShrink: 0, padding: '10px 14px', borderBottom: `1px solid ${BDR}`, background: BG0 }}>
            <div style={{ fontSize: 13.5, fontWeight: 600, color: TX1, lineHeight: 1.55 }}>{selected.title}</div>
            <div style={{ fontSize: 10.5, color: TX3, marginTop: 4, lineHeight: 1.6 }}>
              {selected.chartLabel || '当前盘'} · {formatRecordTime(selected.ts)}
              {selected.mode ? ` · ${selected.mode}` : ''}
              {selected.model ? ` · ${selected.model}` : ''}
              {` · ${selected.chars.toLocaleString()} 字`}
            </div>
          </div>
          <div style={{ flex: 1, overflowY: 'auto', minHeight: 0, padding: '12px 14px', display: 'flex', flexDirection: 'column', gap: 10 }}>
            {visibleMessages.map((m, i) => {
              const isUser = m.role === 'user';
              return (
                <div key={i} style={{ display: 'flex', flexDirection: 'column', alignItems: isUser ? 'flex-end' : 'flex-start', gap: 4 }}>
                  <span style={{ fontSize: 9.5, letterSpacing: '0.16em', fontWeight: 600, color: isUser ? GOLD : TX3 }}>
                    {isUser ? '我' : 'AI'}
                  </span>
                  <div style={{
                    maxWidth: '96%', whiteSpace: 'pre-wrap', wordBreak: 'break-word',
                    background: isUser ? AC_BG : BG1,
                    border: `1px solid ${isUser ? AC_BDR : BDR_SOFT}`,
                    borderRadius: isUser ? '12px 12px 3px 12px' : '12px 12px 12px 3px',
                    padding: '8px 11px', fontSize: 12.5, lineHeight: 1.8, color: TX1,
                  }}>
                    {m.content}
                  </div>
                </div>
              );
            })}
            {visibleMessages.length === 0 && <div style={{ fontSize: 12, color: TX3 }}>这条记录没有可显示的正文。</div>}
          </div>
          <div style={{ flexShrink: 0, padding: '10px 14px', borderTop: `1px solid ${BDR}`, background: BG1, display: 'flex', alignItems: 'center', gap: 8 }}>
            <span style={{ flex: 1, fontSize: 10.5, color: TX3, lineHeight: 1.55 }}>
              {isCurrent ? '同一张盘，可载入后继续追问。' : '这条记录来自另一张盘，只能查看，不能载入当前盘。'}
            </span>
            {isCurrent ? (
              <button type="button" onClick={() => { onLoad(selected); onClose(); }} style={btnStyle(true)}>载入并继续</button>
            ) : (
              <button type="button" onClick={onClose} style={btnStyle()}>关闭</button>
            )}
          </div>
        </>
      ) : (
        <div style={{ flex: 1, overflowY: 'auto', minHeight: 0, padding: '10px 12px 16px' }}>
          {records.length === 0 ? (
            <div style={{ padding: '48px 20px', textAlign: 'center', color: TX3 }}>
              <div style={{ fontSize: 30, color: GOLD, opacity: 0.18, marginBottom: 8 }}>✦</div>
              <div style={{ fontSize: 13, color: TX2, marginBottom: 5 }}>还没有本地记录</div>
              <div style={{ fontSize: 11.5, lineHeight: 1.8, maxWidth: 260, margin: '0 auto' }}>
                生成一次 AI 解读后会自动保存到这台设备。<br />
                下次点这里就能直接查看，或载入继续追问。
              </div>
            </div>
          ) : records.map((r) => {
            const same = r.chartKey === currentChartKey;
            return (
              <div
                key={r.id}
                style={{
                  position: 'relative', display: 'flex', alignItems: 'stretch', gap: 4,
                  borderBottom: `1px solid ${BDR_SOFT}`,
                }}
              >
                <button
                  type="button"
                  onClick={() => setSelected(r)}
                  style={{
                    flex: 1, minWidth: 0, textAlign: 'left', cursor: 'pointer',
                    background: 'transparent', border: 'none', padding: '10px 6px',
                    display: 'flex', flexDirection: 'column', gap: 3,
                  }}
                >
                  <span style={{ display: 'flex', alignItems: 'center', gap: 6, minWidth: 0 }}>
                    <span style={{ fontSize: 12.5, color: TX1, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{r.title}</span>
                    {same && <span style={{ flexShrink: 0, fontSize: 8.5, color: GOLD, border: `1px solid ${AC_BDR}`, background: AC_BG, borderRadius: 999, padding: '1px 5px' }}>当前盘</span>}
                  </span>
                  <span style={{ fontSize: 10.5, color: TX3, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{r.chartLabel || r.scopeLabel}</span>
                  <span style={{ fontSize: 10, color: TX3 }}>
                    {formatRecordTime(r.ts)} · {r.chars.toLocaleString()} 字{r.mode ? ` · ${r.mode}` : ''}
                  </span>
                </button>
                <button
                  type="button"
                  onClick={() => onDelete(r.id)}
                  aria-label={`删除记录：${r.title}`}
                  style={{ flexShrink: 0, alignSelf: 'center', width: 26, height: 26, borderRadius: 8, border: 'none', background: 'transparent', color: TX3, cursor: 'pointer', fontSize: 14 }}
                >
                  ×
                </button>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
