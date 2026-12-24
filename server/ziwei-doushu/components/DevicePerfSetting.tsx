'use client';
/**
 * DevicePerfSetting — 抽屉「系统画质 · 帧率」弹窗。
 * 画质与帧率都可手动覆盖开机自动优化；也可一键重新自动检测，选最合适的档位。
 * 所有设置只写本机 localStorage，不上传、不影响其他设备。
 */
import { useEffect, useState } from 'react';
import {
  applyProfile,
  detectProfile,
  fpsLabel,
  getFpsOverride,
  getOverride,
  kindLabel,
  profileLine,
  readProfile,
  resolveFps,
  resolveTier,
  saveProfile,
  screenModeLabel,
  socTuning,
  setFpsOverride,
  setOverride,
  tierLabel,
  type DeviceProfile,
  type FpsOverride,
  type InfoSource,
  type PerfOverride,
  type PerfTier,
} from '@/lib/client/device-profile';
import { useBackClose } from './useBackClose';

const QUALITY_OPTIONS: { key: PerfOverride; label: string; desc: string }[] = [
  { key: 'auto', label: '自动', desc: '按本机检测档位，自动降三档' },
  { key: 'ultralow', label: '超低画质', desc: '纯静态，关星空/模糊/阴影/动画' },
  { key: 'minimal', label: '极低画质', desc: '关星空/模糊/动画，很省电' },
  { key: 'low', label: '低画质', desc: '去毛玻璃与动画，省电' },
  { key: 'mid', label: '中画质', desc: '保留主要效果，日常推荐' },
  { key: 'high', label: '高画质', desc: '全部模糊、光影与动画' },
  { key: 'ultra', label: '超高画质', desc: '更多星空粒子，全特效' },
  { key: 'extreme', label: '极高画质', desc: '最多星空粒子，全特效拉满' },
];

const FPS_OPTIONS: { key: FpsOverride; label: string; desc: string }[] = [
  { key: 'auto', label: '自动', desc: '按画质档位匹配' },
  { key: 30, label: '30 帧', desc: '省电' },
  { key: 60, label: '60 帧', desc: '常规' },
  { key: 120, label: '120 帧', desc: '高刷屏' },
  { key: 0, label: '无限制', desc: '跟随屏幕' },
];

function sourceLabel(s: InfoSource | undefined, role: 'screen' | 'cpu' | 'gpu'): string {
  if (s === 'native') return role === 'screen' ? '系统原生显示器' : '系统原生';
  if (s === 'webgl') return 'WebGL 报告';
  if (s === 'browser') return role === 'screen' ? '浏览器换算' : '浏览器报告';
  if (s === 'estimated') return '估算';
  return '浏览器未公开';
}

export default function DevicePerfSetting({ onClose }: { onClose: () => void }) {
  useBackClose(true, onClose);
  const [profile, setProfile] = useState<DeviceProfile | null>(null);
  const [quality, setQualityState] = useState<PerfOverride>('auto');
  const [fps, setFpsState] = useState<FpsOverride>('auto');
  const [busy, setBusy] = useState(false);
  const [justDetected, setJustDetected] = useState(false);

  useEffect(() => {
    setQualityState(getOverride());
    setFpsState(getFpsOverride());
    const cached = readProfile();
    if (cached) setProfile(cached);
    detectProfile()
      .then((p) => {
        saveProfile(p);
        applyProfile(p);
        setProfile(p);
      })
      .catch(() => {
        /* ignore */
      });
  }, []);

  const currentTier: PerfTier = profile ? resolveTier(profile) : 'mid';
  const currentFps = profile ? resolveFps(profile) : 60;
  const refreshHz = profile?.refreshHz;

  const chooseQuality = (key: PerfOverride) => {
    setQualityState(key);
    setOverride(key);
    if (profile) applyProfile(profile);
    setJustDetected(false);
  };

  const chooseFps = (key: FpsOverride) => {
    setFpsState(key);
    setFpsOverride(key);
    if (profile) applyProfile(profile);
    setJustDetected(false);
  };

  /** 清掉两项手动设置，重新检测硬件与刷新率，选最合适的一套 */
  const autoOptimize = async () => {
    setBusy(true);
    try {
      const p = await detectProfile(true);
      saveProfile(p);
      setOverride('auto');
      setFpsOverride('auto');
      applyProfile(p);
      setProfile(p);
      setQualityState('auto');
      setFpsState('auto');
      setJustDetected(true);
      window.setTimeout(() => setJustDetected(false), 2200);
    } finally {
      setBusy(false);
    }
  };

  const cell: React.CSSProperties = {
    padding: '9px 11px',
    borderRadius: 10,
    border: '1px solid var(--bdr)',
    background: 'var(--bg-2, rgba(255,255,255,0.03))',
    minWidth: 0,
  };
  const cellLabel: React.CSSProperties = {
    fontSize: 10.5,
    color: 'var(--tx-3)',
    letterSpacing: '0.12em',
    marginBottom: 3,
  };
  const cellValue: React.CSSProperties = {
    fontSize: 12.5,
    color: 'var(--tx-1)',
    lineHeight: 1.45,
    overflow: 'hidden',
    textOverflow: 'ellipsis',
    whiteSpace: 'nowrap',
  };
  const cellSub: React.CSSProperties = {
    fontSize: 10.5,
    color: 'var(--tx-3)',
    lineHeight: 1.55,
    marginTop: 3,
    overflow: 'hidden',
    textOverflow: 'ellipsis',
    whiteSpace: 'nowrap',
  };
  const sectionTitle: React.CSSProperties = {
    marginTop: 14,
    fontSize: 12,
    color: 'var(--tx-3)',
    letterSpacing: '0.08em',
    display: 'flex',
    alignItems: 'baseline',
    gap: 8,
    flexWrap: 'wrap',
  };
  const sectionNow: React.CSSProperties = { color: 'var(--tx-2)', fontSize: 11.5 };

  return (
    <>
      <div className="zsnav-mask" style={{ zIndex: 120 }} onClick={onClose} aria-hidden="true" />
      <div
        role="dialog"
        aria-modal="true"
        aria-label="系统画质与帧率设置"
        className="zw-side-panel"
        style={{ zIndex: 121 }}
      >
        <div className="flex items-start justify-between gap-3">
          <div>
            <div style={{ fontSize: 15, letterSpacing: '0.12em', color: 'var(--tx-1)' }}>系统画质 · 帧率</div>
            <div style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 5, letterSpacing: '0.02em' }}>
              {profile ? profileLine(profile) : '正在读取本机信息…'}
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="关闭"
            style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', fontSize: 18, cursor: 'pointer', lineHeight: 1, padding: 2 }}
          >×</button>
        </div>

        <div
          style={{
            fontSize: 11.5,
            lineHeight: 1.9,
            color: 'var(--tx-3)',
            margin: '10px 0 12px',
            padding: '9px 12px',
            borderRadius: 10,
            border: '1px dashed var(--bdr)',
          }}
        >
          <b style={{ color: 'var(--tx-2)' }}>只存本机、不上传</b>：手动选择会覆盖开机自动优化并记住；服务器不接收、不进日志。每台手机 / 电脑各存各的，互不影响。
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
          <div style={cell}>
            <div style={cellLabel}>设备</div>
            <div style={cellValue}>{profile ? kindLabel(profile.kind) : '—'}</div>
            {profile?.model && <div style={cellSub}>{profile.model}</div>}
          </div>
          <div style={cell}>
            <div style={cellLabel}>系统 / 版本</div>
            <div style={cellValue}>{profile ? profile.osName : '—'}</div>
            {profile?.osVersion && <div style={cellSub}>版本 {profile.osVersion}</div>}
            {profile?.arch && <div style={cellSub}>架构 {profile.arch}</div>}
          </div>

          <div style={{ ...cell, gridColumn: '1 / -1' }}>
            <div style={cellLabel}>芯片 / GPU</div>
            <div style={cellValue}>{profile ? profile.chip : '—'}</div>
            {profile && (
              <>
                <div style={{ ...cellSub, whiteSpace: 'normal' }} title={profile.gpu}>
                  {profile.gpu.length > 96 ? `${profile.gpu.slice(0, 96)}…` : profile.gpu}
                </div>
                <div style={{ ...cellSub, whiteSpace: 'normal' }}>
                  来源：{sourceLabel(profile.chipSource, 'gpu')}
                  {profile.chipSource === 'native' ? ` · GPU 原始：${sourceLabel(profile.gpuSource, 'gpu')}` : ''}
                  {profile.gpuSoftware ? ' · 当前浏览器为软件渲染' : ''}
                </div>
              </>
            )}
          </div>

          <div style={{ ...cell, gridColumn: '1 / -1' }}>
            <div style={cellLabel}>芯片策略</div>
            <div style={cellValue}>{profile ? socTuning(profile.soc, profile.kind).label : '—'}</div>
            {profile && (
              <div style={{ ...cellSub, whiteSpace: 'normal' }}>{socTuning(profile.soc, profile.kind).note}</div>
            )}
          </div>

          <div style={{ ...cell, gridColumn: '1 / -1' }}>
            <div style={cellLabel}>CPU / 内存</div>
            <div style={cellValue} title={profile?.cpu || undefined}>
              {profile ? (profile.cpu || `${profile.cores} 核`) : '—'}
            </div>
            {profile && (
              <>
                <div style={cellSub}>
                  {profile.cpu ? `${profile.cores} 核 · ` : ''}
                  {profile.memoryGB ? `${profile.memoryGB >= 8 ? '≥' : ''}${profile.memoryGB}GB 内存` : '内存未公开'}
                </div>
                <div style={cellSub}>来源：{sourceLabel(profile.coresSource, 'cpu')}</div>
              </>
            )}
          </div>

          <div style={{ ...cell, gridColumn: '1 / -1' }}>
            <div style={cellLabel}>屏幕</div>
            <div style={{ ...cellValue, whiteSpace: 'normal' }}>{profile ? profile.screen : '—'}</div>
            {profile && (
              <>
                <div style={cellSub}>排版：{screenModeLabel(profile.screenMode)} · {profile.orientation === 'landscape' ? '横屏' : '竖屏'}</div>
                <div style={cellSub}>
                  刷新率：{refreshHz ? `约 ${refreshHz}Hz（浏览器实测）` : '未公开'}
                </div>
                <div style={cellSub}>屏幕来源：{sourceLabel(profile.screenSource, 'screen')}</div>
              </>
            )}
          </div>
        </div>

        <div style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.75, marginTop: 7 }}>
          屏幕只决定排版（紧凑/标准/大屏/平板/桌面与横竖屏），芯片与 GPU 决定画质和帧率，两者分开判断；屏幕优先取系统原生分辨率，否则按 screen × 设备像素比换算。
        </div>

        {/* 画质 */}
        <div style={sectionTitle}>
          <span>画质</span>
          <span style={sectionNow}>
            当前：{tierLabel(currentTier)}
            {quality === 'auto'
              ? (profile && profile.tier !== currentTier ? `（自动，检测${tierLabel(profile.tier)} → ${tierLabel(currentTier)}）` : '（自动）')
              : '（手动）'}
          </span>
        </div>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(140px, 1fr))', gap: 8, marginTop: 8 }}>
          {QUALITY_OPTIONS.map((o) => {
            const active = quality === o.key;
            return (
              <button
                key={o.key}
                type="button"
                onClick={() => chooseQuality(o.key)}
                style={{
                  textAlign: 'left',
                  padding: '10px 12px',
                  borderRadius: 11,
                  border: `1px solid ${active ? 'var(--ac)' : 'var(--bdr)'}`,
                  background: active ? 'var(--ac-bg)' : 'transparent',
                  cursor: 'pointer',
                  transition: 'border-color .15s ease, background .15s ease',
                }}
              >
                <div style={{ fontSize: 13, color: active ? 'var(--ac)' : 'var(--tx-1)', letterSpacing: '0.06em' }}>{o.label}</div>
                <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 3, lineHeight: 1.5 }}>{o.desc}</div>
              </button>
            );
          })}
        </div>

        {/* 帧率 */}
        <div style={sectionTitle}>
          <span>帧率上限</span>
          <span style={sectionNow}>
            当前：{fpsLabel(currentFps)}{fps === 'auto' ? '（自动）' : '（手动）'}
          </span>
        </div>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 8, marginTop: 8 }}>
          {FPS_OPTIONS.map((o) => {
            const active = fps === o.key;
            return (
              <button
                key={String(o.key)}
                type="button"
                onClick={() => chooseFps(o.key)}
                style={{
                  textAlign: 'left',
                  padding: '9px 10px',
                  borderRadius: 11,
                  border: `1px solid ${active ? 'var(--ac)' : 'var(--bdr)'}`,
                  background: active ? 'var(--ac-bg)' : 'transparent',
                  cursor: 'pointer',
                  transition: 'border-color .15s ease, background .15s ease',
                }}
              >
                <div style={{ fontSize: 12.5, color: active ? 'var(--ac)' : 'var(--tx-1)', letterSpacing: '0.04em' }}>{o.label}</div>
                <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 3, lineHeight: 1.5 }}>{o.desc}</div>
              </button>
            );
          })}
        </div>

        <div style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.7, marginTop: 7 }}>
          自动模式在检测档位基础上降三档；手动选择优先于自动。帧率上限主要作用于星空画布和可编程动画，系统滚动仍由设备合成器决定。
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginTop: 14, flexWrap: 'wrap' }}>
          <button
            type="button"
            onClick={autoOptimize}
            disabled={busy}
            style={{
              fontSize: 12.5,
              color: 'var(--ac)',
              background: 'var(--ac-bg)',
              border: '1px solid var(--ac-bdr)',
              borderRadius: 9,
              padding: '8px 14px',
              cursor: busy ? 'default' : 'pointer',
              opacity: busy ? 0.6 : 1,
            }}
          >{busy ? '正在重新检测…' : '自动再优化一次'}</button>
          <span style={{ fontSize: 10.5, color: justDetected ? 'var(--ac)' : 'var(--tx-3)' }}>
            {justDetected ? '已重新识别并应用' : `识别评分 ${profile?.score ?? '—'} / 100`}
          </span>
        </div>
      </div>
    </>
  );
}
