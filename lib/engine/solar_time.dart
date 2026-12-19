/// 真太阳时统一计算（与网页版 `lib/ziwei/true-solar-time.ts` 逐式移植）。
///
/// 口径：地方真太阳时 = 钟表时间 + 经度修正 + 均时差；
/// 经度修正 = (出生地经度 − 时区中央经线) × 4 分钟，国内按东八区（中央经线 120°）。
/// 均时差用 NOAA 的 fractional-year 近似式，1900–2026 年内足以稳定判定时辰边界。
/// 参考：https://gml.noaa.gov/grad/solcalc/solareqns.PDF
///
/// **与网页版一致的关键口径**：
/// - 未提供经度（未选出生地）时**不做任何校正**——均时差也不单独生效，
///   否则钟表 23:00 会被均时差挪成 22:4x，与"不填出生地按北京时间排盘"矛盾。
/// - 精度按分钟输入、按最近一秒取整，避免浮点毛刺落在时辰边界上。
library;

import 'dart:math' as math;

/// 公历日期。
class MjGregorianDate {
  const MjGregorianDate({
    required this.year,
    required this.month,
    required this.day,
  });
  final int year;
  final int month;
  final int day;
}

/// 真太阳时计算结果。
class TrueSolarTimeResult {
  const TrueSolarTimeResult({
    required this.dateValid,
    required this.corrected,
    required this.longitudeCorrectionMinutes,
    required this.equationOfTimeMinutes,
    required this.totalCorrectionMinutes,
    required this.rawMinutes,
    required this.normalizedMinutes,
    required this.dayOffset,
    required this.hour,
    required this.minute,
    required this.second,
    required this.branch,
  });

  final bool dateValid;
  final bool corrected;
  final double longitudeCorrectionMinutes;
  final double equationOfTimeMinutes;
  final double totalCorrectionMinutes;
  final double rawMinutes;
  final double normalizedMinutes;
  final int dayOffset;
  final int hour;
  final int minute;
  final int second;

  /// 时辰地支索引：0=子 … 11=亥。
  final int branch;
}

const int _secondsPerDay = 86400;

int _mod(int value, int base) => ((value % base) + base) % base;

/// 公历日期是否真实存在。
bool isValidGregorianDate(int year, int month, int day) {
  if (year < 1 || month < 1 || month > 12 || day < 1) return false;
  final d = DateTime(year, month, day);
  return d.year == year && d.month == month && d.day == day;
}

/// 把公历日期平移 [dayOffset] 天（跨月跨年由 DateTime 溢出自然处理）。
MjGregorianDate shiftGregorianDate(MjGregorianDate date, int dayOffset) {
  final d = DateTime.utc(date.year, date.month, date.day + dayOffset);
  return MjGregorianDate(year: d.year, month: d.month, day: d.day);
}

bool _isLeapYear(int year) =>
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

/// 一年中的第几天（1 月 1 日 = 1）。
int _dayOfYear(int year, int month, int day) =>
    DateTime.utc(year, month, day).difference(DateTime.utc(year, 1, 1)).inDays +
    1;

/// NOAA 均时差近似值（分钟）。正值 = 真太阳时快于平太阳时。
///
/// [clockHour]/[clockMinute] 参与 fractional-year 的日内修正，与网页版同式。
double equationOfTimeMinutes(
  int year,
  int month,
  int day, [
  int clockHour = 12,
  int clockMinute = 0,
]) {
  if (!isValidGregorianDate(year, month, day)) return 0;
  final daysInYear = _isLeapYear(year) ? 366 : 365;
  final fractionalHour = clockHour + clockMinute / 60;
  final gamma = (2 * math.pi / daysInYear) *
      (_dayOfYear(year, month, day) - 1 + (fractionalHour - 12) / 24);
  return 229.18 *
      (0.000075 +
          0.001868 * math.cos(gamma) -
          0.032077 * math.sin(gamma) -
          0.014615 * math.cos(2 * gamma) -
          0.040849 * math.sin(2 * gamma));
}

/// 由真太阳时的"日内分钟数"给时辰地支：
/// `≥23:00 或 <01:00` → 子(0)；其余 `floor((分钟 − 60) / 120) + 1`。
int branchFromSolarMinutes(double normalizedMinutes) {
  if (normalizedMinutes >= 1380 || normalizedMinutes < 60) return 0;
  return ((normalizedMinutes - 60) / 120).floor() + 1;
}

/// 计算真太阳时。输入精度为分钟；[longitude] 不传 = 不校正（钟表时间原样）。
TrueSolarTimeResult calculateTrueSolarTime({
  required int year,
  required int month,
  required int day,
  required int clockHour,
  required int clockMinute,
  double? longitude,
  /// 钟表时间所在时区的标准偏移（分钟，东正西负）；不传 = 北京时间 480。
  int? utcOffsetMinutes,
}) {
  final dateValid = isValidGregorianDate(year, month, day);
  final corrected = longitude != null && longitude.isFinite;
  final meridian =
      utcOffsetMinutes != null && utcOffsetMinutes.isFinite && utcOffsetMinutes != 0
          ? utcOffsetMinutes / 4
          : 120.0;
  final longitudeCorrectionMinutes =
      corrected ? (longitude - meridian) * 4 : 0.0;
  final eot = corrected && dateValid
      ? equationOfTimeMinutes(year, month, day, clockHour, clockMinute)
      : 0.0;
  final totalCorrectionMinutes = longitudeCorrectionMinutes + eot;
  final rawMinutes =
      clockHour * 60 + clockMinute + totalCorrectionMinutes;

  // 输入精度为分钟；显示与时辰边界统一按最近一秒取整。
  final roundedTotalSeconds = (rawMinutes * 60).round();
  final dayOffset = roundedTotalSeconds ~/ _secondsPerDay;
  final secondOfDay = _mod(roundedTotalSeconds, _secondsPerDay);
  final hour = secondOfDay ~/ 3600;
  final minute = (secondOfDay % 3600) ~/ 60;
  final second = secondOfDay % 60;
  final normalizedMinutes = secondOfDay / 60;

  return TrueSolarTimeResult(
    dateValid: dateValid,
    corrected: corrected,
    longitudeCorrectionMinutes: longitudeCorrectionMinutes,
    equationOfTimeMinutes: eot,
    totalCorrectionMinutes: totalCorrectionMinutes,
    rawMinutes: rawMinutes,
    normalizedMinutes: normalizedMinutes,
    dayOffset: dayOffset,
    hour: hour,
    minute: minute,
    second: second,
    branch: branchFromSolarMinutes(normalizedMinutes),
  );
}

/// 把真太阳日与晚子时流派规则合并成最终排盘日相对输入日的偏移。
///
/// 默认 `next-day`：晚子时（真太阳时 ≥23:00）归次日。
/// 跨日负偏移与晚子时并存时只回退一天，避免双重换日。
int resolveZiweiDayOffset(TrueSolarTimeResult solar,
    {bool nextDayRule = true}) {
  final isLateZishi = solar.branch == 0 && solar.normalizedMinutes >= 1380;

  if (solar.dayOffset < 0 && isLateZishi) {
    return nextDayRule ? solar.dayOffset + 1 : solar.dayOffset;
  }
  if (solar.dayOffset != 0) return solar.dayOffset;
  if (isLateZishi) return nextDayRule ? 1 : 0;
  return 0;
}

/// 真太阳时刻 HH:MM（[withSeconds] = HH:MM:SS）。
String formatTrueSolarClock(TrueSolarTimeResult solar,
    {bool withSeconds = false}) {
  final base =
      '${solar.hour.toString().padLeft(2, '0')}:${solar.minute.toString().padLeft(2, '0')}';
  return withSeconds ? '$base:${solar.second.toString().padLeft(2, '0')}' : base;
}

/// 带符号整数（+8 / -5）。
String formatSignedMinutes(num value) {
  final rounded = value.round();
  return '${rounded > 0 ? '+' : ''}$rounded';
}
