'use client';
/**
 * DeviceOptimizer — 打开页面时先识别本机芯片 / 系统 / 核心 / 内存，
 * 按能力写入 data-perf 档位后再呈现页面；识别结果只存本机 localStorage。
 *
 * 启动浮层只在本次安装的第一次启动出现；后续启动静默识别并应用档位，不再遮挡页面。
 */
import { useEffect, useRef, useState } from 'react';
import {
  applyProfile,
  detectProfile,
  fpsLabel,
  getFpsOverride,
  getOverride,
  readProfile,
  resolveFps,
  resolveTier,
  screenModeLabel,
  saveProfile,
  socTuning,
  tierLabel,
  type DeviceProfile,
} from '@/lib/client/device-profile';

type Stage = 'idle' | 'checking' | 'ready' | 'done';

export default function DeviceOptimizer() {
  const [stage, setStage] = useState<Stage>('idle');
  const [profile, setProfile] = useState<DeviceProfile | null>(null);
  const startRef = useRef(0);

  useEffect(() => {
    // 通知 legacy-boot 看门狗：React 已接管，不要再弹“脚本未启动”横幅
    try {
      (window as unknown as { __ZW_BOOT_OK__?: boolean }).__ZW_BOOT_OK__ = true;
      document.documentElement.setAttribute('data-hydrated', '1');
    } catch {
      /* ignore */
    }
    // 先用缓存档位立即生效，避免首屏闪烁
    const cached = readProfile();
    if (cached) {
      setProfile(cached);
      applyProfile(cached);
    }

    let show = false;
    try {
      // 只在“本设备第一次安装/首次启动”展示；已有设备档案的老用户直接静默适配。
      const firstRunDone = localStorage.getItem('zwBootFirstRunDone') === '1';
      const hasProfile = !!localStorage.getItem('zwDeviceProfileV3');
      show = !firstRunDone && !hasProfile;
    } catch {
      show = false;
    }

    if (show) {
      startRef.current = Date.now();
      setStage('checking');
    }

    let timerReady = 0;
    let timerDone = 0;
    let alive = true;

    detectProfile()
      .then((p) => {
        if (!alive) return;
        saveProfile(p);
        applyProfile(p);
        setProfile(p);
        if (!show) return;

        const wait = Math.max(0, 520 - (Date.now() - startRef.current));
        timerReady = window.setTimeout(() => {
          if (!alive) return;
          setStage('ready');
          try {
            localStorage.setItem('zwBootFirstRunDone', '1');
          } catch {
            /* ignore */
          }
          timerDone = window.setTimeout(() => setStage('done'), 1250);
        }, wait);
      })
      .catch(() => {
        if (!alive) return;
        try {
          localStorage.setItem('zwBootFirstRunDone', '1');
        } catch {
          /* ignore */
        }
        if (show) setStage('done');
      });

    return () => {
      alive = false;
      window.clearTimeout(timerReady);
      window.clearTimeout(timerDone);
    };
  }, []);

  // 横竖屏切换 / 分屏拖动时只重算排版档位，不重新跑芯片检测。
  useEffect(() => {
    const onViewport = () => {
      const p = readProfile();
      if (p) applyProfile(p);
    };
    window.addEventListener('resize', onViewport, { passive: true });
    window.addEventListener('orientationchange', onViewport, { passive: true });
    if (window.visualViewport) window.visualViewport.addEventListener('resize', onViewport, { passive: true });
    return () => {
      window.removeEventListener('resize', onViewport);
      window.removeEventListener('orientationchange', onViewport);
      if (window.visualViewport) window.visualViewport.removeEventListener('resize', onViewport);
    };
  }, []);

  if (stage === 'idle' || stage === 'done') return null;

  const tier = profile ? resolveTier(profile) : 'mid';
  const fps = profile ? resolveFps(profile) : 60;
  const manual = profile ? getOverride() !== 'auto' || getFpsOverride() !== 'auto' : false;

  return (
    <div className="zw-boot" data-ready={stage === 'ready' ? '1' : '0'} role="status" aria-live="polite">
      <div className="zw-boot-inner">
        <div className="zw-boot-mark" aria-hidden="true">术</div>
        <div className="zw-boot-title">墨荆</div>

        {stage === 'checking' || !profile ? (
          <>
            <div className="zw-boot-sub">正在识别本机芯片、系统与屏幕…</div>
            <div className="zw-boot-bar" aria-hidden="true">
              <i />
            </div>
            <div className="zw-boot-hint">仅在本机识别，不上传任何设备信息</div>
          </>
        ) : (
          <>
            <div className="zw-boot-sub">
              {manual ? '已应用你的设置' : '已按芯片策略适配'} · {tierLabel(tier)} · {fpsLabel(fps)}
            </div>
            <div className="zw-boot-device">{profile.socName} · {socTuning(profile.soc, profile.kind).fx === 'full' ? '满血' : socTuning(profile.soc, profile.kind).fx === 'lite' ? '省电稳帧' : '均衡稳帧'}策略</div>
            <div className="zw-boot-hint" style={{ marginTop: 2 }}>{profile.osName}{profile.osVersion ? ` · ${profile.osVersion}` : ''} · {profile.chip}</div>
            <div className="zw-boot-hint">屏幕：{screenModeLabel(profile.screenMode)}</div>
            <div className="zw-boot-hint">仅在本机识别，不上传任何设备信息</div>
          </>
        )}
      </div>
    </div>
  );
}
