/**
 * 墨荆线上简易版 · 出生信息解析与基础排盘（紫微斗数 / 八字）。
 * 复用 App 同一套排盘引擎，保证线上简易版与客户端排盘结果一致。
 */
import { generateChart } from '@/lib/ziwei/algorithm';
import { formToBirthInfo } from '@/lib/ziwei/share';
import { BRANCHES } from '@/lib/ziwei/constants';
import type { ZiweiChart } from '@/lib/ziwei/types';
import { buildBaziChart, type BaziChart } from '@/lib/bazi/calc';

export type LiteSystem = 'ziwei' | 'bazi';

export type LiteBirth = {
  calendar: 'solar' | 'lunar';
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
  gender: 'male' | 'female';
  leapMonth: boolean;
};

export function parseLiteBirth(raw: unknown): { birth?: LiteBirth; error?: string } {
  if (!raw || typeof raw !== 'object') return { error: '缺少出生信息' };
  const b = raw as Record<string, unknown>;
  const calendar = b.calendar === 'lunar' ? 'lunar' : 'solar';
  const year = Number(b.year);
  const month = Number(b.month);
  const day = Number(b.day);
  const hour = b.hour === undefined || b.hour === '' ? 12 : Number(b.hour);
  const minute = b.minute === undefined || b.minute === '' ? 0 : Number(b.minute);
  const gender = b.gender === 'female' ? 'female' : b.gender === 'male' ? 'male' : null;
  if (!gender) return { error: '请选择性别' };
  if (!Number.isInteger(year) || year < 1900 || year > 2100) return { error: '出生年份需在 1900–2100 之间' };
  if (!Number.isInteger(month) || month < 1 || month > 12) return { error: '出生月份无效' };
  if (!Number.isInteger(day) || day < 1 || day > 31) return { error: '出生日期无效' };
  if (!Number.isInteger(hour) || hour < 0 || hour > 23 || !Number.isInteger(minute) || minute < 0 || minute > 59) {
    return { error: '出生时间无效' };
  }
  if (calendar === 'solar') {
    const probe = new Date(Date.UTC(year, month - 1, day));
    if (probe.getUTCFullYear() !== year || probe.getUTCMonth() !== month - 1 || probe.getUTCDate() !== day) {
      return { error: '出生日期不存在，请检查年月日' };
    }
  }
  return { birth: { calendar, year, month, day, hour, minute, gender, leapMonth: b.leapMonth === true } };
}

export function parseLiteSystem(v: unknown): LiteSystem | null {
  return v === 'ziwei' || v === 'bazi' ? v : null;
}

export type LiteZiweiView = {
  system: 'ziwei';
  solar: string;
  lunar: string;
  gender: string;
  yinYangGender: string;
  wuxingJu: string;
  mingGong: string;
  shenGong: string;
  mingZhu: string;
  shenZhu: string;
  fourPillars: string[];
  palaces: {
    name: string; ganzhi: string; branch: number; isMing: boolean; isShen: boolean;
    major: { name: string; brightness: string; siHua: string }[];
    minor: { name: string; siHua: string; type: string }[];
    daXian: string;
  }[];
};

const STEMS = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];

export function buildLiteZiwei(b: LiteBirth): { chart: ZiweiChart; view: LiteZiweiView } {
  const info = formToBirthInfo({
    name: '',
    year: String(b.year),
    month: String(b.month),
    day: String(b.day),
    clockHour: String(b.hour),
    clockMinute: String(b.minute),
    unknownTime: false,
    province: '',
    city: '',
    longitude: 120,
    gender: b.gender,
    calendar: b.calendar,
    leapMonth: b.leapMonth,
  });
  const chart = generateChart(info);
  const li = chart.lunarInfo;
  const view: LiteZiweiView = {
    system: 'ziwei',
    solar: `${info.year}-${String(info.month).padStart(2, '0')}-${String(info.day).padStart(2, '0')}`,
    lunar: `农历${li?.lunarYear ?? ''}年${li?.isLeapMonth ? '闰' : ''}${Math.abs(li?.lunarMonth ?? 0)}月${li?.lunarDay ?? ''}日`,
    gender: b.gender === 'male' ? '男' : '女',
    yinYangGender: chart.yinYangGender || '',
    wuxingJu: chart.wuxingJuName || '',
    mingGong: BRANCHES[chart.mingGongBranch] ?? '',
    shenGong: BRANCHES[chart.shenGongBranch] ?? '',
    mingZhu: chart.mingZhu || '',
    shenZhu: chart.shenZhu || '',
    fourPillars: li?.fourPillars ? [...li.fourPillars] : [],
    palaces: chart.palaces.map((p) => ({
      name: p.name,
      ganzhi: `${STEMS[p.stem] ?? ''}${BRANCHES[p.branch] ?? ''}`,
      branch: p.branch,
      isMing: !!p.isMingGong || p.branch === chart.mingGongBranch,
      isShen: !!p.isShenGong || p.branch === chart.shenGongBranch,
      major: p.stars.filter((s) => s.type === 'major').map((s) => ({
        name: s.name, brightness: s.brightnessRaw || '', siHua: s.siHua || '',
      })),
      minor: p.stars.filter((s) => s.type !== 'major').map((s) => ({
        name: s.name, siHua: s.siHua || '', type: s.type,
      })),
      daXian: p.daXianAge ? `${p.daXianAge[0]}-${p.daXianAge[1]}` : '',
    })),
  };
  return { chart, view };
}

export type LiteBaziView = {
  system: 'bazi';
  lunar: string;
  shengXiao: string;
  gender: string;
  pillars: { label: string; gan: string; zhi: string; shiShenGan: string; hideGan: string[]; hideGanShiShen: string[]; naYin: string }[];
  dayMaster: string;
  strength: string;
  wuxing: Record<string, number>;
  missing: string[];
  daYun: { ganzhi: string; startAge: number; startYear: number }[];
  currentDaYun: string;
  timeNote: string;
};

export function buildLiteBazi(b: LiteBirth): { chart: BaziChart; view: LiteBaziView } {
  const chart = buildBaziChart({
    calendar: b.calendar,
    year: b.year,
    month: b.month,
    day: b.day,
    hour: b.hour,
    minute: b.minute,
    gender: b.gender,
    leapMonth: b.leapMonth,
  });
  const view: LiteBaziView = {
    system: 'bazi',
    lunar: chart.lunarText || '',
    shengXiao: chart.shengXiao || '',
    gender: b.gender === 'male' ? '男' : '女',
    pillars: chart.pillars.map((p) => ({
      label: p.label, gan: p.gan, zhi: p.zhi, shiShenGan: p.shiShenGan,
      hideGan: p.hideGan || [], hideGanShiShen: p.hideGanShiShen || [], naYin: p.naYin || '',
    })),
    dayMaster: `${chart.dayMaster.gan}（${chart.dayMaster.yinYang}${chart.dayMaster.element}）`,
    strength: chart.dayMaster.level || '',
    wuxing: chart.wuXing?.percent || {},
    missing: chart.wuXing?.missing || [],
    daYun: (chart.luck?.daYun || []).slice(0, 8).map((d) => ({
      ganzhi: d.ganZhi || '',
      startAge: (d as { startAge?: number }).startAge ?? 0,
      startYear: d.startYear ?? 0,
    })),
    currentDaYun: chart.luck?.currentDaYun || '',
    timeNote: chart.usedTime?.note || '',
  };
  return { chart, view };
}
