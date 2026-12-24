'use client';
import { useCallback, useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import BirthForm, { type BirthFormState } from '@/components/BirthForm';
import ChartBoard from '@/components/ChartBoard';
import InsightPanel from '@/components/InsightPanel';
import V4Panel from '@/components/V4Panel';
import HistoryList from '@/components/HistoryList';
import { generateChart } from '@/lib/ziwei/algorithm';
import { useHistory, historyKey, type HistoryEntry } from '@/lib/ziwei/history';
import AgreementModal from '@/components/AgreementModal';
import SiteHeader from '@/components/SiteHeader';
import { formToBirthInfo } from '@/lib/ziwei/share';
import { chargePoints } from '@/lib/client/points';
import type { BirthInfo, ZiweiChart } from '@/lib/ziwei/types';

/**
 * 命盘页 —— 排盘引擎 Demo
 *
 * 用本仓库的排盘引擎 generateChart() 配合基础 UI 组件，渲染一张完整紫微命盘
 * + 基础解读，并支持本命 / 大限 / 流年切换。
 *
 * 记忆存储：每次成功排盘会把出生资料写进浏览器 localStorage（lib/ziwei/history.ts），
 * 下次进来直接点就能复现同一张盘；也可「编辑」回填表单改参数再排。
 */
export default function ChartPage() {
  const [chart, setChart] = useState<ZiweiChart | null>(null);

  const { history, ready, saveForm, open, remove, clear } = useHistory();

  // BirthForm 每次改动都会回传最新表单；排盘成功时用它写记忆，避免在提交处手拼 BirthInfo
  const latestForm = useRef<BirthFormState | null>(null);
  const submitLock = useRef(false);
  // 当前这张盘来自哪条历史记录（用于高亮 + 再次点击时 MRU 置顶）
  const [activeId, setActiveId] = useState<string | null>(null);
  // 回填表单：BirthForm 只在挂载时读 initialData，所以换人时要靠 key 重新挂载
  const [prefill, setPrefill] = useState<{ form: BirthFormState; key: number } | null>(null);
  // 右栏视图：AI 解读 / 数据参考原文（同盘互相印证）
  const [rightTab, setRightTab] = useState<'ai' | 'v4'>('ai');

  const showChart = useCallback((info: BirthInfo) => {
    setChart(generateChart(info));
  }, []);

  // ── 表单提交：排盘 + 记进历史 ──
  const handleSubmit = useCallback(async (info: BirthInfo) => {
    if (!ready || submitLock.current) return;
    submitLock.current = true;
    try {
    const form = latestForm.current;
    // 同一份出生资料已经排过盘：只打开，不再重复扣排盘积分。
    const already = !!form && history.some((entry) => historyKey(entry.form) === historyKey(form));
    if (!already) {
      const charged = await chargePoints('chart', 'ziwei');
      if (!charged.ok) return;
    }
    if (form) saveForm(form);
    setActiveId(null);
    showChart(info);
    } finally {
      submitLock.current = false;
    }
  }, [history, ready, saveForm, showChart]);

  // ── 从历史点进去：同一份资料直接复现盘，不用重填 ──
  const handleOpen = useCallback((entry: HistoryEntry) => {
    open(entry.id);
    setActiveId(entry.id);
    showChart(formToBirthInfo(entry.form));
  }, [open, showChart]);

  // ── 「编辑」：把资料回填到表单，回到输入态 ──
  const handleEdit = useCallback((entry: HistoryEntry) => {
    latestForm.current = entry.form;
    setPrefill({ form: entry.form, key: Date.now() });
    setActiveId(entry.id);
    setChart(null);
  }, []);

  const startNew = useCallback(() => {
    latestForm.current = null;
    setPrefill(null);
    setActiveId(null);
    setChart(null);
  }, []);

  // 首页「继续上次排盘」带 ?open=last / ?open=<id> 进来时，自动打开那张盘；
  // 数据参考 查阅页带 ?y=&m=&d=&h=&g= 进来时，按该出生信息直接起盘并切到印证栏。
  // 直接读 window.location.search，不用 useSearchParams（避免客户端页的预渲染 Suspense 约束）。
  const autoOpened = useRef(false);
  const wantedOpen = useRef<string | undefined>(undefined);
  useEffect(() => {
    if (!ready || autoOpened.current) return;

    // 优先读当前 URL；静态导出下 router.push 会吃掉 query，首页同时写 sessionStorage 标记。
    const liveSearch = window.location.search;
    const sp = new URLSearchParams(liveSearch || (window as unknown as { __ZW_INIT_SEARCH__?: string }).__ZW_INIT_SEARCH__ || '');
    if (wantedOpen.current === undefined) {
      window.history.replaceState(null, '', '/chart');

      // ── 来自 数据参考 查阅页：按参数起盘，并直接落到「数据参考」栏 ──
      const y = Number(sp.get('y'));
      const mo = Number(sp.get('m'));
      const d = Number(sp.get('d'));
      const h = Number(sp.get('h'));
      const g = sp.get('g');
      const dateOk = Number.isInteger(y) && y >= 1900 && y <= 2026
        && Number.isInteger(mo) && mo >= 1 && mo <= 12
        && Number.isInteger(d) && d >= 1 && d <= 31
        && (() => { const dt = new Date(y, mo - 1, d); return dt.getFullYear() === y && dt.getMonth() === mo - 1 && dt.getDate() === d; })();
      if (dateOk && Number.isInteger(h) && h >= 0 && h <= 11 && (g === 'male' || g === 'female')) {
        autoOpened.current = true;
        setRightTab('v4');
        showChart({ year: y, month: mo, day: d, hour: h, gender: g });
        return;
      }

      let flagged = '';
      try {
        flagged = sessionStorage.getItem('zwOpenChart') || '';
      } catch { /* ignore */ }
      wantedOpen.current = sp.get('open') || flagged || '';
      if (!wantedOpen.current) {
        autoOpened.current = true;
        return;
      }
    }

    const want = wantedOpen.current;
    if (!want) return;
    let cached: HistoryEntry | null = null;
    if (want === 'last') {
      try {
        const raw = sessionStorage.getItem('zwOpenChartEntry');
        if (raw) cached = JSON.parse(raw) as HistoryEntry;
      } catch { /* ignore */ }
    }
    // ready 已 true 但 history 还有一帧才写入时，先等历史加载，别把 autoOpened 提前锁死。
    if (history.length === 0 && !cached) return;
    const entry = want === 'last' ? (history[0] || cached) : history.find(e => e.id === want);
    if (entry) {
      if (history.length === 0 && cached) {
        // 客户端跳转时 chart 页的历史还没读完：直接用首页带过来的那条记录起盘。
        setActiveId(entry.id);
        showChart(formToBirthInfo(entry.form));
        saveForm(entry.form);
      } else {
        handleOpen(entry);
      }
    }
    autoOpened.current = true;
    wantedOpen.current = '';
    // 客户端路由可能短暂重挂载一次：标记晚一点清，避免第二实例读不到。
    if (want === 'last') {
      setTimeout(() => {
        try {
          sessionStorage.removeItem('zwOpenChart');
          sessionStorage.removeItem('zwOpenChartEntry');
        } catch { /* ignore */ }
      }, 15000);
    }
  }, [ready, history, handleOpen, showChart, saveForm]);

  // ── 未起盘：出生信息表单 + 历史快速入口 ──
  if (!chart) {
    return (
      <>
      <SiteHeader label="墨荆 · 紫微" />
      <main className="zg-container zg-container--reading">
        <div className="text-center" style={{ marginBottom: 28 }}>
          <h1 style={{ fontSize: 'clamp(26px, 5vw, 38px)', fontWeight: 700, letterSpacing: '0.18em', color: 'var(--tx-0)' }}>紫微斗数排盘</h1>
          <p style={{ fontSize: 13, color: 'var(--tx-2)', marginTop: 10, letterSpacing: '0.06em', lineHeight: 1.8 }}>
            输入出生年月日时，排盘引擎即时生成命盘。
          </p>
        </div>
        <BirthForm
          key={prefill?.key ?? 'fresh'}
          initialData={prefill?.form}
          onFormSave={form => { latestForm.current = form; }}
          onSubmit={handleSubmit} draftKey="zwDraftChart"
        />
        <HistoryList
          items={ready ? history : []}
          activeId={activeId}
          onOpen={handleOpen}
          onEdit={handleEdit}
          onRemove={remove}
          onClear={clear}
        />
    <AgreementModal />
      </main>
      </>
    );
  }

  // ── 已起盘：命盘 + 解读 ──
  return (
    <>
    <SiteHeader label="墨荆 · 紫微" />
    <main className="zg-container">
      <div style={{ display: 'flex', alignItems: 'center', gap: 12, marginBottom: 14, flexWrap: 'wrap' }}>
        <button
          type="button"
          onClick={startNew}
          className="ui-btn ui-btn--ghost ui-btn--sm ds-press"
        >
          ← 重新起盘
        </button>
        {activeId && (
          <button
            type="button"
            onClick={() => {
              const entry = history.find(e => e.id === activeId);
              if (entry) handleEdit(entry);
            }}
            className="ui-btn ui-btn--gold ui-btn--sm ds-press"
          >
            编辑这份资料
          </button>
        )}
      </div>

      {ready && history.length > 1 && (
        <div style={{ marginBottom: 12 }}>
          <HistoryList variant="row" items={history} activeId={activeId} onOpen={handleOpen} />
        </div>
      )}

      <div
        className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_minmax(0,460px)] xl:grid-cols-[minmax(0,1fr)_minmax(0,520px)]"
        style={{
          gap: 20, marginTop: 16, alignItems: 'start',
        }}
      >
        <div className="min-w-0">
          <ChartBoard chart={chart} />
        </div>

        <div>
          {/* 右栏视图切换：AI 解读 ⇄ 数据参考 同盘原文（互相印证） */}
          <div
            className="ui-seg grid grid-cols-2 mb-2"
            role="tablist"
            aria-label="右栏内容"
          >
            {([
              { id: 'ai', label: 'AI 解读' },
              { id: 'v4', label: '数据参考' },
            ] as const).map(t => {
              const on = rightTab === t.id;
              return (
                <button
                  key={t.id}
                  type="button"
                  role="tab"
                  aria-selected={on}
                  onClick={() => setRightTab(t.id)}
                  className="ui-seg__item"
                  data-on={on ? 'true' : 'false'}
                >
                  {t.label}
                </button>
              );
            })}
          </div>

          {/* 两个面板都保持挂载：切回 AI 解读时对话与流式结果不丢 */}
          <div style={{ display: rightTab === 'ai' ? 'block' : 'none' }}>
            {/* key 绑定出生信息：换一个人起盘时重置解读，避免沿用上一个人的内容 */}
            <InsightPanel
              key={`${chart.birthInfo.year}-${chart.birthInfo.month}-${chart.birthInfo.day}-${chart.birthInfo.hour}-${chart.birthInfo.gender}`}
              chart={chart}
            />
          </div>
          <div style={{ display: rightTab === 'v4' ? 'block' : 'none' }}>
            <V4Panel chart={chart} active={rightTab === 'v4'} />
          </div>
        </div>
      </div>
    <AgreementModal />
    </main>
    </>
  );
}