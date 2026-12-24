/**
 * POST /api/local-insight —— 本地规则解读（零 AI、零外部依赖）。
 * body: { kind: 'ziwei' | 'bazi', chart?: ZiweiChart, baziInput?: BaziInput, topic?: string }
 * 返回: { engine: 'local-rules', cards: [{ title, lines }] }
 * 毫秒级同步 JSON；不进 SSE 管线。鉴权与解读接口同源守卫一致。
 */
import { NextResponse } from 'next/server';
import { guardAiRequest } from '@/lib/api/ai-guard';
import type { ZiweiChart } from '@/lib/ziwei/types';
import type { BaziInput } from '@/lib/bazi/calc';
import type { VedicChart } from '@/lib/vedic';
import { localZiweiCards } from '@/lib/local-insight/ziwei';
import { localBaziCards } from '@/lib/local-insight/bazi';
import { localVedicCards } from '@/lib/local-insight/vedic';
import { localShushuCards } from '@/lib/local-insight/shushu';
import { localHemingCards } from '@/lib/local-insight/heming';
import { cardsToMarkdown } from '@/lib/local-insight/cards';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

export async function POST(req: Request): Promise<Response> {
  const guard = guardAiRequest(req);
  if (guard) return guard;

  let body: {
    kind?: string;
    chart?: ZiweiChart;
    chartA?: ZiweiChart;
    chartB?: ZiweiChart;
    baziInput?: BaziInput;
    vedicChart?: VedicChart;
    shushuInput?: { method?: string } & Record<string, unknown>;
    labelA?: string;
    labelB?: string;
    topic?: string;
  };
  try {
    body = await req.json();
  } catch {
    return NextResponse.json({ error: '请求体不是合法 JSON' }, { status: 400 });
  }

  const topic = (body.topic || '').trim();

  try {
    if (body.kind === 'ziwei') {
      const chart = body.chart;
      const biOk = chart
        && Array.isArray(chart.palaces) && chart.palaces.length > 0
        && chart.birthInfo && Number.isInteger(chart.birthInfo.year);
      if (!biOk) return NextResponse.json({ error: 'chart 数据不完整' }, { status: 400 });
      const cards = localZiweiCards(chart, topic || undefined);
      return NextResponse.json({ engine: 'local-rules', cards, text: cardsToMarkdown(cards, '紫微斗数') });
    }
    if (body.kind === 'bazi') {
      const input = body.baziInput;
      const ok = input && Number.isInteger(input.year) && Number.isInteger(input.month)
        && Number.isInteger(input.day) && (input.calendar === 'solar' || input.calendar === 'lunar')
        && (input.gender === 'male' || input.gender === 'female');
      if (!ok) return NextResponse.json({ error: 'baziInput 数据不完整' }, { status: 400 });
      const cards = localBaziCards(input, topic || undefined);
      return NextResponse.json({ engine: 'local-rules', cards, text: cardsToMarkdown(cards, '四柱八字') });
    }
    if (body.kind === 'vedic') {
      const chart = body.vedicChart;
      const ok = chart && Array.isArray(chart.planets) && chart.planets.length > 0
        && Array.isArray(chart.houses) && chart.houses.length >= 12 && !!chart.lagna && !!chart.dasha;
      if (!ok) return NextResponse.json({ error: 'vedicChart 数据不完整' }, { status: 400 });
      const cards = localVedicCards(chart, topic || undefined);
      return NextResponse.json({ engine: 'local-rules', cards, text: cardsToMarkdown(cards, '吠陀占星') });
    }
    if (body.kind === 'shushu') {
      // 二级术数：calcShushu 纯函数重排（同 seed 同 result），facts+方法通则出卡
      const input = body.shushuInput as never;
      if (!input || typeof (input as { method?: string }).method !== 'string') {
        return NextResponse.json({ error: 'shushuInput 数据不完整（需 method）' }, { status: 400 });
      }
      const cards = await localShushuCards(input);
      return NextResponse.json({ engine: 'local-rules', cards, text: cardsToMarkdown(cards, body.topic || '二级术数') });
    }
    if (body.kind === 'heming') {
      const ok = (c?: ZiweiChart) =>
        !!c && Array.isArray(c.palaces) && c.palaces.length > 0 && c.birthInfo && Number.isInteger(c.birthInfo.year);
      if (!ok(body.chartA) || !ok(body.chartB)) {
        return NextResponse.json({ error: 'chartA / chartB 数据不完整' }, { status: 400 });
      }
      const cards = localHemingCards(body.chartA!, body.chartB!, body.labelA || '甲方', body.labelB || '乙方');
      return NextResponse.json({ engine: 'local-rules', cards, text: cardsToMarkdown(cards, '紫微合盘') });
    }
    return NextResponse.json({ error: 'kind 仅支持 ziwei / bazi / vedic / shushu / heming' }, { status: 400 });
  } catch (e) {
    return NextResponse.json(
      { error: `本地解读生成失败：${e instanceof Error ? e.message : String(e)}` },
      { status: 500 },
    );
  }
}
