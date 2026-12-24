/** 公历 / 农历互转：统一种类，避免表单和排盘各自实现一套口径。 */
import * as LunarLib from 'lunar-javascript';

// lunar-javascript 没有完整 TS 声明；这里集中收口成 any，避免页面层散落断言。
const { Lunar, Solar, LunarYear } = LunarLib as unknown as {
  Lunar: any;
  Solar: any;
  LunarYear: any;
};

export type SolarDate = { year: number; month: number; day: number };

export function leapMonthOf(year: number): number {
  try {
    return Number(LunarYear.fromYear(year).getLeapMonth()) || 0;
  } catch {
    return 0;
  }
}

export function lunarToSolar(
  year: number,
  month: number,
  day: number,
  leap = false,
): SolarDate | null {
  if (!Number.isInteger(year) || !Number.isInteger(month) || !Number.isInteger(day)) return null;
  if (year < 1900 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 30) return null;
  if (leap && leapMonthOf(year) !== month) return null;
  try {
    const lunar = Lunar.fromYmd(year, leap ? -month : month, day);
    const solar = lunar.getSolar();
    return { year: solar.getYear(), month: solar.getMonth(), day: solar.getDay() };
  } catch {
    return null;
  }
}

export function solarToLunar(year: number, month: number, day: number): {
  year: number;
  month: number;
  day: number;
  leap: boolean;
  text: string;
} | null {
  if (!Number.isInteger(year) || !Number.isInteger(month) || !Number.isInteger(day)) return null;
  try {
    const solar = Solar.fromYmd(year, month, day);
    const lunar = solar.getLunar();
    const m = Number(lunar.getMonth());
    return {
      year: Number(lunar.getYear()),
      month: Math.abs(m),
      day: Number(lunar.getDay()),
      leap: m < 0,
      text: `${lunar.getYearInGanZhi()}年${lunar.getMonthInChinese()}月${lunar.getDayInChinese()}`,
    };
  } catch {
    return null;
  }
}

export function lunarText(year: number, month: number, day: number, leap = false): string {
  try {
    const lunar = Lunar.fromYmd(year, leap ? -month : month, day);
    return `${lunar.getYearInGanZhi()}年${lunar.getMonthInChinese()}月${lunar.getDayInChinese()}`;
  } catch {
    return '';
  }
}
