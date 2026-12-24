'use client';
/**
 * AppInfo — 软件信息 + 更新推送入口（左侧导航栏最底部）。
 * 展示最新版本与更新说明；APK 用户同时有启动时自动检查，此处为手动入口。
 */
import { useEffect, useState } from 'react';
import { useBackClose } from './useBackClose';

type Ver = {
  versionCode: number; versionName: string; apkUrl: string; notes: string; publishedAt?: string;
  winUrl?: string; winVersion?: string; winSize?: string; winNotes?: string;
};

export default function AppInfo({ onClose }: { onClose: () => void }) {
  useBackClose(true, onClose);
  const [ver, setVer] = useState<Ver | null>(null);
  const [err, setErr] = useState('');
  const [downloadHint, setDownloadHint] = useState('');
  const [copied, setCopied] = useState(false);

  const browserDownload = (url: string) => {
    try {
      const a = document.createElement('a');
      a.href = url;
      a.target = '_blank';
      a.rel = 'noopener noreferrer';
      a.style.display = 'none';
      document.body.appendChild(a);
      a.click();
      a.remove();
      return true;
    } catch {
      try { window.open(url, '_blank', 'noopener,noreferrer'); return true; } catch { return false; }
    }
  };

  const openDownload = (url: string) => {
    // 统一交给系统默认浏览器下载：安卓走 openExternal，Windows 走 Neutralino.os.open
    const native = (window as unknown as {
      ShushuNative?: { openExternal?: (u: string) => boolean };
    }).ShushuNative;
    if (native?.openExternal) {
      let opened = false;
      try { opened = native.openExternal(url); } catch { opened = false; }
      if (opened) return;
    }
    const nl = (window as unknown as {
      Neutralino?: { os?: { open?: (u: string) => void | Promise<void> } };
    }).Neutralino;
    if (nl?.os?.open) {
      try {
        const ret = nl.os.open(url);
        if (ret && typeof (ret as Promise<void>).catch === 'function') {
          (ret as Promise<void>).catch(() => {
            if (!browserDownload(url)) setDownloadHint('浏览器没有打开，请复制下面的下载地址。');
          });
        }
        return;
      } catch {
        /* fall through */
      }
    }
    if (!browserDownload(url)) setDownloadHint('浏览器拦截了下载，请复制下面的下载地址。');
  };

  const copyWinLink = async () => {
    if (!ver?.winUrl) return;
    try {
      await navigator.clipboard.writeText(ver.winUrl);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1800);
    } catch {
      setDownloadHint('复制失败，请长按下面的下载地址手动复制。');
    }
  };

  useEffect(() => {
    // 安装包内是 appassets 静态页，相对路径拿不到服务器清单；统一走 API 基址。
    const base = (window as unknown as { __ZW_API_BASE__?: string }).__ZW_API_BASE__ || 'http://203.0.113.10/zw-api';
    const offline = (window as unknown as { __ZW_OFFLINE__?: boolean }).__ZW_OFFLINE__;
    fetch((offline ? base.replace(/\/$/, '') : '') + '/app-version.json?t=' + Date.now(), { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error('HTTP ' + r.status))))
      .then((d) => setVer(d))
      .catch(() => setErr('无法获取版本信息（可能离线）'));
  }, []);

  return (
    <>
      <div className="zsnav-mask" style={{ zIndex: 120 }} onClick={onClose} aria-hidden="true" />
      <div role="dialog" aria-modal="true" aria-label="软件与更新"
        className="zw-side-panel"
        style={{ zIndex: 121, width: 'min(440px, 100vw)' }}>
        <div style={{ fontSize: 15, letterSpacing: '0.12em', color: 'var(--tx-1)', marginBottom: 6 }}>软件与更新</div>
        {err && <p style={{ fontSize: 12.5, color: 'var(--tx-3)', lineHeight: 1.8 }}>{err}</p>}
        {ver && (
          <div style={{ fontSize: 12.5, lineHeight: 1.9, color: 'var(--tx-2)' }}>
            <div>名称：<b style={{ color: 'var(--tx-1)' }}>墨荆</b></div>
            <div>安卓最新版：v{ver.versionName}（build {ver.versionCode}）{ver.publishedAt ? ` · ${ver.publishedAt}` : ''}</div>
            {ver.notes && <div style={{ marginTop: 8, whiteSpace: 'pre-wrap', color: 'var(--tx-3)' }}>{ver.notes}</div>}
            {ver.apkUrl && (
              <button type="button" onClick={() => openDownload(ver.apkUrl)}
                style={{
                  display: 'inline-block', marginTop: 14, fontSize: 12.5, padding: '8px 18px',
                  borderRadius: 999, cursor: 'pointer', letterSpacing: '0.08em',
                  border: '1px solid var(--ac, #8c6414)', color: 'var(--ac, #8c6414)',
                  background: 'var(--ac-bg, transparent)',
                }}>
                浏览器下载（安卓 APK）
              </button>
            )}
            {ver.winUrl && (
              <div style={{ marginTop: 16, paddingTop: 12, borderTop: '1px dashed var(--bdr)' }}>
                <div>Windows 版：v{ver.winVersion}{ver.winSize ? ` · ${ver.winSize}` : ''}（绿色免安装）</div>
                {ver.winNotes && <div style={{ marginTop: 6, whiteSpace: 'pre-wrap', color: 'var(--tx-3)' }}>{ver.winNotes}</div>}
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 10 }}>
                  <button type="button" onClick={() => openDownload(ver.winUrl!)}
                    style={{
                      fontSize: 12.5, padding: '8px 18px', borderRadius: 999, cursor: 'pointer', letterSpacing: '0.08em',
                      border: '1px solid var(--ac, #8c6414)', color: 'var(--ac, #8c6414)',
                      background: 'var(--ac-bg, transparent)',
                    }}>
                    浏览器下载（Windows EXE）
                  </button>
                  <button type="button" onClick={copyWinLink}
                    style={{
                      fontSize: 11.5, padding: '8px 14px', borderRadius: 999, cursor: 'pointer',
                      border: '1px solid var(--bdr)', color: 'var(--tx-3)', background: 'transparent',
                    }}>
                    {copied ? '已复制' : '复制下载地址'}
                  </button>
                </div>
                {downloadHint && <div style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.7, marginTop: 8 }}>{downloadHint}</div>}
                <div style={{ fontSize: 10, color: 'var(--tx-3)', marginTop: 8, wordBreak: 'break-all', userSelect: 'all' }}>{ver.winUrl}</div>
              </div>
            )}
            <p style={{ fontSize: 11, color: 'var(--tx-3)', marginTop: 10 }}>应用内更新由热更新组件负责；安装包只在需要大版本时通过浏览器下载。</p>
            <p style={{ fontSize: 11, color: 'var(--tx-3)', marginTop: 10 }}>
              所有下载按钮点击后都会跳转系统默认浏览器下载，不再在应用内下载或安装。若浏览器没有弹出，可点“复制下载地址”粘贴到浏览器打开。
            </p>
          </div>
        )}
        <div style={{ marginTop: 16, paddingTop: 12, borderTop: '1px dashed var(--bdr)', fontSize: 11.5, lineHeight: 1.85, color: 'var(--tx-3)' }}>
          <div style={{ color: 'var(--tx-1)', fontWeight: 700, marginBottom: 5 }}>技术支持 / 售后</div>
          <div>QQ群：<b style={{ color: 'var(--ac, #8c6414)' }}>586147774</b></div>
          <div>管理员 QQ：<b style={{ color: 'var(--ac, #8c6414)' }}>2629932694</b></div>
          <div>安装、积分到账、账号问题直接联系管理员。</div>
        </div>

        <div style={{ textAlign: 'right', marginTop: 14 }}>
          <button type="button" onClick={onClose}
            style={{ fontSize: 12.5, padding: '7px 16px', borderRadius: 999, cursor: 'pointer',
              border: '1px solid var(--bdr)', background: 'transparent', color: 'var(--tx-3)' }}>
            关闭
          </button>
        </div>
      </div>
    </>
  );
}
