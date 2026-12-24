'use client';
/**
 * 网易云音乐悬浮播放器（全局挂载，所有页面常驻）。
 * - 固定在右下角；不再允许拖到左上角遮挡导航。
 * - 可收起为小圆标（不挡视野），点击圆标展开；audio 元素常驻在视图之外，
 *   收起/展开不会中断播放。
 * - 进入页面即自动播放《空山•野马》；被浏览器自动播放策略拦截时，
 *   退化为静音播放，并在用户首次点击/按键时自动解锁声音。
 * - 播放地址由 `/api/music/url` 换取，音频统一经 `/api/music/stream` 服务器代理，
 *   不再让安卓 MediaPlayer 直连网易 CDN；原生桥失败时也不会出现“显示在播但没声音”。
 * - 播放 URL 带短签名并会过期，onError 自动重新取址续播。
 */
import { memo, useCallback, useEffect, useRef, useState } from 'react';
import { useTheme } from './ThemeProvider';
import { motion, AnimatePresence } from 'framer-motion';
import { createPortal } from 'react-dom';
import { useAuth } from './AuthProvider';
import { formatPoints, getAccessToken, getCachedUser, saveUser } from '@/lib/client/auth';

type Hit = { id: number; name: string; artist: string; album: string; picUrl: string; duration: number };
type Play = { id: number; url: string; level: string; br: number; type: string; size: number };

function friendlyAudioError(e: unknown): string {
  const raw = e instanceof Error ? e.message : String(e);
  if (/no playable|无可播放地址/i.test(raw)) return '这首歌暂时没有可用音源，换一首试试。';
  if (/network|fetch|timeout|load/i.test(raw)) return '网络有点慢，稍后再试。';
  return '播放失败，换一首试试。';
}
type NativeAudioEvent = { type: 'playing' | 'paused' | 'time' | 'error'; position?: number; duration?: number; message?: string };
type NativeAudioBridge = {
  playAudio?: (url: string, loop: boolean) => void;
  pauseAudio?: () => void;
  resumeAudio?: () => void;
  stopAudio?: () => void;
  setAudioVolume?: (volume: number) => void;
  seekAudio?: (positionMs: number) => void;
  openAudio?: (url: string) => boolean;
  openExternal?: (url: string) => boolean;
};

const POS_KEY = 'zwPlayerPos4'; // 换 key：清掉旧的悬浮位置，统一固定在底部右侧
const COLLAPSE_KEY = 'zwPlayerCollapsed';
const RESUME_KEY = 'zwMusicResumeV2';
const RESUME_WINDOW_MS = 6 * 60 * 60 * 1000;
const DEFAULT_POS = { left: 12, top: 72 }; // 桌面左上角；手机在 effect 里改到底部左侧
// 本地曲库：随 APK/EXE 一起打包，不联网、不占在线点歌次数。
type LocalTrack = Hit & { url: string; size: number };
const LOCAL_TRACKS: LocalTrack[] = [
  {
    id: -1,
    name: '空山•野马',
    artist: '墨荆 · 默认曲目',
    album: '本地',
    picUrl: '',
    duration: 212903,
    url: '/music/shushu-local.mp3',
    size: 8519097,
  },
  {
    id: -2,
    name: 'Cherry Candy',
    artist: 'Lunak',
    album: 'Cherry Candy',
    picUrl: '',
    duration: 141034,
    url: '/music/cherry-candy.mp3',
    size: 5643538,
  },
];
const LOCAL_SONG = LOCAL_TRACKS[0];
const localTrack = (song: Hit | null): LocalTrack | null =>
  song && song.id < 0 ? (LOCAL_TRACKS.find((t) => t.id === song.id) || LOCAL_SONG) : null;

// 本地曲走完整 Blob：安卓 WebView 的 asset 响应不支持 Range 时，
// <audio> 的 seekable 会一直是 [0,0]，进度条看起来“拖不动”。Blob 可自由 seek。
const localBlobCache = new Map<string, string>();
async function localPlayableUrl(url: string): Promise<string> {
  if (!url.startsWith('/music/')) return url;
  const cached = localBlobCache.get(url);
  if (cached) return cached;
  const r = await fetch(url, { cache: 'force-cache' });
  if (!r.ok) throw new Error('local music not ready');
  const blob = await r.blob();
  const objectUrl = URL.createObjectURL(blob);
  localBlobCache.set(url, objectUrl);
  return objectUrl;
}

const fmtDur = (ms: number) => {
  const s = Math.max(0, Math.round(ms / 1000));
  return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
};

type ResumeSnapshot = { song: Hit | null; id: number; t: number; playing: boolean; at: number };
/** 同步读取上次曲目与进度；本地曲和在线曲都保存，刷新/重开后续播而不是从头重播。 */
function readResumeSnapshot(): ResumeSnapshot | null {
  try {
    const raw = localStorage.getItem(RESUME_KEY);
    if (!raw) return null;
    const s = JSON.parse(raw) as { song?: Hit | null; id?: number; t?: number; playing?: boolean; at?: number };
    if (!s || typeof s.t !== 'number' || typeof s.at !== 'number' || Date.now() - s.at > RESUME_WINDOW_MS) return null;
    const song = s.song && typeof s.song.id === 'number' && typeof s.song.name === 'string' ? s.song : null;
    const id = typeof s.id === 'number' ? s.id : (song?.id ?? -1);
    if (!song && id >= 0) return null;
    return { song, id, t: Math.max(0, s.t), playing: s.playing !== false, at: s.at };
  } catch { /* ignore */ }
  return null;
}

function MusicPlayer() {
  // 只读一次路径，不订阅路由变化：路由切换不再触发播放器重渲染。
  const { theme } = useTheme();
  const { openPanel } = useAuth();
  const dark = theme === 'dark';
  const [query, setQuery] = useState('');
  // 中文输入防误发：候选框开着（或选完字半秒内）时回车不触发搜索
  const composingRef = useRef(false);
  const composeEndAtRef = useRef(0);
  const [hits, setHits] = useState<Hit[]>([]);
  const [searching, setSearching] = useState(false);
  const [showList, setShowList] = useState(false);
  const [current, setCurrent] = useState<Hit | null>(LOCAL_SONG);
  const [play, setPlay] = useState<Play | null>({ id: LOCAL_SONG.id, url: LOCAL_SONG.url, level: 'local', br: 320, type: 'mp3', size: LOCAL_SONG.size });
  const [playing, setPlaying] = useState(false);
  const [elapsedMs, setElapsedMs] = useState(0);
  const [muted, setMuted] = useState(false);
  const [loading, setLoading] = useState(false);
  const [msg, setMsg] = useState('');
  const [pos, setPos] = useState<{ x: number; y: number } | null>(null);
  const [collapsed, setCollapsed] = useState(true);
  const [mounted, setMounted] = useState(false);
  const [progress, setProgress] = useState(0); // 0–100，播放进度条
  const seekBarRef = useRef<HTMLDivElement | null>(null);
  const scrubRef = useRef(false);
  const [showSearch, setShowSearch] = useState(false);
  const [buyTarget, setBuyTarget] = useState<Hit | null>(null);
  const [buyBusy, setBuyBusy] = useState(false);
  const [buyMsg, setBuyMsg] = useState('');
  const engineRef = useRef<'native' | 'html' | null>(null);
  const dragRef = useRef<{ dx: number; dy: number; startX: number; startY: number; moved: boolean; w: number; h: number; pointerId: number } | null>(null);
  const clickGuardRef = useRef(false);
  const posRef = useRef<{ x: number; y: number } | null>(null);
  const boxRef = useRef<HTMLDivElement | null>(null);
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const reqSeq = useRef(0);
  const retryRef = useRef(0);
  const bootResume = typeof window !== 'undefined' ? readResumeSnapshot() : null;
  const resumeAtRef = useRef(bootResume?.t || 0);
  const resumeIdRef = useRef(bootResume?.id ?? -1);
  const resumeSavedRef = useRef(0);
  const elapsedRef = useRef(0);
  const resumeOnForegroundRef = useRef(false);
  const pendingSeekRef = useRef(0);
  const isMobile = typeof navigator !== 'undefined' && /Android|iPhone|iPad|Mobile/i.test(navigator.userAgent);
  // 桌面客户端（Neutralino/WebView2）：常驻层毛玻璃同样吃 GPU，按手机档位处理
  const isShell = typeof document !== 'undefined' && document.documentElement.getAttribute('data-shell') === 'desktop';
  // 安卓壳内置 MediaPlayer 原生音频桥：绕开 WebView 音频管线，解决发闷/发糊；
  // 没有桥的浏览器和桌面端继续用 <audio> 兜底。
  const native = typeof window !== 'undefined'
    ? (window as unknown as { ShushuNative?: NativeAudioBridge }).ShushuNative
    : undefined;
  const hasNativeAudio = !!native?.playAudio;
  // 统一 320k mp3：走服务器代理时体积小、跨端稳定；避免整首 FLAC 经公网转发。
  const qLevel = 'exhigh';
  const currentSongRef = useRef<Hit | null>(null);
  const wantPlayRef = useRef(true);
  const unlockArmedRef = useRef(false);

  // 整页刷新兜底：正常客户端路由不会销毁播放器；若某些壳或外部链接仍触发
  // 整页加载，至少从上次位置续播，而不是从 0 重放。
  const saveResume = useCallback(() => {
    const song = currentSongRef.current;
    if (!song) return;
    const a = audioRef.current;
    const t = a && Number.isFinite(a.currentTime) && a.currentTime > 0
      ? a.currentTime * 1000
      : Math.max(0, elapsedRef.current);
    try {
      localStorage.setItem(RESUME_KEY, JSON.stringify({
        song,
        id: song.id,
        t,
        playing: wantPlayRef.current,
        at: Date.now(),
      }));
    } catch {
      /* ignore */
    }
  }, []);

  // 收起态固定停靠右下；展开面板允许在本次会话内拖动，刷新后回到默认位。
  useEffect(() => {
    try {
      localStorage.removeItem(POS_KEY);
      setCollapsed(true);
    } catch {
      /* ignore */
    }
  }, []);

  // 旧版本可能把圆标拖到表单中间；窗口变化 / 横竖屏切换后统一夹回可视区，
  // 避免悬浮层压住「出生日期」「立即起盘」等输入控件。
  useEffect(() => {
    const clamp = () => {
      const cur = posRef.current;
      if (!cur) return;
      const w = collapsed ? 40 : Math.min(420, Math.max(240, window.innerWidth - 24));
      const h = collapsed ? 40 : Math.min(560, Math.max(300, window.innerHeight - 90));
      const nx = Math.min(Math.max(8, cur.x), Math.max(8, window.innerWidth - w - 8));
      const ny = Math.min(Math.max(8, cur.y), Math.max(8, window.innerHeight - h - 8));
      if (nx !== cur.x || ny !== cur.y) {
        const next = { x: nx, y: ny };
        posRef.current = next;
        setPos(next);
      }
    };
    clamp();
    window.addEventListener('resize', clamp);
    window.addEventListener('orientationchange', clamp);
    return () => {
      window.removeEventListener('resize', clamp);
      window.removeEventListener('orientationchange', clamp);
    };
  }, [collapsed]);

  // 原生 MediaPlayer 的状态 / 进度回调；网页只在桥存在时注册。
  useEffect(() => {
    if (!hasNativeAudio) return;
    const w = window as unknown as { __ZW_NATIVE_AUDIO__?: (e: NativeAudioEvent) => void };
    w.__ZW_NATIVE_AUDIO__ = (e) => {
      if (!e || !e.type) return;
      if (e.type === 'playing') {
        setPlaying(true);
        setLoading(false);
        setMsg('');
        if (pendingSeekRef.current > 0) {
          const target = pendingSeekRef.current;
          pendingSeekRef.current = 0;
          window.setTimeout(() => native?.seekAudio?.(Math.round(target)), 60);
        }
      } else if (e.type === 'paused') {
        setPlaying(false);
        wantPlayRef.current = false;
      } else if (e.type === 'time') {
        const d = Number(e.duration) || 0;
        const p = Number(e.position) || 0;
        elapsedRef.current = Math.max(0, p);
        if (d > 0) {
          setCurrent((prev) => (prev && (!prev.duration || prev.duration <= 0) ? { ...prev, duration: d } : prev));
        }
        if (!scrubRef.current) {
          setElapsedMs(Math.max(0, p));
          if (d > 0) setProgress(Math.min(100, Math.max(0, (p / d) * 100)));
        }
      } else if (e.type === 'error') {
        setPlaying(false);
        setLoading(false);
        setMsg(friendlyAudioError(e));
      }
    };
    return () => {
      delete w.__ZW_NATIVE_AUDIO__;
      native?.stopAudio?.();
    };
  }, [hasNativeAudio, native]);

  // 首次点击/按键时解锁声音（浏览器拦截带声音自动播放时的兜底）
  const armUnmute = useCallback(() => {
    if (unlockArmedRef.current) return;
    unlockArmedRef.current = true;
    const unlock = () => {
      const a = audioRef.current;
      if (a && a.muted) {
        a.muted = false;
        setMuted(false);
        setMsg('');
      }
      window.removeEventListener('pointerdown', unlock);
      window.removeEventListener('keydown', unlock);
      window.removeEventListener('touchstart', unlock);
      unlockArmedRef.current = false;
    };
    window.addEventListener('pointerdown', unlock);
    window.addEventListener('keydown', unlock);
    window.addEventListener('touchstart', unlock);
  }, []);

  const loadUrl = useCallback(async (song: Hit, seq: number): Promise<string | null> => {
    const r = await fetch('/api/music/url?id=' + song.id + (qLevel ? '&level=' + qLevel : ''), { cache: 'no-store' });
    const d = await r.json();
    if (seq !== reqSeq.current) return null;
    if (!r.ok || !d.url) throw new Error(d.error || '无可播放地址');
    setPlay(d);
    if (native?.playAudio) {
      native?.setAudioVolume?.(1);
      native?.playAudio?.(d.url, true);
    } else {
      const a = audioRef.current;
      if (a) {
        a.src = d.url;
        a.loop = true;
        a.load();
      }
    }
    return d.url as string;
  }, []);

  const playSong = useCallback(
    async (song: Hit, auto = false, startAtMs = 0) => {
      const seq = ++reqSeq.current;
      const startAt = Math.max(0, Number(startAtMs) || 0);
      resumeAtRef.current = startAt;
      setLoading(true);
      setMsg('');
      retryRef.current = 0;
      wantPlayRef.current = true;
      engineRef.current = song.id < 0 || !native?.playAudio ? 'html' : 'native';
      const a = audioRef.current;
      if (a) {
        a.pause();
        a.src = '';
      }
      if (native?.playAudio) native?.stopAudio?.();
      setPlaying(false);
      setPlay(null);
      setProgress(0);
      setElapsedMs(0);
      setCurrent(song);
      currentSongRef.current = song;
      if (song.id < 0) {
        try {
          localStorage.setItem(RESUME_KEY, JSON.stringify({ id: song.id, t: 0, playing: true, at: Date.now() }));
        } catch { /* ignore */ }
      }
      // 本地曲库：直接用 <audio> 播 asset，不经过原生桥/服务器/在线额度。
      if (song.id < 0) {
        const track = localTrack(song) || LOCAL_SONG;
        engineRef.current = 'html';
        setPlay({ id: track.id, url: track.url, level: 'local', br: 320, type: 'mp3', size: track.size });
        if (a) {
          let src = track.url;
          try {
            src = await localPlayableUrl(track.url);
          } catch {
            /* 资源包未就绪时保留原地址，交给 onError 提示 */
          }
          if (seq !== reqSeq.current) return;
          a.src = src;
          a.loop = true;
          a.load();
          const applyResume = () => {
            if (startAt <= 0) return;
            if (a.readyState < 1 || !Number.isFinite(a.duration) || a.duration <= 0) return;
            try {
              a.currentTime = Math.max(0, Math.min(startAt / 1000, a.duration - 0.25));
              elapsedRef.current = startAt;
            } catch {
              /* ignore */
            }
          };
          if (startAt > 0) {
            // 元数据可用后再 seek；在 load()/play() 之前设置会被重置回 0。
            a.addEventListener('loadedmetadata', applyResume, { once: true });
            a.addEventListener('playing', applyResume, { once: true });
          }
          try {
            a.muted = false;
            setMuted(false);
            await a.play();
            window.setTimeout(applyResume, 160);
            setPlaying(true);
          } catch {
            a.muted = true;
            setMuted(true);
            try {
              await a.play();
              window.setTimeout(applyResume, 160);
              setPlaying(true);
            } catch {
              setPlaying(false);
              setMsg('点播放键开始');
            }
            armUnmute();
          }
        }
        setLoading(false);
        return;
      }
      try {
        const url = await loadUrl(song, seq);
        if (!url || seq !== reqSeq.current) return;
        if (native?.playAudio) {
          setMuted(false);
          setPlaying(true);
          pendingSeekRef.current = startAt;
          if (startAt > 0) window.setTimeout(() => native?.seekAudio?.(Math.round(startAt)), 220);
          return;
        }
        if (!a) return;
        a.volume = 1;
        const applyOnlineResume = () => {
          if (startAt <= 0) return;
          if (!Number.isFinite(a.duration) || a.duration <= 0) return;
          try {
            a.currentTime = Math.max(0, Math.min(startAt / 1000, a.duration - 0.25));
            elapsedRef.current = startAt;
          } catch { /* ignore */ }
        };
        if (startAt > 0) {
          a.addEventListener('loadedmetadata', applyOnlineResume, { once: true });
          a.addEventListener('playing', applyOnlineResume, { once: true });
          window.setTimeout(applyOnlineResume, 300);
        }
        if (auto) {
          // 直接带声音播放（不静音）；被浏览器策略拦截再退化为静音 + 首次交互解锁
          try {
            a.muted = false;
            await a.play();
            setPlaying(true);
            setMuted(false);
          } catch {
            a.muted = true;
            setMuted(true);
            try {
              await a.play();
              setPlaying(true);
            } catch {
              setPlaying(false);
            }
            armUnmute();
            setMsg('点击页面任意处开启声音');
          }
        } else {
          try {
            a.muted = false;
            setMuted(false);
            await a.play();
            setPlaying(true);
          } catch {
            setPlaying(false);
            setMsg('点播放键开始');
          }
        }
      } catch (e) {
        if (seq !== reqSeq.current) return;
        setMsg(friendlyAudioError(e));
      } finally {
        if (seq === reqSeq.current) setLoading(false);
      }
    },
    [loadUrl, armUnmute],
  );

  // 组件卸载时移除解锁监听
  useEffect(
    () => () => {
      unlockArmedRef.current = false;
    },
    [],
  );

  // 挂载到 body：避免任何页面容器的 transform / overflow / 路由切换把播放器裁掉或挤走。
  useEffect(() => { setMounted(true); }, []);

  useEffect(() => () => {
    dragCleanupRef.current?.();
    dragCleanupRef.current = null;
    dragRef.current = null;
    scrubRef.current = false;
  }, []);

  // 切后台/锁屏时暂停并记住进度；回到前台从原位置继续，绝不回到 0 重播。
  // 桌面端切换窗口不再监听 blur，避免只是换个窗口就被暂停。
  const pauseForBackground = useCallback(() => {
    const a = audioRef.current;
    const wasPlaying = wantPlayRef.current && (engineRef.current === 'native' || !a || !a.paused);
    saveResume();
    resumeOnForegroundRef.current = wasPlaying;
    if (a && !a.paused) a.pause();
    if (engineRef.current === 'native') native?.pauseAudio?.();
    setPlaying(false);
    if (wasPlaying) setMsg('已暂停 · 回到前台从原位置继续');
  }, [native, saveResume]);

  const resumeForForeground = useCallback(() => {
    if (!resumeOnForegroundRef.current) return;
    resumeOnForegroundRef.current = false;
    const a = audioRef.current;
    if (engineRef.current === 'native') {
      native?.resumeAudio?.();
      setPlaying(true);
      return;
    }
    if (a && a.src) {
      a.play().then(() => setPlaying(true)).catch(() => {
        setPlaying(false);
        setMsg('点播放键继续');
      });
    }
  }, [native]);

  useEffect(() => {
    const onVisibility = () => {
      if (document.visibilityState === 'hidden') pauseForBackground();
      else resumeForForeground();
    };
    const w = window as unknown as { __shushuPauseAudio?: () => void; __shushuResumeAudio?: () => void };
    w.__shushuPauseAudio = pauseForBackground;
    w.__shushuResumeAudio = resumeForForeground;
    const saveOnly = () => saveResume();
    window.addEventListener('pagehide', saveOnly);
    window.addEventListener('beforeunload', saveOnly);
    document.addEventListener('visibilitychange', onVisibility);
    return () => {
      if (w.__shushuPauseAudio === pauseForBackground) delete w.__shushuPauseAudio;
      if (w.__shushuResumeAudio === resumeForForeground) delete w.__shushuResumeAudio;
      window.removeEventListener('pagehide', saveOnly);
      window.removeEventListener('beforeunload', saveOnly);
      document.removeEventListener('visibilitychange', onVisibility);
    };
  }, [pauseForBackground, resumeForForeground, saveResume]);

  // 进入页面即播放随包本地曲库，不请求服务器；被浏览器自动播放策略拦截
  // 时由 playSong 退化为静音起播并挂首次交互解锁。
  useEffect(() => {
    if (!mounted) return;
    const snap = readResumeSnapshot();
    const resumeSong = snap?.song || LOCAL_TRACKS.find((t) => t.id === (snap?.id ?? resumeIdRef.current)) || LOCAL_SONG;
    resumeAtRef.current = snap?.t || 0;
    resumeIdRef.current = resumeSong.id;
    playSong(resumeSong, true, snap?.t || 0);
  }, [playSong, mounted]);

  const handleAudioError = useCallback(async () => {
    const song = currentSongRef.current;
    const a = audioRef.current;
    if (song && song.id < 0) {
      setPlaying(false);
      setMsg('本地音乐还在后台下载，稍后再点播放；不影响登录和其他功能。');
      return;
    }
    if (!song || !a || retryRef.current >= 2 || !wantPlayRef.current) return;
    retryRef.current += 1;
    const seq = reqSeq.current;
    try {
      await loadUrl(song, seq);
      if (seq === reqSeq.current && wantPlayRef.current) {
        await a.play();
        setPlaying(true);
      }
    } catch {
      /* 续播失败就停，避免死循环 */
    }
  }, [loadUrl]);

  const doSearch = async () => {
    const q = query.trim();
    if (!q) return;
    setSearching(true);
    setShowList(true);
    try {
      const r = await fetch('/api/music/search?q=' + encodeURIComponent(q), { cache: 'no-store' });
      const d = await r.json();
      if (r.status === 429) {
        setHits([]);
        setMsg(d.error || '今日在线点歌次数已用完，明天再来；本地曲库可继续播放。');
        return;
      }
      if (!r.ok) throw new Error(d.error || '搜索失败');
      setHits(d.songs || []);
    } catch (e) {
      setHits([]);
      setMsg(friendlyAudioError(e));
    } finally {
      setSearching(false);
    }
  };

  const openBuy = (song: Hit) => {
    setBuyMsg('');
    setBuyTarget(song);
  };

  const purchaseAndDownload = async () => {
    if (!buyTarget || buyBusy) return;
    const token = getAccessToken();
    if (!token) {
      setBuyMsg('请先登录账号，登录后即可用积分下载。');
      openPanel();
      return;
    }
    setBuyBusy(true);
    setBuyMsg('');
    const requestId = (() => {
      try {
        if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') return crypto.randomUUID();
      } catch { /* ignore */ }
      return `music-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
    })();
    try {
      const r = await fetch('/api/music/download', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-auth-token': token,
        },
        body: JSON.stringify({
          songId: buyTarget.id,
          songName: buyTarget.name,
          artist: buyTarget.artist,
          requestId,
        }),
      });
      const d = await r.json().catch(() => null) as {
        url?: string; filename?: string; balance?: number; message?: string; error?: string;
      } | null;
      if (!r.ok || !d?.url) {
        if (r.status === 401) openPanel();
        setBuyMsg(d?.message || (r.status === 429 ? '今天已经下载过一首了，明天再来。' : '下载失败，请稍后再试。'));
        return;
      }
      if (typeof d.balance === 'number') {
        const cached = getCachedUser();
        if (cached) {
          const updated = { ...cached, points: d.balance };
          saveUser(updated);
          try {
            window.dispatchEvent(new CustomEvent('zw:points-updated', { detail: { user: updated } }));
          } catch { /* ignore */ }
        }
      }
      const filename = d.filename || `${buyTarget.name}.mp3`;
      if (native?.openExternal) {
        const opened = native.openExternal(d.url);
        if (!opened) window.open(d.url, '_blank', 'noopener,noreferrer');
      } else {
        const a = document.createElement('a');
        a.href = d.url;
        a.download = filename;
        a.target = '_blank';
        a.rel = 'noopener noreferrer';
        document.body.appendChild(a);
        a.click();
        a.remove();
      }
      setBuyMsg('已开始下载，请到浏览器下载列表或系统“下载”目录查看。');
      window.setTimeout(() => {
        setBuyTarget(null);
        setBuyMsg('');
      }, 1600);
    } catch {
      setBuyMsg('网络不可用，下载失败，请稍后再试。');
    } finally {
      setBuyBusy(false);
    }
  };

  const toggleMute = () => {
    const next = !muted;
    // 本地默认曲目走 <audio>，在线歌曲才走原生 MediaPlayer。
    if (engineRef.current === 'native' && native?.playAudio) {
      native?.setAudioVolume?.(next ? 0 : 1);
      setMuted(next);
      return;
    }
    const a = audioRef.current;
    if (!a) return;
    a.muted = next;
    setMuted(next);
    if (!next && a.paused && play) {
      wantPlayRef.current = true;
      a.play().then(() => setPlaying(true)).catch(() => setPlaying(false));
    }
  };

  const toggle = () => {
    if (!play) return;
    // 关键：本地曲目在 APK 里由 <audio> 播放，不能误调原生桥暂停。
    if (engineRef.current === 'native' && native?.playAudio) {
      if (playing) {
        wantPlayRef.current = false;
        native.pauseAudio?.();
        setPlaying(false);
      } else {
        wantPlayRef.current = true;
        native.resumeAudio?.();
        setPlaying(true);
      }
      return;
    }
    const a = audioRef.current;
    if (!a) return;
    if (a.paused) {
      wantPlayRef.current = true;
      a.muted = false;
      setMuted(false);
      a.play().then(() => setPlaying(true)).catch(() => {
        wantPlayRef.current = false;
        setPlaying(false);
        setMsg('点播放键开始');
      });
    } else {
      wantPlayRef.current = false;
      a.pause();
      setPlaying(false);
    }
  };

  // ── 拖动：整条顶栏（或收起态胶囊）都能拖 ──
  // 关键点：Android WebView 里 element 上的 pointermove 会在手指移出元素后
  // 被浏览器取消；统一挂到 window 捕获阶段，并用 touch-action:none 禁止原生滚动。
  const dragCleanupRef = useRef<null | (() => void)>(null);

  const finishDrag = (commit: boolean) => {
    const d = dragRef.current;
    dragRef.current = null;
    dragCleanupRef.current?.();
    dragCleanupRef.current = null;
    if (!d) return;

    if (commit && !d.moved && collapsed) {
      setCollapsed(false);
      // 就在胶囊原位展开；夹取逻辑会按展开后的宽高把它推回屏内。
      try {
        localStorage.setItem(COLLAPSE_KEY, '0');
      } catch {
        /* ignore */
      }
    }
    if (commit && posRef.current) {
      try {
        localStorage.setItem(POS_KEY, JSON.stringify(posRef.current));
      } catch {
        /* ignore */
      }
    }
  };

  const beginDrag = (
    e: React.PointerEvent,
    rect: DOMRect,
    options: { allowButtons?: boolean; collapseOnTap?: boolean } = {},
  ) => {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    const target = e.target as HTMLElement;
    if (!options.allowButtons && target.closest('input, button, a, textarea, [role="slider"], [data-no-drag]')) return;

    // 上一次拖动若被系统打断，先清理旧监听，避免叠加重影。
    dragCleanupRef.current?.();
    dragRef.current = {
      dx: e.clientX - rect.left,
      dy: e.clientY - rect.top,
      startX: e.clientX,
      startY: e.clientY,
      moved: false,
      w: rect.width,
      h: rect.height,
      pointerId: e.pointerId,
    };
    clickGuardRef.current = false;

    const move = (ev: PointerEvent) => {
      const d = dragRef.current;
      if (!d || ev.pointerId !== d.pointerId) return;
      if (Math.abs(ev.clientX - d.startX) + Math.abs(ev.clientY - d.startY) > 4) {
        d.moved = true;
        clickGuardRef.current = true;
      }
      const w = d.w || boxRef.current?.offsetWidth || 340;
      const h = d.h || boxRef.current?.offsetHeight || 60;
      const x = Math.min(Math.max(0, ev.clientX - d.dx), Math.max(0, window.innerWidth - w));
      const y = Math.min(Math.max(0, ev.clientY - d.dy), Math.max(0, window.innerHeight - h));
      setPos({ x, y });
      posRef.current = { x, y };
      if (ev.cancelable) ev.preventDefault();
    };

    const up = (ev: PointerEvent) => {
      const d = dragRef.current;
      if (!d || ev.pointerId !== d.pointerId) return;
      finishDrag(true);
    };

    const cancel = (ev: PointerEvent) => {
      const d = dragRef.current;
      if (!d || ev.pointerId !== d.pointerId) return;
      finishDrag(false);
    };

    const cleanup = () => {
      window.removeEventListener('pointermove', move, true);
      window.removeEventListener('pointerup', up, true);
      window.removeEventListener('pointercancel', cancel, true);
    };
    dragCleanupRef.current = cleanup;
    window.addEventListener('pointermove', move, { capture: true, passive: false });
    window.addEventListener('pointerup', up, true);
    window.addEventListener('pointercancel', cancel, true);

    // 指针捕获是加分项，不是必要条件；window 监听保证 WebView 里也能跟手。
    try { (e.currentTarget as HTMLElement).setPointerCapture?.(e.pointerId); } catch { /* ignore */ }
  };

  const onPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!boxRef.current) return;
    beginDrag(e, boxRef.current.getBoundingClientRect());
  };

  // 收起态整颗胶囊都能拖：button 自身也要允许开始拖动。
  const onCollapsedPointerDown = (e: React.PointerEvent<HTMLButtonElement>) => {
    beginDrag(e, e.currentTarget.getBoundingClientRect(), { allowButtons: true });
  };

  const toggleCollapse = () => {
    const next = !collapsed;
    setCollapsed(next);
    try {
      localStorage.setItem(COLLAPSE_KEY, next ? '1' : '0');
    } catch {
      /* ignore */
    }
  };

  const accent = dark ? '#C8A96A' : '#72551F';
  // 液态玻璃底：不再用整块不透明深蓝；低端机由 CSS 的 data-perf 规则强制退回实底。
  const panelBg = dark
    ? 'linear-gradient(145deg, rgba(13,35,73,.94), rgba(13,35,73,.86) 58%, rgba(151,125,191,.26))'
    : 'linear-gradient(145deg, rgba(255,252,244,.95), rgba(248,241,226,.90) 58%, rgba(255,252,244,.95))';
  const border = dark ? 'rgba(189,205,220,0.28)' : 'rgba(114,85,31,0.30)';
  const text = dark ? 'rgba(242,247,250,0.96)' : 'rgba(13,35,73,0.92)';
  const mutedColor = dark ? 'rgba(189,205,220,0.64)' : 'rgba(13,35,73,0.62)';

  // 定位样式：拖过就用记忆坐标；没拖过固定在右下安全区。
  const posStyle: React.CSSProperties = pos
    ? { left: pos.x, top: pos.y, right: 'auto', bottom: 'auto', zIndex: 2147483000, isolation: 'isolate' }
    : { right: 14, bottom: 'calc(var(--shushu-nav-offset, 14px) + env(safe-area-inset-bottom))', zIndex: 2147483000, isolation: 'isolate' };
  const collapsedPosStyle: React.CSSProperties = pos && typeof window !== 'undefined'
    ? {
        left: Math.max(8, Math.min(pos.x, window.innerWidth - 152)),
        top: Math.max(8, Math.min(pos.y, window.innerHeight - 52)),
        right: 'auto',
        bottom: 'auto',
        zIndex: 2147483000,
        isolation: 'isolate',
      }
    : {
        right: 14,
        bottom: 'calc(var(--shushu-nav-offset, 14px) + env(safe-area-inset-bottom))',
        zIndex: 2147483000,
        isolation: 'isolate',
      };

  // 进度条拖动：本地 <audio> 原生 seek；在线曲走安卓 MediaPlayer 的 seekAudio 桥。
  const seekToRatio = useCallback((ratio: number) => {
    if (!current) return;
    let durMs = Number(current.duration) || 0;
    const a = audioRef.current;
    if ((!durMs || durMs <= 0) && a && Number.isFinite(a.duration)) durMs = a.duration * 1000;
    if (!Number.isFinite(durMs) || durMs <= 0) return;
    const target = Math.min(Math.max(0, durMs - 250), Math.max(0, ratio * durMs));
    elapsedRef.current = target;
    setElapsedMs(target);
    setProgress(Math.min(100, Math.max(0, (target / durMs) * 100)));
    if (engineRef.current === 'native') {
      native?.seekAudio?.(Math.round(target));
    } else if (a && Number.isFinite(a.duration) && a.duration > 0) {
      try { a.currentTime = Math.min(target / 1000, a.duration - 0.25); } catch { /* ignore */ }
    }
  }, [current, native]);

  const seekFromClientX = (clientX: number) => {
    const el = seekBarRef.current;
    if (!el) return;
    const r = el.getBoundingClientRect();
    if (r.width <= 0) return;
    seekToRatio((clientX - r.left) / r.width);
  };

  const onSeekDown = (e: React.PointerEvent<HTMLDivElement>) => {
    e.preventDefault();
    e.stopPropagation();
    scrubRef.current = true;
    const pointerId = e.pointerId;
    try { e.currentTarget.setPointerCapture?.(pointerId); } catch { /* ignore */ }
    seekFromClientX(e.clientX);

    // Android WebView 有时不把 pointermove 派发给 React 元素；window 捕获兜底，
    // 同时 stopPropagation 已阻止父级拖动，避免“拖进度变成拖面板”。
    const move = (ev: PointerEvent) => {
      if (!scrubRef.current || ev.pointerId !== pointerId) return;
      if (ev.cancelable) ev.preventDefault();
      seekFromClientX(ev.clientX);
    };
    const end = (ev: PointerEvent) => {
      if (ev.pointerId !== pointerId) return;
      scrubRef.current = false;
      window.removeEventListener('pointermove', move, true);
      window.removeEventListener('pointerup', end, true);
      window.removeEventListener('pointercancel', end, true);
      saveResume();
    };
    window.addEventListener('pointermove', move, { capture: true, passive: false });
    window.addEventListener('pointerup', end, true);
    window.addEventListener('pointercancel', end, true);
  };

  const onSeekMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!scrubRef.current) return;
    e.preventDefault();
    e.stopPropagation();
    seekFromClientX(e.clientX);
  };

  const onSeekEnd = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!scrubRef.current) return;
    e.stopPropagation();
    scrubRef.current = false;
    try { e.currentTarget.releasePointerCapture?.(e.pointerId); } catch { /* ignore */ }
    saveResume();
  };

  // audio 常驻元素：放在收起/展开两个视图分支之外，切换视图不重建、播放不中断
  const audioEl = (
    <audio
      ref={audioRef}
      preload="none"
      onLoadedMetadata={(e) => {
        const d = e.currentTarget.duration;
        if (Number.isFinite(d) && d > 0) {
          setCurrent((prev) => (prev && (!prev.duration || prev.duration <= 0) ? { ...prev, duration: d * 1000 } : prev));
        }
      }}
      onPlay={() => {
        setPlaying(true);
        setMsg('');
      }}
      onPause={() => setPlaying(false)}
      onTimeUpdate={(e) => {
        const a = e.currentTarget;
        elapsedRef.current = Math.max(0, a.currentTime * 1000);
        if (!scrubRef.current) {
          setElapsedMs(Math.max(0, a.currentTime * 1000));
          if (Number.isFinite(a.duration) && a.duration > 0) {
            setProgress(Math.min(100, Math.max(0, (a.currentTime / a.duration) * 100)));
          }
        }
        const now = Date.now();
        if (now - resumeSavedRef.current > 1000) {
          resumeSavedRef.current = now;
          saveResume();
        }
      }}
      onError={handleAudioError}
    />
  );

  if (!mounted) return null;

  // 音频元素独立成一个永久 portal，收起/展开、路由切换都不重建。
  const audioPortal = createPortal(audioEl, document.body);

  // ── 收起态：只留一个可拖动的小圆标 ──
  if (collapsed) {
    return (
      <>
        {audioPortal}
        {createPortal(
          <>
        <button
          type="button"
          onPointerDown={onCollapsedPointerDown}
          onClick={() => {
            if (clickGuardRef.current) { clickGuardRef.current = false; return; }
            setCollapsed(false);
            try { localStorage.setItem(COLLAPSE_KEY, '0'); } catch { /* ignore */ }
          }}
          title={playing ? (muted ? '音乐播放中（已静音）· 点击展开，按住可拖动' : '音乐播放中 · 点击展开，按住可拖动') : '音乐播放器 · 点击展开，按住可拖动'}
          aria-label={playing ? (muted ? '音乐播放中，已静音，点击展开' : '音乐播放中，点击展开') : '打开音乐播放器'}
          className="fixed flex items-center justify-center rounded-full select-none"
          style={{
            ...collapsedPosStyle,
            minWidth: 44,
            width: 44,
            height: 44,
            padding: 0,
            gap: 0,
            background: panelBg, transition: 'background 0.35s ease, border-color 0.35s ease, color 0.35s ease',
            border: '1px solid ' + border,
            backdropFilter: 'blur(14px) saturate(1.28)',
            cursor: 'pointer',
            touchAction: 'none',
            userSelect: 'none',
            WebkitUserSelect: 'none',
            WebkitTouchCallout: 'none',
            boxShadow: '0 8px 24px rgba(0,0,0,0.28)',
          }}
        >
          <span style={{ color: accent, fontSize: 17, lineHeight: 1 }}>{playing ? '♫' : '♪'}</span>
          <span style={{ display: 'none', flexDirection: 'column', alignItems: 'flex-start', gap: 1 }}>
            <span style={{ fontSize: 11.5, fontWeight: 700, letterSpacing: '.08em', color: text, lineHeight: 1.1 }}>
              {playing ? (muted ? '已静音' : '播放中') : '音乐'}
            </span>
            <span style={{ fontSize: 8, letterSpacing: '.14em', color: mutedColor, lineHeight: 1.1 }}>
              {playing ? '按住可拖 · 点击展开' : '按住可拖 · 本地双曲'}
            </span>
          </span>
          <span aria-hidden style={{ position: 'absolute', right: 4, bottom: 4, width: 6, height: 6, borderRadius: '50%', background: playing ? accent : mutedColor, boxShadow: playing ? `0 0 0 3px ${dark ? 'rgba(212,168,67,.13)' : 'rgba(140,100,20,.1)'}` : 'none' }} />
        </button>
          </>,
          document.body,
        )}
      </>
    );
  }

  return (
    <>
      {audioPortal}
      {createPortal(
        <>
      <div ref={boxRef} className="fixed w-[min(94vw,420px)]" style={posStyle}>
        <div
          className="music-player-panel relative rounded-[22px] p-3.5 shadow-xl"
          style={{ background: panelBg, transition: 'background 0.35s ease, border-color 0.35s ease, color 0.35s ease', border: '1px solid ' + border, backdropFilter: 'blur(18px) saturate(1.3)', maxHeight: 'min(560px, calc(100dvh - 24px))', overflow: 'hidden', display: 'flex', flexDirection: 'column' }}
        >
          {/* 顶栏：明确写出这是音乐播放器，可拖动 */}
          <div className="flex items-center gap-2.5" onPointerDown={onPointerDown} style={{ touchAction: 'none', cursor: 'grab', userSelect: 'none', WebkitUserSelect: 'none' }}>
            <span
              className="flex-shrink-0 flex items-center justify-center rounded-full select-none"
              title="拖动可移动位置"
              style={{ width: 34, height: 34, border: '1px solid ' + border, color: accent, fontSize: 18, background: dark ? 'rgba(212,168,67,.06)' : 'rgba(140,100,20,.05)' }}
            >
              {playing ? '♫' : '♪'}
            </span>
            <div className="min-w-0 flex-1">
              <div style={{ fontSize: 14.5, fontWeight: 750, letterSpacing: '.08em', color: text }}>音乐播放器</div>
              <div style={{ fontSize: 10.5, color: mutedColor, marginTop: 1 }}>
                {current && current.id < 0 ? '本地曲库 · 免费播放' : '在线搜歌 · 每天 1 首'}
              </div>
            </div>
            <button
              type="button"
              onClick={toggleCollapse}
              className="flex-shrink-0 rounded-full flex items-center justify-center gap-1"
              style={{ height: 30, padding: '0 9px 0 10px', border: '1px solid ' + border, color: mutedColor, lineHeight: 1, background: dark ? 'rgba(255,255,255,.035)' : 'rgba(255,255,255,.42)', fontSize: 10.5, letterSpacing: '.06em' }}
              title="收起音乐播放器"
              aria-label="收起音乐播放器"
            >
              <span>收起</span>
              <span aria-hidden style={{ fontSize: 13, lineHeight: 1, transform: 'translateY(-1px)' }}>⌄</span>
            </button>
          </div>

          <div style={{ minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain', paddingRight: 2 }}>
          {/* 在线搜歌默认收起，避免一打开卡片就被输入框和按钮挤满 */}
          <button
            type="button"
            onClick={() => setShowSearch((v) => { const next = !v; if (!next) setShowList(false); return next; })}
            className="w-full rounded-xl mt-3 flex items-center justify-between px-3 text-[11.5px]"
            style={{ height: 34, border: '1px dashed ' + border, color: mutedColor, background: 'transparent' }}
            aria-expanded={showSearch}
          >
            <span>在线搜歌 <span style={{ color: accent }}>· 每天 1 首</span></span>
            <span style={{ color: accent }}>{showSearch ? '收起' : '展开'}</span>
          </button>

          {showSearch && (
            <div className="flex items-center gap-2 mt-2">
              <input
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                onCompositionStart={() => { composingRef.current = true; }}
                onCompositionEnd={() => { composingRef.current = false; composeEndAtRef.current = Date.now(); }}
                onKeyDown={(e) => {
                  if (e.key !== 'Enter') return;
                  const composing = composingRef.current || (e.nativeEvent as KeyboardEvent & { isComposing?: boolean }).isComposing;
                  if (composing || Date.now() - composeEndAtRef.current < 500) return;
                  doSearch();
                }}
                placeholder="歌名 / 歌手；本地曲库不限"
                className="flex-1 min-w-0 rounded-xl px-3 outline-none text-[12.5px]"
                style={{ height: 40, color: text, border: '1px solid ' + border, background: dark ? 'rgba(255,255,255,.035)' : 'rgba(255,255,255,.45)' }}
              />
              <button
                type="button"
                onClick={doSearch}
                disabled={searching}
                className="flex-shrink-0 rounded-xl px-4 text-[12px] font-semibold disabled:opacity-50"
                style={{ height: 40, border: '1px solid ' + border, color: accent, background: 'transparent' }}
              >
                {searching ? '搜索中…' : '搜索'}
              </button>
            </div>
          )}

          {/* 当前歌曲：歌名、歌手、状态一眼能看懂 */}
          {current ? (
            <div className="mt-3 rounded-xl p-2.5" style={{ border: '1px solid ' + border, background: dark ? 'rgba(255,255,255,.025)' : 'rgba(255,255,255,.4)' }}>
              <div className="flex items-start gap-2.5">
                <div className="flex-shrink-0 flex items-center justify-center rounded-full" style={{ width: 38, height: 38, border: '1px solid ' + border, background: dark ? 'rgba(212,168,67,.08)' : 'rgba(140,100,20,.06)', color: accent, fontSize: 18 }} aria-hidden>
                  ♪
                </div>
                <div className="min-w-0 flex-1">
                  <div className="truncate" style={{ fontSize: 14, fontWeight: 650, color: text }}>{current.name}</div>
                  <div className="truncate" style={{ fontSize: 11, color: mutedColor, marginTop: 2 }}>{current.artist}</div>
                </div>
                <span className="flex-shrink-0 rounded-full px-2 py-0.5" style={{ fontSize: 9.5, color: playing ? accent : mutedColor, border: '1px solid ' + border, background: playing ? (dark ? 'rgba(212,168,67,.08)' : 'rgba(140,100,20,.06)') : 'transparent' }}>
                  {loading ? '加载中' : playing ? '正在播放' : '已暂停'}
                </span>
              </div>
              <div
                ref={seekBarRef}
                role="slider"
                aria-label="播放进度，可拖动"
                aria-valuemin={0}
                aria-valuemax={Math.round((current.duration || 0) / 1000)}
                aria-valuenow={Math.round(elapsedMs / 1000)}
                tabIndex={0}
                onPointerDown={onSeekDown}
                onPointerMove={onSeekMove}
                onPointerUp={onSeekEnd}
                onPointerCancel={onSeekEnd}
                className="relative"
                style={{ height: 18, marginTop: 6, display: 'flex', alignItems: 'center', cursor: 'pointer', touchAction: 'none' }}
              >
                <div style={{ height: 4, width: '100%', borderRadius: 999, background: border, overflow: 'hidden' }}>
                  <div style={{ width: `${progress}%`, height: '100%', background: accent, transition: scrubRef.current ? 'none' : 'width 0.2s linear' }} />
                </div>
                <span aria-hidden style={{ position: 'absolute', left: `${progress}%`, top: '50%', width: 10, height: 10, borderRadius: '50%', background: accent, transform: 'translate(-50%,-50%)', boxShadow: `0 0 0 4px ${dark ? 'rgba(212,168,67,.14)' : 'rgba(140,100,20,.12)'}`, pointerEvents: 'none' }} />
              </div>
              <div className="flex justify-between" style={{ fontSize: 9.5, color: mutedColor, marginTop: 5 }}>
                <span>{fmtDur(elapsedMs)}</span>
                <span>{play ? (current && current.id < 0 ? '本地 · 离线' : '标准音质') : ''} · {fmtDur(current?.duration || 0)}</span>
              </div>
              {current && current.id > 0 && (
                <button
                  type="button"
                  onClick={() => openBuy(current)}
                  className="w-full rounded-lg mt-2 text-[10.5px] font-semibold"
                  style={{ height: 30, border: '1px solid ' + border, color: accent, background: 'transparent' }}
                >
                  100 积分 · 下载到本地（每天限 1 首）
                </button>
              )}
            </div>
          ) : (
            <div className="mt-3 rounded-xl px-3 py-2.5" style={{ border: '1px dashed ' + border, fontSize: 11.5, lineHeight: 1.7, color: mutedColor }}>
              搜到歌后，点一下歌曲就会自动播放；不想在线搜歌时，随包默认曲目也可以直接播放。
            </div>
          )}


          {/* 本地曲库：两首随包曲目，直接可见，避免“怎么只有一首”的误解 */}
          <div className="mt-2 rounded-xl p-2.5" style={{ border: '1px solid ' + border, background: dark ? 'rgba(255,255,255,.02)' : 'rgba(255,255,255,.28)' }}>
            <div className="flex items-center justify-between" style={{ marginBottom: 4 }}>
              <span style={{ fontSize: 10.5, letterSpacing: '.12em', color: mutedColor }}>本地曲库</span>
              <span style={{ fontSize: 9.5, color: accent }}>{LOCAL_TRACKS.length} 首 · 免费</span>
            </div>
            {LOCAL_TRACKS.map((track) => {
              const active = current?.id === track.id;
              return (
                <button
                  key={track.id}
                  type="button"
                  onClick={() => playSong(track)}
                  className="w-full flex items-center gap-2 py-1.5 text-left"
                  style={{ borderTop: '1px solid ' + border }}
                >
                  <span style={{ color: active ? accent : mutedColor, fontSize: 12 }}>{active && playing ? '♫' : '♪'}</span>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate" style={{ color: active ? accent : text, fontSize: 12, fontWeight: active ? 700 : 500 }}>{track.name}</span>
                    <span className="block truncate" style={{ color: mutedColor, fontSize: 9.5 }}>{track.artist}</span>
                  </span>
                  <span style={{ color: active ? accent : mutedColor, fontSize: 9.5 }}>{active ? (playing ? '播放中' : '已选中') : '播放'}</span>
                </button>
              );
            })}
          </div>

          {!loading && msg && (
            <div style={{ fontSize: 10, lineHeight: 1.6, color: accent, marginTop: 7 }}>{msg}</div>
          )}

          {showList && (
            <div
              className="mt-2 rounded-xl overflow-y-auto shadow-xl"
              style={{ maxHeight: 170, border: '1px solid ' + border, background: panelBg, backdropFilter: isMobile ? undefined : 'blur(10px)' }}
            >
              {searching && <div className="px-2.5 py-2 text-[11px] flex items-center gap-1.5" style={{ color: mutedColor }}><span className="spin-ring" style={{ width: 11, height: 11 }} />搜索中…</div>}
              {!searching && hits.length === 0 && (
                <div className="px-2.5 py-2 text-[11px]" style={{ color: mutedColor }}>没有找到相关歌曲</div>
              )}
              {!searching &&
                hits.map((s) => (
                  <div
                    key={s.id}
                    className="flex items-center gap-1 px-2 py-1.5"
                    style={{
                      borderBottom: '1px solid ' + border,
                      background:
                        current?.id === s.id ? (dark ? 'rgba(212,168,67,0.1)' : 'rgba(140,100,20,0.08)') : 'transparent',
                    }}
                  >
                    <button
                      type="button"
                      onClick={() => {
                        // 切换歌曲时保留列表：用户要连续换歌时界面不能被“选一首就关”打断；
                        // 列表底部有独立「收起」，想回到大播放卡时再手动关。
                        playSong(s);
                      }}
                      className="min-w-0 flex-1 text-left transition-colors hover:opacity-80"
                    >
                      <span className="text-[11.5px] truncate block" style={{ color: text }}>
                        {s.name} <span style={{ color: mutedColor }}>— {s.artist}</span>
                      </span>
                      <span className="text-[9px] block" style={{ color: mutedColor }}>{fmtDur(s.duration)}</span>
                    </button>
                    <button
                      type="button"
                      onClick={() => openBuy(s)}
                      className="flex-shrink-0 rounded-lg px-2 text-[9.5px] font-semibold"
                      style={{ height: 28, border: '1px solid ' + border, color: accent, background: 'transparent' }}
                      title="100 积分下载到本地，每天限 1 首"
                    >
                      100 分下载
                    </button>
                  </div>
                ))}
              {hits.length > 0 && !searching && (
                <button
                  type="button"
                  onClick={() => {
                    setShowList(false);
                    setHits([]);
                  }}
                  className="w-full px-2.5 py-1 text-[10px] text-right"
                  style={{ color: accent }}
                >
                  收起
                </button>
              )}
            </div>
          )}
          </div>

          {/* 播放控制固定在卡片底部，搜索列表再长也不会把按钮顶出屏幕 */}
          <div className="flex items-center gap-2 mt-3">
            <button
              type="button"
              onClick={toggle}
              disabled={!play}
              className="flex-1 rounded-xl flex items-center justify-center gap-1.5 text-[12.5px] font-semibold disabled:opacity-40"
              style={{ height: 44, background: accent, color: dark ? '#121c3a' : '#fff', border: 'none' }}
              title={playing ? '暂停' : '播放'}
              aria-label={playing ? '暂停' : '播放'}
            >
              <span style={{ position: 'relative', display: 'inline-flex', width: '12px', height: '12px', alignItems: 'center', justifyContent: 'center' }}>
                <AnimatePresence mode="wait" initial={false}>
                  <motion.span key={playing ? 'pause' : 'play'}
                    initial={{ scale: 0.4, opacity: 0, rotate: playing ? -12 : 12 }}
                    animate={{ scale: 1, opacity: 1, rotate: 0 }}
                    exit={{ scale: 0.4, opacity: 0 }}
                    transition={{ duration: 0.18 }}
                    style={{ position: 'absolute', lineHeight: 1, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: '100%', height: '100%' }}
                  >
                    {playing ? '❚❚' : '▶'}
                  </motion.span>
                </AnimatePresence>
              </span>
              {playing ? '暂停' : '播放'}
            </button>
            <button
              type="button"
              onClick={toggleMute}
              className="flex-shrink-0 rounded-xl px-3 text-[11.5px]"
              style={{ height: 44, border: '1px solid ' + border, color: muted ? accent : mutedColor, background: 'transparent' }}
              title={muted ? '开启声音' : '静音'}
              aria-label={muted ? '开启声音' : '静音'}
            >
              {muted ? '开声' : '静音'}
            </button>
          </div>

        </div>
      </div>

      {buyTarget && typeof document !== 'undefined' && createPortal(
        <div
          role="dialog"
          aria-modal="true"
          aria-label="音乐下载确认"
          onClick={() => { if (!buyBusy) setBuyTarget(null); }}
          style={{
            position: 'fixed', inset: 0, zIndex: 2147483100,
            background: 'rgba(4,8,18,.64)', backdropFilter: 'blur(12px)',
            display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 18,
          }}
        >
          <div
            onClick={(e) => e.stopPropagation()}
            style={{
              width: 'min(92vw, 380px)', borderRadius: 24, padding: 18,
              background: panelBg, border: '1px solid ' + border,
              boxShadow: '0 28px 90px rgba(0,0,0,.5)',
            }}
          >
            <div style={{ fontSize: 10, letterSpacing: '.2em', color: accent }}>音乐下载 · 100 积分</div>
            <div style={{ marginTop: 8, fontSize: 20, fontWeight: 800, letterSpacing: '.02em', color: text }}>
              {buyTarget.name}
            </div>
            <div style={{ marginTop: 3, fontSize: 11.5, color: mutedColor }}>{buyTarget.artist}</div>

            <div style={{ marginTop: 14, borderRadius: 14, border: '1px solid ' + border, padding: 12, background: dark ? 'rgba(255,255,255,.025)' : 'rgba(255,255,255,.35)' }}>
              <div className="flex items-center justify-between">
                <span style={{ fontSize: 12, color: text }}>本次消耗</span>
                <span style={{ fontSize: 18, fontWeight: 800, color: accent }}>100 <span style={{ fontSize: 10, fontWeight: 500 }}>积分</span></span>
              </div>
              <div style={{ marginTop: 8, fontSize: 10, lineHeight: 1.7, color: mutedColor }}>
                每天最多下载 1 首；下载后保存到系统“下载”目录，可直接离线播放。
              </div>
            </div>

            <div className="flex items-center justify-between" style={{ marginTop: 11, fontSize: 10.5, color: mutedColor }}>
              <span>当前积分</span>
              <span style={{ color: text, fontWeight: 700 }}>{formatPoints(getCachedUser()?.points ?? 0)}</span>
            </div>

            {buyMsg && (
              <div style={{ marginTop: 10, fontSize: 10.5, lineHeight: 1.6, color: accent }}>{buyMsg}</div>
            )}

            <div className="flex gap-2" style={{ marginTop: 14 }}>
              <button
                type="button"
                disabled={buyBusy}
                onClick={() => setBuyTarget(null)}
                className="flex-1 rounded-xl text-[12px] disabled:opacity-50"
                style={{ height: 42, border: '1px solid ' + border, color: mutedColor, background: 'transparent' }}
              >
                取消
              </button>
              <button
                type="button"
                disabled={buyBusy}
                onClick={purchaseAndDownload}
                className="flex-1 rounded-xl text-[12px] font-bold disabled:opacity-50"
                style={{ height: 42, border: 'none', background: accent, color: dark ? '#121c3a' : '#fff' }}
              >
                {buyBusy ? '正在准备…' : '确认下载'}
              </button>
            </div>
          </div>
        </div>,
        document.body,
      )}
        </>,
        document.body,
      )}
    </>
  );
}

export default memo(MusicPlayer);
