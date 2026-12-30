'use client';
/**
 * 通用 AI 解读面板：模型选择 + 追问输入 + SSE 流式输出 + 已等待计时。
 * 供八字 / 吠陀等新模块复用，接口协议与 /api/interpret 一致。
 *
 * 视觉统一：角色浮动标签（我 / AI）、不对称圆角气泡、聚焦态输入框、
 * 统一胶囊标签与 hover 反馈；颜色全部走主题 CSS 变量，亮暗自动适配。
 */
import Link from 'next/link';
import { etaRangeText } from '@/lib/ai/eta-format';
import { useEffect, useRef, useState } from 'react';
import { authHeadersAsync } from '@/lib/client/api-key';
import { localInsightText, type LocalInsightKind } from '@/lib/local-insight/client';
import { buildClientShushuReferences, type ShushuRefMethod } from '@/lib/client/shushu-refs';
import { buildBaziChart, type BaziInput } from '@/lib/bazi/calc';
import { baziToPromptText } from '@/lib/bazi/brief';
import { chargePoints } from '@/lib/client/points';
import ModelPicker from './ModelPicker';
import InterpretModeSwitch, { type InterpretMode } from './InterpretModeSwitch';
import InsightHistoryDrawer, { InsightHistoryButton } from './InsightHistoryDrawer';
import { clearInsightRecords, formatRecordTime, inputChartKey, inputChartLabel, readInsightRecords, removeInsightRecord, saveInsightRecord, type InsightRecord } from '@/lib/ai/insight-records';

type Msg = { role: 'user' | 'assistant'; content: string; hidden?: boolean };

const SHUSHU_METHOD_LABELS: Record<string, string> = {
  tarot: '塔罗', lenormand: '雷诺曼', liuyao: '六爻', meihua: '梅花易数', xiaoliuren: '小六壬',
  qimen: '奇门遁甲', daliuren: '大六壬', huangli: '黄历择日', bazhai: '八宅飞星', wuyun: '五运六气',
  astrology: '西洋占星', dream: '解梦', mbti: 'MBTI', xiangtu: '面相手相', lingqian: '灵签',
};

/** 完整解读前，在客户端把随包古籍检索成原文片段，随请求上传；服务端不再读数据集。 */
function resolveClientRefMethod(api: string, input: Record<string, unknown>): ShushuRefMethod | null {
  if (api.includes('/bazi/')) return 'bazi';
  if (!api.includes('/shushu/')) return null;
  const method = String(input.method || '');
  if (method === 'xiangtu' || method === 'xiangshu') return 'xiangtu';
  if (method === 'tarot' || method === 'meihua' || method === 'huangji') return method;
  return null;
}

function buildClientRefFacts(
  method: ShushuRefMethod,
  input: Record<string, unknown>,
  localResult: Record<string, unknown> | undefined,
  question: string,
): string {
  if (method === 'bazi') {
    try {
      return baziToPromptText(buildBaziChart(input as unknown as BaziInput));
    } catch {
      return '';
    }
  }
  if (method === 'xiangtu') {
    const kind = input.xiangKind === 'hand' ? '手相' : '面相';
    const q = String(input.question || question || '').trim();
    return [`【解读类型】${kind}（照片已附在下方）`, q ? `【所问】${q}` : ''].filter(Boolean).join('\n');
  }
  const facts = (localResult as { facts?: unknown } | undefined)?.facts;
  return typeof facts === 'string' && facts.trim() ? facts : question;
}

function resolveInsightScope(api: string, input: Record<string, unknown>): { scope: string; label: string } {
  if (api.includes('/bazi/')) return { scope: 'bazi', label: '八字' };
  if (api.includes('/vedic/')) return { scope: 'vedic', label: '吠陀' };
  if (api.includes('/shushu/')) {
    const method = String(input.method || 'shushu');
    const label = SHUSHU_METHOD_LABELS[method] || method;
    return { scope: `shushu:${method}`, label: `术数 · ${label}` };
  }
  return { scope: api, label: 'AI 解读' };
}

/** 浮动标签统一胶囊（与 ModelPicker 同一套语言） */
function chip(kind: 'dim' | 'err' | 'ac'): React.CSSProperties {
  if (kind === 'err') {
    return { fontSize: 10.5, lineHeight: 1, padding: '3px 8px', borderRadius: 999, whiteSpace: 'nowrap', fontWeight: 600, color: 'rgb(178,60,50)', background: 'rgba(178,60,50,0.08)', border: '1px solid rgba(178,60,50,0.3)' };
  }
  if (kind === 'ac') {
    return { fontSize: 10.5, lineHeight: 1, padding: '3px 8px', borderRadius: 999, whiteSpace: 'nowrap', fontWeight: 600, color: 'var(--ac)', background: 'var(--ac-bg)', border: '1px solid var(--ac-bdr)' };
  }
  return { fontSize: 10.5, lineHeight: 1, padding: '3px 8px', borderRadius: 999, whiteSpace: 'nowrap', fontWeight: 600, color: 'var(--tx-3)', border: '1px solid var(--bdr)' };
}

export default function ReadingChat({
  api,
  input,
  storageKey = 'zwModuleModel',
  placeholder = '想问什么？例如：今年事业上要注意什么？',
  quick = [],
  disabled = false,
  vision = false,
  localKind,
  localChart,
  localInput,
  localResult,
}: {
  api: string;
  input: Record<string, unknown>;
  storageKey?: string;
  placeholder?: string;
  quick?: string[];
  disabled?: boolean;
  /** 面相手相等视觉通道：模型选择器展示视觉模型清单（__vision_smart__ / glm 系视觉池） */
  vision?: boolean;
  /** 本地规则引擎支持的盘种：'bazi'（八字）/ 'ziwei' / 'vedic'（吠陀）/ 'shushu'（21 门二级术数）；不传=该面板无本地模式 */
  localKind?: 'bazi' | 'ziwei' | 'shushu' | 'vedic';
  /** 本地引擎直接消费的已排定盘面（吠陀用；避免重复排盘） */
  localChart?: Record<string, unknown>;
  /** 本地引擎单独使用的输入（面相图片等：本地不需要把 base64 再传一遍） */
  localInput?: Record<string, unknown>;
  /** 二级术数：已经排好的盘面结果，供离线本地解读直接使用 */
  localResult?: Record<string, unknown>;
}) {
  // 面相/手相属于图片/取象盘，不提供本地规则解读；其余盘种由调用方传入 localKind。
  const effectiveLocalKind = localKind;
  const insightScope = resolveInsightScope(api, input);
  // 完整解读必须真的能带上随包资料；没有资料参考的盘只保留本地 / 快速。
  const allowFull = !!resolveClientRefMethod(api, input);
  const chartKey = inputChartKey(input);
  const chartLabel = inputChartLabel(input, insightScope.label);
  const [records, setRecords] = useState<InsightRecord[]>([]);
  const [historyOpen, setHistoryOpen] = useState(false);
  const [loadedRecord, setLoadedRecord] = useState<InsightRecord | null>(null);
  const scopeRecords = records.filter((r) => r.scope === insightScope.scope);
  const [model, setModel] = useState(vision ? '__vision_smart__' : '__smart__');
  // 解读引擎：ai = 模型流式（快/完整）；local = 本地规则（毫秒级、模板释义）
  const [engine, setEngine] = useState<'ai' | 'local'>('ai');
  // 解读模式：fast=基础数据+快模型（预计 ~20s）；full=全部资料完整解读
  const [mode, setMode] = useState<'fast' | 'full'>('fast'); // 默认快速（~20s 出结果）
  useEffect(() => {
    if (!allowFull && mode === 'full') setMode('fast');
  }, [allowFull, mode]);
  // 三选一：本地 = 本地规则引擎；快速/完整 = AI 的两种资料深度
  const activeMode: InterpretMode = engine === 'local' ? 'local' : mode;
  const pickMode = (m: InterpretMode) => {
    if (m === 'local') { setEngine('local'); return; }
    setEngine('ai');
    setMode(m);
  };
  const [eta, setEta] = useState(0);
  const [q, setQ] = useState('');
  // 中文输入防误发：候选框开着（或选完字半秒内）时回车只算选字，不发送
  const composingRef = useRef(false);
  const composeEndAtRef = useRef(0);
  // 智能滚动跟随：离底一行内才跟随；用户上滚立刻停；超三行给「跳至最新」
  const [pinned, setPinned] = useState(true);
  const [jumpable, setJumpable] = useState(false);
  // 滚动状态用 ref 去重，避免每个 scroll 事件都触发 React 渲染
  const pinnedRef = useRef(true);
  const jumpableRef = useRef(false);
  const scrollRaf = useRef<number | null>(null);
  const [msgs, setMsgs] = useState<Msg[]>([]);
  const [streaming, setStreaming] = useState(false);
  const [usedModel, setUsedModel] = useState('');
  const [text, setText] = useState('');
  const [err, setErr] = useState('');
  const [lastFailed, setLastFailed] = useState<{ mode: 'ai' | 'local'; question: string; base: Msg[] } | null>(null);
  const [note, setNote] = useState('');
  const [elapsed, setElapsed] = useState(0);
  const [retryInfo, setRetryInfo] = useState<{ n: number; max: number; waitMs: number } | null>(null);
  const [qFocus, setQFocus] = useState(false);
  const [hoverQuick, setHoverQuick] = useState<number | null>(null);
  const [hoverAsk, setHoverAsk] = useState(false);
  const abortRef = useRef<AbortController | null>(null);
  const outRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    try {
      const saved = localStorage.getItem(storageKey);
      if (saved) setModel(saved);
    } catch { /* ignore */ }
  }, [storageKey]);

  // 本机记录只在客户端读取
  useEffect(() => { setRecords(readInsightRecords()); }, []);

  useEffect(() => {
    if (!streaming) return;
    setElapsed(0);
    const id = window.setInterval(() => setElapsed((e) => e + 1), 1000);
    return () => window.clearInterval(id);
  }, [streaming]);

  // 智能滚动跟随：仅离底一行（30px）内自动跟随；用户上滚即停。
  // 流式输出时 text 更新非常频繁，合并到下一帧再读写 scrollTop，
  // 避免每个 token 都强制布局，把页面滑动拖到掉帧。
  useEffect(() => {
    if (!pinned) return;
    if (scrollRaf.current !== null) cancelAnimationFrame(scrollRaf.current);
    scrollRaf.current = requestAnimationFrame(() => {
      scrollRaf.current = null;
      if (!pinnedRef.current) return;
      const el = outRef.current;
      if (el) el.scrollTop = el.scrollHeight;
    });
    return () => {
      if (scrollRaf.current !== null) {
        cancelAnimationFrame(scrollRaf.current);
        scrollRaf.current = null;
      }
    };
  }, [text, msgs, pinned]);

  const changeModel = (id: string) => {
    setModel(id);
    try { localStorage.setItem(storageKey, id); } catch { /* ignore */ }
  };

  const saveCompleted = (finalMsgs: Msg[], answer: string) => {
    if (!answer.trim()) return;
    const lastUser = [...finalMsgs].reverse().find((m) => m.role === 'user' && !m.hidden);
    setRecords(saveInsightRecord({
      scope: insightScope.scope,
      scopeLabel: insightScope.label,
      chartKey,
      chartLabel,
      title: lastUser?.content || placeholder || insightScope.label,
      model: engine === 'local' ? '' : usedModel || model,
      mode: engine === 'local' ? '本地规则' : mode === 'full' ? '完整' : '快速',
      messages: finalMsgs.map((m) => ({ role: m.role, content: m.content, hidden: m.hidden })),
    }));
  };

  const loadRecord = (r: InsightRecord) => {
    setMsgs(r.messages.map((m) => ({ role: m.role, content: m.content, hidden: m.hidden })));
    setText('');
    setErr('');
    setUsedModel(r.model || '');
    setLoadedRecord(r);
    setHistoryOpen(false);
    setPinned(true);
    window.setTimeout(() => {
      if (outRef.current) outRef.current.scrollTop = outRef.current.scrollHeight;
    }, 40);
  };

  const stop = () => {
    abortRef.current?.abort();
    abortRef.current = null;
    setStreaming(false);
  };

  // 本地引擎：客户端规则库直接生成（毫秒级、断网可用），打字机展示
  const askLocal = async (question?: string, baseMsgs?: Msg[]) => {
    const content = (question ?? q).trim() || '完整解读';
    if (streaming || disabled) return;
    const charged = await chargePoints('local', 'standard');
    if (!charged.ok) return;
    setQ('');
    setErr('');
    setNote('');
    setNote('');
    setEta(0);
    setRetryInfo(null);
    setLoadedRecord(null);
    setStreaming(true);
    const base = baseMsgs ?? msgs;
    const nextMsgs: Msg[] = [...base, { role: 'user', content }];
    setLastFailed(null);
    setMsgs(nextMsgs);
    setText('');
    let acc = '';
    let finished = false;
    try {
      const localPayload = localInput ?? input;
      acc = localInsightText(effectiveLocalKind as LocalInsightKind, localPayload, {
        chart: localChart,
        result: localResult as never,
      });
      let shown = 0;
      await new Promise<void>(resolve => {
        const tick = window.setInterval(() => {
          const avail = acc.length - shown;
          if (avail <= 0) { window.clearInterval(tick); resolve(); return; }
          shown += Math.max(1, Math.ceil(avail * 0.1));
          setText(acc.slice(0, shown));
        }, 30);
      });
      const finalMsgs: Msg[] = [...nextMsgs, { role: 'assistant', content: acc }];
      setMsgs(finalMsgs);
      setText('');
      saveCompleted(finalMsgs, acc);
      finished = true;
    } catch (e) {
      if (!finished) {
        setErr(e instanceof Error && e.message ? `本地解读失败：${e.message}` : '本地解读暂时不可用，请稍后再试。');
        setLastFailed({ mode: 'local', question: content, base });
      }
    } finally {
      if (!finished && acc) {
        setMsgs((m) => [...m, { role: 'assistant', content: acc }]);
        setText('');
      }
      setStreaming(false);
    }
  };

  const ask = async (question?: string, baseMsgs?: Msg[]) => {
    if (streaming || disabled) return;
    // 本地模式不需要输入问题：点「本地生成」直接按当前盘出模板解读
    if (engine === 'local' && effectiveLocalKind) { void askLocal(question); return; }
    const content = (question ?? q).trim();
    if (!content) return;
    const base = baseMsgs ?? msgs;
    const nextMsgs: Msg[] = [...base, { role: 'user', content }];
    setLastFailed(null);
    setMsgs(nextMsgs);
    setQ('');
    setText('');
    setErr('');
    setEta(0);
    setRetryInfo(null);
    setLoadedRecord(null);
    setStreaming(true);

    // 完整解读：客户端先检索随包古籍，把命中的原文片段随本次请求带上去。
    // 服务端只负责转发给模型，不读取服务器数据集，也不把片段落库。
    let refsText = '';
    if (mode === 'full') {
      const refMethod = resolveClientRefMethod(api, input);
      if (refMethod) {
        setNote('正在本机检索古籍资料…');
        try {
          const refs = await buildClientShushuReferences(
            refMethod,
            content,
            buildClientRefFacts(refMethod, input, localResult, content),
            { full: true, xiangKind: String(input.xiangKind || '') },
          );
          refsText = refs.text;
        } catch { /* 资料缺失不阻断解读 */ }
      }
    }

    const ctrl = new AbortController();
    abortRef.current = ctrl;
    let acc = '';
    let finished = false;
    let timedOut = false;
    let watchdog: number | null = null;
    const armWatchdog = () => {
      if (watchdog) window.clearTimeout(watchdog);
      watchdog = window.setTimeout(() => { timedOut = true; ctrl.abort(); }, mode === 'fast' ? 170000 : 580000);
    };
    armWatchdog();

    try {
      const res = await fetch(api, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...(await authHeadersAsync()) },
        body: JSON.stringify({ input, messages: nextMsgs, model, mode, refsText, followUp: nextMsgs.some((m) => m.role === 'assistant' && m.content.trim().length > 0) }),
        signal: ctrl.signal,
      });
      if (!res.ok || !res.body) throw new Error(`HTTP ${res.status}`);

      const reader = res.body.getReader();
      const dec = new TextDecoder();
      let buf = '';

      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        armWatchdog();
        buf += dec.decode(value, { stream: true });
        const lines = buf.split('\n');
        buf = lines.pop() || '';
        for (const line of lines) {
          const s = line.trim();
          if (!s.startsWith('data:')) continue;
          const payload = s.slice(5).trim();
          if (!payload || payload === '[DONE]') continue;
          try {
            const obj = JSON.parse(payload);
            if (obj.meta) {
              if (obj.meta.label) setUsedModel(String(obj.meta.label));
              else if (obj.meta.model) setUsedModel(String(obj.meta.model));
              if (obj.meta.retry) setRetryInfo(obj.meta.retry);
              else setRetryInfo(null);
              if (obj.meta.eta) setEta(Number(obj.meta.eta));
              if (obj.meta.fallbackToSmart) setNote('这个不能用，正在切换智能…');
              if (obj.meta.unavailable) setNote('这个不能用，暂时没有可用模型');
            }
            if (obj.delta?.text) {
              setNote('');
              acc += obj.delta.text;
              setText(acc);
            }
          } catch { /* 忽略无法解析的行 */ }
        }
      }

      if (acc.trim()) {
        const finalMsgs: Msg[] = [...nextMsgs, { role: 'assistant', content: acc }];
        setMsgs(finalMsgs);
        setText('');
        saveCompleted(finalMsgs, acc);
        finished = true;
      } else if (!ctrl.signal.aborted) {
        setErr('模型这次没有返回内容，可以点“重新生成”再试。');
        setLastFailed({ mode: 'ai', question: content, base });
      }
    } catch {
      if (timedOut) {
        setErr('等待超时，已停止；可以点“重新生成”再试。');
        setLastFailed({ mode: 'ai', question: content, base });
      } else if (!ctrl.signal.aborted) {
        setErr('连接模型失败，可以点“重新生成”再试。');
        setLastFailed({ mode: 'ai', question: content, base });
      }
    } finally {
      if (watchdog) window.clearTimeout(watchdog);
      if (!finished && acc.trim()) {
        setMsgs((m) => [...m, { role: 'assistant', content: acc }]);
        setText('');
      }
      setStreaming(false);
      abortRef.current = null;
    }
  };

  const retryLast = () => {
    if (!lastFailed || streaming) return;
    const { mode, question, base } = lastFailed;
    setLastFailed(null);
    setErr('');
    setNote('');
    if (mode === 'local') void askLocal(question, base);
    else void ask(question, base);
  };

  /** 头部「重新生成」：保留当前提问，砍掉最后一轮回答后重跑。 */
  const regenerateLast = () => {
    if (streaming || disabled) return;
    const lastUser = [...msgs].reverse().find((m) => m.role === 'user' && !m.hidden);
    if (!lastUser) {
      if (effectiveLocalKind) void askLocal('完整解读', []);
      return;
    }
    const at = msgs.lastIndexOf(lastUser);
    const base = at >= 0 ? msgs.slice(0, at) : [];
    setErr('');
    setNote('');
    setLastFailed(null);
    if (engine === 'local' && effectiveLocalKind) void askLocal(lastUser.content, base);
    else void ask(lastUser.content, base);
  };

  /** 行内轻量 markdown：**加粗**；React 文本节点自动转义，无 XSS 面 */
  const inlineBold = (line: string, keyBase: string) => {
    const parts = line.split(/\*\*(.+?)\*\*/g);
    return parts.map((p, i) => (i % 2 === 1
      ? <strong key={`${keyBase}-${i}`} style={{ fontWeight: 700, color: 'var(--tx-0)' }}>{p}</strong>
      : <span key={`${keyBase}-${i}`}>{p}</span>));
  };

  const bubble = (content: string, role: 'user' | 'assistant', key: number | string) => {
    const isUser = role === 'user';
    return (
      <div key={key} style={{ display: 'flex', flexDirection: 'column', alignItems: isUser ? 'flex-end' : 'flex-start', gap: 5 }}>
        {/* 角色浮动标签 */}
        <span style={{
          fontSize: 10, letterSpacing: '0.18em', fontWeight: 600, padding: '2px 9px', borderRadius: 999,
          color: isUser ? 'var(--ac)' : 'var(--tx-3)',
          border: `1px solid ${isUser ? 'var(--ac-bdr)' : 'var(--border-soft)'}`,
          background: 'var(--bg-1)',
        }}>
          {isUser ? '我' : 'AI'}
        </span>
        <div style={{
          maxWidth: '94%',
          background: isUser ? 'var(--ac-bg)' : 'var(--bg-card)',
          border: `1px solid ${isUser ? 'var(--ac-bdr)' : 'var(--border-soft)'}`,
          borderRadius: isUser ? '14px 14px 4px 14px' : '14px 14px 14px 4px',
          padding: '10px 13px',
          fontSize: 13.5,
          lineHeight: 1.85,
          color: 'var(--tx-1)',
          whiteSpace: 'pre-wrap',
          wordBreak: 'break-word',
          boxShadow: '0 1px 8px rgba(0,0,0,0.06)',
        }}>
          {content.split('\n').map((raw, i) => {
            const line = raw.replace(/\s+$/, '');
            const t = line.trim();
            if (!t) return <div key={i} style={{ height: 7 }} />;
            if (isUser) return <div key={i}>{line}</div>;
            // 轻量 markdown：分隔线 / 标题（### 或【】）/ 列表 / 加粗
            if (/^-{3,}$/.test(t)) return <div key={i} style={{ height: 1, background: 'var(--bdr)', margin: '10px 0' }} />;
            const h = /^#{1,4}\s*(.*)$/.exec(t);
            if (h || /^【.+?】/.test(t)) {
              return (
                <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 7, fontWeight: 700, color: 'var(--ac)', fontSize: 14, marginTop: i ? 12 : 0 }}>
                  <span aria-hidden style={{ width: 3, height: 13, borderRadius: 2, background: 'var(--ac)', flexShrink: 0 }} />
                  <span>{h ? h[1] : t}</span>
                </div>
              );
            }
            const li = /^[-*]\s+(.*)$/.exec(t);
            if (li) {
              return (
                <div key={i} style={{ display: 'flex', gap: 7, marginTop: i ? 3 : 0 }}>
                  <span aria-hidden style={{ color: 'var(--ac)', flexShrink: 0, fontWeight: 700 }}>·</span>
                  <span>{inlineBold(li[1], `${i}l`)}</span>
                </div>
              );
            }
            return <div key={i} style={{ marginTop: i ? 3 : 0 }}>{inlineBold(line, String(i))}</div>;
          })}
        </div>
      </div>
    );
  };

  const quickChip = (k: string, i: number) => {
    const hovered = hoverQuick === i;
    return (
      <button key={k} type="button" onClick={() => ask(k)} disabled={disabled}
        onMouseEnter={() => setHoverQuick(i)} onMouseLeave={() => setHoverQuick((h) => (h === i ? null : h))}
        style={{
          fontSize: 11.5, color: 'var(--ac)', borderRadius: 999, padding: '5px 12px', cursor: disabled ? 'not-allowed' : 'pointer',
          border: `1px solid ${hovered ? 'var(--ac)' : 'var(--border-soft)'}`,
          background: hovered ? 'var(--ac-bg)' : 'transparent',
          fontWeight: 500, transition: 'all 0.15s ease',
        }}>
        {k}
      </button>
    );
  };

  return (
    <div className="ui-card ui-card--ink relative flex flex-col h-[88dvh] min-h-[560px] lg:h-[calc(100dvh_-_64px)] lg:min-h-[820px] overflow-hidden">
      {/* ── 头部：徽标 + 状态 + 模型选择 ── */}
      <div className="ds-press flex-shrink-0 px-4 py-3" style={{ borderBottom: '1px solid var(--bdr)', background: 'var(--bg-card)' }}>
        <div className="ds-press flex flex-wrap items-center justify-between gap-x-3 gap-y-2">
          <div className="ds-press flex items-center gap-2.5 min-w-0">
            <span aria-hidden className="ds-press flex-shrink-0 flex items-center justify-center"
              style={{ width: 26, height: 26, borderRadius: '50%', background: 'var(--ac-bg)', border: '1px solid var(--ac-bdr)', color: 'var(--ac)', fontSize: 13 }}>
              ✦
            </span>
            <div className="ds-press min-w-0">
              <div style={{ fontSize: 13, letterSpacing: '0.2em', color: 'var(--ac)', fontWeight: 600 }}>AI 解读</div>
              <div className="ds-press flex items-center gap-1.5 flex-wrap" style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 2 }}>
                {streaming ? (
                  retryInfo ? (
                    <>
                      <span style={chip('dim')}>限流重试</span>
                      <span>第 {retryInfo.n}/{retryInfo.max} 次（{Math.round(retryInfo.waitMs / 1000)}s 后重发）</span>
                    </>
                  ) : (
                    <span className="ds-press animate-pulse">正在生成 · 已 {elapsed}s（${etaRangeText(mode === 'fast' ? 'fast' : 'full', elapsed)}）</span>
                  )
                ) : (
                  usedModel ? 'AI 生成 · ' + usedModel + ' · 仅供娱乐参考' : '盘面由本地引擎计算 · AI 内容仅供传统文化参考'
                )}
              </div>
            </div>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexShrink: 0, maxWidth: '100%' }}>
            <InsightHistoryButton count={scopeRecords.length} onClick={() => setHistoryOpen(true)} disabled={streaming} />
            <button type="button" onClick={regenerateLast} disabled={streaming || disabled || msgs.length === 0}
              title="重新生成上一条回答" aria-label="重新生成上一条回答"
              style={{ width: 30, height: 30, borderRadius: '50%', border: '1px solid var(--bdr)', background: 'transparent', color: 'var(--tx-3)', fontSize: 15, cursor: streaming || msgs.length === 0 ? 'default' : 'pointer', opacity: streaming || msgs.length === 0 ? 0.35 : 1 }}>
              ↻
            </button>
            <div style={{ width: 'min(200px, 52vw)', maxWidth: '100%', flexShrink: 1, minWidth: 136 }}>
              <ModelPicker value={model} onChange={changeModel} storageKey={storageKey} disabled={streaming || engine === 'local'} endpoint={vision ? 'vision' : 'models'} />
            </div>
          </div>
        </div>
        {/* 两个显式动作：AI 解读 / 查找数据；再下面才是本地·快速·完整 */}
        <div className="ds-press" style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8, marginTop: 10 }}>
          <button type="button"
            onClick={() => { if (streaming || disabled) return; void ask(q.trim() || '完整解读'); }}
            disabled={streaming || disabled}
            style={{
              height: 38, borderRadius: 10, cursor: streaming || disabled ? 'not-allowed' : 'pointer',
              border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)',
              fontSize: 12.5, letterSpacing: '0.12em', fontWeight: 600, opacity: streaming || disabled ? 0.55 : 1,
            }}>
            AI 解读
          </button>
          <Link href={`/knowledge-bases?q=${encodeURIComponent(chartLabel || insightScope.label)}`}
            style={{
              height: 38, borderRadius: 10, display: 'flex', alignItems: 'center', justifyContent: 'center',
              border: '1px solid var(--bdr)', background: 'transparent', color: 'var(--tx-2)',
              fontSize: 12.5, letterSpacing: '0.12em', textDecoration: 'none',
            }}>
            查找数据
          </Link>
        </div>
        <InterpretModeSwitch
          value={activeMode}
          onChange={pickMode}
          disabled={streaming}
          allowLocal={!!effectiveLocalKind}
          allowFull={allowFull}
          style={{ marginTop: 8 }}
        />
      </div>

      {/* ── 对话区 ── */}
      <div ref={outRef}
        className="zv-18 ds-press flex flex-col gap-3.5 px-4 py-4 mx-auto w-full"
        style={{ flex: 1, minHeight: 0, overflowY: 'auto', width: '100%' }}
        onScroll={() => {
          const el = outRef.current; if (!el) return;
          const dist = el.scrollHeight - el.scrollTop - el.clientHeight;
          const nextPinned = dist < 30;   // 一行内恢复跟随
          const nextJumpable = dist > 90; // 超三行出现「跳至最新」
          if (nextPinned !== pinnedRef.current) {
            pinnedRef.current = nextPinned;
            setPinned(nextPinned);
          }
          if (nextJumpable !== jumpableRef.current) {
            jumpableRef.current = nextJumpable;
            setJumpable(nextJumpable);
          }
        }}>
        {loadedRecord && (
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 10.5, color: 'var(--tx-3)', paddingBottom: 2 }}>
            <span aria-hidden style={{ width: 5, height: 5, borderRadius: 99, background: 'var(--ac)', opacity: 0.7 }} />
            正在查看本地记录 · {formatRecordTime(loadedRecord.ts)} · 可直接继续追问
          </div>
        )}
        {msgs.length === 0 && !text && (
          <div style={{ fontSize: 12.5, color: 'var(--tx-3)', lineHeight: 1.9 }}>
            盘已排好。可以直接问一个具体问题，也可以让我做一次解读。
            <span style={{ color: 'var(--tx-2)' }}>快速不少于 1000 字、约 1～1.5 分钟；{allowFull ? '完整不少于 5000 字、约 4～6 分钟（不足自动续写）' : '该盘暂无数据参考，完整解读未开放'}；支持输出完成后继续在下方追问。</span>
            {quick.length > 0 && (
              <div className="ds-press flex flex-wrap gap-2 mt-3">
                {quick.map((k, i) => quickChip(k, i))}
              </div>
            )}
            {scopeRecords.length > 0 && (
              <button
                type="button"
                onClick={() => setHistoryOpen(true)}
                style={{ marginTop: 10, background: 'transparent', border: 'none', color: 'var(--tx-3)', fontSize: 11.5, cursor: 'pointer', textDecoration: 'underline', textUnderlineOffset: 3 }}
              >
                查看上次解读（本机 {scopeRecords.length} 条）
              </button>
            )}
          </div>
        )}
        {msgs.map((m, i) => (m.hidden ? null : bubble(m.content, m.role, i)))}
        {streaming && text && bubble(text, 'assistant', 'live')}
        {streaming && !text && (
          <div className="ds-press flex flex-col gap-2" aria-label="正在请求模型">
            <span className="ds-press flex items-center gap-2" style={{ fontSize: 12, color: 'var(--tx-3)' }}>
              <span className="spin-ring" /> 正在请求模型…
            </span>
            <div className="ds-press flex flex-col gap-1.5" aria-hidden>
              <div className="skel" style={{ width: '92%', height: 11 }} />
              <div className="skel" style={{ width: '76%', height: 11 }} />
              <div className="skel" style={{ width: '86%', height: 11 }} />
              <div className="skel" style={{ width: '58%', height: 11 }} />
            </div>
          </div>
        )}
        {note && (
          <div className="ds-press flex items-start gap-2" style={{ fontSize: 12.5, color: 'var(--tx-3)', border: '1px solid var(--bdr)', background: 'var(--bg-1)', borderRadius: 12, padding: '9px 11px' }}>
            <span aria-hidden className="ds-press flex-shrink-0 flex items-center justify-center"
              style={{ width: 16, height: 16, borderRadius: '50%', border: '1px solid var(--bdr-med)', fontSize: 10, fontWeight: 700, marginTop: 1 }}>i</span>
            <span>{note}</span>
          </div>
        )}
        {err && (
          <div className="ds-press" style={{ border: '1px solid var(--bdr-med)', background: 'var(--bg-2)', borderRadius: 14, padding: '12px 13px' }}>
            <div className="flex items-start gap-2.5">
              <span aria-hidden className="flex-shrink-0 flex items-center justify-center"
                style={{ width: 20, height: 20, borderRadius: '50%', border: '1px solid var(--bdr-med)', color: 'var(--tx-3)', fontSize: 11, fontWeight: 700 }}>!</span>
              <div style={{ minWidth: 0, flex: 1 }}>
                <div style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--tx-1)', marginBottom: 3 }}>这次没有生成出来</div>
                <div style={{ fontSize: 11.5, lineHeight: 1.7, color: 'var(--tx-3)' }}>{err}</div>
              </div>
            </div>
            <div className="flex flex-wrap items-center gap-2" style={{ marginTop: 10, paddingLeft: 30 }}>
              <button type="button" onClick={retryLast} disabled={streaming}
                style={{ height: 30, padding: '0 14px', borderRadius: 999, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)', fontSize: 11.5, fontWeight: 600, cursor: streaming ? 'default' : 'pointer' }}>
                重新生成
              </button>
              {effectiveLocalKind && engine !== 'local' && (
                <button type="button" onClick={() => { pickMode('local'); setErr(''); window.setTimeout(() => { void askLocal(lastFailed?.question || '完整解读', lastFailed?.base); }, 0); }} disabled={streaming}
                  style={{ height: 30, padding: '0 14px', borderRadius: 999, border: '1px solid var(--bdr)', background: 'transparent', color: 'var(--tx-2)', fontSize: 11.5, cursor: streaming ? 'default' : 'pointer' }}>
                  改用本地解读
                </button>
              )}
            </div>
          </div>
        )}
        {jumpable && (
          <button type="button" className="jump-latest"
            onClick={() => {
              const el = outRef.current;
              if (el) el.scrollTop = el.scrollHeight;
              pinnedRef.current = true;
              jumpableRef.current = false;
              setPinned(true);
              setJumpable(false);
            }}>
            ↓ 跳至最新
          </button>
        )}
      </div>

      {/* ── 输入区：浮动标签 + 大发送键 ── */}
      <div className="ds-press flex-shrink-0 px-3 pt-4 pb-3 flex items-stretch gap-2.5" style={{ borderTop: '1px solid var(--bdr)' }}>
        <div className="zw-float" data-float={qFocus || q.length > 0 ? '1' : '0'}>
          <span className="zw-float-label" style={{ background: 'var(--bg-card)' }}>继续追问</span>
          <textarea
            value={q}
            onChange={(e) => setQ(e.target.value)}
            onFocus={() => setQFocus(true)}
            onBlur={() => setQFocus(false)}
            onCompositionStart={() => { composingRef.current = true; }}
            onCompositionEnd={() => { composingRef.current = false; composeEndAtRef.current = Date.now(); }}
            onKeyDown={(e) => {
              if (e.key !== 'Enter') return;
              // IME 候选框未关闭（或选完字 0.5s 内）的回车只算选字，不发送
              const composing = composingRef.current || (e.nativeEvent as KeyboardEvent & { isComposing?: boolean }).isComposing;
              if (composing || Date.now() - composeEndAtRef.current < 500) return;
              if (e.metaKey || e.ctrlKey) { e.preventDefault(); ask(); }
            }}
            rows={3}
            placeholder={engine === 'local' ? '本地模式直接生成；切到快速 / 完整可自由追问' : placeholder}
            disabled={disabled || engine === 'local'}
            aria-label="继续追问"
            style={{
              resize: 'none', background: 'var(--bg-card)', color: 'var(--tx-0)',
              border: `1px solid ${qFocus ? 'var(--ac-bdr)' : 'var(--border-soft)'}`,
              boxShadow: qFocus ? '0 0 0 1px var(--ac-bdr), 0 0 0 4px var(--ac-bg)' : 'none',
              borderRadius: 13, padding: '12px 12px 10px',
              minHeight: 94, width: '100%',
              fontSize: 13, lineHeight: 1.6, outline: 'none',
              transition: 'border-color 0.15s ease, box-shadow 0.15s ease',
              opacity: engine === 'local' ? 0.6 : 1,
            }}
          />
        </div>
        {streaming ? (
          <button type="button" onClick={stop}
            style={{ flexShrink: 0, alignSelf: 'stretch', display: 'flex', alignItems: 'center', justifyContent: 'center', minWidth: 76, padding: '0 14px', borderRadius: 13, border: '1px solid var(--border-soft)', background: 'transparent', color: 'var(--tx-2)', fontSize: 12.5, cursor: 'pointer' }}>
            停止
          </button>
        ) : (
          <button type="button" onClick={() => ask()} disabled={disabled || (engine === 'ai' && !q.trim())}
            onMouseEnter={() => setHoverAsk(true)} onMouseLeave={() => setHoverAsk(false)}
            className="ds-press ds-btn-primary"
            style={{
              flexShrink: 0, alignSelf: 'stretch', display: 'flex', alignItems: 'center', justifyContent: 'center',
              minWidth: 86, borderRadius: 13,
            }}>
            {engine === 'local' ? '本地生成' : '解读'}
          </button>
        )}
      </div>

      <InsightHistoryDrawer
        open={historyOpen}
        records={scopeRecords}
        currentChartKey={chartKey}
        scopeLabel={insightScope.label}
        onClose={() => setHistoryOpen(false)}
        onLoad={loadRecord}
        onDelete={(id) => setRecords(removeInsightRecord(id))}
        onClear={() => setRecords(clearInsightRecords(insightScope.scope))}
      />
    </div>
  );
}
