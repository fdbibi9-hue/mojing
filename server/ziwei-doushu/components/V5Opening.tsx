'use client';

/**
 * MOON LEDGER 16 棱镜开屏。
 *
 * 这一版刻意放慢：约 2.6 秒完成聚光、折射与落字，再用 0.5 秒收场。
 * 开屏结束后才发出 OPENING_DONE 信号，更新检查与自动下载都排在它后面；
 * 点击任意处可提前跳过，跳过同样会发出信号。
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { markOpeningDone } from '@/lib/client/opening';

const SESSION_KEY = 'mojing-opening-v2-session';
const SEEN_KEY = 'mojing-opening-v2-seen';
const LAUNCH_KEY = 'mojing-launch-current';
const INTRO_MS = 2600;
const OUT_MS = 520;

export default function V5Opening() {
  const [show, setShow] = useState(false);
  const [out, setOut] = useState(false);
  const timers = useRef<number[]>([]);
  const finished = useRef(false);
  const launchRef = useRef('web');

  const clearTimers = useCallback(() => {
    timers.current.forEach((t) => window.clearTimeout(t));
    timers.current = [];
  }, []);

  const markSeen = useCallback(() => {
    try { sessionStorage.setItem(SESSION_KEY, '1'); } catch { /* ignore */ }
    try {
      localStorage.setItem(SEEN_KEY, JSON.stringify({ launch: launchRef.current, at: Date.now() }));
    } catch { /* ignore */ }
  }, []);

  const finish = useCallback((reason: 'played' | 'skipped' = 'skipped') => {
    if (finished.current) return;
    finished.current = true;
    clearTimers();
    markSeen();
    setOut(true);
    const t = window.setTimeout(() => {
      setShow(false);
      markOpeningDone(reason);
    }, OUT_MS);
    timers.current.push(t);
  }, [clearTimers, markSeen]);

  useEffect(() => {
    let current = 'web';
    try {
      const q = new URLSearchParams(location.search).get('launch');
      if (q) localStorage.setItem(LAUNCH_KEY, q);
      current = q || localStorage.getItem(LAUNCH_KEY) || 'web';
    } catch { /* ignore */ }
    launchRef.current = current;

    let seen = false;
    try { seen = sessionStorage.getItem(SESSION_KEY) === '1'; } catch { /* ignore */ }
    if (!seen) {
      try {
        const raw = localStorage.getItem(SEEN_KEY);
        const saved = raw ? JSON.parse(raw) as { launch?: string; at?: number } : null;
        seen = !!saved && saved.launch === current && Number(saved.at) > 0 && Date.now() - Number(saved.at) < 6 * 60 * 60 * 1000;
      } catch { /* ignore */ }
    }

    if (seen) {
      // 本会话或同一冷启动已经看过：不挡首屏，但仍然要放行更新检查。
      markOpeningDone('seen');
      return;
    }

    setShow(true);
    const t1 = window.setTimeout(() => setOut(true), INTRO_MS);
    const t2 = window.setTimeout(() => {
      markSeen();
      setShow(false);
      markOpeningDone('played');
    }, INTRO_MS + OUT_MS);
    timers.current.push(t1, t2);

    return clearTimers;
  }, [clearTimers, markSeen]);

  if (!show) return null;

  return (
    <div
      className={`moon-prism${out ? ' is-out' : ''}`}
      role="presentation"
      aria-hidden="true"
      onClick={() => finish('skipped')}
    >
      <span className="moon-prism__wash" />
      <span className="moon-prism__beam" />
      <span className="moon-prism__shard moon-prism__shard--a" />
      <span className="moon-prism__shard moon-prism__shard--b" />
      <span className="moon-prism__shard moon-prism__shard--c" />
      <span className="moon-prism__ring" />
      <span className="moon-prism__lens" />
      <span className="moon-prism__word">墨荆<small>MOON LEDGER 16 · V1.0.18</small></span>
      <span className="moon-prism__hint">点击任意处跳过</span>
    </div>
  );
}
