'use client';
/**
 * Windows 更新提示：只负责版本检查。
 * 点击下载后交给系统默认浏览器，不在应用内下载、解压或替换文件。
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import UpdateDialog from './UpdateDialog';

type Manifest = { winVersion?: string; winNotes?: string; winUrl?: string; winSize?: string };

const cmpVer = (a: string, b: string) => {
  const pa = a.split('.').map((x) => parseInt(x, 10) || 0);
  const pb = b.split('.').map((x) => parseInt(x, 10) || 0);
  for (let i = 0; i < Math.max(pa.length, pb.length); i += 1) {
    const d = (pa[i] || 0) - (pb[i] || 0);
    if (d !== 0) return d;
  }
  return 0;
};

function openBrowser(url: string) {
  if (!url) return;
  const nl = (window as unknown as {
    Neutralino?: { os?: { open?: (u: string) => void | Promise<void> } };
  }).Neutralino;
  if (nl?.os?.open) {
    try {
      const ret = nl.os.open(url);
      if (ret && typeof (ret as Promise<void>).catch === 'function') {
        (ret as Promise<void>).catch(() => window.open(url, '_blank', 'noopener,noreferrer'));
      }
      return;
    } catch {
      /* fall through */
    }
  }
  try { window.open(url, '_blank', 'noopener,noreferrer'); } catch { /* ignore */ }
}

export default function DesktopUpdater() {
  const [man, setMan] = useState<Manifest | null>(null);
  const [open, setOpen] = useState(false);
  const own = useRef('');

  const close = useCallback(() => setOpen(false), []);

  useEffect(() => {
    if (typeof document === 'undefined') return;
    if (document.documentElement.getAttribute('data-shell') !== 'desktop') return;
    const v = new URLSearchParams(location.search).get('ver');
    if (!v) return;
    own.current = v;
    const offline = (window as unknown as { __ZW_OFFLINE__?: boolean }).__ZW_OFFLINE__;
    const base = (window as unknown as { __ZW_API_BASE__?: string }).__ZW_API_BASE__ || 'http://203.0.113.10/zw-api';
    fetch((offline ? base : '') + '/app-version.json', { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error('manifest'))))
      .then((d: Manifest) => {
        if (d?.winVersion && cmpVer(d.winVersion, v) > 0) { setMan(d); setOpen(true); }
      })
      .catch(() => { /* 离线忽略 */ });
  }, []);

  if (!open || !man) return null;

  return (
    <UpdateDialog
      open={open}
      platform="windows"
      currentVersion={own.current || '—'}
      nextVersion={man.winVersion || '—'}
      size={man.winSize}
      notes={man.winNotes || ''}
      phase="idle"
      percent={0}
      onPrimary={() => openBrowser(man.winUrl || '')}
      onClose={close}
    />
  );
}
