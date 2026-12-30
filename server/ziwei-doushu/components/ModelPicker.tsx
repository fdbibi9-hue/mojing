'use client';
/**
 * 共享模型选择器：胶囊入口 + 宽幅下拉（两列网格、一屏全显、只显示模型名字）。
 * 2026-11-30：面板经 createPortal 挂到 body + position:fixed 按按钮位置定位——
 * 不再受祖先容器 overflow:hidden 裁剪（此前会被「AI 深度解读」面板卡住）；
 * 高度按视口剩余空间自适应（向下不够自动向上展开），内部可滚动。
 * 智能项置顶；其余按“顶尖 / 长文 / 推理 / 均衡 / 快速”五档分组，
 * 不显示供应商、来源、延迟或探测信息。
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';

export type ModelOption = { id: string; label: string; hint: string; smart?: boolean };

type TierKey = 'top' | 'long' | 'reason' | 'balanced' | 'fast';
const TIERS: { key: TierKey; label: string; note: string; color: string }[] = [
  { key: 'top', label: '顶尖', note: '最强综合，重要解读优先', color: '#d4a843' },
  { key: 'long', label: '长文', note: '长资料、完整命盘', color: '#b18cff' },
  { key: 'reason', label: '推理', note: '复杂问题、结构化分析', color: '#6cb6ff' },
  { key: 'balanced', label: '均衡', note: '日常通用，稳定不挑活', color: '#71c99a' },
  { key: 'fast', label: '快速', note: '秒回、短问答', color: '#93a4b8' },
];

/** 档位按“用途”标注，不暴露供应商。新模型未列时按名称特征兜底。 */
const TIER_BY_LABEL: Record<string, TierKey> = {
  'DeepSeek V4.1 Flash 1214': 'fast',
  'DeepSeek V4.1 Flash 0731（备用）': 'reason',
  'GPT-6.1 Sol': 'long',
  'GPT-6.3 Astra': 'long',
  'GPT-6.2 Sol': 'top',
  'HY-4 Flash': 'fast',
  'Big Pickle': 'balanced',
  'Iceman': 'balanced',
  'Flint V1.1': 'balanced',
  'Nemotron 3.5 Super VL': 'reason',
  'Claude Opus 4.5': 'top',
  'GPT-6 Luna': 'top',
  'Gemini 4 Hydrogen': 'top',
  'Gemini 4 Neon': 'top',
  'DeepSeek V4 Pro OC': 'top',
  'GLM-5.4': 'top',

  'Claude Sonnet 4.5': 'long',
  'Kimi K3': 'long',
  'Gemini 3.8 Flash': 'long',
  'GLM-5.3': 'long',
  'GLM-5.3 1': 'long',
  'Qwen 3.8 27B': 'long',
  'Qwen 3.8 27B 1': 'long',
  'Llama 3.3 70B': 'long',

  'DeepSeek V4.1 Flash 1017': 'reason',
  'DeepSeek V4.1 Flash 0731': 'reason',
  'DeepSeek V4.1 Flash 1': 'reason',
  'GPT-OSS 120B': 'reason',
  'GPT-OSS 20B': 'reason',
  'Nemotron 3 Ultra 550B': 'reason',

  'Xing 4.1 Preview': 'balanced',
  'Gemma 4 31B': 'balanced',
  'Claude Haiku 5.5': 'fast',
  'GLM 5.3 Flash': 'fast',
  'GLM 5.3 Flash Event': 'fast',
  'GLM 5.3 Flash 1': 'fast',
  'GLM 4.7 Flash': 'fast',
  'GLM 4.7 Flash 1': 'fast',
  'GLM 4.6V Flash': 'fast',
  'Gemini 3.5 Flash Lite': 'fast',
  'Gemini 3.1 Flash Lite': 'fast',
  'MiMo V2.6 Flash': 'fast',
  'SenseNova 6.8 Flash Lite': 'fast',
  'Spark X2.6': 'fast',
  'ERNIE 5.5 Flash': 'fast',
  'Nemotron 3.5 Lightning': 'fast',
  'Nemotron 3 Nano Omni': 'fast',
  'LFM 3 1.7B': 'fast',
  'Granite 4.0 H Micro': 'fast',
};

function tierOf(m: ModelOption): TierKey {
  if (m.smart) return 'balanced';
  const exact = TIER_BY_LABEL[m.label];
  if (exact) return exact;
  const s = m.label;
  if (/Opus|Luna|Neon|Hydrogen|V4 Pro|5\.4/i.test(s)) return 'top';
  if (/Sonnet|Kimi|3\.8 Flash|5\.3(?! Flash)/i.test(s)) return 'long';
  if (/OSS|Ultra|V4\.1 Flash|DeepSeek V4.1 Flash 0731|27B/i.test(s)) return 'reason';
  if (/Haiku|Flash|Lite|Lightning|Nano|Small|Micro|1\.7B|Spark/i.test(s)) return 'fast';
  return 'balanced';
}

const FALLBACK: ModelOption[] = [
  { id: '__smart__', label: '智能', hint: '00 优先 · 自动换源', smart: true },
  { id: "kimi-k3.1-pro|antdigital", label: "Kimi K3.1 Pro", hint: "蚂蚁数科" },
  { id: "qwen4-max|antdigital", label: "Qwen 4 Max", hint: "蚂蚁数科" },
  { id: "minimax-m4|antdigital", label: "MiniMax M4", hint: "蚂蚁数科" },
  { id: "glm-5.4|antdigital", label: "GLM-5.4", hint: "蚂蚁数科" },
  { id: "@cf/qwen/qwen3.8-27b|cloudflare", label: "Qwen 3.8 27B", hint: "Cloudflare" },
  { id: "claude-opus-4-5|speed4", label: "Claude Opus 4.5", hint: "Speed4" },
  { id: "claude-sonnet-4-5|speed4", label: "Claude Sonnet 4.5", hint: "Speed4" },
  { id: "claude-haiku-5-5|xxs", label: "Claude Haiku 5.5", hint: "XXS" },
  { id: "抗截断-gemini-4-neon|77625", label: "Gemini 4 Neon", hint: "77625" },
  { id: "deepseek-v4-1-flash-1017|coarena", label: "DeepSeek V4.1 Flash 1017", hint: "Coarena" },
  { id: "deepseek-flash|sensenova", label: "DeepSeek V4.1 Flash 0731", hint: "商汤" },
  { id: "glm-5.3|sensenova", label: "GLM-5.3", hint: "商汤" },
  { id: "kimi-k3|sensenova", label: "Kimi K3", hint: "商汤" },
  { id: "gemini-3.8-flash|gemini", label: "Gemini 3.8 Flash", hint: "Gemini官方" },
  { id: "gemini-3.6-flash|gemini", label: "Gemini 3.6 Flash", hint: "Gemini官方" },
  { id: "gemini-3.5-flash-lite|gemini", label: "Gemini 3.5 Flash Lite", hint: "Gemini官方" },
  { id: "opencode-zen-free/deepseek-v4.1-flash-free|opencode", label: "DeepSeek V4.1 Flash 1214", hint: "OpenCode 免费" },
  { id: "opencode-zen-free/mimo-v2.6-flash-free|opencode", label: "MiMo V2.6 Flash", hint: "OpenCode 免费" },
  { id: "opencode-zen-free/hy4-flash-free|opencode", label: "HY-4 Flash", hint: "OpenCode 免费" },
  { id: "gpt-6.3-astra|arcabox", label: "GPT-6.3 Astra", hint: "Arcabox" },
  { id: "gpt-6.1-sol|arcabox", label: "GPT-6.1 Sol", hint: "Arcabox" },
  { id: "gpt-6.2-sol|arcabox", label: "GPT-6.2 Sol", hint: "Arcabox" },
];
const FALLBACK_VISION: ModelOption[] = [
  { id: '__vision_smart__', label: '智能', hint: '固定顺序 · 自动换源', smart: true },
];

export default function ModelPicker({
  value,
  onChange,
  storageKey = 'zwModel',
  disabled = false,
  endpoint = 'models',
}: {
  value: string;
  onChange: (id: string) => void;
  storageKey?: string;
  disabled?: boolean;
  /** models=文字模型清单（默认）；vision=面相手相视觉模型清单 */
  endpoint?: 'models' | 'vision';
}) {
  const [options, setOptions] = useState<ModelOption[]>(endpoint === 'vision' ? FALLBACK_VISION : FALLBACK);
  const [open, setOpen] = useState(false);
  const [hoverId, setHoverId] = useState<string | null>(null);
  const [pos, setPos] = useState<{ left: number; top: number; width: number; maxH: number } | null>(null);
  const btnRef = useRef<HTMLButtonElement | null>(null);
  const panelRef = useRef<HTMLDivElement | null>(null);

  // 模型清单（单一来源服务端 env，拉不到用兜底）；vision 时读视觉清单
  useEffect(() => {
    let alive = true;
    fetch('/api/models')
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
      .then((d: { models: ModelOption[]; vision?: ModelOption[] }) => {
        if (!alive) return;
        const list = endpoint === 'vision' ? d.vision : d.models;
        if (Array.isArray(list) && list.length > 0) setOptions(list);
      })
      .catch(() => { /* 保持兜底 */ });
    return () => { alive = false; };
  }, [endpoint]);

  // 依据按钮位置计算面板的 fixed 定位与可用高度（向下优先，不够则向上）。
  // 按钮 anchor 先 clamp 到视口内：按钮本身在视口外（长页面深处）时，
  // 面板贴视口边缘展示，保证永远可见。水平方向用 left 定位并 clamp，防左溢。
  const updatePos = useCallback(() => {
    const b = btnRef.current?.getBoundingClientRect();
    if (!b) return;
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const w = Math.max(340, Math.round(b.width));
    const shown = Math.min(w, vw - 24);
    let left = Math.min(b.right, vw - 12) - shown;
    left = Math.max(12, Math.min(left, vw - 12 - shown));
    const anchorBottom = Math.min(Math.max(b.bottom, 10), vh - 10);
    const anchorTop = Math.min(Math.max(b.top, 10), vh - 10);
    const spaceBelow = vh - anchorBottom - 10;
    const spaceAbove = anchorTop - 10;
    const below = spaceBelow >= 300 || spaceBelow >= spaceAbove;
    const capped = Math.min(Math.max(220, below ? spaceBelow : spaceAbove), 660);
    const top = below ? anchorBottom + 6 : Math.max(10, anchorTop - 6 - capped);
    setPos({ left: Math.round(left), top: Math.round(top), width: Math.round(shown), maxH: capped });
  }, []);

  useEffect(() => {
    if (!open) {
      setPos(null);
      return;
    }
    updatePos();
    const onMove = () => updatePos();
    window.addEventListener('scroll', onMove, true);
    window.addEventListener('resize', onMove);
    return () => {
      window.removeEventListener('scroll', onMove, true);
      window.removeEventListener('resize', onMove);
    };
  }, [open, updatePos]);

  // 点外部关闭（按钮与 portal 面板都排除）
  useEffect(() => {
    if (!open) return;
    const onDoc = (e: MouseEvent) => {
      const t = e.target as Node;
      if (btnRef.current?.contains(t) || panelRef.current?.contains(t)) return;
      setOpen(false);
    };
    document.addEventListener('mousedown', onDoc);
    return () => document.removeEventListener('mousedown', onDoc);
  }, [open]);

  const labelOf = (id: string) => {
    const m = options.find((x) => x.id === id);
    if (m) return m.label;
    const byName = options.find((x) => x.id.split('|')[0] === id);
    return byName ? byName.label : id;
  };

  const pick = (id: string) => {
    onChange(id);
    setOpen(false);
    try { localStorage.setItem(storageKey, id); } catch { /* ignore */ }
  };

  const renderOption = (m: ModelOption) => {
    const on = value === m.id;
    const hovered = hoverId === m.id;
    return (
      <button
        key={m.id}
        type="button"
        role="option"
        aria-selected={on}
        title={m.label}
        disabled={disabled}
        onMouseEnter={() => setHoverId(m.id)}
        onMouseLeave={() => setHoverId((h) => (h === m.id ? null : h))}
        onClick={() => pick(m.id)}
        className={m.smart
          ? 'w-full flex items-center gap-2 px-3 py-2 rounded-lg transition-colors duration-100 disabled:opacity-40'
          : 'w-full flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg transition-colors duration-100 disabled:opacity-40'}
        style={{
          background: on ? 'var(--ac-bg)' : hovered ? 'var(--bg-card)' : 'transparent',
          border: `1px solid ${on ? 'var(--ac-bdr)' : 'transparent'}`,
        }}
      >
        {m.smart && <span aria-hidden className="ds-press flex-shrink-0" style={{ color: 'var(--ac)', fontSize: 12 }}>✦</span>}
        <span
          className="ds-press text-[13px] whitespace-nowrap"
          style={{ overflow: 'hidden', textOverflow: 'ellipsis', color: on ? 'var(--ac)' : 'var(--tx-1)', fontWeight: on ? 700 : 600 }}
        >
          {m.label}
        </span>
        {m.smart && <span style={{ marginLeft: 'auto', fontSize: 10, color: 'var(--tx-3)' }}>智能调度</span>}
      </button>
    );
  };

  const isVision = endpoint === 'vision';
  const smart = options.find((m) => m.smart);
  const real = options.filter((m) => !m.smart);
  const groups = TIERS.map((t) => ({
    ...t,
    items: real.filter((m) => tierOf(m) === t.key),
  })).filter((g) => g.items.length > 0);

  return (
    <div style={{ position: 'relative', minWidth: 0 }}>
      <button
        ref={btnRef}
        type="button"
        onClick={() => setOpen((v) => !v)}
        disabled={disabled}
        aria-label="选择模型"
        aria-haspopup="listbox"
        aria-expanded={open}
        className="ds-press w-full flex items-center justify-between gap-2 py-1.5 pl-3 pr-2.5 rounded-full transition-all duration-150 disabled:opacity-40"
        style={{ background: 'var(--bg-1)', border: `1px solid ${open ? 'var(--ac-bdr)' : 'var(--border-soft)'}`, color: 'var(--tx-1, var(--ac))' }}
      >
        <span className="ds-press flex items-center gap-1.5 min-w-0">
          <span aria-hidden className="ds-press flex-shrink-0" style={{ color: 'var(--ac)', fontSize: 12 }}>✦</span>
          <span className="ds-press text-[12px] font-semibold truncate">{labelOf(value)}</span>
        </span>
        <span aria-hidden style={{ fontSize: 10, opacity: 0.6 }}>{open ? '▲' : '▼'}</span>
      </button>

      {open && pos && typeof document !== 'undefined' && createPortal(
        <div
          ref={panelRef}
          role="listbox"
          aria-label="选择模型"
          className="ds-press rounded-2xl overflow-hidden flex flex-col"
          style={{
            position: 'fixed', top: pos.top, left: pos.left, width: pos.width,
            maxWidth: 'calc(100vw - 24px)', maxHeight: pos.maxH, zIndex: 9999,
            background: 'var(--bg-1)', border: '1px solid var(--border-medium)',
            boxShadow: '0 14px 44px rgba(0,0,0,0.28)',
          }}
        >
          <div className="ds-press flex-shrink-0 flex items-center justify-between gap-2 px-3.5 py-2" style={{ borderBottom: '1px solid var(--bdr)' }}>
            <span style={{ fontSize: 11, letterSpacing: '0.22em', color: 'var(--tx-3)' }}>选择模型</span>
            <a href="/models" style={{ fontSize: 9.5, letterSpacing: '0.08em', color: 'var(--ac)', textDecoration: 'none' }}>
              {isVision ? '图片识别 · 选型说明 ↗' : '5 档 · 选型说明 ↗'}
            </a>
          </div>

          <div className="ds-press overflow-y-auto p-1.5 flex-1" style={{ minHeight: 0 }}>
            {smart && renderOption(smart)}
            {isVision ? (
              <>
                <div className="model-tier-head" style={{ marginTop: 4 }}>
                  <span className="model-tier-dot" style={{ background: '#71c99a' }} />
                  <span className="model-tier-name">视觉模型</span>
                  <span className="model-tier-note">手相 / 面相图片</span>
                  <span className="model-tier-count">{real.length}</span>
                </div>
                <div className="grid grid-cols-2 gap-1">{real.map(renderOption)}</div>
              </>
            ) : (
              groups.map((g) => (
                <div key={g.key} className="model-tier-group">
                  <div className="model-tier-head">
                    <span className="model-tier-dot" style={{ background: g.color }} />
                    <span className="model-tier-name">{g.label}</span>
                    <span className="model-tier-note">{g.note}</span>
                    <span className="model-tier-count">{g.items.length}</span>
                  </div>
                  <div className="grid grid-cols-2 gap-1">{g.items.map(renderOption)}</div>
                </div>
              ))
            )}
          </div>
        </div>,
        document.body,
      )}
    </div>
  );
}
