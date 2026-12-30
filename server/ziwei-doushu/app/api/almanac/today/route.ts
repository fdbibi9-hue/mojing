import { NextResponse } from 'next/server';
import { Solar } from 'lunar-javascript';

export const dynamic = 'force-dynamic';
export const runtime = 'nodejs';

interface HourFortune {
  name: string;
  zhi: string;
  range: string;
  ganZhi: string;
  luck: '吉' | '凶';
  tianShen: string;
  tianShenType: string;
  chongSha: string;
  suitable: string[];
  avoid: string[];
}

const HOUR_RANGES: Record<string, string> = {
  '子': '23:00-01:00',
  '丑': '01:00-03:00',
  '寅': '03:00-05:00',
  '卯': '05:00-07:00',
  '辰': '07:00-09:00',
  '巳': '09:00-11:00',
  '午': '11:00-13:00',
  '未': '13:00-15:00',
  '申': '15:00-17:00',
  '酉': '17:00-19:00',
  '戌': '19:00-21:00',
  '亥': '21:00-23:00',
};

const JIAN_CHU_SCORE: Record<string, number> = {
  '除': 10, '定': 10, '执': 6, '危': 2, '成': 12, '开': 12,
  '建': 4, '满': 6, '平': 0, '破': -14, '收': 2, '闭': -10,
};

function getBeijingToday(): { year: number; month: number; day: number } {
  const now = new Date();
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(now);
  const year = Number(parts.find((p) => p.type === 'year')?.value ?? now.getUTCFullYear());
  const month = Number(parts.find((p) => p.type === 'month')?.value ?? now.getUTCMonth() + 1);
  const day = Number(parts.find((p) => p.type === 'day')?.value ?? now.getUTCDate());
  return { year, month, day };
}

function parseDateParam(raw: string | null): { year: number; month: number; day: number } | null {
  if (!raw) return null;
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(raw.trim());
  if (!m) return null;
  const year = Number(m[1]);
  const month = Number(m[2]);
  const day = Number(m[3]);
  if (year < 1901 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) return null;
  const dt = new Date(Date.UTC(year, month - 1, day));
  if (dt.getUTCFullYear() !== year || dt.getUTCMonth() + 1 !== month || dt.getUTCDate() !== day) return null;
  return { year, month, day };
}

function buildAlmanac(year: number, month: number, day: number) {
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const solar: any = Solar.fromYmd(year, month, day);
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const lunar: any = solar.getLunar();

  const suitable: string[] = (lunar.getDayYi() ?? []).filter((s: string) => s && s !== '无');
  const avoid: string[] = (lunar.getDayJi() ?? []).filter((s: string) => s && s !== '无');
  const tianShen = lunar.getDayTianShen() ?? '';
  const tianShenType = lunar.getDayTianShenType() ?? '';
  const tianShenLuck = lunar.getDayTianShenLuck() ?? '';
  const jianChu = lunar.getZhiXing() ?? '';
  const xiuName = lunar.getXiu() ?? '';
  const xiuZheng = lunar.getZheng() ?? '';
  const xiuAnimal = lunar.getAnimal() ?? '';
  const xiuLuck = lunar.getXiuLuck() ?? '';
  const jiShen: string[] = (lunar.getDayJiShen() ?? []).filter(Boolean);
  const xiongSha: string[] = (lunar.getDayXiongSha() ?? []).filter(Boolean);

  const rawTimes = lunar.getTimes() ?? [];
  const seenZhi = new Set<string>();
  const hours: HourFortune[] = [];
  for (const t of rawTimes) {
    const zhi: string = t.getZhi?.() ?? '';
    if (!zhi || seenZhi.has(zhi)) continue;
    seenZhi.add(zhi);
    const luckRaw = t.getTianShenLuck?.() ?? '';
    const luck: '吉' | '凶' = luckRaw === '吉' ? '吉' : '凶';
    hours.push({
      name: zhi + '时',
      zhi,
      range: HOUR_RANGES[zhi] ?? '',
      ganZhi: t.getGanZhi?.() ?? '',
      luck,
      tianShen: t.getTianShen?.() ?? '',
      tianShenType: t.getTianShenType?.() ?? '',
      chongSha: '冲' + (t.getChongDesc?.() ?? '') + ' 煞' + (t.getSha?.() ?? ''),
      suitable: ((t.getYi?.() ?? []) as string[]).filter((s) => s && s !== '无').slice(0, 6),
      avoid: ((t.getJi?.() ?? []) as string[]).filter((s) => s && s !== '无').slice(0, 6),
    });
  }

  let score = 58;
  if (tianShenType === '黄道') score += 14;
  else if (tianShenType === '黑道') score -= 12;
  if (tianShenLuck === '吉') score += 6;
  else if (tianShenLuck === '凶') score -= 6;
  score += JIAN_CHU_SCORE[jianChu] ?? 0;
  if (xiuLuck === '吉') score += 6;
  else if (xiuLuck === '凶') score -= 6;
  if (suitable.includes('诸事不宜')) score -= 18;
  if (avoid.includes('诸事不宜')) score -= 10;
  score += Math.min(8, Math.floor(suitable.length / 2));
  score -= Math.min(8, Math.floor(avoid.length / 3));
  score += Math.min(6, jiShen.length) - Math.min(6, Math.floor(xiongSha.length / 2));
  const goodHours = hours.filter((h) => h.luck === '吉').length;
  score += Math.round((goodHours - 6) * 1.5);
  score = Math.max(15, Math.min(98, Math.round(score)));

  let dayFortune: '大吉' | '中吉' | '平' | '小凶' | '凶';
  let fortuneSummary: string;
  if (score >= 80) {
    dayFortune = '大吉';
    fortuneSummary = `今日${tianShen}${tianShenType}值日，建除为「${jianChu}」日，吉气充盈，诸事顺遂，宜把握良机推进要务。`;
  } else if (score >= 66) {
    dayFortune = '中吉';
    fortuneSummary = `今日${tianShen}${tianShenType}当值，建除为「${jianChu}」日，整体偏吉，顺势而为、避开冲煞即可稳步成事。`;
  } else if (score >= 48) {
    dayFortune = '平';
    fortuneSummary = `今日${tianShen}${tianShenType}值日，建除为「${jianChu}」日，吉凶参半，宜按部就班处理日常，大事宜择吉时而行。`;
  } else if (score >= 34) {
    dayFortune = '小凶';
    fortuneSummary = `今日${tianShen}${tianShenType}值日，建除为「${jianChu}」日，气场微阻，宜守静蓄力、谨慎签约与远行。`;
  } else {
    dayFortune = '凶';
    fortuneSummary = `今日${tianShen}${tianShenType}值日，建除为「${jianChu}」日，忌动大事，宜修身养性、复盘整理，静待吉日。`;
  }

  const currentJieQi = lunar.getJieQi() || '';
  const nextJieQiObj = lunar.getNextJieQi(true);
  const nextJieQi = nextJieQiObj
    ? {
        name: nextJieQiObj.getName(),
        date: nextJieQiObj.getSolar().toYmd(),
      }
    : null;

  const chongDesc = lunar.getDayChongDesc() ?? '';
  const shaDesc = lunar.getDaySha() ?? '';
  const lunarMonthName = lunar.getMonthInChinese();
  const lunarDayName = lunar.getDayInChinese();

  return {
    date: solar.toYmd(),
    weekday: '星期' + solar.getWeekInChinese(),
    lunarDate: `${lunar.getYearInGanZhi()}年 ${lunarMonthName}月${lunarDayName}`,
    lunarMonthDay: `${lunarMonthName}月${lunarDayName}`,
    zodiac: lunar.getYearShengXiao(),
    yearPillar: lunar.getYearInGanZhi(),
    monthPillar: lunar.getMonthInGanZhi(),
    dayPillar: lunar.getDayInGanZhi(),
    solarTerm: {
      current: currentJieQi,
      next: nextJieQi,
    },
    dayFortune,
    fortuneScore: score,
    fortuneSummary,
    suitable: suitable.length > 0 ? suitable : ['诸事平顺'],
    avoid: avoid.length > 0 ? avoid : ['无特别禁忌'],
    zhiShen: `${tianShen}（${tianShenType}·${tianShenLuck}）`,
    zhiShenName: tianShen,
    zhiShenType: tianShenType,
    jianChu,
    xiu: `${xiuName}${xiuZheng}${xiuAnimal}（${xiuLuck}）`,
    naYin: lunar.getDayNaYin(),
    chongSha: `冲${chongDesc} 煞${shaDesc}`,
    pengZu: `${lunar.getPengZuGan()} ${lunar.getPengZuZhi()}`,
    taiShen: lunar.getDayPositionTai(),
    jiShen,
    xiongSha,
    directions: {
      xi: lunar.getDayPositionXiDesc(),
      fu: lunar.getDayPositionFuDesc(),
      cai: lunar.getDayPositionCaiDesc(),
      yangGui: lunar.getDayPositionYangGuiDesc(),
      yinGui: lunar.getDayPositionYinGuiDesc(),
    },
    hours,
    festivals: [
      ...(solar.getFestivals() ?? []),
      ...(lunar.getFestivals() ?? []),
    ],
    timezone: 'Asia/Shanghai',
    updatedAt: new Date().toISOString(),
  };
}

export async function GET(req: Request): Promise<Response> {
  try {
    const url = new URL(req.url);
    const dateRaw = url.searchParams.get('date');
    const parsed = dateRaw ? parseDateParam(dateRaw) : getBeijingToday();
    if (!parsed) {
      return NextResponse.json(
        { error: '日期格式无效，请使用 YYYY-MM-DD（1901-2100）' },
        { status: 400 },
      );
    }
    const payload = buildAlmanac(parsed.year, parsed.month, parsed.day);
    return NextResponse.json(payload, {
      status: 200,
      headers: {
        'Cache-Control': 'public, max-age=300, s-maxage=300',
      },
    });
  } catch (err) {
    console.error('[almanac/today] error:', err);
    return NextResponse.json(
      { error: '黄历计算失败，请稍后重试' },
      { status: 500 },
    );
  }
}
