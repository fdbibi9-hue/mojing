/// 农历桥接层。
///
/// 为什么单独一层：
/// - 现有 TS 版紫微用 `lunar-lite`，八字用 `lunar-javascript`，两套农历实现，
///   闰月与节气边界行为**并不完全一致**。
/// - Dart 侧统一用 6tail 官方 `lunar` 包，但必须验证它在关键边界上与
///   `lunar-lite` 的结果一致，否则紫微排盘会整体偏移。
/// - 因此把农历能力全部收敛到本接口，底层可替换、可对拍。
///
/// 验收：黄金样本里 `lunarInfo` 字段（lunarYear/lunarMonth/lunarDay/
/// yearStem/yearBranch/isLeapMonth）必须逐字段对上。
library;

/// 农历日期快照。
class LunarSnapshot {
  const LunarSnapshot({
    required this.lunarYear,
    required this.lunarMonth,
    required this.lunarDay,
    required this.isLeapMonth,
    required this.yearStemIndex,
    required this.yearBranchIndex,
    required this.monthStemIndex,
    required this.monthBranchIndex,
    required this.dayStemIndex,
    required this.dayBranchIndex,
    required this.hourStemIndex,
    required this.hourBranchIndex,
    required this.totalDaysOfMonth,
    this.jieQiYearStem,
    this.jieQiYearBranch,
    this.jieQiMonthStem,
    this.jieQiMonthBranch,
    this.jieQiName,
  });

  final int lunarYear;

  /// 正数=正常月，负数=闰月（与 TS 版 LunarInfo 一致）
  final int lunarMonth;
  final int lunarDay;
  final bool isLeapMonth;

  final int yearStemIndex;
  final int yearBranchIndex;
  final int monthStemIndex;
  final int monthBranchIndex;
  final int dayStemIndex;
  final int dayBranchIndex;
  final int hourStemIndex;
  final int hourBranchIndex;

  /// 该农历月的总天数（紫微起紫微星时用于跨月修正）
  final int totalDaysOfMonth;

  /// 节气口径的年柱天干（**八字用这个**，以立春换年）。
  ///
  /// 紫微用农历正月初一换年，八字用立春换年，一年里约有一个月两者不同。
  /// 分开存，避免"一套农历两套口径"互相污染。为空时回退 [yearStemIndex]。
  final int? jieQiYearStem;

  /// 节气口径的年柱地支
  final int? jieQiYearBranch;

  /// 节气口径的月柱天干（以节令换月，非农历月）
  final int? jieQiMonthStem;

  /// 节气口径的月柱地支
  final int? jieQiMonthBranch;

  /// 当日所属节气名（如「冬至」「立春」）。
  ///
  /// 奇门遁甲的局数由节气与三元决定，**必须**有这个字段；
  /// 拿不到时宁可不排奇门，也不要用"最近节气"猜——那会错局。
  final String? jieQiName;

  /// 八字年干（带回退）
  int get baziYearStem => jieQiYearStem ?? yearStemIndex;

  /// 八字年支（带回退）
  int get baziYearBranch => jieQiYearBranch ?? yearBranchIndex;

  /// 八字月干（带回退）
  int get baziMonthStem => jieQiMonthStem ?? monthStemIndex;

  /// 换一份农历日期（闰月流派换算后使用），其余字段原样保留。
  ///
  /// 为什么需要：闰月归属由流派决定（拆月 / 归上月 / 归下月 / 归本月），
  /// 换算后「哪个月」变了，但年干支、日柱、节气都不变。
  LunarSnapshot withLunarDate({
    required int lunarYear,
    required int lunarMonth,
    required int lunarDay,
    required bool isLeapMonth,
    int? totalDaysOfMonth,
  }) =>
      LunarSnapshot(
        lunarYear: lunarYear,
        lunarMonth: lunarMonth,
        lunarDay: lunarDay,
        isLeapMonth: isLeapMonth,
        yearStemIndex: yearStemIndex,
        yearBranchIndex: yearBranchIndex,
        monthStemIndex: monthStemIndex,
        monthBranchIndex: monthBranchIndex,
        dayStemIndex: dayStemIndex,
        dayBranchIndex: dayBranchIndex,
        hourStemIndex: hourStemIndex,
        hourBranchIndex: hourBranchIndex,
        totalDaysOfMonth: totalDaysOfMonth ?? this.totalDaysOfMonth,
        jieQiYearStem: jieQiYearStem,
        jieQiYearBranch: jieQiYearBranch,
        jieQiMonthStem: jieQiMonthStem,
        jieQiMonthBranch: jieQiMonthBranch,
        jieQiName: jieQiName,
      );

  /// 八字月支（带回退）
  int get baziMonthBranch => jieQiMonthBranch ?? monthBranchIndex;
}

/// 农历能力接口。
abstract interface class LunarBridge {
  /// 公历 → 农历。
  ///
  /// [year] [month] [day] 为公历；[hourBranch] 为时辰地支索引 0-11。
  LunarSnapshot fromSolar(int year, int month, int day, int hourBranch);
}

/// 农历桥接的默认实现占位。
///
/// **实现依赖 flutter pub 的 `lunar` 包**，其 API 需在 SDK 就位后按实际签名校准：
/// - `Solar.fromYmd(y, m, d)` / `solar.getLunar()`
/// - `lunar.getYearGanIndexExact()` / `getYearZhiIndexExact()`（以立春分年）
/// - `lunar.getMonth()`（负数表示闰月）/ `getDay()`
/// - `lunar.getDayGanIndexExact()` 等
///
/// 在校准完成前不要接入生产路径——宁可抛错，也不要静默排错盘。
class UnimplementedLunarBridge implements LunarBridge {
  const UnimplementedLunarBridge();

  @override
  LunarSnapshot fromSolar(int year, int month, int day, int hourBranch) {
    throw UnimplementedError(
      'LunarBridge 尚未接入 lunar 包。'
      '需先 `flutter pub get` 安装依赖，再按 lunar 包实际 API 校准此处，'
      '然后用黄金样本比对 lunarInfo 五个字段。',
    );
  }
}
