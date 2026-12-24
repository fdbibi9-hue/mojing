'use client';
/**
 * LifeKLine — 人生 K 线图（三套主盘共用）。
 *
 * 页面里只放一个入口按钮，不预渲染 SVG；点击后才挂载全屏图并计算数据。
 * 全屏内部保留完整功能：100 年蜡烛、MA10、峰值、hover/拖动查看、点击选年。
 * 这样首屏不再为三张 K 线付出 SVG 与布局成本，但打开后不删数据、不降细节。
 */
import {
  useCallback, useEffect, useMemo, useRef, useState,
  type CSSProperties, type MouseEvent as ReactMouseEvent, type PointerEvent as ReactPointerEvent,
} from 'react';
import {
  buildBaziLifeKLine, buildVedicLifeKLine, buildZiweiLifeKLine,
  type KLineSystem, type LifeKLineData,
} from '@/lib/lifekline';
import type { BaziChart } from '@/lib/bazi/calc';
import type { ZiweiChart } from '@/lib/ziwei/types';
import type { VedicChart } from '@/lib/vedic';
import { useBackClose } from './useBackClose';

type Props = { style?: CSSProperties; compact?: boolean } & (
  | { system: 'bazi'; chart: BaziChart }
  | { system: 'ziwei'; chart: ZiweiChart }
  | { system: 'vedic'; chart: VedicChart }
);

const UP = 'rgb(46,158,107)';
const DOWN = 'rgb(193,72,59)';
const SYSTEM_LABEL: Record<KLineSystem, string> = {
  bazi: '子平八字',
  ziwei: '紫微斗数',
  vedic: '吠陀占星',
};

function makeData(system: KLineSystem, chart: unknown): LifeKLineData {
  if (system === 'bazi') return buildBaziLifeKLine(chart as BaziChart);
  if (system === 'ziwei') return buildZiweiLifeKLine(chart as ZiweiChart);
  return buildVedicLifeKLine(chart as VedicChart);
}

// V14：全局强制竖屏，不再切换横屏。
function setNativeLandscape(_on: boolean): void {}

function FullKLine(props: Props & { onClose: () => void }) {
  const data = useMemo(() => makeData(props.system, props.chart), [props.system, props.chart]);
  const [picked, setPicked] = useState<number>(() => {
    const i = data.points.findIndex((p) => p.year === new Date().getFullYear());
    return i >= 0 ? i : 0;
  });
  const [hover, setHover] = useState<number | null>(null);
  const lastMove = useRef(0);

  useEffect(() => {
    const body = document.body;
    const root = document.documentElement;
    const prevOverflow = body.style.overflow;
    body.style.overflow = 'hidden';
    // 全屏时把背景星空/装饰动画停掉，避免透明层后面还在合成 Canvas。
    root.classList.add('zw-kline-full-open');
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') props.onClose();
    };
    window.addEventListener('keydown', onKey);
    return () => {
      body.style.overflow = prevOverflow;
      root.classList.remove('zw-kline-full-open');
      window.removeEventListener('keydown', onKey);
    };
  }, [props.onClose]);

  const dims = useMemo(() => ({
    vw: 1000,
    vh: 380,
    m: { l: 42, r: 42, t: 18, b: 30 },
  }), []);

  const geom = useMemo(() => {
    const { vw, vh, m } = dims;
    const plotW = vw - m.l - m.r;
    const plotH = vh - m.t - m.b;
    const step = plotW / 100;
    const bodyW = Math.max(3.2, step * 0.62);
    const x = (i: number) => m.l + (i + 0.5) * step;
    const y = (v: number) => m.t + ((95 - v) / 80) * plotH;
    const labelEvery = 10;

    const grid = [15, 35, 55, 75, 95].map((v) => (
      <g key={`g-${v}`}>
        <line
          x1={m.l} x2={vw - m.r} y1={y(v)} y2={y(v)}
          stroke="var(--bdr)" strokeWidth={0.6} strokeDasharray={v === 55 ? '0' : '3 4'} opacity={0.7}
        />
        <text x={m.l - 4} y={y(v) + 3} textAnchor="end" fontSize={9} fill="var(--tx-3)">{v}</text>
      </g>
    ));

    const years = data.points.map((p, i) => (
      i % labelEvery === 0 ? (
        <text key={`y-${p.year}`} x={x(i)} y={vh - 6} textAnchor="middle" fontSize={9} fill="var(--tx-3)">
          {p.age}岁
        </text>
      ) : null
    ));

    const candles = data.points.map((p, i) => {
      const up = p.close >= p.open;
      const top = y(Math.max(p.open, p.close));
      const h = Math.max(1.1, Math.abs(y(p.open) - y(p.close)));
      return {
        up,
        wick: `M${x(i).toFixed(1)} ${y(p.high).toFixed(1)}V${y(p.low).toFixed(1)}`,
        body: `M${(x(i) - bodyW / 2).toFixed(1)} ${top.toFixed(1)}h${bodyW.toFixed(1)}v${h.toFixed(1)}h${(-bodyW).toFixed(1)}Z`,
      };
    });

    // 100 根蜡烛压成 4 条 path，视觉不变；打开全屏后也不会制造 300 个 DOM 节点。
    const wickPath = (up: boolean) => candles.filter((c) => c.up === up).map((c) => c.wick).join('');
    const bodyPath = (up: boolean) => candles.filter((c) => c.up === up).map((c) => c.body).join('');

    let maPath = '';
    for (let i = 9; i < data.points.length; i += 1) {
      let s = 0;
      for (let k = i - 9; k <= i; k += 1) s += data.points[k].close;
      const v = s / 10;
      maPath += `${maPath ? 'L' : 'M'}${x(i).toFixed(1)},${y(v).toFixed(1)}`;
    }

    const peakIndex = data.peak
      ? data.points.findIndex((p) => p.year === data.peak!.year)
      : -1;

    return {
      vw, vh, m, step, x, y, grid, years,
      upWicks: wickPath(true), downWicks: wickPath(false),
      upBodies: bodyPath(true), downBodies: bodyPath(false),
      maPath, peakIndex,
    };
  }, [data, dims]);

  const staticLayer = useMemo(() => (
    <>
      {geom.grid}
      {geom.years}
      <path d={geom.upWicks} stroke={UP} strokeWidth={1} fill="none" />
      <path d={geom.downWicks} stroke={DOWN} strokeWidth={1} fill="none" />
      <path d={geom.upBodies} fill={UP} />
      <path d={geom.downBodies} fill={DOWN} />
      {geom.maPath && (
        <path d={geom.maPath} fill="none" stroke="var(--ac, #b8860b)" strokeWidth={1.2} opacity={0.75} />
      )}
      {geom.peakIndex >= 0 && data.peak && (
        <text
          x={geom.x(geom.peakIndex)} y={geom.y(data.peak.high) - 5} textAnchor="middle"
          fontSize={11} fill="var(--ac, #b8860b)"
        >★</text>
      )}
    </>
  ), [geom, data]);

  const curIdx = Math.max(0, Math.min(data.points.length - 1, hover ?? picked));
  const cur = data.points[curIdx];

  const indexFromEvent = (e: { currentTarget: SVGSVGElement; clientX: number }): number => {
    const rect = e.currentTarget.getBoundingClientRect();
    const vx = ((e.clientX - rect.left) / Math.max(1, rect.width)) * geom.vw;
    const i = Math.floor((vx - geom.m.l) / geom.step);
    return Math.max(0, Math.min(data.points.length - 1, i));
  };

  const handleMove = (e: ReactPointerEvent<SVGSVGElement>) => {
    const now = performance.now();
    // 拖动查看时 40ms 一次足够，避免低端 WebView 每个 pointermove 都排一次 React 更新。
    if (now - lastMove.current < 40) return;
    lastMove.current = now;
    const i = indexFromEvent(e);
    setHover((prev) => (prev === i ? prev : i));
  };

  const handleClick = (e: ReactMouseEvent<SVGSVGElement>) => {
    setPicked(indexFromEvent(e));
    setHover(null);
  };

  const renderHead = () => (
    <div style={{ display: 'flex', alignItems: 'flex-start', justifyContent: 'space-between', gap: 10, flexWrap: 'wrap' }}>
      <div>
        <div style={{ fontSize: 16, letterSpacing: '0.14em', color: 'var(--tx-1)' }}>
          人生 K 线 <span style={{ fontSize: 10.5, letterSpacing: '0.08em', color: 'var(--tx-3)', marginLeft: 5 }}>算法演示</span>
        </div>
        <div style={{ fontSize: 12, letterSpacing: '0.04em', color: 'var(--tx-3)', marginTop: 4 }}>
          {data.title.replace(/^.*·\s*/, '')} · {data.subtitle}
        </div>
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 14, fontSize: 11, color: 'var(--tx-3)', letterSpacing: '0.04em', flexWrap: 'wrap' }}>
        <span><i style={{ display: 'inline-block', width: 8, height: 8, background: UP, marginRight: 3 }} />吉（涨）</span>
        <span><i style={{ display: 'inline-block', width: 8, height: 8, background: DOWN, marginRight: 3 }} />凶（跌）</span>
        <span>— MA10</span>
      </div>
    </div>
  );

  const renderSvg = () => (
    <svg
      viewBox={`0 0 ${geom.vw} ${geom.vh}`}
      width="100%"
      height="100%"
      style={{ display: 'block', width: '100%', height: '100%', touchAction: 'none' }}
      role="img"
      aria-label={`人生K线，${data.points[0].year} 至 ${data.points[data.points.length - 1].year} 年`}
      onPointerMove={handleMove}
      onPointerLeave={() => setHover(null)}
      onClick={handleClick}
    >
      {staticLayer}
      <line
        x1={geom.x(curIdx)} x2={geom.x(curIdx)} y1={geom.m.t} y2={geom.vh - geom.m.b}
        stroke="var(--tx-2)" strokeWidth={0.8} strokeDasharray="2 3" opacity={0.6}
      />
      <circle
        cx={geom.x(curIdx)} cy={geom.y(cur.close)} r={3.6}
        fill={cur.close >= cur.open ? UP : DOWN} stroke="var(--bg-1, #141a26)" strokeWidth={1}
      />
    </svg>
  );

  return (
    <div
      className="zw-kline-full"
      role="dialog"
      aria-modal="true"
      aria-label="人生K线全屏"
      onClick={(e) => { if (e.target === e.currentTarget) props.onClose(); }}
    >
      <div className="zw-kline-full__panel">
        <div className="zw-kline-full__bar">
          {renderHead()}
          <button type="button" className="zw-kline-full__close" onClick={props.onClose} aria-label="关闭全屏">×</button>
        </div>
        <div className="zw-kline-full__chart">{renderSvg()}</div>
        <div style={{
          display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: '7px 18px',
          marginTop: 10, paddingTop: 10, borderTop: '1px dashed var(--bdr)',
          fontSize: 12.5, color: 'var(--tx-2)', letterSpacing: '0.03em',
        }}>
          <b style={{ color: 'var(--tx-1)' }}>{cur.year} 年 · {cur.age} 岁 · {cur.tag}</b>
          <span>开 {cur.open}</span>
          <span>高 {cur.high}</span>
          <span>低 {cur.low}</span>
          <span style={{ color: cur.close >= cur.open ? UP : DOWN }}>收 {cur.close}</span>
          <span style={{ color: 'var(--tx-3)' }}>{cur.note}</span>
        </div>
        <div style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.7, marginTop: 7 }}>
          峰值 {data.peak?.year}（{data.peak?.age} 岁） · 谷底 {data.valley?.year}（{data.valley?.age} 岁） · 百年均分 {data.avg}。
          {data.method}
          仅为算法演示与文化研究，不构成任何预测。
        </div>
      </div>
    </div>
  );
}

export default function LifeKLine(props: Props) {
  const [full, setFull] = useState(false);
  const close = useCallback(() => setFull(false), []);
  useBackClose(full, close);

  return (
    <>
      <div className="zw-kline-entry-wrap" style={{ marginTop: props.compact ? 0 : 16, ...props.style }}>
        <button
          type="button"
          className={`zw-kline-entry${props.compact ? ' is-compact' : ''}`}
          onClick={() => setFull(true)}
          aria-label="全屏查看人生K线"
        >
          <span className="zw-kline-entry__mark" aria-hidden="true">⛶</span>
          <span className="zw-kline-entry__copy">
            <span className="zw-kline-entry__kicker">LIFE K-LINE · 算法演示</span>
            <strong>人生 K 线</strong>
            <span className="zw-kline-entry__sub">{SYSTEM_LABEL[props.system]} · 100 年流年</span>
          </span>
          <span className="zw-kline-entry__go">全屏 <i>→</i></span>
        </button>
      </div>
      {full && <FullKLine {...props} onClose={close} />}
    </>
  );
}
