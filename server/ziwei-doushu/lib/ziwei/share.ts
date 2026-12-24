import type { BirthFormState } from '@/components/BirthForm';
import type { BirthInfo } from './types';
import { branchFromSolarMinutes, calculateTrueSolarTime, resolveZiweiDayOffset, shiftGregorianDate } from './true-solar-time';
import { lunarToSolar } from './lunar-date';

function isValidLongitude(longitude: number): boolean {
  return longitude >= -180 && longitude <= 180;
}

/**
 * 根据北京时间 + 经度计算真太阳时时辰支 (0-11)。
 *
 * 传了出生日期就用「经度差 + 均时差」的完整真太阳时（与文档、true-solar-time.ts 同一实现）；
 * 日期缺失或非法时退回纯经度差，保证表单未填完也能实时预览。
 */
export function calcTrueSolarBranch(
  clockHour: number,
  clockMinute: number,
  longitude: number,
  date?: { year: number; month: number; day: number },
): number {
  if (date) {
    return calculateTrueSolarTime({ ...date, clockHour, clockMinute, longitude }).branch;
  }
  const clockMins = clockHour * 60 + clockMinute;
  const offset = (longitude - 120) * 4;
  const solar = ((clockMins + offset) % 1440 + 1440) % 1440;
  return branchFromSolarMinutes(solar);
}

/** BirthFormState → BirthInfo
 *
 * 子时规则（倪海厦体系/三合派标准）：
 * · 23:00-23:59 = 晚子时，**按次日**排盘（日期 +1）
 * · 00:00-00:59 = 早子时，按本日排盘
 * 这与「时辰支同为子(0)」并不冲突——子时分早晚两段，需要在日期上区分。
 */
export function formToBirthInfo(form: BirthFormState): BirthInfo {
  let y = parseInt(form.year) || 0;
  let m = parseInt(form.month) || 0;
  let d = parseInt(form.day) || 0;
  let hour = 0;

  // 表单可选农历输入；排盘内部统一用公历。农历转换失败时保留原值，
  // 由 BirthForm 的校验先拦截，避免静默换日。
  if (form.calendar === 'lunar') {
    const solar = lunarToSolar(y, m, d, !!form.leapMonth);
    if (solar) {
      y = solar.year; m = solar.month; d = solar.day;
    }
  }

  // 晚子时换日按真太阳时判定，与时辰支同一口径（见 true-solar-time.ts 的 resolveZiweiDayOffset）。
  // 只看钟表 23 点会和经度校正后的时辰错位：东经 100° 钟表 23:30 是真太阳时 22:10 亥时，不该换日。
  if (!form.unknownTime) {
    // 与 lib/ziwei/true-solar-time.ts 同一实现：经度差 + 均时差，日期非法时均时差自动为 0。
    // 未选出生地时不校正（与返回值里 longitude 的口径一致）：否则均时差单独生效，
    // 钟表 23:00 会被判成 22:4x 亥时，晚子时换日与本盘 longitude=undefined 的排盘结果相矛盾。
    const solar = calculateTrueSolarTime({
      year: y, month: m, day: d,
      clockHour: parseInt(form.clockHour) || 0,
      clockMinute: parseInt(form.clockMinute) || 0,
      longitude: form.province ? form.longitude : undefined,
    });
    hour = solar.branch;
    const dayOffset = resolveZiweiDayOffset(solar);
    if (dayOffset !== 0 && y > 0 && m > 0 && d > 0) {
      ({ year: y, month: m, day: d } = shiftGregorianDate({ year: y, month: m, day: d }, dayOffset));
    }
  }

  return {
    year: y, month: m, day: d,
    hour,
    gender: form.gender,
    name: form.name || undefined,
    province: form.province || undefined,
    city: form.city || undefined,
    longitude: form.province ? form.longitude : undefined,
  };
}

/** BirthFormState → URLSearchParams（用于分享链接） */
export function formToSearchParams(form: BirthFormState): URLSearchParams {
  const p = new URLSearchParams();
  if (form.name) p.set('n', form.name);
  p.set('y', form.year);
  p.set('m', form.month);
  p.set('d', form.day);
  if (form.unknownTime) {
    p.set('u', '1');
  } else {
    p.set('h', form.clockHour);
    p.set('mi', form.clockMinute);
  }
  if (form.province) p.set('p', form.province);
  if (form.city) p.set('c', form.city);
  if (form.longitude !== 120 && isValidLongitude(form.longitude)) p.set('lo', String(form.longitude));
  p.set('g', form.gender === 'male' ? 'm' : 'f');
  if (form.calendar === 'lunar') { p.set('cal', 'l'); if (form.leapMonth) p.set('leap', '1'); }
  return p;
}

/** URLSearchParams → Partial<BirthFormState>，不完整时返回 null */
export function searchParamsToForm(params: URLSearchParams): Partial<BirthFormState> | null {
  const year = params.get('y');
  const month = params.get('m');
  const day = params.get('d');
  if (!year || !month || !day) return null;
  const rawLongitude = params.get('lo')?.trim();
  const longitude = rawLongitude ? Number(rawLongitude) : 120;
  return {
    name: params.get('n') || '',
    year,
    month,
    day,
    unknownTime: params.get('u') === '1',
    clockHour: params.get('h') || '8',
    clockMinute: params.get('mi') || '0',
    province: params.get('p') || '',
    city: params.get('c') || '',
    longitude: isValidLongitude(longitude) ? longitude : 120,
    gender: params.get('g') === 'f' ? 'female' : 'male',
    calendar: params.get('cal') === 'l' ? 'lunar' : 'solar',
    leapMonth: params.get('leap') === '1',
  };
}
