/// 吠陀占星（Jyotish）引擎。
///
/// 与西洋占星的三点硬区别，实现时必须守住：
/// 1. **恒星黄道**（sidereal）：黄经要减去 Lahiri 岁差，不能直接用回归黄道；
/// 2. **整宫制**（whole sign）：上升所在整宫即第 1 宫，不做不等宫划分；
/// 3. **二十七宿**（nakshatra）+ **Vimshottari 大运**，运期由月亮宿度决定。
///
/// 运期是本产品的硬要求：解读提示词必须带【当前运期】段
/// （网页版曾因缺这段被用户指出，已修复）。所以这里稳定输出
/// `currentDashaLine`，不依赖调用方自己拼。
library;

import '../astro/ephemeris.dart';
import '../types.dart';

/// 二十七宿。索引 0–26，每宿 13°20'。
///
/// 名称给梵文原名 + 通行汉译；汉译各家略有差异，
/// 界面展示以梵文为准，汉译只作辅助。
const List<(String, String)> kNakshatras = [
  ('Ashwini', '阿湿毗尼'),
  ('Bharani', '婆罗尼'),
  ('Krittika', '迦利底迦'),
  ('Rohini', '罗希尼'),
  ('Mrigashira', '弥羯尸罗'),
  ('Ardra', '阿陀罗'),
  ('Punarvasu', '布那婆苏'),
  ('Pushya', '布湿耶'),
  ('Ashlesha', '阿湿离沙'),
  ('Magha', '摩伽'),
  ('Purva Phalguni', '布婆帕勒固尼'),
  ('Uttara Phalguni', '乌多罗帕勒固尼'),
  ('Hasta', '哈斯塔'),
  ('Chitra', '质多罗'),
  ('Swati', '斯婆提'),
  ('Vishakha', '毗舍佉'),
  ('Anuradha', '阿奴罗陀'),
  ('Jyeshtha', '逝瑟吒'),
  ('Mula', '穆罗'),
  ('Purva Ashadha', '布婆阿沙陀'),
  ('Uttara Ashadha', '乌多罗阿沙陀'),
  ('Shravana', '室罗婆那'),
  ('Dhanishta', '陀尼什陀'),
  ('Shatabhisha', '室多毗舍'),
  ('Purva Bhadrapada', '布婆帕陀罗'),
  ('Uttara Bhadrapada', '乌多罗帕陀罗'),
  ('Revati', '哩婆底'),
];

/// 十二星座（梵文 Rashi）
const List<(String, String)> kRashis = [
  ('Mesha', '白羊'),
  ('Vrishabha', '金牛'),
  ('Mithuna', '双子'),
  ('Karka', '巨蟹'),
  ('Simha', '狮子'),
  ('Kanya', '处女'),
  ('Tula', '天秤'),
  ('Vrischika', '天蝎'),
  ('Dhanu', '人马'),
  ('Makara', '摩羯'),
  ('Kumbha', '水瓶'),
  ('Meena', '双鱼'),
];

/// 九曜（含罗睺、计都两个虚点）
const List<Body> kGrahas = [
  Body.sun,
  Body.moon,
  Body.mars,
  Body.mercury,
  Body.jupiter,
  Body.venus,
  Body.saturn,
  Body.rahu,
  Body.ketu,
];

/// 行星在吠陀里的汉名（不用西洋叫法，避免体系混淆）
String grahaName(Body b) => switch (b) {
      Body.sun => '日',
      Body.moon => '月',
      Body.mars => '火',
      Body.mercury => '水',
      Body.jupiter => '木',
      Body.venus => '金',
      Body.saturn => '土',
      Body.rahu => '罗睺',
      Body.ketu => '计都',
    };

/// 单曜落宫信息
class GrahaPosition {
  const GrahaPosition({
    required this.body,
    required this.siderealLongitude,
    required this.rashiIndex,
    required this.degreeInRashi,
    required this.nakshatraIndex,
    required this.pada,
    required this.house,
    this.isRetrograde = false,
    this.dignity,
  });

  final Body body;

  /// 恒星黄经 0–360
  final double siderealLongitude;

  /// 所在星座 0–11
  final int rashiIndex;

  /// 星座内度数 0–30
  final double degreeInRashi;

  /// 所在宿 0–26
  final int nakshatraIndex;

  /// 宿内四足 1–4
  final int pada;

  /// 宫位 1–12（整宫制）
  final int house;

  /// 是否逆行（本实现只对罗睺恒逆做标记，行星留待星历升级）
  final bool isRetrograde;

  /// 庙旺 / 落陷 / 自宫，未判定时为 null
  final String? dignity;

  String get name => grahaName(body);
  String get rashiName => kRashis[rashiIndex].$2;
  String get nakshatraName => kNakshatras[nakshatraIndex].$1;

  Map<String, dynamic> toJson() => {
        'body': body.name,
        'name': name,
        'longitude': double.parse(siderealLongitude.toStringAsFixed(3)),
        'rashi': rashiIndex,
        'rashiName': rashiName,
        'degree': double.parse(degreeInRashi.toStringAsFixed(2)),
        'nakshatra': nakshatraIndex,
        'nakshatraName': nakshatraName,
        'pada': pada,
        'house': house,
        'retrograde': isRetrograde,
        'dignity': dignity,
      };
}

/// 一个大运（Mahadasha）
class Mahadasha {
  const Mahadasha({
    required this.lord,
    required this.start,
    required this.end,
    required this.years,
    this.antardashas = const [],
    this.isCurrent = false,
  });

  final Body lord;
  final DateTime start;
  final DateTime end;
  final double years;
  final List<Antardasha> antardashas;
  final bool isCurrent;

  String get lordName => grahaName(lord);

  Map<String, dynamic> toJson() => {
        'lord': lord.name,
        'lordName': lordName,
        'start': start.toIso8601String().substring(0, 10),
        'end': end.toIso8601String().substring(0, 10),
        'years': years,
        'isCurrent': isCurrent,
        'antardashas': antardashas.map((a) => a.toJson()).toList(),
      };
}

/// 小运（Antardasha）
class Antardasha {
  const Antardasha({
    required this.lord,
    required this.start,
    required this.end,
    this.isCurrent = false,
  });

  final Body lord;
  final DateTime start;
  final DateTime end;
  final bool isCurrent;

  String get lordName => grahaName(lord);

  Map<String, dynamic> toJson() => {
        'lord': lord.name,
        'lordName': lordName,
        'start': start.toIso8601String().substring(0, 10),
        'end': end.toIso8601String().substring(0, 10),
        'isCurrent': isCurrent,
      };
}

/// 吠陀星盘
class VedicChart {
  const VedicChart({
    required this.birthInfo,
    required this.lagnaRashi,
    required this.lagnaDegree,
    required this.moonNakshatra,
    required this.moonPada,
    required this.grahas,
    required this.mahadashas,
    required this.currentDashaLine,
    required this.ayanamsa,
    this.currentMahadashaIndex = 0,
    this.currentAntardashaIndex = 0,
  });

  final BirthInfo birthInfo;

  /// 上升星座 0–11
  final int lagnaRashi;

  /// 上升点在该星座内的度数
  final double lagnaDegree;

  /// 月亮所在宿 0–26（Vimshottari 的起点）
  final int moonNakshatra;

  /// 月亮所在宿的第几足 1–4
  final int moonPada;

  final List<GrahaPosition> grahas;
  final List<Mahadasha> mahadashas;

  /// 【当前运期】一行文本。**解读提示词必须带上这段**。
  final String currentDashaLine;

  final double ayanamsa;
  final int currentMahadashaIndex;
  final int currentAntardashaIndex;

  String get lagnaName => kRashis[lagnaRashi].$2;

  /// 按宫位分组的曜（1–12）
  Map<int, List<GrahaPosition>> get byHouse {
    final m = <int, List<GrahaPosition>>{};
    for (final g in grahas) {
      m.putIfAbsent(g.house, () => []).add(g);
    }
    return m;
  }

  Map<String, dynamic> toJson() => {
        'lagna': lagnaRashi,
        'lagnaName': lagnaName,
        'lagnaDegree': double.parse(lagnaDegree.toStringAsFixed(2)),
        'moonNakshatra': moonNakshatra,
        'moonNakshatraName': kNakshatras[moonNakshatra].$1,
        'moonPada': moonPada,
        'ayanamsa': double.parse(ayanamsa.toStringAsFixed(4)),
        'grahas': grahas.map((g) => g.toJson()).toList(),
        'mahadashas': mahadashas.map((m) => m.toJson()).toList(),
        'currentDashaLine': currentDashaLine,
      };
}

/// 吠陀排盘
abstract final class VedicEngine {
  /// 宿主序列（Vimshottari）：计都 7、金 20、日 6、月 10、火 7、
  /// 罗睺 18、木 16、土 19、水 17，合计 120 年。
  static const List<Body> _dashaLords = [
    Body.ketu,
    Body.venus,
    Body.sun,
    Body.moon,
    Body.mars,
    Body.rahu,
    Body.jupiter,
    Body.saturn,
    Body.mercury,
  ];

  static const List<double> _dashaYears = [
    7, 20, 6, 10, 7, 18, 16, 19, 17,
  ];

  static const double _nakSize = 360.0 / 27.0; // 13°20'

  /// 排吠陀盘。
  ///
  /// [latitude] / [longitude]：出生地经纬度（东经、北纬为正）。
  /// 缺省用成都（104.07, 30.67）——与主要用户分布一致，
  /// 但 UI 必须允许用户改，不能把缺省当默认真相。
  static VedicChart build(
    BirthInfo birth, {
    required DateTime now,
    double latitude = 30.67,
    double longitude = 104.07,
    Ephemeris ephemeris = const SimpleEphemeris(),
  }) {
    if (birth.hour < 0 || birth.hour > 11) {
      throw MjEngineException('hour 必须是 0-11 的地支索引，收到 ${birth.hour}');
    }

    // 时辰中点作为出生时刻（子时 0:00 起，每时辰 2 小时）
    final clockHour = birth.hour == 0 ? 0 : birth.hour * 2;
    final utc = DateTime.utc(
      birth.year,
      birth.month,
      birth.day,
      clockHour,
    ).subtract(const Duration(hours: 8)); // 出生地按东八区

    final ayan = ephemeris.ayanamsa(utc);

    // ---- 上升 ----
    final ascTropical = SimpleEphemeris.ascendant(utc, latitude, longitude);
    final ascSidereal = _norm360(ascTropical - ayan);
    final lagnaRashi = (ascSidereal / 30).floor() % 12;

    // ---- 九曜 ----
    final grahas = <GrahaPosition>[];
    for (final b in kGrahas) {
      final lon = ephemeris.siderealLongitude(b, utc);
      final nIdx = (lon / _nakSize).floor() % 27;
      final degInNak = lon - nIdx * _nakSize;
      final pada = (degInNak / (_nakSize / 4)).floor() + 1;
      final rashi = (lon / 30).floor() % 12;
      grahas.add(
        GrahaPosition(
          body: b,
          siderealLongitude: lon,
          rashiIndex: rashi,
          degreeInRashi: lon - rashi * 30,
          nakshatraIndex: nIdx,
          pada: pada.clamp(1, 4),
          house: ((rashi - lagnaRashi) % 12) + 1,
          isRetrograde: b == Body.rahu || b == Body.ketu,
          dignity: _dignityOf(b, rashi),
        ),
      );
    }

    final moon = grahas.firstWhere((g) => g.body == Body.moon);

    // ---- Vimshottari 大运 ----
    final moonLon = moon.siderealLongitude;
    final nakIdx = moon.nakshatraIndex;
    final elapsed = (moonLon - nakIdx * _nakSize) / _nakSize; // 0–1

    final lordIdx = nakIdx % 9;
    final firstYears = _dashaYears[lordIdx];
    final remainYears = firstYears * (1 - elapsed);

    // 出生时刻往前推已走过的部分，使首运从"实际入运日"开始
    var cursor = utc
        .subtract(Duration(minutes: ((1 - elapsed) * firstYears * 365.2425 * 1440).round()));

    final mahadashas = <Mahadasha>[];
    var mdIdx = -1;
    var adIdx = -1;

    for (var i = 0; i < 9; i++) {
      final li = (lordIdx + i) % 9;
      final years = i == 0 ? remainYears : _dashaYears[li];
      final start = cursor;
      final end = _addYears(start, years);

      // 小运：从大运主起，按 120 年比例切分
      final antars = <Antardasha>[];
      var adCursor = start;
      for (var j = 0; j < 9; j++) {
        final ai = (li + j) % 9;
        final adYears = years * _dashaYears[ai] / 120.0;
        final adEnd = _addYears(adCursor, adYears);
        final cur = !now.isBefore(adCursor) && now.isBefore(adEnd);
        if (cur) {
          mdIdx = i;
          adIdx = j;
        }
        antars.add(
          Antardasha(
            lord: _dashaLords[ai],
            start: adCursor,
            end: adEnd,
            isCurrent: cur,
          ),
        );
        adCursor = adEnd;
      }

      mahadashas.add(
        Mahadasha(
          lord: _dashaLords[li],
          start: start,
          end: end,
          years: years,
          antardashas: antars,
          isCurrent: !now.isBefore(start) && now.isBefore(end),
        ),
      );
      cursor = end;
    }

    // ---- 【当前运期】一行 ----
    final line = _dashaLine(mahadashas, mdIdx, adIdx, now);

    return VedicChart(
      birthInfo: birth,
      lagnaRashi: lagnaRashi,
      lagnaDegree: ascSidereal - lagnaRashi * 30,
      moonNakshatra: nakIdx,
      moonPada: moon.pada,
      grahas: grahas,
      mahadashas: mahadashas,
      currentDashaLine: line,
      ayanamsa: ayan,
      currentMahadashaIndex: mdIdx < 0 ? 0 : mdIdx,
      currentAntardashaIndex: adIdx < 0 ? 0 : adIdx,
    );
  }

  static double _norm360(double d) {
    var r = d % 360.0;
    if (r < 0) r += 360.0;
    return r;
  }

  static DateTime _addYears(DateTime base, double years) {
    final days = years * 365.2425;
    return base.add(Duration(minutes: (days * 1440).round()));
  }

  /// 庙旺 / 落陷 / 自宫。
  ///
  /// 只做最基本的四项，不做 Moolatrikona、Navamsa 等细分——
  /// 那些需要完整星历精度支撑，等星历升级再补。
  static String? _dignityOf(Body b, int rashi) {
    final exalt = <Body, int>{
      Body.sun: 0, // 白羊
      Body.moon: 1, // 金牛
      Body.mars: 9, // 摩羯
      Body.mercury: 5, // 处女
      Body.jupiter: 3, // 巨蟹
      Body.venus: 11, // 双鱼
      Body.saturn: 6, // 天秤
    };
    final own = <Body, List<int>>{
      Body.sun: [4],
      Body.moon: [3],
      Body.mars: [0, 7],
      Body.mercury: [2, 5],
      Body.jupiter: [8, 11],
      Body.venus: [1, 6],
      Body.saturn: [9, 10],
    };

    if (exalt[b] == rashi) return '庙';
    if (exalt[b] != null && (exalt[b]! + 6) % 12 == rashi) return '陷';
    if (own[b]?.contains(rashi) ?? false) return '自宫';
    return null;
  }

  static String _dashaLine(
    List<Mahadasha> list,
    int mdIdx,
    int adIdx,
    DateTime now,
  ) {
    if (mdIdx < 0 || mdIdx >= list.length) {
      return '【当前运期】大运序列超出已排范围，请核对出生时间。';
    }
    final md = list[mdIdx];
    final ad = (adIdx >= 0 && adIdx < md.antardashas.length)
        ? md.antardashas[adIdx]
        : null;

    String d(DateTime t) =>
        '${t.year}-${t.month.toString().padLeft(2, '0')}';

    if (ad == null) {
      return '【当前运期】${md.lordName}大运（${d(md.start)} 至 ${d(md.end)}）。';
    }
    return '【当前运期】${md.lordName}大运 · ${ad.lordName}小运'
        '（${d(md.start)} 至 ${d(md.end)}，小运 ${d(ad.start)} 至 ${d(ad.end)}）。';
  }
}
