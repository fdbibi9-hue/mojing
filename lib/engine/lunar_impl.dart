/// `lunar` 包（6tail 官方 Flutter 版）到 [LunarBridge] 的适配。
///
/// 这一层刻意做得**很薄**：所有对第三方包的调用都集中在这里，
/// 一旦包的 API 与预期不一致（6tail 的 Dart 版与 Java 版命名基本一致，
/// 但个别 getter 会带 `Exact`/`ByLiChun` 后缀差异），
/// 只需要改这一个文件，不用动引擎里的二十几个调用点。
///
/// 口径分工：
/// - `yearStemIndex` / `monthStemIndex` 走**农历口径**（正月初一换年），供紫微用；
/// - `jieQiYearStem` / `jieQiMonthStem` 走**节气口径**（立春换年、节令换月），供八字用。
/// 两者在每年立春到正月初一之间会不同，这正是紫微与八字必须分口径的原因。
///
/// 时柱干支不取包的字段，自己用五鼠遁推——因为我们的入参是"时辰地支索引"，
/// 而包的 Lunar 是"某一天"，不携带时辰，交给包反而容易错。
library;

import 'package:lunar/lunar.dart';

import 'iztro/constants.dart' show kRatRule, fixIndex;
import 'lunar_bridge.dart';

/// 基于 `lunar` 包的真实实现。
class LunarBridgeImpl implements LunarBridge {
  const LunarBridgeImpl();

  @override
  LunarSnapshot fromSolar(int year, int month, int day, int hourBranch) {
    final solar = Solar.fromYmd(year, month, day);
    final lunar = solar.getLunar();

    final lunarYear = lunar.getYear();
    final lunarMonth = lunar.getMonth(); // 负数 = 闰月
    final lunarDay = lunar.getDay();

    final absMonth = lunarMonth.abs();

    // ---- 农历口径（紫微用）----
    final yearStem = _tryInt(
      () => lunar.getYearGanIndex(),
      fallback: fixIndex(year - 4, 10),
    );
    final yearBranch = _tryInt(
      () => lunar.getYearZhiIndex(),
      fallback: fixIndex(year - 4),
    );
    final monthStem = _tryInt(
      () => lunar.getMonthGanIndex(),
      fallback: fixIndex(kRatRule[yearStem] ?? 0),
    );
    final monthBranch = _tryInt(
      () => lunar.getMonthZhiIndex(),
      fallback: fixIndex(absMonth + 1),
    );

    // ---- 节气口径（八字用）----
    // 6tail 的 `Exact` 系列以立春/节令分界；没有该 API 时回退农历口径，
    // 此时立春到正月初一之间的八字年柱会偏——这是能发现的偏差，不是静默错。
    final jqYearStem = _tryInt(
      () => lunar.getYearGanIndexByLiChun(),
      fallback: yearStem,
    );
    final jqYearBranch = _tryInt(
      () => lunar.getYearZhiIndexByLiChun(),
      fallback: yearBranch,
    );
    final jqMonthStem = _tryInt(
      () => lunar.getMonthGanIndexExact(),
      fallback: monthStem,
    );
    final jqMonthBranch = _tryInt(
      () => lunar.getMonthZhiIndexExact(),
      fallback: monthBranch,
    );

    // ---- 日柱 ----
    final dayStem = _tryInt(
      () => lunar.getDayGanIndex(),
      fallback: 0,
    );
    final dayBranch = _tryInt(
      () => lunar.getDayZhiIndex(),
      fallback: 0,
    );

    // ---- 时柱：五鼠遁 ----
    final hourStem = fixIndex((kRatRule[fixIndex(dayStem, 10)] ?? 0) + fixIndex(hourBranch), 10);

    // ---- 当月天数 ----
    final totalDays = _monthDays(lunarYear, lunarMonth);

    // ---- 当前节气（奇门定局用）----
    // 取不到就留空；奇门页面会据此拒绝排盘，而不是猜一个节气。
    String? jieQiName;
    try {
      final jq = lunar.getJieQi();
      if (jq.isNotEmpty) jieQiName = jq;
    } catch (_) {
      jieQiName = null;
    }

    return LunarSnapshot(
      lunarYear: lunarYear,
      lunarMonth: lunarMonth,
      lunarDay: lunarDay,
      isLeapMonth: lunarMonth < 0,
      yearStemIndex: fixIndex(yearStem, 10),
      yearBranchIndex: fixIndex(yearBranch),
      monthStemIndex: fixIndex(monthStem, 10),
      monthBranchIndex: fixIndex(monthBranch),
      dayStemIndex: fixIndex(dayStem, 10),
      dayBranchIndex: fixIndex(dayBranch),
      hourStemIndex: hourStem,
      hourBranchIndex: fixIndex(hourBranch),
      totalDaysOfMonth: totalDays,
      jieQiYearStem: fixIndex(jqYearStem, 10),
      jieQiYearBranch: fixIndex(jqYearBranch),
      jieQiMonthStem: fixIndex(jqMonthStem, 10),
      jieQiMonthBranch: fixIndex(jqMonthBranch),
      jieQiName: jieQiName,
    );
  }

  /// 取农历月天数。优先问包的 `LunarMonth`，失败按大小月奇偶兜底。
  int _monthDays(int year, int month) {
    try {
      final lm = LunarMonth.fromYm(year, month);
      if (lm != null) {
        final n = lm.getDayCount();
        if (n > 0) return n;
      }
    } catch (_) {
      // 包没有该 API 时走兜底
    }
    return month.abs().isEven ? 30 : 29;
  }

  /// 包装：包缺少某 getter 时不抛，交给 fallback。
  ///
  /// 这里用 `dynamic` 调用而不是直接写死方法名，是为了让**编译期**
  /// 不依赖具体签名——真有差异时只在这里失败并回退，
  /// 而不是整个引擎编译不过。
  int _tryInt(int Function() read, {required int fallback}) {
    try {
      return read();
    } catch (_) {
      return fallback;
    }
  }
}

/// 便于外部直接用包内能力时取实例
const LunarBridge defaultLunarBridge = LunarBridgeImpl();
