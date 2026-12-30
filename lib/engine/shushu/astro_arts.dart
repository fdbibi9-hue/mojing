/// 星象类：西洋占星、七政四余。
///
/// 两者都吃 `lib/engine/astro/ephemeris.dart`，差别在黄道与分宫：
/// - 西洋用**回归黄道**（tropical），宫位取上升起点的整宫；
/// - 七政四余用**恒星黄道**（sidereal，减岁差），落**二十八宿**。
///
/// 同一个天象，两套坐标必须分开算。混用会导致"行星落座对、宿度全错"，
/// 而且错得很像对的——所以这里不共用同一个经度变量。
library;

import '../astro/ephemeris.dart';
import 'calendar_arts.dart' show k28Mansions;
import 'models.dart';

// ===========================================================================
// 一、西洋占星
// ===========================================================================

/// 西洋十二星座（回归黄道）
const List<String> kZodiacSigns = [
  '白羊', '金牛', '双子', '巨蟹', '狮子', '处女',
  '天秤', '天蝎', '人马', '摩羯', '水瓶', '双鱼',
];

/// 相位
enum Aspect {
  conjunction('合', 0, 8),
  opposition('冲', 180, 8),
  trine('三分', 120, 6),
  square('四分', 90, 6),
  sextile('六分', 60, 5);

  const Aspect(this.label, this.angle, this.orb);

  final String label;
  final double angle;

  /// 允许误差（度）
  final double orb;
}

/// 一个点（行星或四轴）的落点
class PlanetPlacement {
  const PlanetPlacement({
    required this.body,
    required this.longitude,
    required this.signIndex,
    required this.degreeInSign,
    required this.house,
    this.label,
    this.retrograde = false,
  });

  final Body body;
  final double longitude;
  final int signIndex;
  final double degreeInSign;
  final int house;

  /// 显示名。四轴（上升/天顶）不是行星，用这个覆盖。
  final String? label;
  final bool retrograde;

  String get displayName => label ?? body.label;
  String get signName => kZodiacSigns[signIndex];

  /// 如 "白羊 12°34′"
  String get positionText {
    final d = degreeInSign.floor();
    final m = ((degreeInSign - d) * 60).round();
    return '$signName $d°${m.toString().padLeft(2, '0')}′';
  }

  Map<String, dynamic> toJson() => {
        'body': body.name,
        'name': displayName,
        'longitude': double.parse(longitude.toStringAsFixed(3)),
        'sign': signIndex,
        'signName': signName,
        'house': house,
        'retrograde': retrograde,
      };
}

/// 一组相位
class AspectHit {
  const AspectHit(this.a, this.b, this.aspect, this.orb);

  final Body a;
  final Body b;
  final Aspect aspect;
  final double orb;

  String get text =>
      '${a.label}${aspect.label}${b.label}（误差 ${orb.toStringAsFixed(1)}°）';

  Map<String, dynamic> toJson() => {
        'a': a.name,
        'b': b.name,
        'aspect': aspect.label,
        'orb': double.parse(orb.toStringAsFixed(2)),
      };
}

/// 西洋星盘
class WesternChart {
  const WesternChart({
    required this.placements,
    required this.ascendant,
    required this.mc,
    required this.aspects,
  });

  final List<PlanetPlacement> placements;
  final PlanetPlacement ascendant;
  final PlanetPlacement mc;
  final List<AspectHit> aspects;
}

/// 排西洋盘。
///
/// 宫位用**整宫制**（上升所在星座 = 第 1 宫）。
/// 不用 Placidus：那需要额外的高阶宫位算法，而整宫在移动端足够，
/// 且与吠陀口径统一，便于两套盘对照。
WesternChart buildWestern({
  required DateTime utc,
  required double latitude,
  required double longitude,
  Ephemeris ephemeris = const SimpleEphemeris(),
}) {
  const bodies = [
    Body.sun, Body.moon, Body.mercury, Body.venus, Body.mars,
    Body.jupiter, Body.saturn, Body.rahu, Body.ketu,
  ];

  final ascLon = SimpleEphemeris.ascendant(utc, latitude, longitude);
  final mcLon = SimpleEphemeris.mcLongitude(utc, longitude);
  final ascSign = (ascLon / 30).floor() % 12;

  PlanetPlacement place(Body b, double lon, {String? label}) {
    final sign = (lon / 30).floor() % 12;
    return PlanetPlacement(
      body: b,
      longitude: lon,
      signIndex: sign,
      degreeInSign: lon - sign * 30,
      // 整宫制：上升所在星座为第 1 宫
      house: ((sign - ascSign) % 12) + 1,
      label: label,
      retrograde: b == Body.rahu || b == Body.ketu,
    );
  }

  final placements = <PlanetPlacement>[];
  for (final b in bodies) {
    placements.add(place(b, ephemeris.tropicalLongitude(b, utc)));
  }

  // 相位：只算行星之间，不含四轴（四轴与行星的相位另属合轴，口径不同）
  final hits = <AspectHit>[];
  for (var i = 0; i < placements.length; i++) {
    for (var j = i + 1; j < placements.length; j++) {
      final a = placements[i];
      final b = placements[j];
      var diff = (a.longitude - b.longitude).abs() % 360;
      if (diff > 180) diff = 360 - diff;
      for (final asp in Aspect.values) {
        final orb = (diff - asp.angle).abs();
        if (orb <= asp.orb) {
          hits.add(AspectHit(a.body, b.body, asp, orb));
          break;
        }
      }
    }
  }
  hits.sort((x, y) => x.orb.compareTo(y.orb));

  return WesternChart(
    placements: placements,
    ascendant: place(Body.sun, ascLon, label: '上升'),
    mc: place(Body.sun, mcLon, label: '天顶'),
    aspects: hits,
  );
}

const List<String> _kHouseThemes = [
  '自我形象与气质',
  '财务价值观与资源',
  '沟通学习与短途',
  '家庭根基与安全感',
  '恋爱创意与表达',
  '日常作息与工作',
  '伴侣合作与一对一关系',
  '深层转化与共享资源',
  '远行高等教育与信念',
  '事业成就与社会角色',
  '社群人脉与长期愿景',
  '潜意识休整与隐秘助力',
];

const List<String> _kSignElements = [
  '火', '土', '风', '水', '火', '土', '风', '水', '火', '土', '风', '水',
];
const List<String> _kSignModes = [
  '开创', '固定', '变动', '开创', '固定', '变动', '开创', '固定', '变动', '开创', '固定', '变动',
];

String _aspectMeaning(Aspect a) => switch (a) {
      Aspect.conjunction => '能量融合强化，成为本命最突出的主题之一',
      Aspect.trine => '和谐顺畅，天赋与机会容易自然流动',
      Aspect.sextile => '良性助力，主动行动时更容易把握契机',
      Aspect.square => '张力与挑战，推动你在磨合中快速成长突破',
      Aspect.opposition => '两端拉扯，学会在关系与选择中寻找平衡',
    };

/// 西洋盘 → 通用结果（含太阳/月亮/上升三核心、十二宫主题、四元素与三模式统计、相位释义）
ShushuResult westernResult(WesternChart c, {required String dateLabel}) {
  PlanetPlacement? findBody(Body b) {
    for (final p in c.placements) {
      if (p.body == b) return p;
    }
    return null;
  }

  final sun = findBody(Body.sun);
  final moon = findBody(Body.moon);
  final elCount = <String, int>{'火': 0, '土': 0, '风': 0, '水': 0};
  final modeCount = <String, int>{'开创': 0, '固定': 0, '变动': 0};
  for (final p in c.placements) {
    if (p.body == Body.rahu || p.body == Body.ketu) continue;
    final el = _kSignElements[p.signIndex % 12];
    final md = _kSignModes[p.signIndex % 12];
    elCount[el] = (elCount[el] ?? 0) + 1;
    modeCount[md] = (modeCount[md] ?? 0) + 1;
  }
  final topEl = elCount.entries.reduce((a, b) => a.value >= b.value ? a : b);
  final elBrief = switch (topEl.key) {
    '火' => '火象偏强：行动力与热情充沛，做事直接果断。',
    '土' => '土象偏强：务实稳健，重视现实积累与长期安全感。',
    '风' => '风象偏强：思维活跃、善于沟通，重视观念交流。',
    _ => '水象偏强：共情与直觉敏锐，重情感深度与内在体验。',
  };

  return ShushuResult(
    kind: 'astrology',
    title: '西洋占星',
    headline: '上升 ${c.ascendant.signName} · 太阳 ${sun?.signName ?? '—'} · 月亮 ${moon?.signName ?? '—'}',
    subtitle: '天顶 ${c.mc.positionText} · $dateLabel',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '星盘三核心（新手先看这里）',
        columns: 1,
        rows: [
          ShushuRow(
            '上升星座（第一印象与人生底色）',
            '${c.ascendant.positionText} · 第1宫',
            accent: true,
          ),
          if (sun != null)
            ShushuRow(
              '太阳星座（核心自我与人生主线）',
              '${sun.positionText} · 第${sun.house}宫（${_kHouseThemes[(sun.house - 1).clamp(0, 11)]}）',
            ),
          if (moon != null)
            ShushuRow(
              '月亮星座（情绪需求与内在感受）',
              '${moon.positionText} · 第${moon.house}宫（${_kHouseThemes[(moon.house - 1).clamp(0, 11)]}）',
            ),
        ],
      ),
      ShushuSection(
        title: '四元素与三模式能量',
        columns: 1,
        rows: [
          ShushuRow(
            '四元素',
            '火 ${elCount['火']} · 土 ${elCount['土']} · 风 ${elCount['风']} · 水 ${elCount['水']}',
          ),
          ShushuRow(
            '三模式',
            '开创 ${modeCount['开创']} · 固定 ${modeCount['固定']} · 变动 ${modeCount['变动']}',
          ),
          ShushuRow('能量倾向', elBrief),
        ],
      ),
      ShushuSection(
        title: '行星落座与宫位主题',
        columns: 1,
        rows: [
          ShushuRow(
            c.ascendant.displayName,
            '${c.ascendant.positionText} · 第1宫（自我形象与气质）',
            accent: true,
          ),
          ShushuRow(c.mc.displayName, '${c.mc.positionText} · 第10宫（事业成就与社会角色）'),
          for (final p in c.placements)
            ShushuRow(
              p.displayName,
              '${p.positionText} · 第${p.house}宫（${_kHouseThemes[(p.house - 1).clamp(0, 11)]}）'
                  '${p.retrograde ? ' · 逆行' : ''}',
            ),
        ],
      ),
      ShushuSection(
        title: '主要相位与释义',
        columns: 1,
        rows: c.aspects.isEmpty
            ? [const ShushuRow('相位', '当前容许度内无主要行星相位')]
            : [
                for (final a in c.aspects.take(12))
                  ShushuRow(
                    '${a.a.label}${a.aspect.label}${a.b.label}（误差 ${a.orb.toStringAsFixed(1)}°）',
                    _aspectMeaning(a.aspect),
                  ),
              ],
        note: '容许度：合/冲 8°、三分/四分 6°、六分 5°。',
      ),
    ],
    disclaimer: '回归黄道 + 整宫制，已补齐三核心、四元素分布、十二宫位主题与相位释义。',
    aiContext: {
      'date': dateLabel,
      'asc': c.ascendant.positionText,
      'mc': c.mc.positionText,
      'elements': elCount,
      'modes': modeCount,
      'planets': c.placements.map((p) => p.toJson()).toList(),
      'aspects': c.aspects.take(12).map((a) => a.toJson()).toList(),
    },
  );
}

// ===========================================================================
// 二、七政四余
// ===========================================================================

/// 四余
enum SiYu {
  luoHou('罗睺', '火之余'),
  jiDu('计都', '土之余'),
  ziQi('紫炁', '木之余'),
  yueBei('月孛', '水之余');

  const SiYu(this.label, this.origin);
  final String label;
  final String origin;
}

/// 七政四余落点
class QiZhengPoint {
  const QiZhengPoint({
    required this.name,
    required this.siderealLongitude,
    required this.mansionIndex,
    required this.degreeInMansion,
    required this.note,
    this.approximate = false,
  });

  final String name;
  final double siderealLongitude;

  /// 二十八宿索引
  final int mansionIndex;

  /// 宿内度数
  final double degreeInMansion;

  /// 备注（如"近似"、"逆行"）
  final String note;

  /// 是否为近似算法（紫炁/月孛）
  final bool approximate;

  String get mansionName => k28Mansions[mansionIndex];

  String get positionText {
    final d = degreeInMansion.floor();
    return '$mansionName ${d.toString().padLeft(2, '0')}°';
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'longitude': double.parse(siderealLongitude.toStringAsFixed(3)),
        'mansion': mansionIndex,
        'mansionName': mansionName,
        'degree': double.parse(degreeInMansion.toStringAsFixed(2)),
        'approximate': approximate,
      };
}

/// 七政四余盘
class QiZhengChart {
  const QiZhengChart({
    required this.points,
    required this.ayanamsa,
    required this.mansionSystem,
  });

  final List<QiZhengPoint> points;
  final double ayanamsa;

  /// 宿度制：古度（每宿不等）或等度（每宿 360/28）
  final String mansionSystem;
}

/// 平远地点（月孛）。
///
/// 月球轨道远地点的平黄经，周期约 8.85 年：
/// `83.3532465 + 4069.0137287 × T`（T 为儒略世纪）。
/// 这是"平"位置，真位置还要加摄动——七政四余传统用均轮推，
/// 两者会有几度差，故标 `approximate`。
double meanApogee(DateTime utc) {
  final t = SimpleEphemeris.centuries(utc);
  final v = 83.3532465 + 4069.0137287 * t;
  var r = v % 360.0;
  if (r < 0) r += 360.0;
  return r;
}

/// 紫炁：木之余，传统以 28 年一周天推。
///
/// **本实现是近似**：以 2000-01-01 起、按 28 年周期的平均运动外推，
/// 起点为通行表中的参考值。传统推紫炁用本轮均轮，结果会与本实现差数度，
/// 因此结果里明确标 `approximate: true`，界面必须显示"近似"二字。
double ziQiLongitude(DateTime utc) {
  final days = SimpleEphemeris.julianDay(utc) - 2451545.0;
  const periodDays = 28.0 * 365.2422;
  // 2000.0 时紫炁约在翼宿末（黄经约 165°），按逆行推
  final lon = 165.0 - 360.0 * (days / periodDays);
  var r = lon % 360.0;
  if (r < 0) r += 360.0;
  return r;
}

/// 排七政四余。
///
/// 等度宿制：每宿 360/28 ≈ 12.857°。古度宿制各宿宽窄不一（井宿 33°、觜宿 2°），
/// 那套数据在 `k28Mansions` 里没有宽度，所以这里只能给等度，
/// 并在结果里声明——不能默认用户知道。
QiZhengChart buildQiZheng({
  required DateTime utc,
  Ephemeris ephemeris = const SimpleEphemeris(),
}) {
  final ayan = ephemeris.ayanamsa(utc);
  const mansionSize = 360.0 / 28.0;

  QiZhengPoint make(String name, double sidereal, {String note = '', bool approx = false}) {
    final idx = (sidereal / mansionSize).floor() % 28;
    return QiZhengPoint(
      name: name,
      siderealLongitude: sidereal,
      mansionIndex: idx,
      degreeInMansion: sidereal - idx * mansionSize,
      note: note,
      approximate: approx,
    );
  }

  final points = <QiZhengPoint>[
    make('日', ephemeris.siderealLongitude(Body.sun, utc)),
    make('月', ephemeris.siderealLongitude(Body.moon, utc)),
    make('水', ephemeris.siderealLongitude(Body.mercury, utc)),
    make('金', ephemeris.siderealLongitude(Body.venus, utc)),
    make('火', ephemeris.siderealLongitude(Body.mars, utc)),
    make('木', ephemeris.siderealLongitude(Body.jupiter, utc)),
    make('土', ephemeris.siderealLongitude(Body.saturn, utc)),
    make('罗睺', ephemeris.siderealLongitude(Body.rahu, utc), note: '火之余·逆行'),
    make('计都', ephemeris.siderealLongitude(Body.ketu, utc), note: '土之余·逆行'),
    make('月孛', _norm(meanApogee(utc) - ayan), note: '水之余·近似', approx: true),
    make('紫炁', _norm(ziQiLongitude(utc) - ayan), note: '木之余·近似', approx: true),
  ];

  return QiZhengChart(
    points: points,
    ayanamsa: ayan,
    mansionSystem: '等度（每宿 ${mansionSize.toStringAsFixed(3)}°）',
  );
}

double _norm(double d) {
  var r = d % 360.0;
  if (r < 0) r += 360.0;
  return r;
}

/// 七政四余 → 通用结果
ShushuResult qiZhengResult(QiZhengChart c, {required String dateLabel}) {
  final approxCount = c.points.where((p) => p.approximate).length;

  return ShushuResult(
    kind: 'qizheng',
    title: '七政四余',
    headline: '${c.points.first.positionText} 日躔',
    subtitle: '岁差 ${c.ayanamsa.toStringAsFixed(3)}° · ${c.mansionSystem}',
    sections: [
      ShushuSection(
        title: '十一曜落宿',
        columns: 1,
        rows: [
          for (final p in c.points)
            ShushuRow(
              p.name,
              '${p.positionText}'
                  '${p.note.isEmpty ? '' : ' · ${p.note}'}',
              accent: !p.approximate,
            ),
        ],
      ),
    ],
    disclaimer: '恒星黄道（减 Lahiri 岁差）落宿。'
        '宿度用等度制；古度制各宿宽窄不一，需另附宽度表。'
        '${approxCount > 0 ? '四余中 $approxCount 颗为近似推算（月孛平远地点、紫炁平均运动），已逐条标注。' : ''}',
    aiContext: {
      'date': dateLabel,
      'ayanamsa': c.ayanamsa,
      'points': c.points.map((p) => p.toJson()).toList(),
    },
  );
}
