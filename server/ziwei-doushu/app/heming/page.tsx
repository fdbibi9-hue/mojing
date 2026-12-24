'use client';
import { useState, useCallback, useRef, useEffect } from 'react';
import { etaRangeText } from '@/lib/ai/eta-format';
import { authHeadersAsync } from '@/lib/client/api-key';
import { localHemingText } from '@/lib/local-insight/client';
import { chargePoints } from '@/lib/client/points';
import ModelPicker from '@/components/ModelPicker';
import InterpretModeSwitch, { type InterpretMode } from '@/components/InterpretModeSwitch';
import SiteHeader from '@/components/SiteHeader';
import BirthForm, { type BirthFormState } from '@/components/BirthForm';
import { formToBirthInfo } from '@/lib/ziwei/share';
import { generateChart as buildChart } from '@/lib/ziwei/algorithm';
import type { BirthInfo, ZiweiChart } from '@/lib/ziwei/types';
import { useTheme } from '@/components/ThemeProvider';
import InsightHistoryDrawer, { InsightHistoryButton } from '@/components/InsightHistoryDrawer';
import { readInsightRecords, saveInsightRecord, removeInsightRecord, clearInsightRecords, inputChartKey, type InsightRecord } from '@/lib/ai/insight-records';
import { useHistory, type HistoryEntry } from '@/lib/ziwei/history';

// ─── AiContent 渲染器（与 InsightPanel 一致）────────────────
function AiContent({ text, streaming }: { text: string; streaming?: boolean }) {
  const lines = text.split('\n');
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
      {lines.map((line, i) => {
        const sectionMatch = line.match(/^\*\*【(.+?)】\*\*$/);
        if (sectionMatch) {
          return (
            <div key={i} style={{ paddingTop: i === 0 ? 0 : '14px', paddingBottom: '4px' }}>
              <span style={{ fontSize: '14px', fontWeight: 600, color: 'var(--ac)', letterSpacing: '0.04em' }}>
                【{sectionMatch[1]}】
              </span>
            </div>
          );
        }
        if (line.trim() === '') return <div key={i} style={{ height: '4px' }} />;
        const parts = line.split(/\*\*(.+?)\*\*/);
        return (
          <div key={i} style={{ fontSize: '15px', lineHeight: 1.75, color: 'var(--tx-2)' }}>
            {parts.map((part, j) =>
              j % 2 === 0
                ? part
                : <strong key={j} style={{ fontWeight: 500, color: 'var(--tx-0)' }}>{part}</strong>
            )}
          </div>
        );
      })}
      {streaming && (
        <span style={{
          display: 'inline-block', width: '7px', height: '13px',
          background: 'var(--ac)', opacity: 0.5, borderRadius: '2px',
          animation: 'pulse 1s ease-in-out infinite',
          verticalAlign: 'middle', marginLeft: '2px',
        }} />
      )}
    </div>
  );
}

export default function HemingPage() {
  const { theme } = useTheme();
  const isDark = theme === 'dark';

  // ─── 双方命盘状态 ─────────────────────────────────────────
  const [chartA, setChartA] = useState<ZiweiChart | null>(null);
  const [chartB, setChartB] = useState<ZiweiChart | null>(null);
  // 双方表单状态由 BirthForm onFormSave 同步到此处，统一按钮触发起盘
  const [formA, setFormA] = useState<BirthFormState | null>(null);
  const [formB, setFormB] = useState<BirthFormState | null>(null);
  // 快捷填入：从「最近排过」的资料里回填甲方 / 乙方，不直接沿用旧分析
  const { history, ready, saveForm } = useHistory();
  const [prefillA, setPrefillA] = useState<{ form: BirthFormState; key: number } | null>(null);
  const [prefillB, setPrefillB] = useState<{ form: BirthFormState; key: number } | null>(null);

  // ─── AI 合盘分析状态 ─────────────────────────────────────
  const [analysis, setAnalysis] = useState('');
  const [analyzing, setAnalyzing] = useState(false);
  const [question, setQuestion] = useState('');
  // 中文输入防误发：候选框开着（或选完字半秒内）时回车不触发分析
  const composingRef = useRef(false);
  const composeEndAtRef = useRef(0);
  const [analysisError, setAnalysisError] = useState(false);
  // 模型选择（与解读页同款入口；localStorage 独立记忆）
  const [model, setModel] = useState<string>('__smart__');
  // 解读模式：fast=基础数据+快模型（预计 ~20s）；full=全部资料完整解读
  const [mode, setMode] = useState<'fast' | 'full'>('fast'); // 默认快速（~20s 出结果）
  // 解读引擎：ai = 模型流式；local = 本地规则（毫秒级对照卡）
  const [engine, setEngine] = useState<'ai' | 'local'>('ai');
  const activeMode: InterpretMode = engine === 'local' ? 'local' : mode;
  const pickMode = (m: InterpretMode) => {
    if (m === 'local') { setEngine('local'); return; }
    setEngine('ai');
    setMode(m);
  };
  const [eta, setEta] = useState(0);
  useEffect(() => {
    try { const saved = localStorage.getItem('zwHemingModel'); if (saved) setModel(saved); } catch { /* ignore */ }
  }, []);
  // 限流自动重试状态（后端在重试前推 meta.retry）
  const [retryInfo, setRetryInfo] = useState<{ n: number; max: number; waitMs: number } | null>(null);
  // 数据参考准备提示 + 已等待秒数（合盘耗时长，给用户预估）
  const [prepNote, setPrepNote] = useState('');
  const [elapsed, setElapsed] = useState(0);
  // 上一轮完成的完整分析文本：追问时作为 assistant 历史一并发送
  const analysisTextRef = useRef('');
  // 开源版不含 /api/heming：接口 404 时单独说明，而不是让用户反复重试
  const [apiMissing, setApiMissing] = useState(false);
  const [formError, setFormError] = useState<string | null>(null);
  const analysisRef = useRef<HTMLDivElement>(null);
  // AI 合盘历史：与紫微/八字/二级术数共用本地记录，不区分是否追问
  const [historyOpen, setHistoryOpen] = useState(false);
  const [records, setRecords] = useState<InsightRecord[]>([]);
  useEffect(() => { setRecords(readInsightRecords()); }, []);
  const hemingChartKey = inputChartKey({ method: 'heming', birthA: formA, birthB: formB });
  const scopeRecords = records.filter((r) => r.scope === 'heming');

  const persistHeming = useCallback((text: string, q?: string, local = false) => {
    if (!text.trim()) return;
    const next = saveInsightRecord({
      scope: 'heming',
      scopeLabel: '紫微合盘',
      chartKey: hemingChartKey,
      chartLabel: `${formA?.name?.trim() || '甲方'} × ${formB?.name?.trim() || '乙方'}`,
      title: q ? `合盘追问：${q}` : '紫微合盘分析',
      model: local ? '本地规则' : model,
      mode: local ? 'local' : mode,
      messages: [
        { role: 'user', content: q || '请分析双方合盘' },
        { role: 'assistant', content: text },
      ],
    });
    setRecords(next);
  }, [formA, formB, hemingChartKey, model, mode]);

  // ─── 快捷填入：点一下只回填资料，仍由用户自己触发合盘 ───
  const quickFill = useCallback((side: 'A' | 'B', entry: HistoryEntry) => {
    const next = { form: entry.form, key: Date.now() };
    if (side === 'A') { setPrefillA(next); setFormA(entry.form); }
    else { setPrefillB(next); setFormB(entry.form); }
    setChartA(null);
    setChartB(null);
    setAnalysis('');
    analysisTextRef.current = '';
    setAnalysisError(false);
    setApiMissing(false);
    setFormError(null);
  }, []);

  // ─── 起盘（单次调用，返回 chart 给统一流程使用）──────────
  // 开源版不含后端 /api/generate：直接用本仓库的排盘引擎在浏览器里起盘
  const generateChart = useCallback(async (info: BirthInfo): Promise<ZiweiChart | null> => {
    try {
      return buildChart(info);
    } catch {
      return null;
    }
  }, [model]);

  // 合盘等待计时：analyzing 期间每秒推进，用于显示已等待/预计
  useEffect(() => {
    if (!analyzing) return;
    setElapsed(0);
    const id = window.setInterval(() => setElapsed((e) => e + 1), 1000);
    return () => window.clearInterval(id);
  }, [analyzing]);

  // 表单是否填齐
  const isFormReady = (f: BirthFormState | null): boolean =>
    !!(f && f.year && f.month && f.day && f.gender && (f.unknownTime || (f.clockHour !== '' && f.clockMinute !== '')));

  // ─── 本地引擎：起盘后用客户端规则库直接生成（断网可用）──
  const runLocalAnalysis = useCallback(async () => {
    setFormError(null);
    if (!isFormReady(formA) || !isFormReady(formB)) {
      setFormError('请先填写双方完整出生信息');
      return;
    }
    const charged = await chargePoints('local', 'heming');
    if (!charged.ok) return;
    saveForm(formA!);
    saveForm(formB!);
    setAnalyzing(true);
    setAnalysis('');
    setAnalysisError(false);
    try {
      const [cA, cB] = await Promise.all([
        generateChart(formToBirthInfo(formA!)),
        generateChart(formToBirthInfo(formB!)),
      ]);
      if (!cA || !cB) { setAnalysisError(true); setAnalyzing(false); return; }
      setChartA(cA);
      setChartB(cB);
      const full = localHemingText(cA, cB, '甲方', '乙方');
      // 打字机
      let shown = 0;
      await new Promise<void>(resolve => {
        const tick = window.setInterval(() => {
          const avail = full.length - shown;
          if (avail <= 0) { window.clearInterval(tick); resolve(); return; }
          shown += Math.max(1, Math.ceil(avail * 0.12));
          setAnalysis(full.slice(0, shown));
          analysisTextRef.current = full.slice(0, shown);
        }, 40);
      });
      setAnalysis(full);
      analysisTextRef.current = full;
      persistHeming(full, undefined, true);
    } catch {
      setAnalysisError(true);
    } finally {
      setAnalyzing(false);
    }
  }, [formA, formB, generateChart, persistHeming, saveForm]);

  // ─── 统一入口：起盘 + 合盘分析 ─────────────────────────────
  const runAnalysis = useCallback(async (q?: string) => {
    setFormError(null);
    if (!isFormReady(formA) || !isFormReady(formB)) {
      setFormError('请先填写双方完整出生信息');
      return;
    }
    setAnalyzing(true);
    setAnalysis('');
    setAnalysisError(false);
    if (!q) {
      saveForm(formA!);
      saveForm(formB!);
    }

    try {
      // 每次按当前表单起盘，避免编辑出生信息后复用旧盘。
      const [cA, cB] = await Promise.all([
        generateChart(formToBirthInfo(formA!)),
        generateChart(formToBirthInfo(formB!)),
      ]);
      if (!cA || !cB) {
        setAnalysisError(true);
        setAnalyzing(false);
        return;
      }
      setChartA(cA);
      setChartB(cB);

      const res = await fetch('/api/heming', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...(await authHeadersAsync()) },
        body: JSON.stringify({
          chartA: cA,
          chartB: cB,
          model,
          question: q ?? undefined,
          mode,
          // 追问时把上一轮完整分析带上，后端作为 assistant 历史注入，上下文才连续
          history: q && analysisTextRef.current
            ? [{ role: 'assistant', content: analysisTextRef.current }]
            : undefined,
        }),
      });
      if (res.status === 404) { setApiMissing(true); throw new Error('api-missing'); }
      if (!res.ok || !res.body) throw new Error();

      const reader = res.body.getReader();
      const decoder = new TextDecoder();
      let text = '';
      let pendingLine = '';

      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        pendingLine += decoder.decode(value, { stream: true });
        const lines = pendingLine.split('\n');
        pendingLine = lines.pop() ?? '';
        for (const rawLine of lines) {
          const line = rawLine.endsWith('\r') ? rawLine.slice(0, -1) : rawLine;
          if (!line.startsWith('data: ')) continue;
          const data = line.slice(6);
          if (data === '[DONE]') break;
          try {
            const obj = JSON.parse(data);
            if (obj.meta) {
              // 限流重试状态：后端在每次重试前推 meta.retry
              if (obj.meta.eta) setEta(Number(obj.meta.eta));
              if (obj.meta.phase === 'dataset') {
                setPrepNote(obj.meta.loading ? (obj.meta.message || '正在加载双方数据参考与本地资料…') : '');
              } else if (obj.meta.model) {
                setPrepNote('');
              }
              if (obj.meta.retry) {
                setRetryInfo({ n: obj.meta.retry.n, max: obj.meta.retry.max, waitMs: obj.meta.retry.waitMs });
              } else {
                setRetryInfo(null);
              }
            }
            const delta = obj.delta?.text ?? '';
            text += delta;
            setAnalysis(text);
          } catch { /* skip */ }
        }
      }
      analysisTextRef.current = text;
      persistHeming(text, q);
      // scroll to analysis
      setTimeout(() => analysisRef.current?.scrollIntoView({ behavior: 'smooth', block: 'start' }), 100);
    } catch {
      setAnalysisError(true);
    } finally {
      setAnalyzing(false);
    }
  }, [formA, formB, generateChart, persistHeming, saveForm]);

  const cardStyle = {
    background: isDark ? 'rgba(255,255,255,0.04)' : 'rgba(255,255,255,0.9)',
    border: `1px solid ${isDark ? 'rgba(255,255,255,0.1)' : 'rgba(200,160,60,0.2)'}`,
    borderRadius: '16px',
    padding: '24px',
  };

  const labelStyle = {
    fontSize: '12px', letterSpacing: '0.4em', color: 'var(--ac)', opacity: 0.7,
    marginBottom: '16px', display: 'block',
  };

  return (
    <div style={{ minHeight: '100vh', background: 'var(--bg-0)' }}>
      <SiteHeader label="墨荆 · 合盘" />

      {/* 主体 */}
      <div className="zg-container">

        {/* 标题 */}
        <div style={{ textAlign: 'center', marginBottom: '36px' }}>
          <div style={{ fontSize: '32px', color: 'var(--ac)', opacity: 0.15, marginBottom: '12px' }}>☯</div>
          <h1 style={{ fontSize: 'clamp(26px, 5vw, 38px)', fontWeight: 700, letterSpacing: '0.18em', color: 'var(--tx-0)', marginBottom: '10px' }}>
            紫微合盘
          </h1>
          <p style={{ fontSize: '13px', color: 'var(--tx-2)', lineHeight: 1.8, letterSpacing: '0.06em' }}>
            输入两个人的出生信息，AI 从传统斗数体系对双方盘面结构做趣味性格对照，聚焦相处风格与沟通建议（仅供娱乐，不预测姻缘）
          </p>
        </div>

        {ready && history.length > 0 && (
          <section className="zw-quickfill zw-quickfill--pair" aria-label="快捷填入已填过的资料">
            <div className="zw-quickfill__head">
              <strong>快捷填入</strong>
              <span>点姓名，回填甲方或乙方；仍可改完再合盘</span>
            </div>
            {(['A', 'B'] as const).map((side) => (
              <div className="zw-quickfill__row" key={side}>
                <span className="zw-quickfill__side">{side === 'A' ? '甲方' : '乙方'}</span>
                <div className="zw-quickfill__list">
                  {history.slice(0, 4).map((entry) => (
                    <button
                      key={`${side}-${entry.id}`}
                      type="button"
                      className="zw-quickfill__item"
                      onClick={() => quickFill(side, entry)}
                      title={entry.label}
                    >
                      <b>{entry.form.name || `${entry.form.year}.${entry.form.month}.${entry.form.day}`}</b>
                      <span>{entry.label}</span>
                    </button>
                  ))}
                </div>
              </div>
            ))}
          </section>
        )}

        {/* 双栏表单 */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))', gap: '20px', marginBottom: '24px' }}
          className="heming-grid">
          {/* 甲方 */}
          <div style={cardStyle}>
            <span style={labelStyle}>甲方 — A</span>
            <BirthForm
              key={prefillA?.key ?? 'a-fresh'}
              initialData={prefillA?.form}
              draftKey="zwDraftHemingA"
              hideSubmit
              onSubmit={() => {}}
              onFormSave={setFormA}
            />
          </div>

          {/* 乙方 */}
          <div style={cardStyle}>
            <span style={labelStyle}>乙方 — B</span>
            <BirthForm
              key={prefillB?.key ?? 'b-fresh'}
              initialData={prefillB?.form}
              draftKey="zwDraftHemingB"
              hideSubmit
              onSubmit={() => {}}
              onFormSave={setFormB}
            />
          </div>
        </div>

        {/* ═══ 大合盘分析框（视觉中心，始终显示）════════════════ */}
        <div ref={analysisRef} style={{
          ...cardStyle,
          minHeight: '320px',
          padding: '32px',
          display: 'flex',
          flexDirection: 'column',
          justifyContent: (!analysis && !analyzing) ? 'center' : 'flex-start',
        }}>
          {/* 区块标题 */}
          <div style={{ display: 'flex', alignItems: 'center', gap: '10px', marginBottom: (analysis || analyzing) ? '20px' : '24px' }}>
            <span style={{ color: 'var(--ac)', opacity: 0.6 }}>◉</span>
            <span style={{ fontSize: '13px', letterSpacing: '0.3em', color: 'var(--tx-3)' }}>合盘分析 · HEMING</span>
            <div style={{ marginLeft: 'auto' }}>
              <InsightHistoryButton count={scopeRecords.length} onClick={() => setHistoryOpen(true)} disabled={analyzing} />
            </div>
          </div>

          {/* 模型选择 + 统一三档（与主盘页同一套口径） */}
          <div style={{ maxWidth: 300, marginBottom: 16 }}>
            <ModelPicker value={model} onChange={setModel} storageKey="zwHemingModel" disabled={analyzing || engine === 'local'} />
            <InterpretModeSwitch value={activeMode} onChange={pickMode} disabled={analyzing} system="heming" style={{ marginTop: 10 }} />
            {engine === 'local' && (
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 6 }}>本地规则 · 毫秒级 · 不消耗模型额度</div>
            )}
          </div>

          {/* 状态分支 */}
          {!analysis && !analyzing && (
            <div style={{ textAlign: 'center', padding: '32px 0' }}>
              <div style={{ fontSize: '15px', color: 'var(--tx-3)', marginBottom: '24px', lineHeight: 1.7 }}>
                填好双方出生信息后，点击下方按钮<br />
                将对照两张命盘的结构，呈现双方性格特点与相处风格的差异与互补
              </div>
              <button
                onClick={() => (engine === 'local' ? runLocalAnalysis() : runAnalysis())}
                style={{
                  padding: '14px 40px', borderRadius: 'var(--r-pill)', border: 'none',
                  background: 'linear-gradient(135deg, #9a6210, #c88020)',
                  color: '#fff8e8', fontSize: '16px', fontWeight: 600,
                  letterSpacing: '0.15em', cursor: 'pointer',
                  boxShadow: '0 4px 16px rgba(140,100,20,0.25)',
                  transition: 'transform 0.15s',
                }}
                onMouseEnter={e => { (e.currentTarget as HTMLElement).style.transform = 'translateY(-1px)'; }}
                onMouseLeave={e => { (e.currentTarget as HTMLElement).style.transform = 'translateY(0)'; }}
              >
                开始合盘分析
              </button>
              {formError && (
                <div style={{ marginTop: '20px', fontSize: '15px', color: '#dc2626' }}>
                  {formError}
                </div>
              )}
            </div>
          )}

          {analyzing && (
            <div style={{ display: 'flex', flexDirection: 'column', gap: '10px', alignItems: 'center', justifyContent: 'center', padding: analysis ? '12px 0' : '40px 0', color: 'var(--tx-3)', fontSize: '15px' }}>
              {retryInfo && (
                <div style={{ fontSize: '13px', color: 'var(--amber, #ffce6b)' }}>
                  限流重试中 · 第 {retryInfo.n}/{retryInfo.max} 次（{Math.round(retryInfo.waitMs / 1000)} 秒后自动重发，完整资料不变）
                </div>
              )}
              {!analysis && (
                <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                  <div style={{
                    width: '14px', height: '14px',
                    border: '2px solid var(--bdr-med)', borderTopColor: 'var(--ac)',
                    borderRadius: '50%', animation: 'spin 0.8s linear infinite',
                  }} />
                  <span>
                    {prepNote
                      ? `${prepNote}（已 ${elapsed}s）`
                      : `正在${mode === 'fast' ? '快速' : '完整'}对比双方命盘 · 已 ${elapsed}s（${etaRangeText(mode === 'fast' ? 'fast' : 'full', elapsed)}）`}
                  </span>
                </div>
              )}
            </div>
          )}

          {analysis && <AiContent text={analysis} streaming={analyzing} />}

          {analysisError && (
            <div style={{ padding: '12px 16px', borderRadius: '10px', border: '1px solid var(--bdr)', background: 'var(--bg-card)', fontSize: '15px', color: 'var(--tx-2)', marginTop: '12px' }}>
              {apiMissing
                ? '开源版不含合盘 AI 分析接口（/api/heming），需要你自己实现后才能用。两人的命盘可以分别到「排盘」页（/chart）查看。'
                : '分析暂时不可用，请重试。'}
            </div>
          )}
        </div>

        {/* ═══ 针对合盘的追问聊天框（仅分析完成后显示）═══════════ */}
        {analysis && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: '10px', marginTop: '16px' }}>
            <div style={{ fontSize: '13px', letterSpacing: '0.2em', color: 'var(--tx-3)', marginBottom: '4px' }}>
              针对此次合盘继续追问
            </div>

            {/* 快捷问题 */}
            <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
              {[
                '感情匹配度如何？',
                '适合合伙创业吗？',
                '两人结婚是否合适？',
                '哪方面最容易产生矛盾？',
                '财运是否互补？',
              ].map(q => (
                <button
                  key={q}
                  onClick={() => { setQuestion(q); runAnalysis(q); }}
                  disabled={analyzing}
                  style={{
                    fontSize: '14px', padding: '6px 14px',
                    borderRadius: 'var(--r-pill)',
                    border: '1px solid var(--bdr-med)',
                    background: 'transparent', color: 'var(--tx-2)',
                    cursor: analyzing ? 'not-allowed' : 'pointer',
                    opacity: analyzing ? 0.5 : 1,
                    transition: 'border-color 0.15s',
                  }}
                  onMouseEnter={e => { if (!analyzing) (e.currentTarget as HTMLElement).style.borderColor = 'var(--ac-bdr)'; }}
                  onMouseLeave={e => { (e.currentTarget as HTMLElement).style.borderColor = 'var(--bdr-med)'; }}
                >
                  {q}
                </button>
              ))}
            </div>

            {/* 输入框 + 追问按钮 */}
            <div style={{ display: 'flex', gap: '8px' }}>
              <input
                type="text"
                value={question}
                onChange={e => setQuestion(e.target.value)}
                onCompositionStart={() => { composingRef.current = true; }}
                onCompositionEnd={() => { composingRef.current = false; composeEndAtRef.current = Date.now(); }}
                onKeyDown={e => {
                  if (e.key !== 'Enter' || analyzing) return;
                  const composing = composingRef.current || (e.nativeEvent as KeyboardEvent & { isComposing?: boolean }).isComposing;
                  if (composing || Date.now() - composeEndAtRef.current < 500) return;
                  runAnalysis(question || undefined);
                }}
                placeholder="继续追问，如：哪几年是两人感情关键期？"
                disabled={analyzing}
                className="input-base"
                style={{ fontSize: '15px', flex: 1 }}
              />
              <button
                onClick={() => runAnalysis(question || undefined)}
                disabled={analyzing}
                style={{
                  padding: '10px 20px', borderRadius: 'var(--r-sm)', border: 'none',
                  background: analyzing ? 'var(--bg-2)' : 'var(--tx-0)',
                  color: analyzing ? 'var(--tx-3)' : 'white',
                  fontSize: '15px', fontWeight: 500,
                  cursor: analyzing ? 'not-allowed' : 'pointer',
                  transition: 'all 0.15s', whiteSpace: 'normal', wordBreak: 'break-word',
                }}
              >
                {analyzing ? '分析中…' : '继续追问'}
              </button>
            </div>
          </div>
        )}
      </div>

      <InsightHistoryDrawer
        open={historyOpen}
        records={scopeRecords}
        currentChartKey={hemingChartKey}
        scopeLabel="紫微合盘"
        onClose={() => setHistoryOpen(false)}
        onLoad={(r) => {
          const last = [...r.messages].reverse().find((m) => m.role === 'assistant' && !m.hidden);
          if (!last) return;
          setAnalysis(last.content);
          analysisTextRef.current = last.content;
          setAnalysisError(false);
          setApiMissing(false);
          setHistoryOpen(false);
          setTimeout(() => analysisRef.current?.scrollIntoView({ behavior: 'smooth', block: 'start' }), 80);
        }}
        onDelete={(id) => setRecords(removeInsightRecord(id))}
        onClear={() => setRecords(clearInsightRecords('heming'))}
      />

      <style>{`
        @media (max-width: 680px) {
          .heming-grid { grid-template-columns: 1fr !important; }
        }
      `}</style>
    </div>
  );
}