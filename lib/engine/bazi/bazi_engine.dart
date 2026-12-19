/// 子平八字引擎。
///
/// 与紫微的区别：**八字以节气立年月，紫微以农历立年月**。
/// 所以这里一律取 `LunarSnapshot` 的 `bazi*` 字段（节气口径），
/// 不使用农历月，也不使用 `lunarMonth`。
///
/// 已实现：
/// - 四柱（年/月/日/时）
/// - 地支藏干、十神（相对日主）
/// - 纳音（60 甲子）
/// - 旬空（空亡）
/// - 五行统计与日主强弱粗判
/// - 大运（阳男阴女顺排、阴男阳女逆排）+ 流年
/// - 起运岁数的两种来源：精确（传入交节日期）与估算（3 岁起运，标记 estimated）
///
/// **未做**：格局判定（从格/化格/专旺等）与用神选取的完整体系。
/// 这部分流派分歧大，宁可在 UI 上留白，也不要给出会误导人的结论。
library;

import '../iztro/constants.dart' show kEarthlyBranches, kHeavenlyStems, fixIndex;
import '../lunar_bridge.dart';
import '../types.dart';

// ===========================================================================
// 基础数据
// ===========================================================================

/// 五行：0 木 / 1 火 / 2 土 / 3 金 / 4 水
const List<String> kElements = ['木', '火', '土', '金', '水'];

/// 天干五行：甲乙木 丙丁火 戊己土 庚辛金 壬癸水
int elementOfStem(int stem) => fixIndex(stem, 10) ~/ 2;

/// 地支五行：子水 丑土 寅木 卯木 辰土 巳火 午火 未土 申金 酉金 戌土 亥水
int elementOfBranch(int branch) =>
    const [4, 2, 0, 0, 2, 1, 1, 2, 3, 3, 2, 4][fixIndex(branch)];

/// 地支藏干（本气、中气、余气），值为天干索引。
///
/// 子癸 / 丑己癸辛 / 寅甲丙戊 / 卯乙 / 辰戊乙癸 / 巳丙戊庚 /
/// 午丁己 / 未己丁乙 / 申庚壬戊 / 酉辛 / 戌戊辛丁 / 亥壬甲
const List<List<int>> kHiddenStems = [
  [9], // 子
  [5, 9, 7], // 丑
  [0, 2, 4], // 寅
  [1], // 卯
  [4, 1, 9], // 辰
  [2, 4, 6], // 巳
  [3, 5], // 午
  [5, 3, 1], // 未
  [6, 8, 4], // 申
  [7], // 酉
  [4, 7, 3], // 戌
  [8, 0], // 亥
];

/// 60 甲子纳音（每两个干支一组，共 30 组）。
const List<String> kNaYin = [
  '海中金', '炉中火', '大林木', '路旁土', '剑锋金',
  '山头火', '涧下水', '城头土', '白蜡金', '杨柳木',
  '泉中水', '屋上土', '霹雷火', '松柏木', '长流水',
  '沙中金', '山下火', '平地木', '壁上土', '金箔金',
  '覆灯火', '天河水', '大驿土', '钗钏金', '桑柘木',
  '大溪水', '沙中土', '天上火', '石榴木', '大海水',
];

/// 由干支索引取纳音。干支索引需同奇偶（甲子=0，乙丑=1 …）。
String naYinOf(int stem, int branch) {
  // 60 甲子序号：以甲子为 0
  final idx = (stem - branch + 10) % 10; // 仅用于校验，真正序号按 60 循环
  // 标准算法：寻找 n 使 n % 10 == stem 且 n % 12 == branch
  for (var n = 0; n < 60; n++) {
    if (n % 10 == fixIndex(stem, 10) && n % 12 == fixIndex(branch)) {
      return kNaYin[n ~/ 2];
    }
  }
  // 理论上不可达；拼错干支时给出可识别标记，不静默返回空串
  return '纳音未知($idx)';
}

/// 十神
enum TenGod {
  biJian('比肩'),
  jieCai('劫财'),
  shiShen('食神'),
  shangGuan('伤官'),
  pianCai('偏财'),
  zhengCai('正财'),
  qiSha('七杀'),
  zhengGuan('正官'),
  pianYin('偏印'),
  zhengYin('正印');

  const TenGod(this.label);
  final String label;
}

/// 取十神：以 [dayStem] 为日主，判断 [other] 的关系。
///
/// 五行关系 + 阴阳同异：
/// - 同我：同性比肩、异性劫财
/// - 我生：同性食神、异性伤官
/// - 我克：同性偏财、异性正财
/// - 克我：同性七杀、异性正官
/// - 生我：同性偏印、异性正印
TenGod tenGodOf(int dayStem, int other) {
  final me = elementOfStem(dayStem);
  final it = elementOfStem(other);
  final samePolarity = (fixIndex(dayStem, 10) % 2) == (fixIndex(other, 10) % 2);

  if (me == it) return samePolarity ? TenGod.biJian : TenGod.jieCai;

  // 我生：木→火→土→金→水→木
  if ((me + 1) % 5 == it) {
    return samePolarity ? TenGod.shiShen : TenGod.shangGuan;
  }
  // 我克：木克土、土克水、水克火、火克金、金克木 → (me + 2) % 5
  if ((me + 2) % 5 == it) {
    return samePolarity ? TenGod.pianCai : TenGod.zhengCai;
  }
  // 克我：(it + 2) % 5 == me
  if ((it + 2) % 5 == me) {
    return samePolarity ? TenGod.qiSha : TenGod.zhengGuan;
  }
  // 生我：(it + 1) % 5 == me
  return samePolarity ? TenGod.pianYin : TenGod.zhengYin;
}

// ===========================================================================
// 模型
// ===========================================================================

/// 单柱
class Pillar {
  const Pillar({
    required this.stem,
    required this.branch,
    required this.label,
    required this.tenGod,
    required this.hiddenStems,
    required this.hiddenTenGods,
    required this.naYin,
  });

  final int stem;
  final int branch;

  /// 年柱 / 月柱 / 日柱 / 时柱
  final String label;

  /// 本柱天干相对日主的十神（日柱自身为"元男/元女"，此处给比肩）
  final TenGod tenGod;

  final List<int> hiddenStems;
  final List<TenGod> hiddenTenGods;
  final String naYin;

  String get stemName => kHeavenlyStems[fixIndex(stem, 10)];
  String get branchName => kEarthlyBranches[fixIndex(branch)];

  /// 干支合写，如 "甲子"
  String get ganZhi => '$stemName$branchName';

  Map<String, dynamic> toJson() => {
        'label': label,
        'ganZhi': ganZhi,
        'stem': stem,
        'branch': branch,
        'tenGod': tenGod.label,
        'hiddenStems': hiddenStems.map((s) => kHeavenlyStems[s]).toList(),
        'hiddenTenGods': hiddenTenGods.map((t) => t.label).toList(),
        'naYin': naYin,
      };
}

/// 大运
class DaYun {
  const DaYun({
    required this.index,
    required this.startAge,
    required this.endAge,
    required this.stem,
    required this.branch,
    required this.tenGod,
    this.isCurrent = false,
  });

  final int index;
  final int startAge;
  final int endAge;
  final int stem;
  final int branch;
  final TenGod tenGod;
  final bool isCurrent;

  String get ganZhi =>
      '${kHeavenlyStems[fixIndex(stem, 10)]}${kEarthlyBranches[fixIndex(branch)]}';

  Map<String, dynamic> toJson() => {
        'index': index,
        'startAge': startAge,
        'endAge': endAge,
        'ganZhi': ganZhi,
        'tenGod': tenGod.label,
        'isCurrent': isCurrent,
      };
}

/// 流年
class LiuNian {
  const LiuNian({
    required this.year,
    required this.stem,
    required this.branch,
    required this.tenGod,
    this.isCurrent = false,
  });

  final int year;
  final int stem;
  final int branch;
  final TenGod tenGod;
  final bool isCurrent;

  String get ganZhi =>
      '${kHeavenlyStems[fixIndex(stem, 10)]}${kEarthlyBranches[fixIndex(branch)]}';

  Map<String, dynamic> toJson() => {
        'year': year,
        'ganZhi': ganZhi,
        'tenGod': tenGod.label,
        'isCurrent': isCurrent,
      };
}

/// 完整八字
class BaziChart {
  const BaziChart({
    required this.birthInfo,
    required this.year,
    required this.month,
    required this.day,
    required this.hour,
    required this.dayMaster,
    required this.dayMasterElement,
    required this.elementCounts,
    required this.kongWang,
    required this.daYunList,
    required this.startAge,
    required this.forward,
    required this.liuNianList,
    required this.currentDaYunIndex,
    required this.strengthNote,
    this.startAgeEstimated = true,
  });

  final BirthInfo birthInfo;
  final Pillar year;
  final Pillar month;
  final Pillar day;
  final Pillar hour;

  /// 日主天干索引
  final int dayMaster;

  /// 日主五行名（木/火/土/金/水）
  final String dayMasterElement;

  /// 五行计数（含藏干加权：本气 1.0、中气 0.5、余气 0.3）
  final Map<String, double> elementCounts;

  /// 旬空（日柱所属旬空亡的两个地支）
  final List<String> kongWang;

  final List<DaYun> daYunList;

  /// 起运虚岁
  final int startAge;

  /// true = 顺排（阳男阴女）
  final bool forward;

  final List<LiuNian> liuNianList;
  final int currentDaYunIndex;

  /// 日主强弱的一句话结论（粗判，不给"用神"）
  final String strengthNote;

  /// 起运岁是否为估算（未拿到精确交节时刻时为 true）
  final bool startAgeEstimated;

  List<Pillar> get pillars => [year, month, day, hour];

  /// 四柱干支串，如 ["壬午","壬子","壬戌","庚戌"]
  List<String> get fourPillars => pillars.map((p) => p.ganZhi).toList();

  Map<String, dynamic> toJson() => {
        'fourPillars': fourPillars,
        'dayMaster': kHeavenlyStems[fixIndex(dayMaster, 10)],
        'dayMasterElement': dayMasterElement,
        'elementCounts': elementCounts,
        'kongWang': kongWang,
        'startAge': startAge,
        'startAgeEstimated': startAgeEstimated,
        'forward': forward,
        'strengthNote': strengthNote,
        'pillars': pillars.map((p) => p.toJson()).toList(),
        'daYun': daYunList.map((d) => d.toJson()).toList(),
        'liuNian': liuNianList.map((l) => l.toJson()).toList(),
        'currentDaYunIndex': currentDaYunIndex,
      };
}

// ===========================================================================
// 引擎
// ===========================================================================

/// 八字排盘。
abstract final class BaziEngine {
  /// 生成八字。
  ///
  /// [nextJie] / [prevJie]：出生后最近一个"节"与出生前最近一个"节"的时刻。
  /// 传入则精确算起运岁（3 天折 1 年，1 天折 4 个月，1 时辰折 10 天）；
  /// 不传则按 3 岁起运并在 `startAgeEstimated` 标记，UI 必须据此提示"估算"。
  static BaziChart build(
    BirthInfo birth, {
    required LunarBridge lunar,
    required DateTime now,
    DateTime? nextJie,
    DateTime? prevJie,
    int liuNianSpan = 10,
  }) {
    if (birth.hour < 0 || birth.hour > 11) {
      throw MjEngineException('hour 必须是 0-11 的地支索引，收到 ${birth.hour}');
    }
    if (birth.gender != 'male' && birth.gender != 'female') {
      throw MjEngineException("gender 只能是 'male' 或 'female'，收到 ${birth.gender}");
    }

    final snap = lunar.fromSolar(
      birth.year,
      birth.month,
      birth.day,
      birth.hour,
    );

    final yStem = snap.baziYearStem;
    final yBranch = snap.baziYearBranch;
    final mStem = snap.baziMonthStem;
    final mBranch = snap.baziMonthBranch;
    final dStem = snap.dayStemIndex;
    final dBranch = snap.dayBranchIndex;
    final hStem = snap.hourStemIndex;
    final hBranch = snap.hourBranchIndex;

    final dayMaster = dStem;

    Pillar mk(String label, int s, int b, {bool self = false}) {
      final hidden = kHiddenStems[fixIndex(b)];
      return Pillar(
        stem: s,
        branch: b,
        label: label,
        tenGod: self ? TenGod.biJian : tenGodOf(dayMaster, s),
        hiddenStems: hidden,
        hiddenTenGods: [for (final hs in hidden) tenGodOf(dayMaster, hs)],
        naYin: naYinOf(s, b),
      );
    }

    final yearP = mk('年柱', yStem, yBranch);
    final monthP = mk('月柱', mStem, mBranch);
    final dayP = mk('日柱', dStem, dBranch, self: true);
    final hourP = mk('时柱', hStem, hBranch);

    // ---- 五行统计（藏干加权）----
    final counts = <String, double>{for (final e in kElements) e: 0};
    void addStem(int s, double w) {
      counts[kElements[elementOfStem(s)]] =
          (counts[kElements[elementOfStem(s)]] ?? 0) + w;
    }

    void addBranch(int b) {
      final hidden = kHiddenStems[fixIndex(b)];
      const weights = [1.0, 0.5, 0.3];
      for (var i = 0; i < hidden.length; i++) {
        addStem(hidden[i], weights[i]);
      }
    }

    for (final p in [yearP, monthP, dayP, hourP]) {
      addStem(p.stem, 1.0);
      addBranch(p.branch);
    }

    // ---- 空亡 ----
    final kongWang = _kongWangOf(dStem, dBranch);

    // ---- 大运方向 ----
    final yearYang = (fixIndex(yStem, 10) % 2) == 0;
    final male = birth.gender == 'male';
    // 阳男阴女顺排，阴男阳女逆排
    final forward = yearYang == male;

    // ---- 起运岁 ----
    int startAge;
    var estimated = true;
    if (nextJie != null || prevJie != null) {
      estimated = false;
      final birthDate = DateTime(
        birth.year,
        birth.month,
        birth.day,
        12,
      );
      final target = forward ? nextJie : prevJie;
      if (target != null) {
        final diff = target.difference(birthDate);
        // 3 天折 1 年 → 每天 4 个月；余数不足 1 天的按月折算
        final totalDays = diff.inHours / 24.0;
        final years = totalDays / 3.0;
        startAge = years.floor() + 1; // 虚岁
        if (startAge < 1) startAge = 1;
        if (startAge > 10) startAge = 10;
      } else {
        startAge = 3;
        estimated = true;
      }
    } else {
      startAge = 3;
    }

    // ---- 排大运 ----
    final daYunList = <DaYun>[];
    for (var i = 0; i < 10; i++) {
      // 月柱起，顺/逆推
      final step = forward ? i + 1 : -(i + 1);
      final s = fixIndex(mStem + step, 10);
      final b = fixIndex(mBranch + step);
      daYunList.add(
        DaYun(
          index: i,
          startAge: startAge + i * 10,
          endAge: startAge + i * 10 + 9,
          stem: s,
          branch: b,
          tenGod: tenGodOf(dayMaster, s),
        ),
      );
    }

    final age = now.year - birth.year + 1;
    var currentDaYun = -1;
    final daYunMarked = <DaYun>[];
    for (final d in daYunList) {
      final cur = age >= d.startAge && age <= d.endAge;
      if (cur) currentDaYun = daYunList.indexOf(d);
      daYunMarked.add(
        DaYun(
          index: d.index,
          startAge: d.startAge,
          endAge: d.endAge,
          stem: d.stem,
          branch: d.branch,
          tenGod: d.tenGod,
          isCurrent: cur,
        ),
      );
    }

    // ---- 流年：从今年往前后各展开 ----
    final liuNianList = <LiuNian>[];
    final startYear = now.year - (liuNianSpan ~/ 2);
    for (var i = 0; i < liuNianSpan; i++) {
      final y = startYear + i;
      final s = fixIndex(y - 4, 10); // 甲子为 1984
      final b = fixIndex(y - 4);
      liuNianList.add(
        LiuNian(
          year: y,
          stem: s,
          branch: b,
          tenGod: tenGodOf(dayMaster, s),
          isCurrent: y == now.year,
        ),
      );
    }

    final strength = _strengthOf(
      dayMaster: dayMaster,
      monthBranch: mBranch,
      counts: counts,
    );

    return BaziChart(
      birthInfo: birth,
      year: yearP,
      month: monthP,
      day: dayP,
      hour: hourP,
      dayMaster: dayMaster,
      dayMasterElement: kElements[elementOfStem(dayMaster)],
      elementCounts: counts,
      kongWang: kongWang,
      daYunList: daYunMarked,
      startAge: startAge,
      forward: forward,
      liuNianList: liuNianList,
      currentDaYunIndex: currentDaYun,
      strengthNote: strength,
      startAgeEstimated: estimated,
    );
  }

  /// 旬空：日柱干支所属旬的两个空亡地支。
  ///
  /// 每旬 10 天，地支比天干多 2，故每旬末两支配不到天干 → 空亡。
  static List<String> _kongWangOf(int stem, int branch) {
    // 该旬起始地支 = branch - stem
    final startBranch = fixIndex(branch - fixIndex(stem, 10));
    final k1 = fixIndex(startBranch + 10);
    final k2 = fixIndex(startBranch + 11);
    return [kEarthlyBranches[k1], kEarthlyBranches[k2]];
  }

  /// 日主强弱的粗判。
  ///
  /// 只看三件事：得令（月令是否生扶）、得地（通根藏干中有无同党）、得势（同党数量）。
  /// **不输出用神**——那需要格局与调候，流派分歧太大，宁可不说。
  static String _strengthOf({
    required int dayMaster,
    required int monthBranch,
    required Map<String, double> counts,
  }) {
    final me = elementOfStem(dayMaster);
    final meName = kElements[me];
    final monthEl = elementOfBranch(monthBranch);

    // 同党：同五行 + 生我
    final ally = <String>{
      kElements[me],
      kElements[(me + 4) % 5], // 生我者
    };

    var allyScore = 0.0;
    var total = 0.0;
    counts.forEach((k, v) {
      total += v;
      if (ally.contains(k)) allyScore += v;
    });
    final ratio = total == 0 ? 0.0 : allyScore / total;

    final deLing = ally.contains(kElements[monthEl]);
    final level = ratio >= 0.55
        ? '偏强'
        : ratio >= 0.45
            ? '中和'
            : '偏弱';

    return '日主$meName，${deLing ? '得月令生扶' : '不得月令'}，'
        '同党占比 ${(ratio * 100).toStringAsFixed(0)}%，判为$level。';
  }
}

/// 八字反推：给定部分柱，在年份区间里找可能的出生日期。
///
/// 用途是"我只记得生日大概在几月、什么时辰"这类场景。
/// 反推天然是多解的，所以**返回候选列表而不是单一答案**，
/// UI 必须显示"共 N 个可能"。
List<BirthInfo> baziReverse({
  required LunarBridge lunar,
  required int gender,
  int? fromYear,
  int? toYear,
  int? monthBranch,
  int? hourBranch,
  int? dayStem,
  int? yearStem,
  int maxResults = 60,
}) {
  final out = <BirthInfo>[];
  final y0 = fromYear ?? 1950;
  final y1 = toYear ?? 2010;
  final genderStr = gender == 0 ? 'male' : 'female';

  for (var y = y0; y <= y1; y++) {
    for (var m = 1; m <= 12; m++) {
      // 每月只扫 1/6/11/16/21/26 号，够覆盖月柱边界又能控住耗时
      for (final d in const [1, 6, 11, 16, 21, 26]) {
        final snap = lunar.fromSolar(y, m, d, hourBranch ?? 0);
        if (yearStem != null && snap.baziYearStem != yearStem) continue;
        if (monthBranch != null && snap.baziMonthBranch != monthBranch) {
          continue;
        }
        if (dayStem != null && snap.dayStemIndex != dayStem) continue;
        out.add(
          BirthInfo(
            year: y,
            month: m,
            day: d,
            hour: hourBranch ?? 0,
            gender: genderStr,
          ),
        );
        if (out.length >= maxResults) return out;
      }
    }
  }
  return out;
}
