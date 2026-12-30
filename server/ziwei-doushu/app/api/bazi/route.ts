/**
 * POST /api/bazi — 八字排盘（确定性计算，不调用模型）
 * body: BaziInput
 * 向后兼容升级：强化参数校验，并在原 chart 字段外补充结构化 summary（用神与格局提示）。
 */
import { buildBaziChart, type BaziInput, type BaziChart } from '@/lib/bazi/calc';
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const WX_GEN: Record<string, string> = { 木: '水', 火: '木', 土: '火', 金: '土', 水: '金' };
const WX_OUT: Record<string, string> = { 木: '火', 火: '土', 土: '金', 金: '水', 水: '木' };
const WX_WEALTH: Record<string, string> = { 木: '土', 火: '金', 土: '水', 金: '木', 水: '火' };
const WX_CTRL: Record<string, string> = { 木: '金', 火: '水', 土: '木', 金: '火', 水: '土' };

function buildBaziSummary(chart: BaziChart) {
  const dm = chart.dayMaster;
  const el = dm.element;
  const isStrong = dm.level.includes('强');
  const isWeak = dm.level.includes('弱');
  const favorableElements = isStrong
    ? [WX_OUT[el], WX_WEALTH[el], WX_CTRL[el]].filter(Boolean)
    : isWeak
      ? [WX_GEN[el], el].filter(Boolean)
      : [WX_OUT[el], WX_WEALTH[el]].filter(Boolean);

  const visibleShiShen = new Set(
    (chart.pillars || []).map((p) => p.shiShenGan).filter((s) => s && s !== '日主'),
  );
  const patternHints: string[] = [];
  if (visibleShiShen.has('七杀') && visibleShiShen.has('食神')) patternHints.push('食神制杀象：化压力为魄力与执行力');
  if (visibleShiShen.has('伤官') && (visibleShiShen.has('正印') || visibleShiShen.has('偏印'))) patternHints.push('伤官配印象：才华表达兼得学养涵养');
  if (visibleShiShen.has('正官') && (visibleShiShen.has('正财') || visibleShiShen.has('偏财'))) patternHints.push('财官相生象：利于稳健经营与职级晋升');
  if (visibleShiShen.has('食神') && (visibleShiShen.has('正财') || visibleShiShen.has('偏财'))) patternHints.push('食神生财象：利于专业技能与口碑变现');
  if (!patternHints.length) {
    patternHints.push(isStrong ? '身强宜泄耗：重输出、实干与资源开拓' : isWeak ? '身弱宜扶助：重平台借力、贵人与团队协作' : '中和守平衡：顺应大运流年节奏灵活发力');
  }

  return {
    dayMaster: `${dm.gan}（${dm.yinYang}${dm.element}）`,
    strength: `${dm.level}（${dm.strengthScore}%）`,
    wuxingStrongest: chart.wuXing.strongest,
    wuxingWeakest: chart.wuXing.weakest || '',
    missingElements: chart.wuXing.missing || [],
    favorableElements,
    favorableHint: isStrong
      ? `日主偏强，参考喜${favorableElements.join('、')}泄秀克耗以流通气机`
      : isWeak
        ? `日主偏弱，参考喜${favorableElements.join('、')}生扶助身以稳根基`
        : `日主中和，参考顺势取${favorableElements.join('、')}调和全局`,
    patternHints,
  };
}

export async function POST(req: Request) {
  if (rateLimited(clientIp(req), 60)) return tooManyRequests();

  let body: Partial<BaziInput>;
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'invalid JSON body' }), { status: 400 });
  }

  if (!body || (body.calendar !== 'solar' && body.calendar !== 'lunar')) {
    return new Response(JSON.stringify({ error: '缺少排盘参数（calendar 需为 solar 或 lunar）' }), { status: 400 });
  }
  const y = Number(body.year);
  const m = Number(body.month);
  const d = Number(body.day);
  const h = Number(body.hour ?? 12);
  const min = Number(body.minute ?? 0);
  if (!Number.isInteger(y) || y < 1900 || y > 2100) {
    return new Response(JSON.stringify({ error: '出生年份需在 1900–2100 之间' }), { status: 400 });
  }
  if (!Number.isInteger(m) || m < 1 || m > 12 || !Number.isInteger(d) || d < 1 || d > 31) {
    return new Response(JSON.stringify({ error: '出生月日格式无效' }), { status: 400 });
  }
  if (!Number.isFinite(h) || h < 0 || h > 23 || !Number.isFinite(min) || min < 0 || min > 59) {
    return new Response(JSON.stringify({ error: '出生时分需在 00:00–23:59 之间' }), { status: 400 });
  }

  try {
    const chart = buildBaziChart({
      ...(body as BaziInput),
      year: y,
      month: m,
      day: d,
      hour: Math.trunc(h),
      minute: Math.trunc(min),
      gender: body.gender === 'female' ? 'female' : 'male',
    });
    const summary = buildBaziSummary(chart);
    return new Response(JSON.stringify({ chart, summary }), {
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e instanceof Error ? e.message : '排盘失败' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
}
