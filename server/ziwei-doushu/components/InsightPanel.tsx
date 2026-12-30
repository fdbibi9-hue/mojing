'use client';
import Link from 'next/link';
import { etaRangeText } from '@/lib/ai/eta-format';
import { useState, useRef, useEffect } from 'react';
import { authHeadersAsync } from '@/lib/client/api-key';
import { localInsightText } from '@/lib/local-insight/client';
import { chargePoints } from '@/lib/client/points';
import { motion, AnimatePresence } from 'framer-motion';
import ModelPicker from './ModelPicker';
import InterpretModeSwitch, { type InterpretMode } from './InterpretModeSwitch';
import InsightHistoryDrawer, { InsightHistoryButton } from './InsightHistoryDrawer';
import { birthChartKey, birthChartLabel, clearInsightRecords, formatRecordTime, readInsightRecords, removeInsightRecord, saveInsightRecord, type InsightRecord } from '@/lib/ai/insight-records';
import type { ZiweiChart } from '@/lib/ziwei/types';

interface Message {
  role: 'user' | 'assistant';
  content: string;
  hidden?: boolean; // don't show user bubble for auto/topic messages
  model?: string;   // which model produced this answer
  fallback?: boolean; // 首选模型失败后由降级候选作答
  retried?: number;  // 同一模型限流重试 N 次后成功
  v4Ref?: boolean;  // 本次回答带 数据参考
  refs?: RefStats;  // 本次回答检索到的本地资料条数
}

/** 后端 meta.refs：本地资料命中统计 */
interface RefStats {
  classics: number;
  tianji: number;
  quotes: number;
  heming: number;
  renji: number;
  fengshui: number;
  stars: number;
  chars?: number;
}

/** 进度条阶段：等待首字节 → 流式生成 → 完成 / 失败 */
type Phase = 'idle' | 'waiting' | 'streaming' | 'done' | 'error';

interface InsightPanelProps {
  chart: ZiweiChart;
}

const TOPICS = [
  { key: 'overview',     label: '性格' },
  { key: 'love',        label: '人际' },
  { key: 'career',      label: '职业' },
  { key: 'wealth',      label: '消费' },
  { key: 'health',      label: '习惯' },
  { key: 'personality', label: '成长' },
] as const;

/** 模型清单单一来源是 /api/models（读 .env.local 的 AI_1/AI_2_MODELS）。
 *  8 个模型平级无顺序，点谁用谁（后端把选中的提到最前，失败仍自动兜底）；
 *  这里只留展示名映射与接口失败时的兑底清单。 */
const FALLBACK_MODELS = [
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

type ModelOption = { id: string; label: string; hint: string; smart?: boolean };

/** 专题 key → 短标签（本地引擎卡片标题） */
const TOPIC_LABELS: Record<string, string> = {
  overview: '性格速览',
  love: '相处风格',
  career: '职业风格',
  wealth: '消费与投入',
  health: '身心节奏',
  growth: '成长功课',
};


const TOPIC_PROMPTS: Record<string, string> = {
  overview: `请生成「性格趣味速览」，按以下结构输出（定位：传统文化娱乐内容，只描述性格与风格倾向，不预测未来）：

**【命格定性】**
用一句话概括这个命盘的核心格局与命主气质。

**【主星解读】**
命宫主星的核心特质，引用倪海厦原话或观点。

**【三方四正】**
财、官、迁三宫的联动分析及整体格局。

**【传统术语说明】**
简述本盘大限术语的传统文化含义（不预测运势吉凶）。

**【优势与注意】**
命盘天赋优势，以及需要注意的风险或功课。`,

  love: `请从性格与相处风格角度做趣味分析（传统文化娱乐定位，不预测姻缘），按以下结构输出：

**【感情格局】**
一句话概括在亲密关系中的风格基调。

**【夫妻宫分析】**
夫妻宫主星、四化，以及倪海厦体系的具体解读。

**【三方联动】**
相关宫位对感情的影响。

**【相处风格小结】**
总结沟通与相处中的风格特点（不预测姻缘与婚期）。

**【实际建议】**
具体可行的感情建议。`,

  career: `请从职业风格与做事方式角度做趣味分析（传统文化娱乐定位），按以下结构输出：

**【事业格局】**
一句话概括做事风格基调。

**【官禄宫分析】**
官禄宫主星、四化，以及倪师对这种配置的判断。

**【财帛宫联动】**
财运与事业的关系，对资源使用的风格倾向描述（仅供娱乐）。

**【职业风格小结】**
总结适配的工作方式（不预测升迁与具体事件）。

**【实际建议】**
适合的方向、行业与策略。`,

  wealth: `请从金钱观与消费风格做趣味分析（传统文化娱乐定位，不构成任何理财建议），按以下结构输出：

**【财运格局】**
一句话概括金钱使用风格。

**【财帛宫分析】**
财帛宫主星、四化，对金钱的态度与规划风格（仅供娱乐）。

**【田宅宫（财库）】**
储蓄与置物风格倾向（仅供娱乐）。

**【消费风格小结】**
总结消费与规划倾向（不预测盈亏）。

**【生活习惯建议】**
仅供参考的消费习惯建议。`,

  health: `请从生活习惯角度做趣味提示（传统文化娱乐定位，非医疗建议），按以下结构输出：

**【疾厄宫主星】**
疾厄宫星曜与健康含义。

**【生活节奏】**
结合传统养生文化聊生活习惯（不诊断、不判断疾病风险）。

**【作息风格】**
描述本盘对应的精力节奏倾向（不预测健康事件）。

**【预防建议】**
具体注意事项与养生方向。`,

  personality: `请深度解析性格特质，按以下结构输出：

**【命宫主星性格】**
命宫主星的核心性格特质，引用倪师原话。

**【三方性格综合】**
财、官、迁三宫对性格的影响，全貌描绘。

**【人际关系模式】**
与他人互动方式、待人处世风格。

**【优势与人生课题】**
天赋优势，以及需要面对的人生功课。`,
};

/** Render AI markdown: **【Title】** → gold header, **bold** → strong */
function AiContent({ text, streaming }: { text: string; streaming?: boolean }) {
  const lines = text.split('\n');
  return (
    <div className="space-y-0.5">
      {lines.map((line, i) => {
        const sectionMatch = line.match(/^\*\*【(.+?)】\*\*$/) || line.match(/^【(.+?)】\*?\*?/);
        if (sectionMatch) {
          return (
            <div key={i} className="pt-4 pb-1 first:pt-0 flex items-center gap-2">
              <span aria-hidden className="flex-shrink-0 rounded-full" style={{ width: 3, height: 13, background: 'var(--ac)' }} />
              <span className="text-[15px] font-semibold tracking-wide" style={{ color: 'var(--ac)' }}>
                【{sectionMatch[1]}】
              </span>
            </div>
          );
        }
        if (line.trim() === '') return <div key={i} className="h-1.5" />;
        if (/^-{3,}$/.test(line.trim())) {
          return <div key={i} className="my-2" style={{ height: 1, background: 'var(--bdr)' }} />;
        }
        const li = /^[-*]\s+(.*)$/.exec(line.trim());
        const parts = (li ? li[1] : line).split(/\*\*(.+?)\*\*/);
        const body = parts.map((part, j) =>
          j % 2 === 0
            ? part
            : <strong key={j} className="font-medium" style={{ color: 'var(--tx-0)' }}>{part}</strong>
        );
        if (li) {
          return (
            <div key={i} className="flex gap-2 text-[16px] leading-[1.8]" style={{ color: 'var(--tx-2)' }}>
              <span aria-hidden className="flex-shrink-0" style={{ color: 'var(--ac)', fontWeight: 700 }}>·</span>
              <span>{body}</span>
            </div>
          );
        }
        return (
          <div key={i} className="text-[16px] leading-[1.8]" style={{ color: 'var(--tx-2)' }}>{body}</div>
        );
      })}
      {streaming && (
        <span
          className="inline-block w-1.5 h-4 ml-0.5 animate-pulse rounded-sm align-middle"
          style={{ background: 'var(--ac)', opacity: 0.6 }}
        />
      )}
    </div>
  );
}

export default function InsightPanel({ chart }: InsightPanelProps) {
  const [messages, setMessages] = useState<Message[]>([]);
  const [records, setRecords] = useState<InsightRecord[]>([]);
  const [historyOpen, setHistoryOpen] = useState(false);
  const [loadedRecord, setLoadedRecord] = useState<InsightRecord | null>(null);
  const chartKey = birthChartKey(chart.birthInfo);
  const chartLabel = birthChartLabel(chart.birthInfo);
  const scopeRecords = records.filter((r) => r.scope === 'ziwei');
  const [input, setInput] = useState('');
  const [inputFocus, setInputFocus] = useState(false);
  const [loading, setLoading] = useState(false);
  // 空串 = 还没点过专题（不自动生成，避免起盘就消耗上游额度）
  const [activeTopic, setActiveTopic] = useState<string>('');
  const [phase, setPhase] = useState<Phase>('idle');
  // 数据参考准备提示 + 已等待秒数（长耗时任务给用户预估）
  const [prepNote, setPrepNote] = useState('');
  const [elapsed, setElapsed] = useState(0);
  const [progress, setProgress] = useState(0);
  const [chars, setChars] = useState(0);
  const [model, setModel] = useState<string>(FALLBACK_MODELS[0].id);
  const [modelOptions, setModelOptions] = useState<ModelOption[]>([...FALLBACK_MODELS]);
  const [smartBusy, setSmartBusy] = useState(false);     // 智能探测中
  const [smartNote, setSmartNote] = useState('');        // 智能探测结果提示
  // 解读模式：fast=基础数据+快模型（预计 ~20s）；full=全部资料完整解读
  const [mode, setMode] = useState<'fast' | 'full'>('fast'); // 默认快速（~20s 出结果）
  // 解读引擎：ai = 模型流式解读（快/完整）；local = 本地规则引擎（零模型、毫秒级）
  const [engine, setEngine] = useState<'ai' | 'local'>('ai');
  // 三选一：本地 = 本地规则引擎；快速/完整 = AI 的两种资料深度
  const activeMode: InterpretMode = engine === 'local' ? 'local' : mode;
  const pickMode = (m: InterpretMode) => {
    if (m === 'local') { setEngine('local'); return; }
    setEngine('ai');
    setMode(m);
  };
  const [eta, setEta] = useState(0);
  // 中文输入防误发 + 智能滚动跟随
  const composingRef = useRef(false);
  const composeEndAtRef = useRef(0);
  const [pinned, setPinned] = useState(true);
  const [jumpable, setJumpable] = useState(false);
  // 滚动状态用 ref 去重，避免每个 scroll 事件都触发一次 React 渲染
  const pinnedRef = useRef(true);
  const jumpableRef = useRef(false);
  const scrollRaf = useRef<number | null>(null);
  const [answerMeta, setAnswerMeta] = useState<{ model: string; rank?: number } | null>(null);
  const [retryInfo, setRetryInfo] = useState<{ n: number; max: number; waitMs: number } | null>(null);
  const [stats, setStats] = useState<{ ttft: number; cps: number } | null>(null);
  const doneTimer = useRef<number | null>(null);
  const messagesRef = useRef<Message[]>([]); // always-current copy for closures
  const loadingRef = useRef(false);
  const scrollRef = useRef<HTMLDivElement>(null);
  const reqStart = useRef(0); // 本次请求发出时刻，用来算首字延迟
  const firstAt = useRef(0);  // 本次请求首字到达时刻

  // Keep refs in sync
  useEffect(() => { messagesRef.current = messages; }, [messages]);
  useEffect(() => { loadingRef.current = loading; }, [loading]);

  // 本地记录只在客户端读取，服务端渲染时保持空列表
  useEffect(() => { setRecords(readInsightRecords()); }, []);

  // 记住上次点选的模型（localStorage），刷新/重开页面不丢
  useEffect(() => {
    try {
      const saved = localStorage.getItem('zwModel');
      if (saved && modelOptions.some(m => m.id === saved)) setModel(saved);
    } catch { /* private mode 等 */ }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // 拉取服务端模型清单（单一来源：.env.local）；拉不到就用上面的兑底清单
  useEffect(() => {
    let alive = true;
    fetch('/api/models')
      .then(r => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
      .then((d: { models: ModelOption[] }) => {
        if (!alive || !Array.isArray(d.models) || d.models.length === 0) return;
        setModelOptions(d.models);
        setModel(cur => {
          try {
            const saved = localStorage.getItem('zwModel');
            if (saved && d.models.some(m => m.id === saved)) return saved;
          } catch { /* ignore */ }
          return d.models.some(m => m.id === cur) ? cur : d.models[0].id;
        });
      })
      .catch(() => { /* 保持兑底清单 */ });
    return () => { alive = false; };
  }, []);

  // 智能滚动跟随：仅离底一行内跟随；用户上滚立刻停。
  // 流式文本每几毫秒就更新一次，不能每次都同步读取 scrollHeight / 写 scrollTop，
  // 否则主线程被强制布局拖住，手指滑动会明显发涩。这里合并到下一帧执行，
  // 并在帧内再确认一次“仍处于跟随状态”。
  useEffect(() => {
    if (!pinned) return;
    if (scrollRaf.current !== null) cancelAnimationFrame(scrollRaf.current);
    scrollRaf.current = requestAnimationFrame(() => {
      scrollRaf.current = null;
      if (!pinnedRef.current) return;
      const el = scrollRef.current;
      if (el) el.scrollTop = el.scrollHeight;
    });
    return () => {
      if (scrollRaf.current !== null) {
        cancelAnimationFrame(scrollRaf.current);
        scrollRaf.current = null;
      }
    };
  }, [messages, pinned]);

  // 等首字节（最长 45s）期间让进度条自己慢慢挪，避免看起来卡死
  useEffect(() => {
    if (phase !== 'waiting') return;
    setElapsed(0);
    const id = window.setInterval(() => {
      setProgress(p => (p >= 26 ? p : p + (26 - p) * 0.06));
      setElapsed(e => e + 1);
    }, 1000);
    return () => window.clearInterval(id);
  }, [phase]);

  // 卸载时清掉收尾定时器
  useEffect(() => () => {
    if (doneTimer.current) window.clearTimeout(doneTimer.current);
  }, []);

  // 不在挂载时自动生成；命盘上的点击（宫位/四化）只做盘面展示，不调用 AI。
  // AI 仅由面板内的显式操作触发：专题按钮 / 开始解读 / 追问 / 重新生成。

  const finishProgress = (ok: boolean) => {
    if (doneTimer.current) window.clearTimeout(doneTimer.current);
    setPhase(ok ? 'done' : 'error');
    setProgress(100);
    // 成功状态短暂显示后回到 idle；失败状态必须保留，否则「重试」按钮 3 秒后就消失，
    // 用户会以为模块没有重试入口。
    if (ok) {
      doneTimer.current = window.setTimeout(() => {
        setPhase('idle');
        setProgress(0);
      }, 1000);
    }
  };

  /** 一次回答完成后写入本机记录；不保存流式中途的半截内容 */
  const saveCompleted = (snapshot: Message[], answer: string) => {
    if (!answer.trim()) return;
    const hasAnswer = snapshot.some((m) => m.role === 'assistant' && m.content.trim());
    const finalSnapshot = hasAnswer ? snapshot : [...snapshot, { role: 'assistant' as const, content: answer }];
    const lastAssistant = [...finalSnapshot].reverse().find((m) => m.role === 'assistant');
    const lastVisibleUser = [...finalSnapshot].reverse().find((m) => m.role === 'user' && !m.hidden);
    const title = (lastVisibleUser?.content || TOPIC_LABELS[activeTopic] || '生成性格速览').replace(/\s+/g, ' ').slice(0, 48);
    setRecords(saveInsightRecord({
      scope: 'ziwei',
      scopeLabel: '紫微',
      chartKey,
      chartLabel,
      title,
      model: engine === 'local' ? '' : lastAssistant?.model || '智能',
      mode: engine === 'local' ? '本地规则' : mode === 'full' ? '完整' : '快速',
      messages: finalSnapshot.map((m) => ({ role: m.role, content: m.content, hidden: m.hidden })),
    }));
  };

  /** 等最后一次 setMessages 落到 DOM 后拿快照，避免保存到少一条的旧状态 */
  const scheduleSave = () => {
    window.setTimeout(() => {
      const snapshot = messagesRef.current;
      const last = [...snapshot].reverse().find((m) => m.role === 'assistant');
      if (last?.content) saveCompleted(snapshot, last.content);
    }, 160);
  };

  const loadRecord = (r: InsightRecord) => {
    setMessages(r.messages.map((m) => ({ role: m.role, content: m.content, hidden: m.hidden })));
    setLoadedRecord(r);
    setHistoryOpen(false);
    setActiveTopic('');
    setPhase('idle');
    setProgress(0);
    setChars(r.chars);
    setAnswerMeta(null);
    setRetryInfo(null);
    setPinned(true);
    window.setTimeout(() => {
      if (scrollRef.current) scrollRef.current.scrollTop = scrollRef.current.scrollHeight;
    }, 40);
  };

  const streamResponse = async (apiMessages: { role: 'user' | 'assistant'; content: string }[]) => {
    // 智能入口：只读运维面板手动探测后落盘的结果，自己绝不发探测请求。
    // 探测过→按结果选最快可用模型；没探测过→不传 model，走服务端兜底链。
    let sendModel = model;
    setEta(0);
    if (model === '__smart__') {
      // 智能：明确传 __smart__，服务端走“全文字池随机”，不能传空（空会落快速队列）
      sendModel = '__smart__';
      setSmartNote('');
    }
    // 客户端兜底：服务端正常情况下会在长文预算内结束（自动无缝续写）；
    // 这里再留一点余量，防止网络中断或代理挂住时永远转圈。
    const abortCtrl = new AbortController();
    let watchdog: number | null = null;
    const armWatchdog = () => {
      if (watchdog) window.clearTimeout(watchdog);
      watchdog = window.setTimeout(() => abortCtrl.abort(), mode === 'fast' ? 170000 : 580000);
    };
    armWatchdog();
    try {
      const res = await fetch('/api/interpret', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...(await authHeadersAsync()) },
        body: JSON.stringify({ chart, messages: apiMessages, model: sendModel, mode, followUp: apiMessages.some((m) => m.role === 'assistant' && m.content.trim().length > 0) }),
        signal: abortCtrl.signal,
      });
      if (res.status === 404) throw new Error('api-missing');
      if (!res.ok) throw new Error('unavailable');
      if (!res.body) throw new Error('no-stream');

      const reader = res.body.getReader();
      const decoder = new TextDecoder();
      let assistantText = '';
      let shownLen = 0; // 打字机已显示的字符数：上游数据进缓冲，匀速慢出
      // SSE 事件可能被 TCP 分包从中间截断，必须跨 chunk 缓冲，否则 JSON.parse 失败会丢字
      let sseBuf = '';

      setMessages(prev => [...prev, { role: 'assistant', content: '' }]);

      // 统一打字机：无论上游是一次性大块还是逐字小片，都按比例匀速显示
      const flushReveal = () => {
        const avail = assistantText.length - shownLen;
        if (avail <= 0) return;
        shownLen += Math.max(1, Math.ceil(avail * 0.07));
        const text = assistantText.slice(0, shownLen);
        setMessages(prev => {
          const updated = [...prev];
          const last = updated[updated.length - 1];
          if (last && last.role === 'assistant') {
            updated[updated.length - 1] = { ...last, content: text };
          }
          return updated;
        });
      };

      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        armWatchdog();
        sseBuf += decoder.decode(value, { stream: true });
        const lines = sseBuf.split('\n');
        sseBuf = lines.pop() || ''; // 最后一段可能不完整，留到下一个 chunk
        for (const line of lines) {
          if (!line.startsWith('data: ')) continue;
          const data = line.slice(6);
          if (data === '[DONE]') break;
          try {
            const obj = JSON.parse(data);
            if (obj.meta) {
              const meta = obj.meta as { model: string; rank?: number; v4?: { injected?: boolean }; refs?: RefStats; retry?: { n: number; max: number; waitMs: number }; retried?: number; fallbackToSmart?: boolean; unavailable?: boolean; from?: string; phase?: string; message?: string; loading?: boolean; eta?: number; mode?: string };
              // 限流重试状态：后端重试前推 meta.retry，重试成功/切回正文时清除
              if (meta.retry) setRetryInfo({ n: meta.retry.n, max: meta.retry.max, waitMs: meta.retry.waitMs });
              else setRetryInfo(null);
              if (meta.phase === 'dataset') {
                setPrepNote(meta.loading ? (meta.message || '正在加载数据参考与本地资料…') : '');
              } else if (meta.model) {
                setPrepNote('');
              }
              if (meta.fallbackToSmart) setSmartNote('这个不能用，正在切换智能…');
              if (meta.unavailable) setSmartNote('这个不能用，暂时没有可用模型');
              if (meta.eta) setEta(meta.eta);
              setAnswerMeta(meta);
              setMessages(prev => {
                const updated = [...prev];
                const last = updated[updated.length - 1];
                if (last && last.role === 'assistant') {
                  updated[updated.length - 1] = {
                    ...last,
                    model: meta.model,
                    fallback: (meta.rank ?? 1) > 1 && !meta.retry && !meta.retried,
                    retried: meta.retried ?? 0,
                    v4Ref: !!meta.v4?.injected,
                    refs: meta.refs,
                  };
                }
                return updated;
              });
              continue;
            }
            const delta = obj.delta?.text ?? '';
            if (delta) {
              assistantText += delta;
              setSmartNote('');
              const now = performance.now();
              if (!firstAt.current) firstAt.current = now;
              setPhase('streaming');
              setChars(assistantText.length);
              setStats({
                ttft: (firstAt.current - reqStart.current) / 1000,
                cps: assistantText.length / Math.max(0.4, (now - firstAt.current) / 1000),
              });
              // 按已生成字数渐近推进到 95%，收尾时再补满 100%
              setProgress(Math.min(95, 24 + 71 * (1 - Math.exp(-assistantText.length / 900))));
              // 正文不再直接上屏，由打字机匀速显示
            }
          } catch { /* skip */ }
        }
      }
      // 所有候选都失败时路由会推一段【解读未完成】正文，按失败收尾
      // 收尾前先等打字机把缓冲的正文全部匀速吐完
      await new Promise<void>((resolve) => {
        const tick = window.setInterval(() => {
          flushReveal();
          if (shownLen >= assistantText.length) {
            window.clearInterval(tick);
            resolve();
          }
        }, 40);
      });
      // 失败流只有两种前缀：【解读未完成】（全候选失败）与【模型名 暂不可用】（点选模型失败）。
      // 不能用 startsWith('【') 粗判——正常解读的小节标题就是以【开头的。
      // 新版后端不再输出任何报错正文，空内容同样按“这个不能用”收尾。
      const failed = !assistantText.trim() ||
        /^【(解读未完成|合盘未完成)/.test(assistantText) ||
        /^【\S+ 暂不可用】/.test(assistantText);
      if (!assistantText.trim()) setSmartNote('这个不能用，暂时没有可用模型');
      finishProgress(!failed);
      if (failed) {
        // 失败时不保留空白 AI 气泡，统一由下方错误卡提供「重试」入口。
        setMessages(prev => {
          const t = [...prev];
          if (t[t.length - 1]?.role === 'assistant' && !t[t.length - 1].content.trim()) t.pop();
          return t;
        });
      }
      if (!failed) scheduleSave();
    } catch (e) {
      finishProgress(false);
      setSmartNote(abortCtrl.signal.aborted
        ? '等待超时，已停止；请点“重新生成”再试。'
        : '这个不能用，请稍后再试。');
      // 静默：接口 404 时也只移除空消息，不向用户展示报错文案
      setMessages(prev => { const t = [...prev]; if (t[t.length - 1]?.role === 'assistant' && !t[t.length - 1].content) t.pop(); return t; });
    } finally {
      if (watchdog) window.clearTimeout(watchdog);
      setLoading(false);
      loadingRef.current = false;
    }
  };

  // 本地引擎：客户端规则库直接生成（毫秒级、断网可用），结果作为一条 assistant 消息注入
  const runLocalInsight = async (topicKey: string, topicLabel: string, userMsg?: Message) => {
    if (loadingRef.current) return;
    const charged = await chargePoints('local', 'ziwei');
    if (!charged.ok) return;
    loadingRef.current = true;
    setLoading(true);
    setPhase('waiting');
    setProgress(20);
    setAnswerMeta(null);
    setRetryInfo(null);
    setStats(null);
    setLoadedRecord(null);
    setActiveTopic(topicKey);
    if (userMsg) setMessages(prev => [...prev, userMsg]);
    setMessages(prev => [...prev, { role: 'assistant', content: '', model: '本地规则引擎' }]);
    try {
      if (!chart) throw new Error('命盘未就绪');
      const full = localInsightText('ziwei', chart as unknown as Record<string, unknown>, { topic: topicLabel });
      setPhase('streaming');
      // 打字机匀速出字（与 AI 链同一体验）
      let shown = 0;
      await new Promise<void>(resolve => {
        const tick = window.setInterval(() => {
          const avail = full.length - shown;
          if (avail <= 0) { window.clearInterval(tick); resolve(); return; }
          shown += Math.max(1, Math.ceil(avail * 0.12));
          const text = full.slice(0, shown);
          setChars(text.length);
          setProgress(Math.min(96, 24 + 72 * (1 - Math.exp(-text.length / 900))));
          setMessages(prev => {
            const t = [...prev];
            const last = t[t.length - 1];
            if (last && last.role === 'assistant') t[t.length - 1] = { ...last, content: text };
            return t;
          });
        }, 40);
      });
      finishProgress(true);
      scheduleSave();
    } catch (e) {
      setSmartNote(e instanceof Error && e.message ? `本地解读失败：${e.message}` : '本地解读暂时不可用，请稍后再试。');
      setMessages(prev => { const t = [...prev]; const last = t[t.length - 1]; if (last && last.role === 'assistant' && !last.content) t.pop(); return t; });
      finishProgress(false);
    } finally {
      setLoading(false);
      loadingRef.current = false;
    }
  };

  const startRequest = (
    apiMessages: { role: 'user' | 'assistant'; content: string }[],
    userMsg?: Message,
  ) => {
    loadingRef.current = true;
    setLoading(true);

    // 进度 / 速度归位：进入等首字节阶段
    if (doneTimer.current) window.clearTimeout(doneTimer.current);
    setPhase('waiting');
    setProgress(4);
    setChars(0);
    setAnswerMeta(null);
    setRetryInfo(null); // 清掉上一次请求可能残留的重试状态
    setStats(null);
    setLoadedRecord(null);
    reqStart.current = performance.now();
    firstAt.current = 0;

    if (userMsg) setMessages(prev => [...prev, userMsg]);
    void streamResponse(apiMessages);
  };

  const sendMessage = (text: string, hidden = false) => {
    if (!text.trim() || loadingRef.current) return;

    const userMsg: Message = { role: 'user', content: text, hidden };
    // Capture current messages synchronously via ref (avoids stale closure)
    const apiMessages = [...messagesRef.current, userMsg].map(m => ({
      role: m.role,
      content: m.content,
    }));

    setInput('');
    startRequest(apiMessages, userMsg);
  };

  // 重新生成：砍掉最后一条回答，用同一个问题再问一遍（新选的模型从这里生效）
  const regenerate = () => {
    if (loadingRef.current) return;

    const msgs = messagesRef.current;
    let cut = -1;
    for (let i = msgs.length - 1; i >= 0; i--) {
      if (msgs[i].role === 'user') { cut = i; break; }
    }
    const base = cut >= 0 ? msgs.slice(0, cut + 1) : [];
    if (base.length === 0) {
      base.push({ role: 'user', content: TOPIC_PROMPTS[activeTopic] ?? TOPIC_PROMPTS.overview, hidden: true });
    }

    setMessages(base);
    messagesRef.current = base;
    if (engine === 'local') {
      void runLocalInsight(activeTopic || 'overview', TOPIC_LABELS[activeTopic] ?? '性格速览');
      return;
    }
    startRequest(base.map(m => ({ role: m.role, content: m.content })));
  };

  const handleTopicClick = (topicKey: string) => {
    if (loadingRef.current) return;
    if (engine === 'local') {
      void runLocalInsight(topicKey, TOPIC_LABELS[topicKey] ?? topicKey, { role: 'user', content: TOPIC_PROMPTS[topicKey], hidden: true });
      return;
    }
    setActiveTopic(topicKey);
    sendMessage(TOPIC_PROMPTS[topicKey], true);
  };

  const handleSend = () => {
    if (engine === 'local') {
      void runLocalInsight(activeTopic || 'overview', TOPIC_LABELS[activeTopic] ?? '性格速览');
      return;
    }
    sendMessage(input);
  };

  const speedLabel = (() => {
    if (phase === 'waiting') return '等待首字…';
    if (!stats) return '';
    const cps = `${Math.round(stats.cps)} 字/秒`;
    return phase === 'streaming' ? cps : `首字 ${stats.ttft.toFixed(1)}s · ${cps}`;
  })();

  return (
    <div
      className="insight-shell ui-card ui-card--ink relative flex flex-col overflow-hidden"
    >

      {/* ── Topic buttons ── */}
      <div className="flex-shrink-0 px-2 py-2.5" style={{ borderBottom: '1px solid var(--bdr)' }}>
        <div className="grid grid-cols-6 gap-1">
          {TOPICS.map(t => {
            const isActive = activeTopic === t.key;
            return (
              <button
                key={t.key}
                onClick={() => handleTopicClick(t.key)}
                disabled={loading}
                className="py-1.5 text-[12px] font-medium rounded-lg transition-all duration-150 disabled:opacity-40"
                style={{
                  background: isActive ? 'var(--ac-bg)' : 'var(--bg-2)',
                  border: 'none',
                  color: isActive ? 'var(--ac)' : 'var(--tx-3)',
                }}
              >
                {t.label}
              </button>
            );
          })}
        </div>
      </div>

      {/* ── 模型 / 模式 / 速度 / 重生成（两行制：行距统一 8px，同一行内全部垂直居中）── */}
      <div className="flex-shrink-0 px-2 pt-2 pb-2.5 flex flex-col gap-2.5" style={{ borderBottom: '1px solid var(--bdr-med)' }}>
        {/* 行一：模型选择 + 速度 + 重生成（items-center 保证刷新钮与下拉框同一中轴线） */}
        <div className="flex items-center gap-1.5">
          <div style={{ position: 'relative', flex: 1, minWidth: 0 }}>
            <ModelPicker
              value={model}
              onChange={(id) => {
                setModel(id);
                setSmartNote('');
              }}
              storageKey="zwModel"
              disabled={loading}
            />
          </div>
          <span
            className="text-[11px] tabular-nums whitespace-nowrap hidden sm:inline flex-shrink-0"
            style={{ color: 'var(--tx-3)' }}
            title="首字延迟 · 生成速度"
          >
            {speedLabel}
          </span>
          <InsightHistoryButton
            count={scopeRecords.length}
            onClick={() => setHistoryOpen(true)}
            disabled={loading}
          />
          <button
            type="button"
            onClick={regenerate}
            disabled={loading}
            aria-label="重新生成回答"
            title="重新生成"
            className="w-6 h-6 flex-shrink-0 flex items-center justify-center rounded-md transition-colors disabled:opacity-30 disabled:cursor-not-allowed"
            style={{ background: 'var(--bg-2)', border: 'none', color: 'var(--tx-2)' }}
          >
            <svg
              className={loading ? 'animate-spin' : ''}
              width="11" height="11" viewBox="0 0 24 24" fill="none"
              stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"
              aria-hidden="true"
            >
              <path d="M21 12a9 9 0 1 1-2.64-6.36" />
              <path d="M21 3v6h-6" />
            </svg>
          </button>
        </div>
        {/* 两个显式动作：AI 解读 / 查找数据；再下面才是本地·快速·完整 */}
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 7 }}>
          <button type="button" onClick={() => handleTopicClick(activeTopic || 'overview')} disabled={loading}
            style={{ height: 34, borderRadius: 9, cursor: loading ? 'not-allowed' : 'pointer', border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)', fontSize: 11.5, letterSpacing: '0.1em', fontWeight: 600, opacity: loading ? 0.55 : 1 }}>
            AI 解读
          </button>
          <Link href={`/knowledge-bases?q=${encodeURIComponent(chartLabel)}`}
            style={{ height: 34, borderRadius: 9, display: 'flex', alignItems: 'center', justifyContent: 'center', border: '1px solid var(--bdr)', color: 'var(--tx-2)', background: 'transparent', fontSize: 11.5, letterSpacing: '0.1em', textDecoration: 'none' }}>
            查找数据
          </Link>
        </div>
        {/* 行二：解读方式三选一（本地 / 快速 / 完整），整行大按钮 */}
        <InterpretModeSwitch value={activeMode} onChange={pickMode} disabled={loading} system="ziwei" />
        {(engine === 'local' || loading || smartNote) && (
          <div className="flex items-center gap-1.5 flex-wrap min-h-[16px]">
            {engine === 'local' && (
              <span className="text-[10px] whitespace-nowrap" style={{ color: 'var(--tx-3)' }}>本地规则 · 即时出结果 · 不消耗模型额度</span>
            )}
            {loading && engine === 'ai' && (
              <span className="text-[10px] whitespace-nowrap" style={{ color: 'var(--tx-3)' }}>
                {etaRangeText(mode === 'fast' ? 'fast' : 'full', elapsed)}
              </span>
            )}
            {smartNote && (
              <span className="text-[10px] truncate" style={{ color: smartBusy ? 'var(--ac)' : 'var(--tx-3)' }}>{smartNote}</span>
            )}
          </div>
        )}
      </div>

      {/* ── Progress bar ── */}
      <AnimatePresence initial={false}>
        {phase !== 'idle' && (
          <motion.div
            key="progress"
            initial={{ height: 0, opacity: 0 }}
            animate={{ height: 'auto', opacity: 1 }}
            exit={{ height: 0, opacity: 0 }}
            transition={{ duration: 0.22 }}
            className="flex-shrink-0 overflow-hidden"
            style={{ borderBottom: '1px solid var(--bdr)' }}
          >
            <div className="px-3 pt-2 pb-2">
              <div className="flex items-center justify-between mb-1.5 text-[11px] tracking-wider">
                {phase === 'waiting' && <span className="spin-ring" />}
                <span className="truncate" style={{ color: 'var(--tx-3)' }}>
                  {phase === 'waiting'   && (retryInfo
                    ? `限流重试中 第${retryInfo.n}/${retryInfo.max}次（${Math.round(retryInfo.waitMs / 1000)}s 后重发）…`
                    : prepNote
                      ? `${prepNote}（已 ${elapsed}s）`
                      : elapsed > (eta || 60)
                        ? `正在生成 · 已 ${elapsed}s（模型较慢，仍在等待…）`
                        : `正在生成 · 已 ${elapsed}s（${etaRangeText(mode === 'fast' ? 'fast' : 'full', elapsed)}）`)}
                  {phase === 'streaming' && <>正在生成解读 · <span style={{ color: 'var(--ac)' }}>{chars.toLocaleString()}</span> 字</>}
                  {phase === 'done'      && <>解读完成 · 共 {chars.toLocaleString()} 字</>}
                  {phase === 'error'     && (smartNote || '这个不能用')}
                </span>
                {phase === 'error' ? (
                  <button
                    type="button"
                    onClick={regenerate}
                    className="flex-shrink-0 ml-2"
                    style={{ height: 26, padding: '0 10px', borderRadius: 999, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)', fontSize: 10.5, fontWeight: 600, cursor: 'pointer' }}
                  >
                    重新生成
                  </button>
                ) : (
                  <span
                    className="flex-shrink-0 tabular-nums ml-2"
                    style={{ color: 'var(--tx-3)', opacity: 0.75 }}
                  >
                    {Math.round(progress)}%
                  </span>
                )}
              </div>
              <div
                className="h-[3px] rounded-full overflow-hidden"
                style={{ background: 'var(--bg-1)' }}
                role="progressbar"
                aria-label="AI 解读进度"
                aria-valuemin={0}
                aria-valuemax={100}
                aria-valuenow={Math.round(progress)}
              >
                <div
                  className="h-full rounded-full transition-[width] duration-300 ease-out"
                  style={{
                    width: `${progress}%`,
                    background: phase === 'error'
                      ? 'var(--tx-3)'
                      : 'linear-gradient(90deg, var(--ac-dim), var(--ac))',
                    boxShadow: phase === 'streaming' ? '0 0 8px rgba(212,168,67,0.35)' : 'none',
                  }}
                />
              </div>
            </div>
          </motion.div>
        )}
      </AnimatePresence>

      {/* ── Messages ── */}
      <div ref={scrollRef} className="flex-1 overflow-y-auto p-4 space-y-4 min-h-0 relative"
        onScroll={() => {
          const el = scrollRef.current; if (!el) return;
          const dist = el.scrollHeight - el.scrollTop - el.clientHeight;
          const nextPinned = dist < 30;
          const nextJumpable = dist > 90;
          if (nextPinned !== pinnedRef.current) {
            pinnedRef.current = nextPinned;
            setPinned(nextPinned);
          }
          if (nextJumpable !== jumpableRef.current) {
            jumpableRef.current = nextJumpable;
            setJumpable(nextJumpable);
          }
        }}>
        {jumpable && (
          <button type="button" className="jump-latest"
            onClick={() => {
              const el = scrollRef.current;
              if (el) el.scrollTop = el.scrollHeight;
              pinnedRef.current = true;
              jumpableRef.current = false;
              setPinned(true);
              setJumpable(false);
            }}>
            ↓ 跳至最新
          </button>
        )}

        {loadedRecord && (
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 10.5, color: 'var(--tx-3)', padding: '2px 2px 6px' }}>
            <span aria-hidden style={{ width: 5, height: 5, borderRadius: 99, background: 'var(--ac)', opacity: 0.7 }} />
            正在查看本地记录 · {formatRecordTime(loadedRecord.ts)} · 可直接继续追问
          </div>
        )}

        {/* 空态：不自动生成，等用户点击 */}
        {messages.length === 0 && (
          <div className="flex flex-col items-center justify-center h-full text-center px-4">
            <div className="text-[42px] mb-2" style={{ color: 'var(--ac)', opacity: 0.14 }}>✦</div>
            <p className="text-[15px] font-medium mb-1.5" style={{ color: 'var(--tx-1)' }}>
              AI 趣味解读按需生成
            </p>
            <p className="text-[12px] leading-relaxed mb-5" style={{ color: 'var(--tx-3)', maxWidth: 290 }}>
              起盘不会自动调用模型。点下方按钮生成性格趣味速览，<br />
              也可以点上方专题，或在输入框自由追问。
            </p>
            <button
              type="button"
              onClick={() => handleTopicClick('overview')}
              disabled={loading}
              className="px-5 py-2.5 rounded-lg text-[13px] font-medium transition-all duration-150 disabled:opacity-40"
              style={{
                background: 'var(--ac-bg)',
                border: 'none',
                color: 'var(--ac)',
              }}
            >
              {engine === 'local' ? '生成性格速览（本地即时）' : '生成性格速览'}
            </button>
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

        <div className="zv-18 mx-auto w-full">
        <AnimatePresence initial={false}>
          {messages.map((msg, i) => {
            if (msg.role === 'user' && msg.hidden) return null;

            if (msg.role === 'user') {
              return (
                <motion.div
                  key={i}
                  initial={{ opacity: 0, y: 6 }}
                  animate={{ opacity: 1, y: 0 }}
                  className="flex flex-col items-end gap-1"
                >
                  <span
                    className="text-[10px] font-semibold px-2 py-0.5 rounded-full"
                    style={{ letterSpacing: '0.18em', color: 'var(--ac)', border: '1px solid var(--ac-bdr)', background: 'var(--bg-1)' }}
                  >
                    我
                  </span>
                  <div
                    className="max-w-[85%] px-3 py-2 text-[13px]"
                    style={{
                      background: 'var(--ac-bg)',
                      border: '1px solid var(--ac-bdr)',
                      color: 'var(--ac)',
                      borderRadius: '14px 14px 4px 14px',
                      boxShadow: '0 1px 8px rgba(0,0,0,0.06)',
                    }}
                  >
                    {msg.content}
                  </div>
                </motion.div>
              );
            }

            // Assistant message
            const isLastMsg = i === messages.length - 1;
            return (
              <motion.div
                key={i}
                initial={{ opacity: 0, y: 6 }}
                animate={{ opacity: 1, y: 0 }}
              >
                <div
                  className="text-[12px] tracking-widest mb-2 flex items-center gap-1.5 flex-wrap"
                  style={{ color: 'var(--tx-3)' }}
                >
                  <span className="text-[10px] font-semibold px-2 py-0.5 rounded-full" style={{ letterSpacing: '0.18em', color: 'var(--tx-3)', border: '1px solid var(--border-soft)', background: 'var(--bg-1)' }}>AI</span>
                  <span style={{ color: 'var(--tx-3)' }}>命理解读</span>
                  {msg.retried ? (
                    <span className="tracking-normal" style={{ color: 'var(--tx-3)' }}>（重试{msg.retried}次后成功）</span>
                  ) : msg.fallback ? (
                    <span className="tracking-normal" style={{ color: 'var(--tx-3)' }}>（自动兜底）</span>
                  ) : null}
                  {msg.v4Ref && (
                    <span
                      className="tracking-normal text-[10px] px-1.5 rounded-full border"
                      style={{ color: 'var(--ac)', opacity: 0.75, borderColor: 'var(--bdr-med)' }}
                    >
                      数据参考 已参考
                    </span>
                  )}
                  {msg.refs && (() => {
                    const r = msg.refs;
                    const total = r.classics + r.tianji + r.quotes + r.heming + r.renji + r.fengshui;
                    if (total === 0) return null;
                    const detail = [
                      r.classics ? `古籍 ${r.classics}` : '',
                      r.tianji ? `天纪 ${r.tianji}` : '',
                      r.quotes ? `语录 ${r.quotes}` : '',
                      r.heming ? `夫妻宫 ${r.heming}` : '',
                      r.renji ? `人纪 ${r.renji}` : '',
                      r.fengshui ? `堪舆 ${r.fengshui}` : '',
                    ].filter(Boolean).join(' · ');
                    return (
                      <span
                        title={detail}
                        className="tracking-normal text-[10px] px-1.5 rounded-full border"
                        style={{ color: 'var(--ac)', opacity: 0.75, borderColor: 'var(--bdr-med)' }}
                      >
                        资料 {total} 条
                      </span>
                    );
                  })()}
                </div>
                <div
                  style={{
                    background: 'var(--bg-1)',
                    border: '1px solid var(--border-soft)',
                    borderRadius: '14px 14px 14px 4px',
                    padding: '10px 14px',
                    boxShadow: '0 1px 8px rgba(0,0,0,0.06)',
                  }}
                >
                  <AiContent text={msg.content} streaming={loading && isLastMsg} />
                </div>
              </motion.div>
            );
          })}
        </AnimatePresence>
        {phase === 'error' && (
          <div
            className="mt-3 rounded-xl px-3 py-3 flex flex-col gap-2"
            style={{ border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)' }}
            role="alert"
          >
            <div className="text-[12px] leading-relaxed" style={{ color: 'var(--tx-2)' }}>
              {smartNote || '这次没有生成成功。点下方重试，系统会按智能顺序换下一个可用模型。'}
            </div>
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={regenerate}
                disabled={loading}
                className="rounded-full px-3.5 text-[11px] font-semibold disabled:opacity-40"
                style={{ height: 30, background: 'var(--ac)', color: '#fff', border: 'none' }}
              >
                重试
              </button>
              <button
                type="button"
                onClick={() => { setModel('__smart__'); setSmartNote(''); }}
                className="rounded-full px-3.5 text-[11px]"
                style={{ height: 30, background: 'transparent', color: 'var(--ac)', border: '1px solid var(--ac-bdr)' }}
              >
                改用智能
              </button>
            </div>
          </div>
        )}
        </div>
      </div>

      {/* ── Input：浮动标签 + 大按钮 ── */}
      <div className="flex-shrink-0 px-3 pb-3 pt-5" style={{ borderTop: '1px solid var(--bdr)' }}>
        <div className="text-[10px] mb-2" style={{ color: 'var(--tx-3)' }}>
          {engine === 'local'
            ? '本地规则引擎生成 · 仅供娱乐参考，不构成任何预测或决策建议'
            : '内容由 AI 生成 · 仅供娱乐参考，不构成任何预测或决策建议'}
        </div>
        <div className="flex items-stretch gap-2.5">
          <div className="zw-float" data-float={inputFocus || input.length > 0 ? '1' : '0'}>
            <span className="zw-float-label" style={{ background: 'var(--bg-0)' }}>继续追问</span>
            <textarea
              value={input}
              onChange={e => setInput(e.target.value)}
              onFocus={() => setInputFocus(true)}
              onBlur={() => setInputFocus(false)}
              onCompositionStart={() => { composingRef.current = true; }}
              onCompositionEnd={() => { composingRef.current = false; composeEndAtRef.current = Date.now(); }}
              onKeyDown={e => {
                if (e.key !== 'Enter') return;
                // IME 候选框未关闭（或选完字 0.5s 内）的回车只算选字，不发送
                const composing = composingRef.current || (e.nativeEvent as KeyboardEvent & { isComposing?: boolean }).isComposing;
                if (composing || Date.now() - composeEndAtRef.current < 500) return;
                if (!e.shiftKey) { e.preventDefault(); handleSend(); }
              }}
              placeholder={engine === 'local' ? '本地模式直接生成；切到快速 / 完整可继续追问' : '继续追问，如：今年适合换工作吗？'}
              disabled={loading || engine === 'local'}
              aria-label="继续追问"
              rows={3}
              className="rounded-xl px-3 text-[13px] focus:outline-none"
              style={{
                background: 'var(--bg-0)',
                border: `1px solid ${inputFocus ? 'var(--ac-bdr)' : 'var(--bdr-med)'}`,
                boxShadow: inputFocus ? '0 0 0 3px var(--ac-bg)' : 'none',
                color: 'var(--tx-0)',
                paddingTop: 10,
                paddingBottom: 8,
                minHeight: 92,
                width: '100%',
                resize: 'none',
                lineHeight: 1.6,
                transition: 'border-color 0.15s ease, box-shadow 0.15s ease',
                opacity: engine === 'local' ? 0.6 : 1,
              }}
            />
          </div>
          <button
            onClick={handleSend}
            disabled={loading || (engine === 'ai' && !input.trim())}
            className="px-4 rounded-xl text-[13px] font-semibold tracking-wider transition-all disabled:opacity-30 disabled:cursor-not-allowed flex items-center justify-center ds-press"
            style={{
              background: 'var(--ac)',
              border: 'none',
              color: '#fff',
              alignSelf: 'stretch',
              minWidth: 78,
            }}
          >
            {loading ? '…' : engine === 'local' ? '生成' : '追问'}
          </button>
        </div>
      </div>

      <InsightHistoryDrawer
        open={historyOpen}
        records={scopeRecords}
        currentChartKey={chartKey}
        scopeLabel="紫微"
        onClose={() => setHistoryOpen(false)}
        onLoad={loadRecord}
        onDelete={(id) => setRecords(removeInsightRecord(id))}
        onClear={() => setRecords(clearInsightRecords('ziwei'))}
      />

    </div>
  );
}
