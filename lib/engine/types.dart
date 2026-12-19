/// 排盘引擎类型定义。
///
/// **逐字段对齐** `lib/ziwei/types.ts`——因为验收方式是拿 64 个黄金样本
/// （`test/fixtures/golden-ziwei.json`）
/// 对同一输入跑一遍，逐字段比对输出。
///
/// 字段名刻意保持与 TS 版一致（含拼写习惯），避免比对时做名称映射——
/// 名称映射本身就是 bug 温床。
library;

/// 出生信息。
class BirthInfo {
  const BirthInfo({
    required this.year,
    required this.month,
    required this.day,
    required this.hour,
    required this.gender,
    this.name,
    this.province,
    this.city,
    this.longitude,
    this.origInput,
  });

  /// 公历年（已经过子时换日修正后的"排盘日"）
  final int year;

  /// 公历月 1-12
  final int month;

  /// 公历日
  final int day;

  /// 时辰地支索引 0=子 … 11=亥。**不是钟点**。
  final int hour;

  /// 'male' | 'female'
  final String gender;

  final String? name;
  final String? province;
  final String? city;

  /// 出生地经度（真太阳时校正用）
  final double? longitude;

  /// 用户在表单里实际填的时间（用于展示"已按子时规则归到次日"）
  final OrigInput? origInput;

  BirthInfo copyWith({
    int? year,
    int? month,
    int? day,
    int? hour,
    String? gender,
    String? name,
    String? province,
    String? city,
    double? longitude,
    OrigInput? origInput,
  }) {
    return BirthInfo(
      year: year ?? this.year,
      month: month ?? this.month,
      day: day ?? this.day,
      hour: hour ?? this.hour,
      gender: gender ?? this.gender,
      name: name ?? this.name,
      province: province ?? this.province,
      city: city ?? this.city,
      longitude: longitude ?? this.longitude,
      origInput: origInput ?? this.origInput,
    );
  }
}

class OrigInput {
  const OrigInput({
    required this.year,
    required this.month,
    required this.day,
    required this.clockHour,
    required this.clockMinute,
  });

  final int year;
  final int month;
  final int day;
  final int clockHour;
  final int clockMinute;
}

/// 农历信息 + 节气四柱。
class LunarInfo {
  const LunarInfo({
    required this.lunarYear,
    required this.lunarMonth,
    required this.lunarDay,
    required this.yearStem,
    required this.yearBranch,
    required this.isLeapMonth,
    this.fourPillars,
    this.fourPillarsLunar,
  });

  final int lunarYear;

  /// 正数=正常月，负数=闰月
  final int lunarMonth;
  final int lunarDay;

  /// 0-9 甲乙丙丁戊己庚辛壬癸
  final int yearStem;

  /// 0-11 子丑寅卯辰巳午未申酉戌亥
  final int yearBranch;
  final bool isLeapMonth;

  /// 节气四柱（年/月/日/时），如 ["壬午","壬子","壬戌","庚戌"]
  final List<String>? fourPillars;

  /// 非节气四柱（农历口径：正月初一换年 + 农历月）
  final List<String>? fourPillarsLunar;

  Map<String, dynamic> toJson() => {
        'lunarYear': lunarYear,
        'lunarMonth': lunarMonth,
        'lunarDay': lunarDay,
        'yearStem': yearStem,
        'yearBranch': yearBranch,
        'isLeapMonth': isLeapMonth,
        if (fourPillars != null) 'fourPillars': fourPillars,
        if (fourPillarsLunar != null) 'fourPillarsLunar': fourPillarsLunar,
      };
}

/// 四化
enum SiHua {
  lu('禄'),
  quan('权'),
  ke('科'),
  ji('忌');

  const SiHua(this.label);
  final String label;

  static SiHua? fromLabel(String? s) {
    if (s == null) return null;
    for (final v in values) {
      if (v.label == s) return v;
    }
    return null;
  }
}

/// 星辰亮度 8 档
enum StarBrightness {
  miao('庙'),
  wang('旺'),
  de('得'),
  li('利'),
  ping('平'),
  bu('不'),
  xian('闲'),
  xian2('陷'),
  di('地');

  const StarBrightness(this.label);
  final String label;

  static StarBrightness? fromLabel(String? s) {
    if (s == null) return null;
    for (final v in values) {
      if (v.label == s) return v;
    }
    return null;
  }
}

/// 单颗星
class Star {
  const Star({
    required this.name,
    required this.type,
    this.siHua,
    this.brightness,
    this.brightnessRaw,
  });

  final String name;

  /// 'major' | 'minor' | 'lucky' | 'sha'
  final String type;

  final SiHua? siHua;

  /// 粗粒度：bright | normal | dim（算法判断用）
  final String? brightness;

  /// 原始 8 档（显示用）
  final StarBrightness? brightnessRaw;

  Map<String, dynamic> toJson() => {
        'name': name,
        'type': type,
        'siHua': siHua?.label,
        'brightnessRaw': brightnessRaw?.label,
      };
}

/// 宫干自化标记
class SelfSihuaMark {
  const SelfSihuaMark({required this.siHua, required this.starName});

  final SiHua siHua;
  final String starName;

  Map<String, dynamic> toJson() => {'siHua': siHua.label, 'starName': starName};
}

/// 单宫
class Palace {
  const Palace({
    required this.branch,
    required this.stem,
    required this.name,
    required this.stars,
    this.daXianAge,
    this.isCurrentDaXian = false,
    this.isMingGong = false,
    this.isShenGong = false,
    this.selfSihua,
    this.oppositeBranch,
    this.isEmpty = false,
    this.borrowedFromBranch,
    this.borrowedFromName,
    this.borrowedStars,
  });

  /// 0-11 地支索引
  final int branch;

  /// 0-9 天干索引
  final int stem;
  final String name;
  final List<Star> stars;

  /// 大限年龄段
  final List<int>? daXianAge;
  final bool isCurrentDaXian;
  final bool isMingGong;
  final bool isShenGong;

  /// 宫干自化（倪师体系核心）
  final List<SelfSihuaMark>? selfSihua;

  /// 对宫地支索引 = (branch + 6) % 12
  final int? oppositeBranch;

  /// 是否空宫（无主星）
  final bool isEmpty;
  final int? borrowedFromBranch;
  final String? borrowedFromName;
  final List<String>? borrowedStars;

  Map<String, dynamic> toJson() => {
        'branch': branch,
        'stem': stem,
        'name': name,
        'stars': stars.map((s) => s.toJson()).toList(),
        'daXianAge': daXianAge,
        'isCurrentDaXian': isCurrentDaXian,
        'isMingGong': isMingGong,
        'isShenGong': isShenGong,
        'isEmpty': isEmpty,
        'oppositeBranch': oppositeBranch,
        'borrowedFromBranch': borrowedFromBranch,
        'borrowedFromName': borrowedFromName,
        'borrowedStars': borrowedStars,
        'selfSihua': selfSihua?.map((s) => s.toJson()).toList(),
      };
}

/// 大限
class DaXian {
  const DaXian({
    required this.index,
    required this.startAge,
    required this.endAge,
    required this.startYear,
    required this.endYear,
    required this.branch,
    required this.stem,
    this.isCurrent = false,
  });

  final int index;
  final int startAge;
  final int endAge;
  final int startYear;
  final int endYear;
  final int branch;
  final int stem;
  final bool isCurrent;

  Map<String, dynamic> toJson() => {
        'index': index,
        'startAge': startAge,
        'endAge': endAge,
        'startYear': startYear,
        'endYear': endYear,
        'branch': branch,
        'stem': stem,
        'isCurrent': isCurrent,
      };
}

/// 完整命盘
class ZiweiChart {
  const ZiweiChart({
    required this.birthInfo,
    required this.lunarInfo,
    required this.mingGongBranch,
    required this.shenGongBranch,
    required this.wuxingJu,
    required this.wuxingJuName,
    required this.ziweiPos,
    required this.palaces,
    required this.daXians,
    required this.currentAge,
    required this.currentDaXianIndex,
    this.mingZhu,
    this.shenZhu,
    this.yinYangGender,
    this.analysisCacheProfile,
  });

  final BirthInfo birthInfo;
  final LunarInfo lunarInfo;

  /// 命宫地支
  final int mingGongBranch;

  /// 身宫地支
  final int shenGongBranch;

  /// 五行局 (2,3,4,5,6)
  final int wuxingJu;
  final String wuxingJuName;

  /// 紫微星位置
  final int ziweiPos;

  /// 12 宫，按地支 0-11 排序
  final List<Palace> palaces;
  final List<DaXian> daXians;
  final int currentAge;
  final int currentDaXianIndex;

  final String? mingZhu;
  final String? shenZhu;

  /// 阳男/阴男/阳女/阴女
  final String? yinYangGender;

  final String? analysisCacheProfile;

  Map<String, dynamic> toJson() => {
        'lunarInfo': lunarInfo.toJson(),
        'mingGongBranch': mingGongBranch,
        'shenGongBranch': shenGongBranch,
        'wuxingJu': wuxingJu,
        'wuxingJuName': wuxingJuName,
        'ziweiPos': ziweiPos,
        'mingZhu': mingZhu,
        'shenZhu': shenZhu,
        'yinYangGender': yinYangGender,
        'currentAge': currentAge,
        'currentDaXianIndex': currentDaXianIndex,
        'palaces': palaces.map((p) => p.toJson()).toList(),
        'daXians': daXians.map((d) => d.toJson()).toList(),
      };
}

/// 闰月归属流派。默认 split（月中分界），与 TS 版 DEFAULT_LEAP_MONTH 一致。
enum LeapMonthPolicy {
  /// 月中分界（主流默认）
  split,

  /// 归下月（倪师派）
  nextMonth,

  /// 归上月
  prevMonth,

  /// 归本月
  originMonth,
}

/// 引擎错误：输入非法时抛，**不允许静默排出一张错盘**。
///
/// 这条是从 TS 版继承的硬约束——那边 `generateChart` 对非法 gender、
/// 不存在的公历日期（2 月 30 日）都显式抛 RangeError，
/// 因为 iztro 本身会顺延日期而不报错，导致错盘。
class MjEngineException implements Exception {
  MjEngineException(this.message);
  final String message;

  @override
  String toString() => 'MjEngineException: $message';
}
