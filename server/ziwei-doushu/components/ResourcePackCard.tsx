'use client';

/** 离线资源包 + 应用内热更新：资源包走原生下载，页面与资料走 bundle 热更新。 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { checkHotUpdate, getHotState, subscribeHotState, type HotState } from '@/lib/client/hot-update';

type PackBridge = { installExtraPack?: () => void; retry?: () => void; getHotVersion?: () => string };
type PackState = 'checking' | 'missing' | 'downloading' | 'ready' | 'error';

const PHASE_LABEL: Record<HotState['phase'], string> = {
  idle: '待检查',
  checking: '检查中',
  downloading: '下载中',
  applying: '应用中',
  uptodate: '已是最新',
  error: '失败',
};

export default function ResourcePackCard() {
  const [state, setState] = useState<PackState>('checking');
  const [pct, setPct] = useState(0);
  const [message, setMessage] = useState('');
  const [hasBridge, setHasBridge] = useState(false);
  const [hotVersion, setHotVersion] = useState('');
  const [hot, setHot] = useState<HotState>(() => getHotState());
  const pollingRef = useRef<number | null>(null);

  const getBridge = () => (typeof window !== 'undefined'
    ? (window as unknown as { ShushuPack?: PackBridge }).ShushuPack
    : undefined);

  useEffect(() => {
    const bridge = getBridge();
    setHasBridge(!!bridge?.installExtraPack);
    try { setHotVersion(bridge?.getHotVersion?.() || ''); } catch { /* ignore */ }
  }, []);

  useEffect(() => subscribeHotState(setHot), []);

  const checkReady = useCallback(async () => {
    try {
      const r = await fetch('/music/shushu-local.mp3', { method: 'HEAD', cache: 'no-store' });
      if (r.ok) {
        setState('ready');
        setPct(100);
        setMessage('资源包已就绪：字体、知识库、音乐与本地资料可用');
        return true;
      }
    } catch { /* ignore */ }
    return false;
  }, []);

  useEffect(() => {
    if (!hasBridge) {
      setState('ready');
      setPct(100);
      setMessage('当前平台使用内置核心资源，页面与资料由热更新同步');
      return;
    }
    let cancelled = false;
    (async () => {
      if (await checkReady()) return;
      if (cancelled) return;
      setState('missing');
      setMessage('首次启动会在后台自动下载，不耽误进入应用');
    })();
    return () => { cancelled = true; };
  }, [hasBridge, checkReady]);

  useEffect(() => {
    const w = window as unknown as {
      __packProgress?: (p: number, t?: string) => void;
      __packError?: (m?: string) => void;
      __shushuPackReady?: () => void;
    };
    w.__packProgress = (p: number, t?: string) => {
      setState('downloading');
      setPct(Math.max(0, Math.min(100, Number(p) || 0)));
      if (t) setMessage(t);
    };
    w.__packError = (m?: string) => {
      setState('error');
      setMessage(m || '资源包下载失败，可重新下载');
    };
    w.__shushuPackReady = () => {
      setState('ready');
      setPct(100);
      setMessage('资源包已就绪，音乐与离线资料可用');
      try { setHotVersion(getBridge()?.getHotVersion?.() || ''); } catch { /* ignore */ }
    };
    return () => {
      delete w.__packProgress;
      delete w.__packError;
      delete w.__shushuPackReady;
    };
  }, []);

  useEffect(() => {
    if (!hasBridge || state === 'ready') return;
    pollingRef.current = window.setInterval(() => { void checkReady(); }, 3000);
    return () => {
      if (pollingRef.current) window.clearInterval(pollingRef.current);
      pollingRef.current = null;
    };
  }, [hasBridge, state, checkReady]);

  const start = () => {
    if (state === 'downloading') return;
    setState('downloading');
    setPct(0);
    setMessage('已转入后台下载，可以继续使用应用');
    try {
      getBridge()?.installExtraPack?.();
    } catch {
      setState('error');
      setMessage('无法启动下载，请重启应用再试');
    }
  };

  const labels: Record<PackState, string> = {
    checking: '检查中',
    missing: '待下载',
    downloading: '下载中',
    ready: '已就绪',
    error: '下载失败',
  };

  const hotMessage = hot.message || '检查页面、样式与资料更新';
  const hotPhaseLabel = PHASE_LABEL[hot.phase] || '待检查';

  return (
    <section className="moon-resource-card" aria-label="离线资源包与应用内更新">
      <div className="moon-resource-card__top">
        <div>
          <b>离线资源包</b>
          <span>{message || '字体、知识库、音乐与本地资料；安装包只带核心，下载后合并'}</span>
        </div>
        <span className={`moon-resource-badge${state === 'ready' ? ' is-ready' : ''}`}>{labels[state]}</span>
      </div>

      {state === 'downloading' && (
        <div className="moon-progress" aria-label={`资源包下载 ${pct}%`}>
          <i style={{ width: `${pct}%` }} />
        </div>
      )}

      {(state === 'missing' || state === 'error') && (
        <div className="moon-resource-actions" style={{ gridTemplateColumns: '1fr' }}>
          <button type="button" className="moon-resource-action is-primary" onClick={start}>
            <b>{state === 'error' ? '重新下载离线资源包' : '下载离线资源包'}</b>
            <span>约 26 MB · 后台下载，可继续使用应用</span>
          </button>
        </div>
      )}

      <div className="moon-hot" data-phase={hot.phase} aria-live="polite">
        <div className="moon-hot__row">
          <b>应用内热更新</b>
          <span className="moon-hot__phase">{hotPhaseLabel}{hot.phase === 'downloading' ? ` · ${hot.pct}%` : ''}</span>
        </div>
        <div className="moon-hot__msg">{hotMessage}</div>
        {(hot.phase === 'downloading' || hot.phase === 'applying') ? (
          <div className="moon-hot__bar" aria-hidden="true"><i style={{ width: `${hot.phase === 'applying' ? 100 : Math.max(4, hot.pct)}%` }} /></div>
        ) : null}
        {hotVersion ? <div className="moon-hot__msg">当前热更新版本：{hotVersion}</div> : null}
      </div>

      <div className="moon-resource-actions">
        <button type="button" className="moon-resource-action" onClick={() => { void checkHotUpdate(true); }}>
          <b>检查应用内更新</b>
          <span>页面、样式与资料 · 无需重装</span>
        </button>
        <button type="button" className="moon-resource-action" onClick={() => window.location.reload()}>
          <b>重载界面</b>
          <span>仅重新加载当前页面资源</span>
        </button>
      </div>
    </section>
  );
}
