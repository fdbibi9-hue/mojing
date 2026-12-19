/// 星历：自包含的低精度行星位置计算。
///
/// **为什么自己写而不直接用 `astro_ephemeris`**：
/// 1. 吠陀、七政四余、西洋占星三处都要用，接口必须统一；
/// 2. `astro_ephemeris` 的 Dart API 尚未在本机校验（SDK 未装），
///    直接依赖会把"能否编译"押在未验证的第三方签名上；
/// 3. 本文件只依赖 `dart:math`，**永远可编译**，且可离线跑测试。
///
/// 精度：太阳/月亮约 0.01°–0.1°，内行星约 0.1°，外行星约 0.2°–0.5°。
/// 这对**宫位、宿度、大运**足够（宫位边界 30°、宿度 13°20'），
/// 但**不足以做精确合相/择时**——那类需求应换 `astro_ephemeris`。
/// 换实现的入口是 `Ephemeris` 接口，不是改调用方。
library;

import 'dart:math' as math;

/// 天体
enum Body {
  sun('太阳'),
  moon('太阴'),
  mercury('水星'),
  venus('金星'),
  mars('火星'),
  jupiter('木星'),
  saturn('土星'),
  rahu('罗睺'),
  ketu('计都');

  const Body(this.label);
  final String label;
}

/// 星历接口。将来接 `astro_ephemeris` 只需另写一个实现，调用方不动。
abstract interface class Ephemeris {
  /// 赤道坐标下的**视黄经**（tropical，回归黄道），单位度，0–360。
  double tropicalLongitude(Body body, DateTime utc);

  /// 黄赤交角（度）
  double obliquity(DateTime utc);

  /// 恒星黄道经度（sidereal）= 回归黄道经度 − 岁差（ayanamsa）
  double siderealLongitude(Body body, DateTime utc);

  /// 岁差（Lahiri 口径），度
  double ayanamsa(DateTime utc);
}

/// 默认实现：Meeus 低精度算法 + JPL 近似轨道根数。
class SimpleEphemeris implements Ephemeris {
  const SimpleEphemeris();

  // ---------------------------------------------------------------------
  // 时间
  // ---------------------------------------------------------------------

  /// 儒略日（UTC）
  static double julianDay(DateTime utc) {
    final u = utc.toUtc();
    return u.millisecondsSinceEpoch / 86400000.0 + 2440587.5;
  }

  /// 儒略世纪数（自 J2000.0）
  static double centuries(DateTime utc) =>
      (julianDay(utc) - 2451545.0) / 36525.0;

  static double _norm360(double d) {
    var r = d % 360.0;
    if (r < 0) r += 360.0;
    return r;
  }

  static double _rad(double deg) => deg * math.pi / 180.0;
  static double _deg(double rad) => rad * 180.0 / math.pi;

  // ---------------------------------------------------------------------
  // 太阳
  // ---------------------------------------------------------------------

  /// 太阳视黄经（低精度，误差 < 0.01°）
  static double sunLongitude(DateTime utc) {
    final t = centuries(utc);
    final l0 = _norm360(280.46646 + 36000.76983 * t + 0.0003032 * t * t);
    final m = _norm360(357.52911 + 35999.05029 * t - 0.0001537 * t * t);
    final c = (1.914602 - 0.004817 * t - 0.000014 * t * t) * math.sin(_rad(m)) +
        (0.019993 - 0.000101 * t) * math.sin(_rad(2 * m)) +
        0.000289 * math.sin(_rad(3 * m));
    final trueLong = l0 + c;
    final omega = 125.04 - 1934.136 * t;
    return _norm360(trueLong - 0.00569 - 0.00478 * math.sin(_rad(omega)));
  }

  // ---------------------------------------------------------------------
  // 月亮
  // ---------------------------------------------------------------------

  /// 月亮视黄经（Meeus 简化式，误差约 0.05°）
  static double moonLongitude(DateTime utc) {
    final t = centuries(utc);
    final lp = _norm360(
      218.3164477 + 481267.88123421 * t - 0.0015786 * t * t,
    );
    final d = _norm360(297.8501921 + 445267.1114034 * t - 0.0018819 * t * t);
    final m = _norm360(357.5291092 + 35999.0502909 * t - 0.0001536 * t * t);
    final mp = _norm360(134.9633964 + 477198.8675055 * t + 0.0087414 * t * t);
    final f = _norm360(93.2720950 + 483202.0175233 * t - 0.0036539 * t * t);

    final sum = 6.288774 * math.sin(_rad(mp)) +
        1.274027 * math.sin(_rad(2 * d - mp)) +
        0.658314 * math.sin(_rad(2 * d)) +
        0.213618 * math.sin(_rad(2 * mp)) -
        0.185116 * math.sin(_rad(m)) -
        0.114332 * math.sin(_rad(2 * f)) +
        0.058793 * math.sin(_rad(2 * d - 2 * mp)) +
        0.057066 * math.sin(_rad(2 * d - m - mp)) +
        0.053322 * math.sin(_rad(2 * d + mp)) +
        0.045758 * math.sin(_rad(2 * d - m)) -
        0.040923 * math.sin(_rad(m - mp)) -
        0.034720 * math.sin(_rad(d)) -
        0.030383 * math.sin(_rad(m + mp)) +
        0.015327 * math.sin(_rad(2 * d - 2 * f)) -
        0.012528 * math.sin(_rad(mp + 2 * f)) +
        0.010980 * math.sin(_rad(mp - 2 * f));

    return _norm360(lp + sum);
  }

  // ---------------------------------------------------------------------
  // 行星（JPL 近似轨道根数，J2000 历元 + 每世纪变率）
  // ---------------------------------------------------------------------

  /// 轨道根数：[a, e, I, L, peri(ϖ), node(Ω)]
  static const Map<Body, List<double>> _elements = {
    Body.mercury: [
      0.38709927, 0.20563593, 7.00497902, 252.25032350, 77.45779628, 48.33076593,
    ],
    Body.venus: [
      0.72333566, 0.00677672, 3.39467605, 181.97909950, 131.60246718, 76.67984255,
    ],
    Body.mars: [
      1.52371034, 0.09339410, 1.84969142, -4.55343205, -23.94362959, 49.55953891,
    ],
    Body.jupiter: [
      5.20288700, 0.04838624, 1.30439695, 34.39644051, 14.72847983, 100.47390909,
    ],
    Body.saturn: [
      9.53667594, 0.05386179, 2.48599187, 49.95424423, 92.59887831, 113.66242448,
    ],
  };

  static const Map<Body, List<double>> _rates = {
    Body.mercury: [
      0.00000037, 0.00001906, -0.00594749, 149472.67411175, 0.16047689, -0.12534081,
    ],
    Body.venus: [
      0.00000390, -0.00004107, -0.00078890, 58517.81538729, 0.00268329, -0.27769418,
    ],
    Body.mars: [
      0.00001847, 0.00007882, -0.00813131, 19140.30268499, 0.44441088, -0.29257343,
    ],
    Body.jupiter: [
      -0.00011607, -0.00013253, -0.00183714, 3034.74612775, 0.21252668, 0.20469106,
    ],
    Body.saturn: [
      -0.00125060, -0.00050991, 0.00193609, 1222.49362201, -0.41897216, -0.28867794,
    ],
  };

  /// 地月质心轨道根数
  static const List<double> _earth = [
    1.00000261, 0.01671123, -0.00001531, 100.46457166, 102.93768193, 0.0,
  ];
  static const List<double> _earthRates = [
    0.00000562, -0.00004392, -0.01294668, 35999.37244981, 0.32327364, 0.0,
  ];

  /// 日心黄道直角坐标（AU）。
  static List<double> _heliocentric(
    List<double> el,
    List<double> rate,
    double t,
  ) {
    final a = el[0] + rate[0] * t;
    final e = el[1] + rate[1] * t;
    final inc = el[2] + rate[2] * t;
    final l = el[3] + rate[3] * t;
    final peri = el[4] + rate[4] * t;
    final node = el[5] + rate[5] * t;

    final m = _rad(_norm360(l - peri));
    // 解开普勒方程
    var ea = m;
    for (var i = 0; i < 12; i++) {
      ea = ea - (ea - e * math.sin(ea) - m) / (1 - e * math.cos(ea));
    }

    final xv = a * (math.cos(ea) - e);
    final yv = a * math.sqrt(1 - e * e) * math.sin(ea);

    final argPeri = _rad(peri - node);
    final n = _rad(node);
    final i0 = _rad(inc);

    final xh = xv * math.cos(argPeri) - yv * math.sin(argPeri);
    final yh = xv * math.sin(argPeri) + yv * math.cos(argPeri);

    final x = (xh * math.cos(n) - yh * math.cos(i0) * math.sin(n));
    final y = (xh * math.sin(n) + yh * math.cos(i0) * math.cos(n));
    final z = yh * math.sin(i0);
    return [x, y, z];
  }

  /// 行星地心视黄经。
  static double _planetLongitude(Body body, DateTime utc) {
    final t = centuries(utc);
    final el = _elements[body];
    final rate = _rates[body];
    if (el == null || rate == null) return 0;

    final p = _heliocentric(el, rate, t);
    final e = _heliocentric(_earth, _earthRates, t);

    final gx = p[0] - e[0];
    final gy = p[1] - e[1];
    return _norm360(_deg(math.atan2(gy, gx)));
  }

  /// 平升交点（罗睺），度
  static double meanNode(DateTime utc) {
    final t = centuries(utc);
    return _norm360(
      125.0445479 - 1934.1362891 * t + 0.0020754 * t * t,
    );
  }

  @override
  double tropicalLongitude(Body body, DateTime utc) {
    switch (body) {
      case Body.sun:
        return sunLongitude(utc);
      case Body.moon:
        return moonLongitude(utc);
      case Body.rahu:
        return meanNode(utc);
      case Body.ketu:
        return _norm360(meanNode(utc) + 180.0);
      default:
        return _planetLongitude(body, utc);
    }
  }

  /// 平黄赤交角（IAU 1980）。静态版本，供静态方法内部调用。
  static double meanObliquity(DateTime utc) {
    final t = centuries(utc);
    return 23.439291 - 0.0130042 * t - 1.64e-7 * t * t + 5.04e-7 * t * t * t;
  }

  @override
  double obliquity(DateTime utc) => meanObliquity(utc);

  /// Lahiri 岁差。2000.0 时为 23°51'11"≈23.8531°，每年增约 50.29"。
  @override
  double ayanamsa(DateTime utc) {
    final years = (julianDay(utc) - 2451545.0) / 365.25;
    return 23.8531 + 0.0139722 * years;
  }

  @override
  double siderealLongitude(Body body, DateTime utc) =>
      _norm360(tropicalLongitude(body, utc) - ayanamsa(utc));

  // ---------------------------------------------------------------------
  // 上升 / 天顶
  // ---------------------------------------------------------------------

  /// 格林尼治恒星时（度）
  static double gmst(DateTime utc) {
    final d = julianDay(utc) - 2451545.0;
    return _norm360(280.46061837 + 360.98564736629 * d);
  }

  /// 地方恒星时（度）。东经为正。
  static double lst(DateTime utc, double longitude) =>
      _norm360(gmst(utc) + longitude);

  /// 天顶黄经（MC）
  static double mcLongitude(DateTime utc, double longitude) {
    final ramc = _rad(lst(utc, longitude));
    final eps = _rad(meanObliquity(utc));
    return _norm360(
      _deg(math.atan2(math.sin(ramc), math.cos(ramc) * math.cos(eps))),
    );
  }

  /// 上升点黄经（Asc）。
  ///
  /// 用标准公式后按 MC 校正 180°：两者在星盘上恒差 0–180°，
  /// 不校正会有一半概率把上升点算到对面宫。
  static double ascendant(DateTime utc, double latitude, double longitude) {
    final ramc = _rad(lst(utc, longitude));
    final eps = _rad(meanObliquity(utc));
    final phi = _rad(latitude);

    final y = math.cos(ramc);
    final x = -(math.sin(ramc) * math.cos(eps) + math.tan(phi) * math.sin(eps));
    var asc = _norm360(_deg(math.atan2(y, x)));

    final mc = mcLongitude(utc, longitude);
    final diff = _norm360(asc - mc);
    if (diff > 180.0) asc = _norm360(asc + 180.0);
    return asc;
  }
}
