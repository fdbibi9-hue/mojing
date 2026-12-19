/// 命盘组装：把各层拼成 ZiweiChart。
///
/// 这一层对应 TS 版 `lib/ziwei/algorithm.ts` 的 `generateChart`，
/// 但**保持与 iztro 的坐标约定一致**：
/// - iztro 内部宫位索引以寅为 0；
/// - 输出 `palaces` 按**宫位顺序**（寅在前），每个 Palace 的 `branch` 是绝对地支。
///
/// 除了拼装，这里还承担**流派修正**（TS 版 `applySchool*` 系列）：
/// 金标准盘采用的是修正后的口径，直接照 iztro 原始输出会有几颗星对不上。
library;

import '../lunar_bridge.dart';
import '../types.dart';
import 'brightness.dart';
import 'constants.dart';
import 'location.dart';
import 'major_stars.dart';
import 'minor_stars.dart';
import 'mutagen.dart';
import 'palace.dart';

/// 排盘参数
class ChartOptions {
  const ChartOptions({
    this.leapMonth = LeapMonthPolicy.split,
    this.fixLeap = true,
    this.withMinorStars = true,
  });

  final LeapMonthPolicy leapMonth;

  /// 是否按"闰月前 15 天算上月、之后算下月"修正
  final bool fixLeap;

  /// 是否排杂曜（默认排；关掉只出十四主星，用于精简视图）
  final bool withMinorStars;
}

/// 生成紫微斗数命盘。
///
/// **输入校验与 TS 版一致，非法输入必须抛错**——不允许静默排出一张错盘。
ZiweiChart generateChart(
  BirthInfo birth, {
  ChartOptions options = const ChartOptions(),
  required LunarBridge lunar,
  required DateTime now,
}) {
  // ---- 1) 输入校验 ----
  if (birth.hour < 0 || birth.hour > 11) {
    throw MjEngineException('hour 必须是 0-11 的地支索引，收到 ${birth.hour}');
  }
  if (birth.gender != 'male' && birth.gender != 'female') {
    throw MjEngineException("gender 只能是 'male' 或 'female'，收到 ${birth.gender}");
  }
  final probe = DateTime.utc(birth.year, birth.month, birth.day);
  if (probe.year != birth.year ||
      probe.month != birth.month ||
      probe.day != birth.day) {
    throw MjEngineException(
      '公历日期不存在：${birth.year}-${birth.month}-${birth.day}',
    );
  }

  // ---- 2) 农历 + 闰月流派换算 ----
  // 闰月归哪个月由流派决定，换算完再把 fixLeap 关掉——
  // 否则 iztro 的 fixLeap 会二次修正，等于把策略叠加了两次。
  final rawSnap = lunar.fromSolar(birth.year, birth.month, birth.day, birth.hour);
  final snap = _applyLeapPolicy(rawSnap, options.leapMonth);

  // ---- 3) 命身宫 ----
  final soul = getSoulAndBody(snap: snap, fixLeap: false);

  // ---- 4) 五行局 ----
  final ju = fiveElementsClassOf(
    soul.heavenlyStemOfSoul,
    soul.earthlyBranchOfSoul,
  );

  // ---- 5) 紫微 / 天府 ----
  final start = getStartIndex(
    ju: ju,
    lunarDay: snap.lunarDay,
    monthDays: snap.totalDaysOfMonth,
  );

  // ---- 6) 主星 ----
  final majorPerPalace = getMajorStars(start);

  // ---- 7) 宫名 ----
  final palaceNames = getPalaceNames(soul.soulIndex);

  // ---- 8) 各宫天干（五虎遁起寅，逐宫顺推）----
  final stemOfYin = kTigerRule[snap.yearStemIndex] ?? 0;
  final stems = [
    for (var p = 0; p < 12; p++) fixIndex(stemOfYin + p, 10),
  ];

  // ---- 9) 大限 ----
  final decadals = getHoroscope(
    snap: snap,
    fixLeap: false,
    gender: birth.gender,
  );

  // ---- 10) 辅星与杂曜：按宫位索引归集「名字」，稍后统一做流派修正 ----
  final auxNames = <int, List<String>>{};
  final auxType = <String, String>{};

  void put(int index, String name, String type) {
    final idx = fixIndex(index);
    final list = auxNames.putIfAbsent(idx, () => <String>[]);
    if (!list.contains(name)) list.add(name);
    auxType.putIfAbsent(name, () => type);
  }

  if (options.withMinorStars) {
    // 六吉
    final ky = getKuiYueIndex(snap.yearStemIndex);
    put(ky.kuiIndex, '天魁', 'lucky');
    put(ky.yueIndex, '天钺', 'lucky');

    // iztro 的左右以「农历月索引 + 1」为入参，不是农历月号
    final zy = getZuoYouIndex(fixLunarMonthIndex(snap, fixLeap: false) + 1);
    put(zy.zuoIndex, '左辅', 'lucky');
    put(zy.youIndex, '右弼', 'lucky');

    final cq = getChangQuIndex(snap.hourBranchIndex);
    put(cq.changIndex, '文昌', 'lucky');
    put(cq.quIndex, '文曲', 'lucky');

    // 禄存与四煞
    final lytm = getLuYangTuoMaIndex(snap.yearStemIndex, snap.yearBranchIndex);
    put(lytm.luIndex, '禄存', 'lucky');
    put(lytm.yangIndex, '擎羊', 'sha');
    put(lytm.tuoIndex, '陀罗', 'sha');
    put(lytm.maIndex, '天马', 'lucky');

    final kj = getKongJieIndex(snap.hourBranchIndex);
    put(kj.kongIndex, '地空', 'sha');
    put(kj.jieIndex, '地劫', 'sha');

    final hl = getHuoLingIndex(snap.yearBranchIndex, snap.hourBranchIndex);
    put(hl.huoIndex, '火星', 'sha');
    put(hl.lingIndex, '铃星', 'sha');

    // 年系
    final ys = getYearlyStars(
      snap: snap,
      soulIndex: soul.soulIndex,
      bodyIndex: soul.bodyIndex,
      gender: birth.gender,
      fixLeap: false,
    );
    put(ys.xianchiIndex, '咸池', 'minor');
    put(ys.huagaiIndex, '华盖', 'minor');
    put(ys.guchenIndex, '孤辰', 'minor');
    put(ys.guasuIndex, '寡宿', 'minor');
    put(ys.tiancaiIndex, '天才', 'minor');
    put(ys.tianshouIndex, '天寿', 'minor');
    put(ys.tianchuIndex, '天厨', 'minor');
    put(ys.posuiIndex, '破碎', 'minor');
    put(ys.feilianIndex, '蜚廉', 'minor');
    put(ys.longchiIndex, '龙池', 'minor');
    put(ys.fenggeIndex, '凤阁', 'minor');
    put(ys.tiankuIndex, '天哭', 'minor');
    put(ys.tianxuIndex, '天虚', 'minor');
    put(ys.tianguanIndex, '天官', 'minor');
    put(ys.tianfuIndex, '天福', 'minor');
    put(ys.tiandeIndex, '天德', 'minor');
    put(ys.yuedeIndex, '月德', 'minor');
    put(ys.tiankongIndex, '天空', 'minor');
    put(ys.tianshiIndex, '天使', 'minor');
    put(ys.tianshangIndex, '天伤', 'minor');
    put(ys.jieshaAdjIndex, '劫煞', 'sha');
    // 龙德：岁前十二神第 8 位（岁建起年支顺行，序 7）。
    // iztro 把岁前十二神放在单独字段，本命盘默认口径只取「劫煞、龙德」两颗补进来。
    put(fixEarthlyBranchIndex(snap.yearBranchIndex + 7), '龙德', 'minor');
    put(ys.nianjieIndex, '年解', 'minor');

    // 截空体系：iztro 给「截路（阳宫）+ 空亡（阴宫）」，稍后改名并做阴干对调
    put(ys.jieluIndex, '截路', 'sha');
    put(ys.kongwangIndex, '空亡', 'sha');

    // 旬空
    put(ys.xunkongIndex, '旬空', 'sha');

    // 大耗：**不用 iztro 的 getDahaoIndex**，金标准盘取「岁破 ±1」口径
    put(
      fixEarthlyBranchIndex(_schoolDahaoBranch(snap.yearBranchIndex)),
      '大耗',
      'sha',
    );

    // 月系
    final ms = getMonthlyStars(snap: snap, fixLeap: false);
    put(ms.yuejieIndex, '解神', 'minor');
    put(ms.tianyaoIndex, '天姚', 'minor');
    put(ms.tianxingIndex, '天刑', 'minor');
    put(ms.yinshaIndex, '阴煞', 'sha');
    put(ms.tianyueIndex, '天月', 'minor');
    put(ms.tianwuIndex, '天巫', 'minor');

    // 日系 / 时系
    final dt = getDailyTimelyStars(
      snap: snap,
      fixLeap: false,
      hourBranch: snap.hourBranchIndex,
    );
    put(dt.santaiIndex, '三台', 'minor');
    put(dt.bazuoIndex, '八座', 'minor');
    put(dt.enguangIndex, '恩光', 'minor');
    put(dt.tianguiIndex, '天贵', 'minor');
    put(dt.taifuIndex, '台辅', 'minor');
    put(dt.fenggaoIndex, '封诰', 'minor');

    // 红鸾天喜
    final lx = getLuanXiIndex(snap.yearBranchIndex);
    put(lx.hongluanIndex, '红鸾', 'minor');
    put(lx.tianxiIndex, '天喜', 'minor');

    // ---- 流派修正三件（顺序不能换）----
    _renameJieKong(auxNames);
    _applySchoolFuXun(auxNames);
    if (snap.yearStemIndex.isOdd) _swapJieKong(auxNames);
  }

  // ---- 11) 生年四化 ----
  final natalTable = mutagenOfStem(snap.yearStemIndex);

  // ---- 12) 组装 12 宫（宫位顺序，寅在前）----
  final palaces = <Palace>[];
  for (var pIdx = 0; pIdx < 12; pIdx++) {
    final branch = fixIndex(pIdx + 2);
    final names = majorPerPalace[pIdx];
    final opposite = fixEarthlyBranchIndex(branch + 6);

    final stars = <Star>[];

    for (final n in names) {
      stars.add(
        Star(
          name: n,
          type: 'major',
          // 亮度以宫位索引（寅=0）查表
          brightnessRaw: brightnessOf(n, pIdx),
          brightness: coarseBrightnessOf(n, pIdx),
          siHua: natalTable[n],
        ),
      );
    }

    for (final n in auxNames[pIdx] ?? const <String>[]) {
      stars.add(
        Star(
          name: n,
          type: auxType[n] ?? 'minor',
          siHua: natalTable[n],
        ),
      );
    }

    final selfHua = selfSihuaOf(
      palaceStem: stems[pIdx],
      starsInPalace: stars.map((s) => s.name).toList(),
    );

    palaces.add(
      Palace(
        branch: branch,
        stem: stems[pIdx],
        name: palaceNames[pIdx],
        stars: stars,
        isMingGong: pIdx == soul.soulIndex,
        isShenGong: pIdx == soul.bodyIndex,
        isEmpty: names.isEmpty,
        oppositeBranch: opposite,
        borrowedFromBranch: names.isEmpty ? opposite : null,
        borrowedFromName: names.isEmpty ? palaceNames[opposite] : null,
        borrowedStars: names.isEmpty ? majorPerPalace[opposite] : null,
        selfSihua: selfHua.isEmpty ? null : selfHua,
      ),
    );
  }

  // ---- 13) 年龄与大限 ----
  final age = now.year - birth.year + 1; // 虚岁
  var currentDaXian = 0;
  final daXians = <DaXian>[];
  for (var i = 0; i < 12; i++) {
    final d = decadals[i];
    if (d == null) continue;
    final isCurrent = age >= d.startAge && age <= d.endAge;
    if (isCurrent) currentDaXian = daXians.length;
    daXians.add(
      DaXian(
        index: d.index,
        startAge: d.startAge,
        endAge: d.endAge,
        startYear: birth.year + d.startAge - 1,
        endYear: birth.year + d.endAge - 1,
        branch: d.earthlyBranch,
        stem: d.heavenlyStem,
        isCurrent: isCurrent,
      ),
    );
  }

  // 大限按起运岁升序输出——与金标准盘的数组顺序一致，
  // 前端直接按序渲染就是"第一限、第二限…"，不用再排一次。
  daXians.sort((a, b) => a.startAge.compareTo(b.startAge));
  for (var i = 0; i < daXians.length; i++) {
    if (daXians[i].isCurrent) {
      currentDaXian = i;
      break;
    }
  }

  final palacesWithAge = [
    for (final p in palaces)
      Palace(
        branch: p.branch,
        stem: p.stem,
        name: p.name,
        stars: p.stars,
        daXianAge: _ageRangeAtBranch(daXians, p.branch),
        isCurrentDaXian:
            daXians.any((d) => d.isCurrent && d.branch == p.branch),
        isMingGong: p.isMingGong,
        isShenGong: p.isShenGong,
        selfSihua: p.selfSihua,
        oppositeBranch: p.oppositeBranch,
        isEmpty: p.isEmpty,
        borrowedFromBranch: p.borrowedFromBranch,
        borrowedFromName: p.borrowedFromName,
        borrowedStars: p.borrowedStars,
      ),
  ];

  return ZiweiChart(
    birthInfo: birth,
    lunarInfo: LunarInfo(
      lunarYear: snap.lunarYear,
      lunarMonth: snap.lunarMonth,
      lunarDay: snap.lunarDay,
      yearStem: snap.yearStemIndex,
      yearBranch: snap.yearBranchIndex,
      isLeapMonth: snap.isLeapMonth,
    ),
    mingGongBranch: soul.earthlyBranchOfSoul,
    shenGongBranch: fixIndex(soul.bodyIndex + 2),
    wuxingJu: ju,
    wuxingJuName: kFiveElementsName[ju] ?? '',
    ziweiPos: fixIndex(start.ziweiIndex + 2),
    palaces: palacesWithAge,
    daXians: daXians,
    currentAge: age,
    currentDaXianIndex: currentDaXian,
    mingZhu: soulStarOf(soul.earthlyBranchOfSoul),
    shenZhu: bodyStarOf(snap.yearBranchIndex),
    yinYangGender: yinYangGenderOf(snap.yearStemIndex, birth.gender),
  );
}

// ===========================================================================
// 流派修正
// ===========================================================================

/// 大耗：岁破（年支对宫）阳支 +1、阴支 −1。
///
/// 与 iztro 的 `getDahaoIndex` 不同，金标准盘用的是这条口径。
int _schoolDahaoBranch(int yearBranch) {
  final suiPo = fixIndex(yearBranch + 6);
  return yearBranch.isEven ? fixIndex(suiPo + 1) : fixIndex(suiPo + 11);
}

/// 截路 → 截空、空亡 → 副截。
void _renameJieKong(Map<int, List<String>> aux) {
  const rename = {'截路': '截空', '空亡': '副截'};
  for (final list in aux.values) {
    for (var i = 0; i < list.length; i++) {
      final to = rename[list[i]];
      if (to != null) list[i] = to;
    }
  }
}

/// 阴干年对调截空与副截（阳干截空落阳宫、副截落阴宫；阴干互换）。
void _swapJieKong(Map<int, List<String>> aux) {
  int? jieIdx;
  int? fuIdx;
  aux.forEach((idx, list) {
    if (list.contains('截空')) jieIdx = idx;
    if (list.contains('副截')) fuIdx = idx;
  });
  if (jieIdx == null || fuIdx == null || jieIdx == fuIdx) return;

  final jieList = aux[jieIdx!]!;
  final fuList = aux[fuIdx!]!;
  jieList.remove('截空');
  fuList.remove('副截');
  jieList.add('副截');
  fuList.add('截空');
}

/// 副旬：与旬空成对，旬空阳支 +1、阴支 −1。
void _applySchoolFuXun(Map<int, List<String>> aux) {
  int? xunPalace;
  aux.forEach((idx, list) {
    if (list.contains('旬空')) xunPalace = idx;
  });
  if (xunPalace == null) return;

  final branch = fixIndex(xunPalace! + 2);
  final fuBranch = branch.isEven ? fixIndex(branch + 1) : fixIndex(branch + 11);
  final fuPalace = fixEarthlyBranchIndex(fuBranch);
  final list = aux.putIfAbsent(fuPalace, () => <String>[]);
  if (!list.contains('副旬')) list.add('副旬');
}

/// 取某地支所在宫的大限年龄段（地支一致即为同一宫）。
List<int>? _ageRangeAtBranch(List<DaXian> daXians, int branch) {
  for (final d in daXians) {
    if (d.branch == branch) return [d.startAge, d.endAge];
  }
  return null;
}

// ===========================================================================
// 闰月流派换算
// ===========================================================================

/// 按流派把「闰月」换成实际用于排盘的月份。
///
/// 与 TS 版 `resolveEffectiveLunarDate` 逐条对应：
/// - `split`：闰月前 15 天算上月、16 日起算下月（iztro 的老规则）
/// - `next-month`：整月算下月
/// - `prev-month`：整月算上月（默认）
/// - `origin-month`：整月算本月（即保留闰月标记）
///
/// 月份超过 12 时进位到下一年正月——这条容易漏，漏了会在闰腊月排错年。
LunarSnapshot _applyLeapPolicy(LunarSnapshot raw, LeapMonthPolicy policy) {
  if (!raw.isLeapMonth) return raw;

  final absoluteMonth = raw.lunarMonth.abs();
  var lunarYear = raw.lunarYear;
  var lunarMonth = absoluteMonth;
  var isLeapMonth = false;
  final rawDay = raw.lunarDay;

  switch (policy) {
    case LeapMonthPolicy.split:
      if (rawDay > 15) lunarMonth = absoluteMonth + 1;
    case LeapMonthPolicy.nextMonth:
      lunarMonth = absoluteMonth + 1;
    case LeapMonthPolicy.prevMonth:
      break;
    case LeapMonthPolicy.originMonth:
      isLeapMonth = true;
  }

  if (lunarMonth > 12) {
    lunarMonth = 1;
    lunarYear += 1;
  }

  return raw.withLunarDate(
    lunarYear: lunarYear,
    lunarMonth: isLeapMonth ? -lunarMonth : lunarMonth,
    lunarDay: rawDay,
    isLeapMonth: isLeapMonth,
  );
}
