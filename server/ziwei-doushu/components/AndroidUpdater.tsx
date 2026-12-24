'use client';
/**
 * Android 更新提示：只负责版本检查。
 * 下载统一跳系统默认浏览器，不在应用内下载或拉起安装器。
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import UpdateDialog from './UpdateDialog';

type AndroidManifest = {
  versionCode?: number;
  versionName?: string;
  apkUrl?: string;
  notes?: string;
};

type NativeUpdate = {
  getAppVersion?: () => string;
  openExternal?: (url: string) => boolean;
};

function openBrowser(url: string) {
  if (!url) return;
  const native = (window as unknown as { ShushuNative?: NativeUpdate }).ShushuNative;
  if (native?.openExternal) {
    try {
      if (native.openExternal(url)) return;
    } catch {
      /* fall through */
    }
  }
  try {
    const a = document.createElement('a');
    a.href = url;
    a.target = '_blank';
    a.rel = 'noopener noreferrer';
    a.style.display = 'none';
    document.body.appendChild(a);
    a.click();
    a.remove();
    return;
  } catch {
    /* fall through */
  }
  try { window.open(url, '_blank', 'noopener,noreferrer'); } catch { /* ignore */ }
}

export default function AndroidUpdater() {
  const [man, setMan] = useState<AndroidManifest | null>(null);
  const [open, setOpen] = useState(false);
  const current = useRef('');
  const apkUrl = useRef('');

  const close = useCallback(() => setOpen(false), []);

  useEffect(() => {
    if (typeof window === 'undefined') return;
    const native = (window as unknown as { ShushuNative?: NativeUpdate }).ShushuNative;
    if (!native?.getAppVersion) return;
    let info: { versionCode?: number; versionName?: string } = {};
    try { info = JSON.parse(native.getAppVersion()); } catch { return; }
    if (!info.versionName) return;
    current.current = info.versionName;

    const base = (window as unknown as { __ZW_API_BASE__?: string }).__ZW_API_BASE__ || 'http://203.0.113.10/zw-api';
    fetch(base.replace(/\/$/, '') + '/app-version.json', { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error('manifest'))))
      .then((d: AndroidManifest) => {
        if (!d?.versionCode || !d.apkUrl) return;
        if (d.versionCode > (info.versionCode || 0)) {
          setMan(d);
          apkUrl.current = new URL(d.apkUrl, base).href;
          setOpen(true);
        }
      })
      .catch(() => { /* 离线时静默 */ });
  }, []);

  if (!open || !man) return null;

  return (
    <UpdateDialog
      open={open}
      platform="android"
      currentVersion={current.current || '—'}
      nextVersion={man.versionName || '—'}
      notes={man.notes || ''}
      phase="idle"
      percent={0}
      onPrimary={() => openBrowser(apkUrl.current)}
      onClose={close}
    />
  );
}
