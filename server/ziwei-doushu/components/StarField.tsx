'use client';
import { useEffect, useRef, useState } from 'react';
import { useTheme } from './ThemeProvider';

export default function StarField() {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const { theme } = useTheme();
  const [perf, setPerf] = useState<'ultralow' | 'minimal' | 'low' | 'mid' | 'high' | 'ultra' | 'extreme'>('high');
  const [fpsCap, setFpsCap] = useState<number>(-1); // -1 = 尚未写入，按档位默认
  const [soc, setSoc] = useState<string>('other');

  useEffect(() => {
    const read = () => {
      const v = document.documentElement.getAttribute('data-perf');
      setPerf(
        v === 'ultralow' ? 'ultralow'
          : v === 'minimal' ? 'minimal'
            : v === 'low' ? 'low'
              : v === 'mid' ? 'mid'
                : v === 'ultra' ? 'ultra'
                  : v === 'extreme' ? 'extreme'
                    : 'high',
      );
      const f = document.documentElement.getAttribute('data-fps');
      setFpsCap(f === null ? -1 : Number(f));
      setSoc(document.documentElement.getAttribute('data-soc') || 'other');
    };
    read();
    window.addEventListener('zw-perf-change', read);
    return () => window.removeEventListener('zw-perf-change', read);
  }, []);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    // 超低 / 极低画质：直接停掉星空，画布由 CSS 隐藏
    if (perf === 'ultralow' || perf === 'minimal' || perf === 'low') return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const isLight = theme === 'light';
    // 性能档位：小屏减粒子；reduced-motion 只画一帧；data-perf 再按本机能力降级
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const mobile = window.innerWidth < 768;
    const shell = document.documentElement.getAttribute('data-shell') === 'desktop';
    // 画布按 CSS 像素坐标绘制；DPR 只影响清晰度，不改变粒子坐标范围。
    // 手机限制 1.5x，避免 3x 屏整屏 canvas 带来额外填充压力。
    let viewW = window.innerWidth;
    let viewH = window.innerHeight;
    const resize = () => {
      viewW = window.innerWidth;
      viewH = window.innerHeight;
      const dpr = Math.min(window.devicePixelRatio || 1, mobile ? 1.5 : 2);
      canvas.width = Math.max(1, Math.floor(viewW * dpr));
      canvas.height = Math.max(1, Math.floor(viewH * dpr));
      canvas.style.width = '100%';
      canvas.style.height = '100%';
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    };
    resize();
    window.addEventListener('resize', resize);
    const baseCount = perf === 'mid'
      ? (mobile ? 46 : shell ? 34 : 110)
      : perf === 'extreme'
          ? (mobile ? 110 : shell ? 180 : (isLight ? 220 : 420))
          : perf === 'ultra'
            ? (mobile ? 90 : shell ? 120 : (isLight ? 180 : 320))
            : (mobile ? 60 : shell ? 60 : (isLight ? 120 : 200));
    // 芯片厂商独立预算：麒麟 0.5、天玑 0.7、骁龙 1.0
    const socScale = soc === 'kirin' ? 0.5 : soc === 'dimensity' ? 0.7 : soc === 'snapdragon' ? 1 : soc === 'desktop' ? 0.55 : 0.75;
    const count = Math.max(12, Math.round(baseCount * socScale));

    type Particle = {
      x: number; y: number; r: number;
      alpha: number; alphaDir: number; speed: number;
    };

    const particles: Particle[] = Array.from({ length: count }, () => ({
      x: Math.random() * viewW,
      y: Math.random() * viewH,
      r: isLight ? Math.random() * 1.5 + 0.3 : Math.random() * 1.2 + 0.2,
      alpha: Math.random(),
      alphaDir: Math.random() > 0.5 ? 1 : -1,
      speed: Math.random() * 0.004 + 0.002,
    }));

    let animId: number;
    let lastFrame = 0;
    let lastRaf = 0;
    let frameAvg = 16;
    let activeCount = count;
    // 快速滚动时暂停星空绘制：WebView 里 canvas 全屏重绘是下滑卡顿的大头之一
    let scrolling = false;
    let scrollTimer: ReturnType<typeof setTimeout> | null = null;
    const onScroll = () => {
      scrolling = true;
      if (scrollTimer) clearTimeout(scrollTimer);
      scrollTimer = setTimeout(() => { scrolling = false; }, 140);
    };
    window.addEventListener('scroll', onScroll, { passive: true });
    // 帧率上限由「系统画质 · 帧率」写入 data-fps；0 = 无限制，跟随屏幕。
    // 45/50 不是 60Hz 的整数分频，直接用会让 RAF 只命中一半；这里统一按
    // 30 / 60 / 120 三档落点，避免“选了 60 实际跑 30”的假优化。
    const targetFps = fpsCap < 0 ? 60 : fpsCap === 0 ? 0 : fpsCap >= 90 ? 120 : fpsCap >= 45 ? 60 : 30;
    const FRAME_MS = targetFps === 0 ? 0 : 1000 / targetFps;
    const draw = () => {
      ctx.clearRect(0, 0, viewW, viewH);
      // 只画 activeCount 个：芯片慢时自动收缩，不重建数组
      const color = isLight ? '#a06e14' : '#c8dcff'; // 亮色金尘 / 暗色蓝白星光
      ctx.fillStyle = color;
      for (let i = 0; i < activeCount; i += 1) {
        const p = particles[i];
        p.alpha += p.alphaDir * p.speed;
        if (p.alpha >= 1) { p.alpha = 1; p.alphaDir = -1; }
        if (p.alpha <= 0) { p.alpha = 0; p.alphaDir = 1; }

        ctx.globalAlpha = p.alpha;
        ctx.beginPath();
        ctx.arc(p.x, p.y, p.r, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.globalAlpha = 1;
    };
    let running = false;
    const tick = (t: number) => {
      if (!running) return;
      if (lastRaf) {
        const gap = t - lastRaf;
        frameAvg = frameAvg * 0.9 + gap * 0.1;
        // 连续掉帧时收缩粒子；恢复后再缓慢加回，优先保帧率
        if (frameAvg > 24 && activeCount > 12) activeCount = Math.max(12, Math.floor(activeCount * 0.88));
        else if (frameAvg < 19 && activeCount < particles.length) activeCount += 1;
      }
      lastRaf = t;
      // 1.5ms 容差：60Hz 的 RAF 间隔常在 16.6~16.7ms 之间，
      // 精确比较 16.666 会让一半帧被误判掉，实际只剩 30fps。
      if (!scrolling && (FRAME_MS === 0 || t - lastFrame >= FRAME_MS - 1.5)) {
        lastFrame = t;
        draw();
      }
      animId = requestAnimationFrame(tick);
    };
    const startLoop = () => {
      if (reduced || running) return;
      running = true;
      animId = requestAnimationFrame(tick);
    };
    const stopLoop = () => {
      running = false;
      cancelAnimationFrame(animId);
    };
    if (reduced) draw(); else startLoop();

    // 页面不可见暂停，回前台恢复；用 running 防止多个 visibilitychange 叠加出双 RAF
    const onVis = () => {
      if (document.hidden) stopLoop();
      else startLoop();
    };
    document.addEventListener('visibilitychange', onVis);

    return () => {
      stopLoop();
      if (scrollTimer) clearTimeout(scrollTimer);
      window.removeEventListener('scroll', onScroll);
      window.removeEventListener('resize', resize);
      document.removeEventListener('visibilitychange', onVis);
    };
  }, [theme, perf, fpsCap, soc]);

  return (
    <canvas
      ref={canvasRef}
      className="zw-stars fixed inset-0 pointer-events-none z-0"
      style={{ opacity: theme === 'light' ? 0.3 : 0.6 }}
    />
  );
}
