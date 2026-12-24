'use client';
/**
 * PwaRegister — 注册 Service Worker（离线可用）。
 * 仅生产环境注册；失败静默（不影响正常使用）。
 */
import { useEffect } from 'react';

export default function PwaRegister() {
  useEffect(() => {
    if (typeof navigator === 'undefined' || !('serviceWorker' in navigator)) return;
    if ((window as unknown as { __ZW_OFFLINE__?: boolean }).__ZW_OFFLINE__) {
      // 离线壳没有 Next 服务端，RSC 请求必须由 SW 改写到同目录 .rsc，
      // 否则客户端路由会退化成整页刷新，正在播放的音乐会被重启。
      const onLoad = () => {
        navigator.serviceWorker.register('/rsc-sw.js').catch(() => { /* 静默 */ });
      };
      if (document.readyState === 'complete') onLoad();
      else window.addEventListener('load', onLoad);
      return () => window.removeEventListener('load', onLoad);
    }
    const onLoad = () => {
      navigator.serviceWorker.register('/sw.js').catch(() => { /* 静默 */ });
    };
    if (document.readyState === 'complete') onLoad();
    else window.addEventListener('load', onLoad);
    return () => window.removeEventListener('load', onLoad);
  }, []);
  return null;
}
