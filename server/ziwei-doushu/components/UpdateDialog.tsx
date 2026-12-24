'use client';
/**
 * 统一更新弹窗：只展示版本与更新说明。
 * 下载按钮统一跳系统默认浏览器，不在应用内下载或安装。
 */
import { useBackClose } from './useBackClose';

export type UpdatePhase = 'idle' | 'downloading' | 'ready' | 'installing' | 'error';

type Props = {
  open: boolean;
  platform: 'android' | 'windows';
  currentVersion: string;
  nextVersion: string;
  size?: string;
  notes?: string;
  phase?: UpdatePhase;
  percent?: number;
  message?: string;
  manualLabel?: string;
  onManual?: () => void;
  onPrimary: () => void;
  onClose: () => void;
};

const PLATFORM_LABEL: Record<Props['platform'], string> = {
  android: 'Android',
  windows: 'Windows',
};

export default function UpdateDialog({
  open, platform, currentVersion, nextVersion, size, notes,
  manualLabel, onManual, onPrimary, onClose,
}: Props) {
  useBackClose(open, onClose);
  if (!open) return null;

  return (
    <>
      <div
        className="zsnav-mask"
        style={{ zIndex: 200, backdropFilter: 'blur(6px)' }}
        onClick={onClose}
        aria-hidden="true"
      />
      <div
        role="dialog"
        aria-modal="true"
        aria-label="版本更新"
        className="fixed left-1/2 top-1/2 -translate-x-1/2 -translate-y-1/2 w-[min(92vw,430px)] overflow-hidden"
        style={{
          zIndex: 201,
          background: 'var(--bg-1, #141a26)',
          border: '1px solid var(--bdr-med, rgba(255,255,255,.12))',
          borderRadius: 22,
          boxShadow: '0 24px 70px rgba(0,0,0,.42), 0 2px 8px rgba(0,0,0,.25)',
        }}
      >
        <div style={{ padding: '18px 18px 16px' }}>
          <div className="flex items-start justify-between gap-3">
            <div className="flex items-center gap-2.5">
              <span
                className="flex items-center justify-center flex-shrink-0"
                style={{
                  width: 34, height: 34, borderRadius: 11,
                  color: 'var(--ac)', background: 'var(--ac-bg, rgba(212,168,67,.1))',
                  border: '1px solid var(--ac-dim, rgba(212,168,67,.35))',
                }}
                aria-hidden
              >
                <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor"
                  strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
                  <path d="M12 3v12" /><path d="m7 10 5 5 5-5" /><path d="M5 21h14" />
                </svg>
              </span>
              <div>
                <div style={{ fontSize: 15, fontWeight: 650, letterSpacing: '.04em', color: 'var(--tx-0)' }}>
                  发现新版本
                </div>
                <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 3, letterSpacing: '.08em' }}>
                  {PLATFORM_LABEL[platform]} · 浏览器下载
                </div>
              </div>
            </div>
            <button
              type="button"
              onClick={onClose}
              aria-label="关闭"
              className="flex items-center justify-center rounded-full"
              style={{ width: 28, height: 28, border: '1px solid var(--bdr)', background: 'transparent', color: 'var(--tx-3)', cursor: 'pointer' }}
            >
              <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round">
                <path d="M6 6l12 12M18 6 6 18" />
              </svg>
            </button>
          </div>

          <div className="flex items-center gap-2" style={{ marginTop: 16, flexWrap: 'wrap' }}>
            <span style={{ fontSize: 11.5, color: 'var(--tx-3)', fontVariantNumeric: 'tabular-nums' }}>v{currentVersion}</span>
            <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="var(--tx-3)" strokeWidth="2" strokeLinecap="round" aria-hidden>
              <path d="M5 12h14M13 6l6 6-6 6" />
            </svg>
            <span style={{
              fontSize: 11.5, color: 'var(--ac)', fontVariantNumeric: 'tabular-nums',
              padding: '3px 8px', borderRadius: 999, background: 'var(--ac-bg, rgba(212,168,67,.1))',
              border: '1px solid var(--ac-dim, rgba(212,168,67,.3))',
            }}>v{nextVersion}</span>
            {size && <span style={{ fontSize: 10.5, color: 'var(--tx-3)', marginLeft: 'auto' }}>{size}</span>}
          </div>

          {notes ? (
            <div
              className="overflow-y-auto"
              style={{
                marginTop: 14, maxHeight: 190, padding: '11px 12px',
                background: 'var(--bg-2, rgba(255,255,255,.035))',
                border: '1px solid var(--bdr)', borderRadius: 13,
                fontSize: 12.5, lineHeight: 1.85, color: 'var(--tx-2)', whiteSpace: 'pre-wrap',
              }}
            >
              {notes}
            </div>
          ) : null}

          <div style={{ marginTop: 12, fontSize: 11, lineHeight: 1.7, color: 'var(--tx-3)' }}>
            点击下方按钮后跳到系统默认浏览器下载；下载完成后按系统提示安装或解压。
          </div>

          <button
            type="button"
            onClick={onPrimary}
            className="w-full"
            style={{
              marginTop: 14, height: 44, borderRadius: 13, cursor: 'pointer',
              border: '1px solid var(--ac, #d4a843)',
              background: 'var(--ac-bg, rgba(212,168,67,.12))',
              color: 'var(--ac)', fontSize: 13, fontWeight: 600, letterSpacing: '.08em',
            }}
          >
            浏览器下载
          </button>
          {onManual && (
            <button
              type="button"
              onClick={onManual}
              className="w-full"
              style={{
                marginTop: 8, height: 34, borderRadius: 10, cursor: 'pointer',
                border: '1px solid var(--bdr)', background: 'transparent',
                color: 'var(--tx-2)', fontSize: 11.5, letterSpacing: '.04em',
              }}
            >
              {manualLabel || '浏览器下载'}
            </button>
          )}
          <button
            type="button"
            onClick={onClose}
            className="w-full"
            style={{
              marginTop: 6, height: 32, border: 'none', background: 'transparent',
              color: 'var(--tx-3)', fontSize: 11.5, cursor: 'pointer',
            }}
          >
            稍后提醒
          </button>
        </div>
      </div>
    </>
  );
}
