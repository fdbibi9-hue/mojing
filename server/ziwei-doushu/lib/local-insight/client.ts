/**
 * 客户端本地解读入口：不经过任何 /api 请求，断网也可以直接出结果。
 *
 * 这里只引入纯函数规则模块（八字 / 紫微 / 吠陀 / 合盘 / 已排好的二级术数结果），
 * 不引入 calcShushu 及任何 node:child_process 计算器，保证能打进 APK / EXE。
 */
import type { BaziInput } from '@/lib/bazi/calc';
import type { ZiweiChart } from '@/lib/ziwei/types';
import type { VedicChart } from '@/lib/vedic';
import { localBaziCards } from './bazi';
import { localZiweiCards } from './ziwei';
import { localVedicCards } from './vedic';
import { localHemingCards } from './heming';
import { cardsToMarkdown } from './cards';
import { localShushuCardsFromResult, type ShushuViewResult } from './shushu-view';

export type LocalInsightKind = 'bazi' | 'ziwei' | 'vedic' | 'shushu';

export type LocalInsightOptions = {
  topic?: string;
  chart?: Record<string, unknown>;
  chartB?: Record<string, unknown>;
  labelA?: string;
  labelB?: string;
  /** 二级术数：ShushuWorkbench 已经排好的结果；没有结果时无法离线重算 */
  result?: ShushuViewResult;
};

export function hasClientLocalInsight(kind: LocalInsightKind): boolean {
  return kind === 'bazi' || kind === 'ziwei' || kind === 'vedic';
}

/** 同步生成与 /api/local-insight 相同的 Markdown 文本。 */
export function localInsightText(
  kind: LocalInsightKind,
  payload: Record<string, unknown>,
  options: LocalInsightOptions = {},
): string {
  const topic = options.topic?.trim() || undefined;

  if (kind === 'bazi') {
    const cards = localBaziCards(payload as unknown as BaziInput, topic);
    return cardsToMarkdown(cards, '四柱八字');
  }
  if (kind === 'ziwei') {
    const chart = (options.chart || payload) as unknown as ZiweiChart;
    if (!chart || !Array.isArray(chart.palaces) || chart.palaces.length === 0) {
      throw new Error('紫微命盘数据不完整');
    }
    const cards = localZiweiCards(chart, topic);
    return cardsToMarkdown(cards, '紫微斗数');
  }
  if (kind === 'vedic') {
    const chart = (options.chart || payload) as unknown as VedicChart;
    if (!chart || !Array.isArray(chart.planets) || chart.planets.length === 0) {
      throw new Error('吠陀盘数据不完整');
    }
    const cards = localVedicCards(chart, topic);
    return cardsToMarkdown(cards, '吠陀占星');
  }
  if (kind === 'shushu') {
    if (!options.result) throw new Error('缺少已排好的二级术数盘面');
    const cards = localShushuCardsFromResult(options.result, String(payload.method || ''));
    return cardsToMarkdown(cards, topic || '二级术数');
  }
  throw new Error('该模块暂无本地解读');
}

/** 紫微合盘：客户端直接生成，不需要服务端。 */
export function localHemingText(
  chartA: ZiweiChart,
  chartB: ZiweiChart,
  labelA = '甲方',
  labelB = '乙方',
): string {
  return cardsToMarkdown(localHemingCards(chartA, chartB, labelA, labelB), '紫微合盘');
}
