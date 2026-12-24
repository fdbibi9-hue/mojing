'use client';
import { useEffect, useState } from 'react';
import { motion, AnimatePresence } from 'framer-motion';
import clsx from 'clsx';
import type { ZiweiChart, Palace } from '@/lib/ziwei/types';
import { BRANCHES, STEMS } from '@/lib/ziwei/constants';
import { detectSelfSihua } from '@/lib/ziwei/sihua';
import PalaceCell from './PalaceCell';
import TimeNav, { type TimeView, getYearStemIndex, buildSiHuaOverlay } from './TimeNav';

interface ChartBoardProps {
  chart: ZiweiChart;
  /** 卜卦盘：隐藏大限/流年导航，并默认高亮用神宫 */
  horary?: {
    focusBranch?: number;
    title?: string;
    subtitle?: string;
  };
}

/** 选中的四化角标：哪颗星、化什么、落在哪个地支宫、是生年还是叠加（大限/流年） */
interface SiHuaSel {
  starName: string;
  hua: string;
  branch: number;
  overlay: boolean;
}

/** 四化通用释义（静态知识，非 AI 生成） */
const HUA_MEANING: Record<string, string> = {
  '禄': '主收获、机会与资源，凡事增益、易结善缘。',
  '权': '主掌控、扩张与竞争，凡事由我主导，宜以专技立身。',
  '科': '主名声、文书与贵人，凡事显达、有条理。',
  '忌': '主执着、阻碍与消耗，为课题所在，宜收敛面对、谨慎行事。',
};

/** 宫干自化释义（静态知识）：自化 = 宫干四化星恰在本宫内，力量外泄不留 */
const SELF_MEANING: Record<string, string> = {
  '禄': '自化禄属「外漏」：机会易得亦易散，财来财去、易结缘却难久守，宜主动落袋为安。',
  '权': '自化权属「自专」：自主意识强、外露强势，但自我加码、缺乏节制，易流于独断。',
  '科': '自化科属「外显」：处事随和、名声文书外扬，为自化中最温和者，瑕不掩瑜。',
  '忌': '自化忌属「忌出」：自我消耗、执着于内，易在不自知中损耗，力量消散于本宫；凡事宜主动放下、勿钻牛角尖。',
};

/** 四化文字色（与角标配色一致） */
const HUA_TEXT: Record<string, string> = {
  '禄': 'text-emerald-400',
  '权': 'text-blue-400',
  '科': 'text-yellow-400',
  '忌': 'text-red-400',
};

const BRANCH_GRID_POS: Record<number, [number, number]> = {
  5: [1, 1], 6: [1, 2], 7: [1, 3], 8: [1, 4],
  4: [2, 1], 9: [2, 4],
  3: [3, 1], 10: [3, 4],
  2: [4, 1], 1: [4, 2], 0: [4, 3], 11: [4, 4],
};

// 每个地支宫位在网格中的中心坐标（百分比）
const BRANCH_SVG_POS: Record<number, [number, number]> = {
  5: [12.5, 12.5], 6: [37.5, 12.5], 7: [62.5, 12.5], 8: [87.5, 12.5],
  4: [12.5, 37.5],                                      9: [87.5, 37.5],
  3: [12.5, 62.5],                                     10: [87.5, 62.5],
  2: [12.5, 87.5], 1: [37.5, 87.5], 0: [62.5, 87.5], 11: [87.5, 87.5],
};

// 绕盘面顺时针排列（用于三方四正四边形排序）
const CLOCKWISE_INDEX: Record<number, number> = {
  5: 0, 6: 1, 7: 2, 8: 3,
  9: 4, 10: 5,
  11: 6, 0: 7, 1: 8, 2: 9,
  3: 10, 4: 11,
};

function sortClockwise(branches: number[]): number[] {
  return [...branches].sort((a, b) => CLOCKWISE_INDEX[a] - CLOCKWISE_INDEX[b]);
}

/** 三方四正：本宫 + 对宫 + 两个三合宫 */
function getSanFangSiZheng(branch: number): [number, number, number, number] {
  return [
    branch,
    (branch + 6) % 12,   // 对宫
    (branch + 4) % 12,   // 三合1
    (branch + 8) % 12,   // 三合2
  ];
}

const ANIMATION_ORDER = [5, 6, 7, 8, 9, 10, 11, 0, 1, 2, 3, 4];

export default function ChartBoard({ chart, horary }: ChartBoardProps) {
  const [selectedBranch, setSelectedBranch] = useState<number | null>(horary?.focusBranch ?? null);
  const [timeView, setTimeView] = useState<TimeView>('mingpan');
  const [liunianYear, setLiunianYear] = useState<number>(new Date().getFullYear());
  // 点四化角标 → 结构化展示（纯引擎数据 + 静态释义，不走 AI）
  const [sihuaSel, setSihuaSel] = useState<SiHuaSel | null>(null);

  const palaceMap: Record<number, Palace> = {};
  chart.palaces.forEach(p => { palaceMap[p.branch] = p; });

  // 计算当前叠加四化数据（大限或流年）
  const currentDx = chart.daXians[chart.currentDaXianIndex];
  const overlayData: Record<string, string> = (() => {
    if (timeView === 'daxian' && currentDx) {
      const dxPalace = chart.palaces.find(p => p.branch === currentDx.palaceBranch);
      if (dxPalace) return buildSiHuaOverlay(dxPalace.stem);
    }
    if (timeView === 'liunian') {
      return buildSiHuaOverlay(getYearStemIndex(liunianYear));
    }
    return {};
  })();
  const overlayLabel = timeView === 'daxian' ? '限' : timeView === 'liunian' ? '年' : undefined;

  const handlePalaceClick = (branch: number) => {
    // 点宫位只做盘面展示（高亮 + 三方四正连线），不触发 AI
    setSelectedBranch(prev => prev === branch ? null : branch);
  };

  // 点四化角标：再次点击同一角标则收起
  const toggleSiHua = (branch: number) => (starName: string, hua: string, overlay: boolean) => {
    setSihuaSel(prev =>
      prev && prev.branch === branch && prev.starName === starName && prev.hua === hua && prev.overlay === overlay
        ? null
        : { starName, hua, branch, overlay },
    );
  };

  // 换人起盘：清掉盘面宫位选择与四化面板
  const chartKey = `${chart.birthInfo.year}-${chart.birthInfo.month}-${chart.birthInfo.day}-${chart.birthInfo.hour}-${chart.birthInfo.gender}`;
  useEffect(() => {
    setSelectedBranch(horary?.focusBranch ?? null);
    setSihuaSel(null);
  }, [chartKey, horary?.focusBranch]); // eslint-disable-line react-hooks/exhaustive-deps

  // 切时间视角 / 换流年：叠加四化整体变化，面板随之失效
  useEffect(() => {
    setSihuaSel(null);
  }, [timeView, liunianYear]);

  // 三方四正
  const sanFangBranches = selectedBranch !== null ? getSanFangSiZheng(selectedBranch) : null;
  const sanFangSet = sanFangBranches ? new Set(sanFangBranches) : null;

  return (
    <div className="w-full select-none">
      {/* 时间导航轴：卜卦盘不推大限流年，整块隐藏 */}
      {!horary && (
        <TimeNav
          chart={chart}
          view={timeView}
          liunianYear={liunianYear}
          onViewChange={setTimeView}
          onYearChange={setLiunianYear}
        />
      )}

      {/* 命盘标题 */}
      <motion.div
        initial={{ opacity: 0, y: -8 }}
        animate={{ opacity: 1, y: 0 }}
        className="text-center mb-3"
      >
        <div className="text-[12px] tracking-[0.5em] uppercase mb-1" style={{ color: 'var(--t-faint)' }}>
          Zi Wei Dou Shu
        </div>
        <h2 className="text-base tracking-[0.25em] font-medium" style={{ color: 'var(--t-gold)' }}>
          {horary ? (horary.title || '紫微卜卦盘') : `${chart.birthInfo.name ? `${chart.birthInfo.name} · ` : ''}紫微斗数命盘`}
        </h2>
        {horary?.subtitle && (
          <div className="text-[11px] tracking-[0.12em] mt-1" style={{ color: 'var(--t-faint)' }}>{horary.subtitle}</div>
        )}
      </motion.div>

      {/* 4x4 命盘网格（含 SVG 叠加层） */}
      <div
        className="grid rounded-xl overflow-hidden relative"
        style={{
          gridTemplateColumns: 'repeat(4, minmax(0, 1fr))',
          gridTemplateRows: 'repeat(4, auto)',
          gap: '1px',
          background: 'var(--t-border)',
          border: '1px solid var(--t-border)',
          boxShadow: '0 4px 32px rgba(0,0,0,0.15)',
        }}
      >
        {ANIMATION_ORDER.map((branch, i) => {
          const [row, col] = BRANCH_GRID_POS[branch];
          const palace = palaceMap[branch];
          if (!palace) return null;
          return (
            <div key={branch} style={{ gridRow: row, gridColumn: col, background: 'var(--t-bg)' }}>
              <PalaceCell
                palace={palace}
                onClick={() => handlePalaceClick(branch)}
                isSelected={selectedBranch === branch}
                isSanFang={!!(sanFangSet?.has(branch) && selectedBranch !== branch)}
                delay={i * 0.04}
                overlayStarSiHua={Object.keys(overlayData).length > 0 ? overlayData : undefined}
                overlayLabel={overlayLabel}
                onSiHuaClick={toggleSiHua(branch)}
                horary={!!horary}
              />
            </div>
          );
        })}

        {/* 中央信息区 */}
        <motion.div
          initial={{ opacity: 0, scale: 0.95 }}
          animate={{ opacity: 1, scale: 1 }}
          transition={{ delay: 0.5 }}
          className="flex flex-col items-center justify-center p-4 gap-3"
          style={{ gridRow: '2 / 4', gridColumn: '2 / 4', background: 'var(--t-bg)' }}
        >
          <div className="text-[52px] select-none leading-none" style={{ color: 'var(--t-gold)', opacity: 0.12, filter: 'drop-shadow(0 0 12px rgba(180,120,30,0.15))' }}>
            ☯
          </div>

          <div className="text-center space-y-1">
            <div className="text-[11px] tracking-[0.3em] font-medium" style={{ color: 'var(--t-gold)' }}>{horary ? '紫微卜卦' : '紫微斗数'}</div>
            <div className="text-[12px] space-y-0.5" style={{ color: 'var(--t-faint)' }}>
              <div>命宫 <span style={{ color: 'var(--t-gold)', opacity: 0.7 }}>{BRANCHES[chart.mingGongBranch]}</span></div>
              <div>身宫 <span className="text-sky-500/70">{BRANCHES[chart.shenGongBranch]}</span></div>
              <div className="text-[11px]" style={{ color: 'var(--t-gold)', opacity: 0.75 }}>{chart.wuxingJuName}</div>
            </div>
          </div>

          {!horary && chart.currentDaXianIndex >= 0 && (() => {
            const dx = chart.daXians[chart.currentDaXianIndex];
            return (
              <div className="border border-purple-500/30 rounded-lg px-3 py-1.5 text-center"
                style={{ background: 'rgba(147,51,234,0.06)' }}>
                <div className="text-[10px] text-purple-500/80 mb-0.5 tracking-wider">当前大限</div>
                <div className="text-[14px] text-purple-400 font-medium tabular-nums">{dx.startAge}–{dx.endAge}岁</div>
                <div className="text-[11px] text-purple-500/60">{dx.palaceName}</div>
              </div>
            );
          })()}

          {horary && (
            <div className="border rounded-lg px-3 py-1.5 text-center"
              style={{ borderColor: 'var(--t-border)', background: 'var(--t-bg)' }}>
              <div className="text-[10px] tracking-wider mb-0.5" style={{ color: 'var(--t-faint)' }}>用神宫</div>
              <div className="text-[13px] font-medium" style={{ color: 'var(--t-gold)' }}>
                {(() => {
                  const name = chart.palaces.find((p) => p.branch === horary.focusBranch)?.name || '命宫';
                  return name.endsWith('宫') ? name : `${name}宫`;
                })()}
              </div>
              <div className="text-[10px] mt-0.5" style={{ color: 'var(--t-faint)' }}>直看为主 · 来因辅参</div>
            </div>
          )}

          <div className="text-[10px] text-center leading-relaxed font-mono" style={{ color: 'var(--t-faint)', opacity: 0.75 }}>
            {chart.lunarInfo.lunarYear}·{chart.lunarInfo.isLeapMonth ? '闰' : ''}
            {chart.lunarInfo.lunarMonth}·{chart.lunarInfo.lunarDay}
          </div>
        </motion.div>

        {/* ── 三方四正 SVG 连线（绝对定位在 grid 内部，受 overflow:hidden 裁切） ── */}
        <AnimatePresence>
          {sanFangBranches !== null && (
            <motion.div
              key={`sf-${selectedBranch}`}
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0 }}
              transition={{ duration: 0.3 }}
              className="pointer-events-none"
              style={{
                position: 'absolute',
                inset: 0,
                zIndex: 20,
              }}
            >
              <svg
                width="100%"
                height="100%"
                xmlns="http://www.w3.org/2000/svg"
                style={{ display: 'block' }}
              >
                {(() => {
                  // 三角形（三方）+ 一条直线（对宫）
                  const p0 = BRANCH_SVG_POS[sanFangBranches[0]]; // 本宫
                  const p1 = BRANCH_SVG_POS[sanFangBranches[1]]; // 对宫
                  const p2 = BRANCH_SVG_POS[sanFangBranches[2]]; // 三合1
                  const p3 = BRANCH_SVG_POS[sanFangBranches[3]]; // 三合2
                  const dash = "6,5";
                  const stroke = "rgba(37,99,235,0.55)";
                  const sw = "1.5";
                  return (
                    <>
                      {/* 对宫直线：本宫 ↔ 对宫（穿过中心） */}
                      <line
                        x1={`${p0[0]}%`} y1={`${p0[1]}%`}
                        x2={`${p1[0]}%`} y2={`${p1[1]}%`}
                        stroke={stroke} strokeWidth={sw}
                        strokeDasharray={dash} strokeLinecap="round"
                      />
                      {/* 三合三角形：本宫 → 三合1 → 三合2 → 本宫 */}
                      <line
                        x1={`${p0[0]}%`} y1={`${p0[1]}%`}
                        x2={`${p2[0]}%`} y2={`${p2[1]}%`}
                        stroke={stroke} strokeWidth={sw}
                        strokeDasharray={dash} strokeLinecap="round"
                      />
                      <line
                        x1={`${p2[0]}%`} y1={`${p2[1]}%`}
                        x2={`${p3[0]}%`} y2={`${p3[1]}%`}
                        stroke={stroke} strokeWidth={sw}
                        strokeDasharray={dash} strokeLinecap="round"
                      />
                      <line
                        x1={`${p3[0]}%`} y1={`${p3[1]}%`}
                        x2={`${p0[0]}%`} y2={`${p0[1]}%`}
                        stroke={stroke} strokeWidth={sw}
                        strokeDasharray={dash} strokeLinecap="round"
                      />
                      {/* 四个宫位中心标记点 */}
                      {[p0, p1, p2, p3].map((p, i) => (
                        <circle
                          key={i}
                          cx={`${p[0]}%`} cy={`${p[1]}%`}
                          r="3"
                          fill={i === 0 ? 'rgba(37,99,235,0.8)' : 'rgba(37,99,235,0.45)'}
                        />
                      ))}
                    </>
                  );
                })()}
              </svg>
            </motion.div>
          )}
        </AnimatePresence>
      </div>

      {/* ── 四化结构化展示（点四化角标触发，不走 AI） ── */}
      <AnimatePresence initial={false}>
        {sihuaSel && (() => {
          const self = palaceMap[sihuaSel.branch];
          if (!self) return null;
          const sf = getSanFangSiZheng(sihuaSel.branch);
          const rows = sf
            .map((b, i) => ({ palace: palaceMap[b], role: i === 0 ? '本宫' : i === 1 ? '对宫' : '三合' }))
            .filter((r): r is { palace: Palace; role: string } => !!r.palace);
          const sourceLabel = sihuaSel.overlay
            ? (timeView === 'daxian' ? '大限四化' : '流年四化')
            : '生年四化';
          const stemName = sihuaSel.overlay
            ? (timeView === 'daxian'
              ? (currentDx?.stemName ?? '')
              : STEMS[getYearStemIndex(liunianYear)])
            : STEMS[chart.lunarInfo.yearStem];
          const starsText = (p: Palace) => {
            const majors = p.stars.filter(s => s.type === 'major');
            if (majors.length === 0) {
              const borrowed = p.borrowedStars && p.borrowedStars.length > 0 ? p.borrowedStars.join('、') : '';
              return borrowed ? `空宫（借 ${p.borrowedFromName ?? ''}：${borrowed}）` : '空宫';
            }
            return majors
              .map(s => {
                const natal = s.siHua ? `化${s.siHua}` : '';
                const ov = overlayData[s.name];
                const ovTxt = ov ? `${overlayLabel ?? ''}化${ov}` : '';
                return `${s.name}${natal}${ovTxt ? `[${ovTxt}]` : ''}`;
              })
              .join('、');
          };
          const b0 = rows[0]?.palace;
          const b1 = rows[1]?.palace;
          const b2 = rows[2]?.palace;
          const b3 = rows[3]?.palace;
          return (
            <motion.div
              key={`sihua-${sihuaSel.branch}-${sihuaSel.starName}-${sihuaSel.hua}-${sihuaSel.overlay}`}
              initial={{ opacity: 0, y: -6 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0, y: -6 }}
              transition={{ duration: 0.22 }}
              className="mt-3 rounded-xl p-4"
              style={{ background: 'var(--t-bg)', border: '1px solid var(--t-border)', boxShadow: '0 2px 16px rgba(0,0,0,0.08)' }}
            >
              {/* 标题行 */}
              <div className="flex items-center gap-2 flex-wrap mb-1.5">
                <span className={clsx('text-[15px] font-bold', HUA_TEXT[sihuaSel.hua])}>化{sihuaSel.hua}</span>
                <span className="text-[15px] font-bold" style={{ color: 'var(--t-gold)' }}>{sihuaSel.starName}</span>
                <span className="text-[13px]" style={{ color: 'var(--t-faint)' }}>
                  落【{self.name}】{STEMS[self.stem]}{BRANCHES[self.branch]}
                </span>
                <span
                  className="text-[10px] px-1.5 py-0.5 rounded-full font-medium"
                  style={{ color: 'var(--t-gold)', border: '1px solid var(--t-border)', opacity: 0.85 }}
                >
                  {sourceLabel}{stemName ? ` · ${stemName}干` : ''}
                </span>
                <button
                  type="button"
                  aria-label="收起四化详情"
                  onClick={() => setSihuaSel(null)}
                  className="ml-auto w-6 h-6 flex items-center justify-center rounded-md transition-colors hover:opacity-70"
                  style={{ color: 'var(--t-faint)', border: '1px solid var(--t-border)' }}
                >
                  ✕
                </button>
              </div>

              {/* 通用释义 */}
              <p className="text-[12px] leading-relaxed mb-3" style={{ color: 'var(--t-faint)' }}>
                {HUA_MEANING[sihuaSel.hua]}
              </p>

              {/* 三方四正明细 */}
              <div className="space-y-1.5 mb-3">
                {rows.map(({ palace: p, role }) => {
                  const selfList = detectSelfSihua(p);
                  return (
                    <div key={p.branch} className="flex items-start gap-2 text-[12px] leading-relaxed">
                      <span
                        className="flex-shrink-0 text-[10px] px-1.5 py-px rounded font-medium mt-px"
                        style={{
                          color: role === '本宫' ? 'var(--t-gold)' : 'var(--t-faint)',
                          border: '1px solid var(--t-border)',
                        }}
                      >
                        {role}
                      </span>
                      <span className="flex-shrink-0 font-medium" style={{ color: 'var(--t-gold)', opacity: 0.85 }}>
                        {p.name}
                      </span>
                      {/* 宫干自化标注（本命宫干使宫内星自化） */}
                      {selfList.map(s => (
                        <span
                          key={s.starName}
                          className={clsx(
                            'flex-shrink-0 text-[10px] px-1 py-px rounded border font-medium mt-px leading-none',
                            'border-dashed',
                            HUA_TEXT[s.siHua],
                          )}
                          title={`宫干${STEMS[p.stem]}使${s.starName}自化${s.siHua}（在本宫内，力量外泄）`}
                        >
                          自化{s.siHua}
                        </span>
                      ))}
                      <span style={{ color: 'var(--t-faint)' }}>
                        {STEMS[p.stem]}{BRANCHES[p.branch]} · {starsText(p)}
                      </span>
                    </div>
                  );
                })}
              </div>

              {/* 本宫自化详情（宫干四化星恰在本宫，力量外泄不留） */}
              {(() => {
                const selfList = detectSelfSihua(self);
                if (selfList.length === 0) return null;
                return (
                  <div
                    className="mb-3 rounded-lg px-3 py-2"
                    style={{ background: 'rgba(37,99,235,0.05)', border: '1px dashed var(--t-border)' }}
                  >
                    <div className="flex items-center gap-1.5 flex-wrap mb-1">
                      <span className="text-[11px] font-medium tracking-wide" style={{ color: 'var(--t-gold)' }}>
                        本宫自化
                      </span>
                      {selfList.map(s => (
                        <span
                          key={s.starName}
                          className={clsx('text-[10px] px-1.5 py-px rounded-full border font-medium border-dashed', HUA_TEXT[s.siHua])}
                        >
                          {s.starName}自化{s.siHua}
                        </span>
                      ))}
                    </div>
                    {selfList.map(s => (
                      <p key={s.starName} className="text-[12px] leading-relaxed" style={{ color: 'var(--t-faint)' }}>
                        {SELF_MEANING[s.siHua]}
                      </p>
                    ))}
                  </div>
                );
              })()}

              {/* 飞化路径一句话（口径：禄权科入宫「照」对宫；忌入宫「冲」对宫） */}
              {b0 && b1 && b2 && b3 && (
                <p className="text-[12px] leading-relaxed" style={{ color: 'var(--t-faint)' }}>
                  飞化路径：化{sihuaSel.hua}入
                  <span className="font-medium" style={{ color: 'var(--t-gold)' }}>【{b0.name}】</span>
                  ，{sihuaSel.hua === '忌' ? '冲' : '照'}
                  <span className="font-medium" style={{ color: 'var(--t-gold)' }}>【{b1.name}】</span>
                  ，三方会<span className="font-medium" style={{ color: 'var(--t-gold)' }}>【{b2.name}】【{b3.name}】</span>
                  ，构成三方四正。
                  {sihuaSel.hua === '忌' && (
                    <>
                      {' '}化忌冲击力指向对宫，<span className="font-medium" style={{ color: 'var(--t-gold)' }}>【{b1.name}】</span>
                      所主事务易受扰动，宜先安内再图外。
                    </>
                  )}
                </p>
              )}
            </motion.div>
          );
        })()}
      </AnimatePresence>

      {/* 图例 */}
      <motion.div
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        transition={{ delay: 0.7 }}
        className="mt-3 flex items-center justify-center gap-2 text-[11px] flex-wrap"
      >
        {[
          { h: '化禄', c: 'text-emerald-500 border-emerald-500/30' },
          { h: '化权', c: 'text-blue-500 border-blue-500/30' },
          { h: '化科', c: 'text-yellow-500 border-yellow-500/30' },
          { h: '化忌', c: 'text-red-500 border-red-500/30' },
        ].map(({ h, c }) => (
          <span key={h} className={`border px-1.5 py-0.5 rounded-full font-medium ${c}`}>{h}</span>
        ))}
        <span className="px-1.5 py-0.5 rounded-full" style={{ color: 'var(--t-faint)', border: '1px solid var(--t-border)' }}>
          点击宫位看三方四正 · 点四化角标看落宫路径
        </span>
      </motion.div>
    </div>
  );
}
