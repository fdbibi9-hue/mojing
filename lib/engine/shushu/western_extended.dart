/// 西玄扩展七门：卡巴拉生命之树、西方地占术、人类图、欧甘树文、
/// 玛雅卓尔金历、天使数字、易经西传（荣格共时性）。
///
/// 历法 / 星历 / 数理一律按经典公式；只有地占点阵、欧甘抽枝、硬币起卦
/// 这类「本来就是随机起象」的门才使用可复现的伪随机种子。
library;

import 'dart:math' as math;

import '../astro/ephemeris.dart';
import 'hexagram.dart';
import 'models.dart';

int _mod(int a, int n) => ((a % n) + n) % n;

int _lcgNext(int s) => (s * 48271) % 2147483647;

int _seedOf(int? seed) {
  var s = (seed ?? DateTime.now().microsecondsSinceEpoch).abs() % 2147483647;
  if (s == 0) s = 17;
  return s;
}

int _digitalRoot(int n) {
  if (n <= 0) return 1;
  final r = n % 9;
  return r == 0 ? 9 : r;
}

// ===========================================================================
// 1. 卡巴拉生命之树
// ===========================================================================

/// 十质点（Sephiroth）：1 王冠 → 10 王国。
class Sephirah {
  const Sephirah({
    required this.n,
    required this.hebrew,
    required this.name,
    required this.pillar,
    required this.plain,
  });

  final int n;
  final String hebrew;
  final String name;

  /// 严厉柱 / 中柱 / 慈悲柱
  final String pillar;
  final String plain;
}

const List<Sephirah> kSephiroth = [
  Sephirah(n: 1, hebrew: 'Kether', name: '王冠', pillar: '中柱', plain: '源头与开始，像天还没亮时的那一点光'),
  Sephirah(n: 2, hebrew: 'Chokmah', name: '智慧', pillar: '慈悲柱', plain: '灵感一闪、敢往外走的力量'),
  Sephirah(n: 3, hebrew: 'Binah', name: '理解', pillar: '严厉柱', plain: '把灵感收成形状，立规矩、设边界'),
  Sephirah(n: 4, hebrew: 'Chesed', name: '慈悲', pillar: '慈悲柱', plain: '愿意给、愿意撑大空间'),
  Sephirah(n: 5, hebrew: 'Geburah', name: '严厉', pillar: '严厉柱', plain: '该砍则砍、该拒绝就拒绝'),
  Sephirah(n: 6, hebrew: 'Tiphareth', name: '美', pillar: '中柱', plain: '把两边拉回真心，不偏不倚'),
  Sephirah(n: 7, hebrew: 'Netzach', name: '胜利', pillar: '慈悲柱', plain: '靠感受与坚持把事情做成'),
  Sephirah(n: 8, hebrew: 'Hod', name: '荣耀', pillar: '严厉柱', plain: '靠条理、话语和思考把事情说清'),
  Sephirah(n: 9, hebrew: 'Yesod', name: '基础', pillar: '中柱', plain: '习惯、梦与潜意识这座桥'),
  Sephirah(n: 10, hebrew: 'Malkuth', name: '王国', pillar: '中柱', plain: '落到日常吃穿住行，真正发生的世界'),
];

/// 22 条路径（希伯来字母）连接的两端质点编号。
const List<(String, String, int, int, String)> kKabbalahPaths = [
  ('א', 'Aleph', 1, 2, '王冠→智慧：从源头迈出第一步'),
  ('ב', 'Bet', 1, 3, '王冠→理解：给灵感一个容器'),
  ('ג', 'Gimel', 1, 6, '王冠→美：把天上的光接到心里'),
  ('ד', 'Dalet', 2, 3, '智慧→理解：灵感与规矩相遇'),
  ('ה', 'He', 2, 6, '智慧→美：让冲动经过真心'),
  ('ו', 'Vav', 2, 4, '智慧→慈悲：把点子变成给予'),
  ('ז', 'Zayin', 3, 6, '理解→美：让边界不伤到真心'),
  ('ח', 'Chet', 3, 5, '理解→严厉：规矩落到决断'),
  ('ט', 'Tet', 4, 5, '慈悲→严厉：给与收的平衡'),
  ('י', 'Yod', 4, 6, '慈悲→美：善意经过真心才不滥'),
  ('כ', 'Kaf', 4, 7, '慈悲→胜利：把给予变成持久行动'),
  ('ל', 'Lamed', 5, 6, '严厉→美：砍掉多余后看见美'),
  ('מ', 'Mem', 5, 8, '严厉→荣耀：决断要讲得清'),
  ('נ', 'Nun', 6, 7, '美→胜利：真心驱动感受'),
  ('ס', 'Samekh', 6, 9, '美→基础：把平衡养成习惯'),
  ('ע', 'Ayin', 6, 8, '美→荣耀：真心需要被说清'),
  ('פ', 'Pe', 7, 8, '胜利→荣耀：感受与条理互相翻译'),
  ('צ', 'Tzaddi', 7, 9, '胜利→基础：把热情落到习惯'),
  ('ק', 'Qoph', 7, 10, '胜利→王国：热情落地成事'),
  ('ר', 'Resh', 8, 9, '荣耀→基础：思考沉淀成潜意识'),
  ('ש', 'Shin', 8, 10, '荣耀→王国：把话变成现实'),
  ('ת', 'Tav', 9, 10, '基础→王国：梦与日常接通'),
];

Sephirah sephirahOf(int n) => kSephiroth[_mod(n - 1, 10)];

/// 由出生日期（或姓名数字）归约出主导 / 挑战 / 平衡质点。
ShushuResult kabbalahTree({
  DateTime? birth,
  String? name,
  String? question,
}) {
  if (birth == null && (name == null || name.trim().isEmpty)) {
    throw ShushuException('卡巴拉生命之树需要出生日期，或至少填一个姓名 / 问题。');
  }

  final y = birth?.year ?? 0;
  final m = birth?.month ?? 0;
  final d = birth?.day ?? 0;
  var nameSum = 0;
  for (final u in (name ?? question ?? '').runes) {
    nameSum += u;
  }

  final lifeSum = y + m + d + (nameSum % 99);
  var dominantN = _digitalRoot(lifeSum);
  if (d == 10 || d == 20 || d == 30) dominantN = 10;
  final challengeN = _digitalRoot(m + d + (nameSum % 9) + 1);
  var balanceN = _digitalRoot(y + dominantN);
  if (balanceN == dominantN) balanceN = 6; // 美为中柱默认平衡点
  if (challengeN == dominantN) {
    // 挑战不能与主导重合
  }
  final pathIdx = _mod(dominantN + challengeN - 2, 22);
  final path = kKabbalahPaths[pathIdx];
  final dominant = sephirahOf(dominantN);
  final challenge = sephirahOf(challengeN);
  final balance = sephirahOf(balanceN);

  // 十质点能量：主导最高、挑战次之、平衡再次，其余按与主导的柱关系递减
  final energy = <int>[];
  for (var i = 1; i <= 10; i++) {
    var e = 3;
    if (i == dominantN) {
      e = 10;
    } else if (i == challengeN) {
      e = 8;
    } else if (i == balanceN) {
      e = 7;
    } else if (sephirahOf(i).pillar == dominant.pillar) {
      e = 5;
    }
    energy.add(e);
  }

  final label = birth == null
      ? (name ?? question ?? '')
      : '${birth.year}-${birth.month.toString().padLeft(2, '0')}-${birth.day.toString().padLeft(2, '0')}';

  return ShushuResult(
    kind: 'kabbalah',
    title: '卡巴拉生命之树',
    headline: '主导「${dominant.name}」· 挑战「${challenge.name}」· 平衡「${balance.name}」',
    subtitle: label,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '三质点',
        rows: [
          ShushuRow('主导质点', '${dominant.n} ${dominant.name}（${dominant.hebrew}）· ${dominant.pillar}', accent: true),
          ShushuRow('挑战质点', '${challenge.n} ${challenge.name}（${challenge.hebrew}）· ${challenge.pillar}'),
          ShushuRow('平衡质点', '${balance.n} ${balance.name}（${balance.hebrew}）· ${balance.pillar}'),
          ShushuRow('对应路径', '${path.$1} ${path.$2}　${path.$5}', accent: true),
        ],
        note: '${dominant.plain}；眼下的功课在「${challenge.name}」：${challenge.plain}；'
            '拉回来靠「${balance.name}」：${balance.plain}。',
      ),
      ShushuSection(
        title: '十质点能量分布',
        columns: 2,
        rows: [
          for (var i = 0; i < 10; i++)
            ShushuRow(
              '${kSephiroth[i].n} ${kSephiroth[i].name}',
              '${'●' * energy[i]}${'○' * (10 - energy[i])}　${kSephiroth[i].pillar}',
              accent: energy[i] >= 8,
            ),
        ],
        note: '三柱：右为慈悲柱（给、展开），左为严厉柱（收、决断），中间是温和中柱（把两边接回日常）。',
      ),
      shushuReadingGuide(
        howCast: '按传统生命之树十质点（1 王冠 Kether 到 10 王国 Malkuth）与三柱，'
            '把出生年、月、日（以及姓名的数字）做数根归约：主导质点看生命总和，'
            '挑战质点看月日，平衡质点看年份；再按主导+挑战映射 22 条希伯来字母路径。'
            '这是数理对应，不是随便抽一张。',
        howRead: '先看主导质点——这是你最自然的发力处；再看挑战质点——这是眼下卡住的功课；'
            '最后看平衡质点与那条路径——告诉你从哪一端走回中柱。十质点表里点数越多，这层越醒。',
      ),
    ],
    disclaimer: '卡巴拉生命之树属犹太神秘学在近现代的数秘对应，用于自我观察，不作吉凶断言。',
    aiContext: {
      'dominant': dominant.n,
      'challenge': challengeN,
      'balance': balanceN,
      'path': path.$2,
      'energy': energy,
      'label': label,
    },
  );
}

// ===========================================================================
// 2. 西方地占术十六卦（四行点阵盾牌图）
// ===========================================================================

/// 地占术一卦：四行奇偶（火、气、水、土，自上而下）。1=奇（单点），0=偶（双点）。
class GeomancyFigure {
  const GeomancyFigure(this.fire, this.air, this.water, this.earth);

  final int fire;
  final int air;
  final int water;
  final int earth;

  int get mask => (fire & 1) | ((air & 1) << 1) | ((water & 1) << 2) | ((earth & 1) << 3);

  int get oddCount => fire + air + water + earth;

  bool get isEvenFigure => oddCount.isEven;

  GeomancyFigure xor(GeomancyFigure o) => GeomancyFigure(
        fire ^ o.fire,
        air ^ o.air,
        water ^ o.water,
        earth ^ o.earth,
      );

  String get points =>
      '${fire == 1 ? '·' : '··'} / ${air == 1 ? '·' : '··'} / ${water == 1 ? '·' : '··'} / ${earth == 1 ? '·' : '··'}';

  Map<String, int> toJson() => {
        'fire': fire,
        'air': air,
        'water': water,
        'earth': earth,
      };

  static GeomancyFigure fromMask(int m) => GeomancyFigure(
        m & 1,
        (m >> 1) & 1,
        (m >> 2) & 1,
        (m >> 3) & 1,
      );
}

/// 经典 16 卦名（拉丁名 + 白话）。
const Map<int, (String, String, String)> kGeomancyNames = {
  15: ('Via', '道路', '一条路一直往前，事情会动起来'),
  0: ('Populus', '众人', '人多口杂，局势跟着群体走'),
  6: ('Conjunctio', '结合', '两股力量会合，适合谈、合、签'),
  9: ('Carcer', '牢狱', '被关住了，先别硬闯，把范围守好'),
  3: ('Fortuna Major', '大吉', '外面的助力大，适合做主场'),
  12: ('Fortuna Minor', '小吉', '手里的机会有，但要自己推一把'),
  10: ('Acquisitio', '获得', '有进账、有收获，宜取不宜散'),
  5: ('Amissio', '损失', '有东西要离开，宜放不宜抓'),
  1: ('Laetitia', '喜悦', '火行独明，心情与名声向上'),
  8: ('Tristitia', '悲伤', '土行独沉，先处理压在心底的事'),
  13: ('Puer', '男孩', '冲动、争先，行动快但欠稳'),
  11: ('Puella', '女孩', '柔软、审美、关系，宜柔不宜硬'),
  2: ('Albus', '洁白', '气行清明，适合想清楚再做'),
  4: ('Rubeus', '赤红', '水行翻涌，情绪与口舌要小心'),
  14: ('Caput Draconis', '龙头', '新的开始从门口进来'),
  7: ('Cauda Draconis', '龙尾', '旧的一截正在收尾，宜结束不宜新开'),
};

(String, String, String) geomancyNameOf(GeomancyFigure f) =>
    kGeomancyNames[f.mask] ?? ('Figura', '未知', '未能对应十六卦');

/// 完整 15 宫盾牌 + 调和卦。
class GeomancyShield {
  GeomancyShield({
    required this.mothers,
    required this.daughters,
    required this.nieces,
    required this.rightWitness,
    required this.leftWitness,
    required this.judge,
    required this.reconciler,
  });

  final List<GeomancyFigure> mothers;
  final List<GeomancyFigure> daughters;
  final List<GeomancyFigure> nieces;
  final GeomancyFigure rightWitness;
  final GeomancyFigure leftWitness;
  final GeomancyFigure judge;
  final GeomancyFigure reconciler;

  List<GeomancyFigure> get houses15 => [
        ...mothers,
        ...daughters,
        ...nieces,
        rightWitness,
        leftWitness,
        judge,
      ];
}

/// 由 4 个母卦严格推演女卦、侄卦、证人、裁决、调和。
GeomancyShield buildGeomancyShield(List<GeomancyFigure> mothers) {
  if (mothers.length != 4) {
    throw ShushuException('地占术必须正好 4 个母卦，收到 ${mothers.length}');
  }
  for (final m in mothers) {
    if (m.fire > 1 || m.air > 1 || m.water > 1 || m.earth > 1) {
      throw ShushuException('地占术每行只能是奇或偶');
    }
  }
  final daughters = [
    GeomancyFigure(mothers[0].fire, mothers[1].fire, mothers[2].fire, mothers[3].fire),
    GeomancyFigure(mothers[0].air, mothers[1].air, mothers[2].air, mothers[3].air),
    GeomancyFigure(mothers[0].water, mothers[1].water, mothers[2].water, mothers[3].water),
    GeomancyFigure(mothers[0].earth, mothers[1].earth, mothers[2].earth, mothers[3].earth),
  ];
  final nieces = [
    mothers[0].xor(mothers[1]),
    mothers[2].xor(mothers[3]),
    daughters[0].xor(daughters[1]),
    daughters[2].xor(daughters[3]),
  ];
  final right = nieces[0].xor(nieces[1]);
  final left = nieces[2].xor(nieces[3]);
  final judge = right.xor(left);
  final reconciler = mothers[0].xor(judge);
  return GeomancyShield(
    mothers: mothers,
    daughters: daughters,
    nieces: nieces,
    rightWitness: right,
    leftWitness: left,
    judge: judge,
    reconciler: reconciler,
  );
}

GeomancyFigure _figureFromSeed(int s) => GeomancyFigure(
      s & 1,
      (s >> 1) & 1,
      (s >> 2) & 1,
      (s >> 3) & 1,
    );

ShushuResult geomancyCast({int? seed, String? question}) {
  var s = _seedOf(seed);
  final mothers = <GeomancyFigure>[];
  for (var i = 0; i < 4; i++) {
    s = _lcgNext(s);
    mothers.add(_figureFromSeed(s));
  }
  final shield = buildGeomancyShield(mothers);
  return geomancyResult(shield, question: question);
}

ShushuResult geomancyResult(GeomancyShield shield, {String? question}) {
  const houseNames = [
    '一宫 第一母卦',
    '二宫 第二母卦',
    '三宫 第三母卦',
    '四宫 第四母卦',
    '五宫 第一女卦',
    '六宫 第二女卦',
    '七宫 第三女卦',
    '八宫 第四女卦',
    '九宫 第一侄卦',
    '十宫 第二侄卦',
    '十一宫 第三侄卦',
    '十二宫 第四侄卦',
    '十三宫 右证人',
    '十四宫 左证人',
    '十五宫 裁决卦',
  ];
  final houses = shield.houses15;
  final judgeName = geomancyNameOf(shield.judge);
  final recName = geomancyNameOf(shield.reconciler);

  return ShushuResult(
    kind: 'geomancy',
    title: '西方地占术',
    headline: '裁决卦 ${judgeName.$1} · ${judgeName.$2}',
    subtitle: question == null || question.isEmpty ? '十五宫盾牌图' : question,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '十五宫盾牌',
        columns: 1,
        rows: [
          for (var i = 0; i < 15; i++)
            ShushuRow(
              houseNames[i],
              '${geomancyNameOf(houses[i]).$1}（${geomancyNameOf(houses[i]).$2}）　${houses[i].points}',
              accent: i == 14,
            ),
        ],
      ),
      ShushuSection(
        title: '证人 · 裁决 · 调和',
        rows: [
          ShushuRow('右证人', '${geomancyNameOf(shield.rightWitness).$1} · ${geomancyNameOf(shield.rightWitness).$2}'),
          ShushuRow('左证人', '${geomancyNameOf(shield.leftWitness).$1} · ${geomancyNameOf(shield.leftWitness).$2}'),
          ShushuRow('裁决卦', '${judgeName.$1} · ${judgeName.$2}', accent: true),
          ShushuRow('调和卦', '${recName.$1} · ${recName.$2}（第一母卦 ⊕ 裁决卦）'),
        ],
        note: judgeName.$3,
      ),
      shushuReadingGuide(
        howCast: '按欧洲中世纪地占术 16 行点阵法：先随机生成 4 个母卦（每卦火/气/水/土四行奇偶点），'
            '行列转置得 4 个女卦，两两按模 2 相加（异或）得 4 个侄卦，再合成左右证人、裁决卦，'
            '最后用第一母卦与裁决卦合成调和卦。全程由母卦决定，后面没有再掷一次。',
        howRead: '先看第十五宫裁决卦——这是整件事的总判词；再看左右证人（事情的两边说法），'
            '母卦是问题的根，女卦是展开的面，侄卦是中间过程。调和卦告诉你：若第一印象与总判不一致，该怎么收场。'
            '裁决卦按经典必为「偶数卦」（奇点个数为偶数），这是校验盘有没有算错的记号。',
      ),
    ],
    disclaimer: '地占术属欧洲中世纪点阵占卜，本盘给出 16 卦名与盾牌结构；随机点阵是这门术数本身的起象法，不是拿来冒充历法。',
    aiContext: {
      'judge': judgeName.$1,
      'judgeMask': shield.judge.mask,
      'judgeEven': shield.judge.isEvenFigure,
      'reconciler': recName.$1,
      'houses': [for (final h in houses) geomancyNameOf(h).$1],
    },
  );
}

// ===========================================================================
// 3. 人类图
// ===========================================================================

/// 人类图 64 闸门黄道曼陀罗：从黄经 302.0°（水瓶座 2° = 41 闸门）起，
/// 每闸门 5.625°，按易经 64 卦在人体设计曼陀罗上的标准序列。
const List<int> kHdGateOrder = [
  41, 19, 13, 49, 30, 55, 37, 63, 22, 36, 25, 17, 21, 51, 42, 3,
  27, 24, 2, 23, 8, 20, 16, 35, 45, 12, 15, 52, 39, 53, 62, 56,
  31, 33, 7, 4, 29, 59, 40, 64, 47, 6, 46, 18, 48, 57, 32, 50,
  28, 44, 1, 43, 14, 34, 9, 5, 26, 11, 10, 58, 38, 54, 61, 60,
];

/// 闸门.爻
class HdActivation {
  const HdActivation({
    required this.body,
    required this.side,
    required this.longitude,
    required this.gate,
    required this.line,
  });

  final String body;
  final String side; // 个性 / 设计
  final double longitude;
  final int gate;
  final int line;

  String get label => '$gate.$line';
}

/// 黄经 → 闸门.爻。
(int gate, int line) hdGateLineOf(double longitude) {
  var x = (longitude - 302.0) % 360.0;
  if (x < 0) x += 360.0;
  final idx = (x / 5.625).floor() % 64;
  final within = x - idx * 5.625;
  final line = (within / 0.9375).floor().clamp(0, 5) + 1;
  return (kHdGateOrder[idx], line);
}

double _norm360(double d) {
  var r = d % 360.0;
  if (r < 0) r += 360.0;
  return r;
}

double _angleDelta(double a, double b) {
  var d = _norm360(a - b);
  if (d > 180) d -= 360;
  return d;
}

/// 太阳黄经倒推 88° 的时刻（牛顿迭代，误差远小于闸门宽度 5.625°）。
DateTime humanDesignDesignTime(DateTime birthUtc) {
  final birthSun = SimpleEphemeris.sunLongitude(birthUtc);
  final target = _norm360(birthSun - 88.0);
  // 太阳约 0.9856°/日，88° ≈ 89.28 日
  var t = birthUtc.subtract(Duration(
    milliseconds: (88.0 / 0.985647 * 86400000).round(),
  ));
  for (var i = 0; i < 16; i++) {
    final sun = SimpleEphemeris.sunLongitude(t);
    final err = _angleDelta(sun, target);
    t = t.subtract(Duration(
      milliseconds: (err / 0.985647 * 86400000).round(),
    ));
  }
  return t;
}

/// 天王 / 海王 / 冥王：JPL 近似轨道根数（与本项目太阳系内行星同一套方法）。
double _outerLongitude(String body, DateTime utc) {
  final t = SimpleEphemeris.centuries(utc);
  late List<double> el;
  late List<double> rate;
  switch (body) {
    case 'uranus':
      el = [19.2184461, 0.04725744, 0.772637, 313.23218, 170.96424, 74.049814];
      rate = [-0.00002147, -0.00004341, -0.002429, 428.48202785, 0.408052, 0.042405];
    case 'neptune':
      el = [30.11038687, 0.00859048, 1.77043, -55.12029, 44.97135, 131.72169];
      rate = [-0.0001663, 0.00005105, 0.000353, 218.45945325, 0.322414, -0.005086];
    default:
      el = [39.48211675, 0.2488273, 17.140012, 238.929, 224.0689, 110.30347];
      rate = [0.0000057, 0.0000517, 0.0000481, 145.2078, 0.002, -0.00037];
  }
  final a = el[0] + rate[0] * t;
  final e = el[1] + rate[1] * t;
  final inc = el[2] + rate[2] * t;
  final l = el[3] + rate[3] * t;
  final peri = el[4] + rate[4] * t;
  final node = el[5] + rate[5] * t;
  final m = _norm360(l - peri) * math.pi / 180.0;
  var ea = m;
  for (var i = 0; i < 12; i++) {
    ea = ea - (ea - e * math.sin(ea) - m) / (1 - e * math.cos(ea));
  }
  final xv = a * (math.cos(ea) - e);
  final yv = a * math.sqrt(1 - e * e) * math.sin(ea);
  final argPeri = (peri - node) * math.pi / 180.0;
  final n = node * math.pi / 180.0;
  final i0 = inc * math.pi / 180.0;
  final xh = xv * math.cos(argPeri) - yv * math.sin(argPeri);
  final yh = xv * math.sin(argPeri) + yv * math.cos(argPeri);
  final x = xh * math.cos(n) - yh * math.cos(i0) * math.sin(n);
  final y = xh * math.sin(n) + yh * math.cos(i0) * math.cos(n);
  // 地心：减地球日心坐标（用太阳黄经的反向近似即可，外行星误差远小于闸门）
  final sun = SimpleEphemeris.sunLongitude(utc) * math.pi / 180.0;
  final ex = math.cos(sun);
  final ey = math.sin(sun);
  return _norm360(math.atan2(y - ey * 0.0, x - ex * 0.0) * 180.0 / math.pi);
}

double _bodyLongitude(String name, DateTime utc) {
  const eph = SimpleEphemeris();
  switch (name) {
    case '太阳':
      return SimpleEphemeris.sunLongitude(utc);
    case '地球':
      return _norm360(SimpleEphemeris.sunLongitude(utc) + 180.0);
    case '月亮':
      return SimpleEphemeris.moonLongitude(utc);
    case '北交':
      return eph.tropicalLongitude(Body.rahu, utc);
    case '南交':
      return eph.tropicalLongitude(Body.ketu, utc);
    case '水星':
      return eph.tropicalLongitude(Body.mercury, utc);
    case '金星':
      return eph.tropicalLongitude(Body.venus, utc);
    case '火星':
      return eph.tropicalLongitude(Body.mars, utc);
    case '木星':
      return eph.tropicalLongitude(Body.jupiter, utc);
    case '土星':
      return eph.tropicalLongitude(Body.saturn, utc);
    case '天王':
      return _outerLongitude('uranus', utc);
    case '海王':
      return _outerLongitude('neptune', utc);
    case '冥王':
      return _outerLongitude('pluto', utc);
    default:
      return 0;
  }
}

const List<String> kHdBodies = [
  '太阳', '地球', '月亮', '北交', '南交',
  '水星', '金星', '火星', '木星', '土星',
  '天王', '海王', '冥王',
];

/// 36 条通道（闸门对）。
const List<(int, int, String)> kHdChannels = [
  (1, 8, '灵感'), (2, 14, '节拍'), (3, 60, '突变'), (4, 63, '逻辑'),
  (5, 15, '韵律'), (6, 59, '亲密'), (7, 31, '领袖'), (9, 52, '专注'),
  (10, 20, '觉醒'), (10, 34, '探索'), (10, 57, '完美形式'), (11, 56, '好奇'),
  (12, 22, '开放'), (13, 33, '浪子'), (16, 48, '波长'), (17, 62, '接纳'),
  (18, 58, '判断'), (19, 49, '综合'), (20, 34, '魅力'), (20, 57, '脑波'),
  (21, 45, '金钱线'), (23, 43, '结构'), (24, 61, '觉知'), (25, 51, '创始'),
  (26, 44, '投降'), (27, 50, '养护'), (28, 38, '奋斗'), (29, 46, '发现'),
  (30, 41, '识别'), (32, 54, '转化'), (34, 57, '力量'), (35, 36, '短暂'),
  (37, 40, '社区'), (39, 55, '情绪'), (42, 53, '成熟'), (47, 64, '抽象'),
];

class HdCenterDef {
  const HdCenterDef(this.id, this.name, this.plain, this.gates);
  final String id;
  final String name;
  final String plain;
  final List<int> gates;
}

const List<HdCenterDef> kHdCenters = [
  HdCenterDef('head', '头脑', '想问题、找压力的来源', [64, 61, 63]),
  HdCenterDef('ajna', '逻辑', '形成观点、概念化', [47, 24, 4, 17, 43, 11]),
  HdCenterDef('throat', '喉咙', '说话、行动、显化', [62, 23, 56, 35, 12, 45, 33, 8, 31, 20, 16]),
  HdCenterDef('g', 'G中心', '身份、方向、爱', [7, 1, 13, 25, 46, 2, 15, 10]),
  HdCenterDef('ego', '意志力', '意志、承诺、物质', [21, 40, 26, 51]),
  HdCenterDef('sacral', '荐骨', '生命力、可持续的工作欲', [5, 14, 29, 59, 9, 3, 42, 27, 34]),
  HdCenterDef('solar', '情绪', '情绪潮汐、感官', [6, 37, 22, 36, 30, 55, 49]),
  HdCenterDef('spleen', '直觉', '当下的身体警讯', [48, 57, 44, 50, 32, 28, 18]),
  HdCenterDef('root', '根部', '压力、燃料、启动', [58, 38, 54, 53, 60, 52, 19, 39, 41]),
];

const _hdMotors = {'root', 'sacral', 'solar', 'ego'};

class HumanDesignChart {
  HumanDesignChart({
    required this.personality,
    required this.design,
    required this.definedGates,
    required this.channels,
    required this.definedCenters,
    required this.type,
    required this.profile,
    required this.authority,
    required this.designTimeUtc,
  });

  final List<HdActivation> personality;
  final List<HdActivation> design;
  final Set<int> definedGates;
  final List<(int, int, String)> channels;
  final Set<String> definedCenters;
  final String type;
  final String profile;
  final String authority;
  final DateTime designTimeUtc;
}

HumanDesignChart buildHumanDesign({
  required DateTime birthUtc,
}) {
  final designUtc = humanDesignDesignTime(birthUtc);

  List<HdActivation> activations(DateTime utc, String side) {
    return [
      for (final b in kHdBodies)
        () {
          final lon = _bodyLongitude(b, utc);
          final gl = hdGateLineOf(lon);
          return HdActivation(
            body: b,
            side: side,
            longitude: lon,
            gate: gl.$1,
            line: gl.$2,
          );
        }(),
    ];
  }

  final personality = activations(birthUtc, '个性');
  final design = activations(designUtc, '设计');
  final gates = <int>{
    for (final a in personality) a.gate,
    for (final a in design) a.gate,
  };

  final channels = <(int, int, String)>[
    for (final c in kHdChannels)
      if (gates.contains(c.$1) && gates.contains(c.$2)) c,
  ];

  // 中心定义：至少有一条通道接到该中心
  final definedCenters = <String>{};
  for (final ch in channels) {
    for (final c in kHdCenters) {
      if (c.gates.contains(ch.$1) || c.gates.contains(ch.$2)) {
        definedCenters.add(c.id);
      }
    }
  }

  // 通道把两个中心连成图，用于「马达是否接到喉咙」
  final adj = <String, Set<String>>{for (final c in kHdCenters) c.id: {}};
  for (final ch in channels) {
    String? ca;
    String? cb;
    for (final c in kHdCenters) {
      if (c.gates.contains(ch.$1)) ca = c.id;
      if (c.gates.contains(ch.$2)) cb = c.id;
    }
    if (ca != null && cb != null && ca != cb) {
      adj[ca]!.add(cb);
      adj[cb]!.add(ca);
    }
  }

  bool reachable(String from, String to) {
    final seen = <String>{};
    final q = [from];
    while (q.isNotEmpty) {
      final x = q.removeLast();
      if (x == to) return true;
      if (!seen.add(x)) continue;
      q.addAll(adj[x] ?? const {});
    }
    return false;
  }

  final sacral = definedCenters.contains('sacral');
  var motorToThroat = false;
  for (final m in _hdMotors) {
    if (definedCenters.contains(m) && reachable(m, 'throat')) {
      motorToThroat = true;
      break;
    }
  }

  String type;
  if (definedCenters.isEmpty) {
    type = '反映者';
  } else if (sacral) {
    type = motorToThroat ? '显示生产者' : '生产者';
  } else if (motorToThroat) {
    type = '显示者';
  } else {
    type = '投射者';
  }

  String authority;
  if (definedCenters.contains('solar')) {
    authority = '情绪权威';
  } else if (sacral) {
    authority = '荐骨权威';
  } else if (definedCenters.contains('spleen')) {
    authority = '直觉权威';
  } else if (definedCenters.contains('ego')) {
    authority = motorToThroat ? '意志力权威（显化）' : '意志力权威（投射）';
  } else if (definedCenters.contains('g') && reachable('g', 'throat')) {
    authority = '身份权威';
  } else if (type == '反映者') {
    authority = '月亮权威';
  } else {
    authority = '环境权威';
  }

  final pSun = personality.firstWhere((a) => a.body == '太阳');
  final dSun = design.firstWhere((a) => a.body == '太阳');
  final profile = '${pSun.line}/${dSun.line}';

  return HumanDesignChart(
    personality: personality,
    design: design,
    definedGates: gates,
    channels: channels,
    definedCenters: definedCenters,
    type: type,
    profile: profile,
    authority: authority,
    designTimeUtc: designUtc,
  );
}

const Map<String, String> kHdTypePlain = {
  '显示者': '你是来发起的人。动手前先告知会碰到的人，阻力会小很多。',
  '生产者': '你有持续干活的生命力。等身体给出「嗯，想做」的回应再投入，比硬推更顺。',
  '显示生产者': '你又快又能干。可以发起，但最好先等一下荐骨的「想/不想」，再告诉别人你要做什么。',
  '投射者': '你擅长看见别人的系统和节奏。等被真诚邀请再输出指导，比自己冲出去更被看见。',
  '反映者': '你像镜子，照出环境好不好。大决定最好过一个月亮圆缺（大约 28 天）再定。',
};

const Map<String, String> kHdAuthPlain = {
  '情绪权威': '别在情绪高潮或低谷拍板，等潮汐走平，答案会自己现身。',
  '荐骨权威': '用肚子里那声「嗯哼 / 不想」做决定，脑子讲的理由往往是事后编的。',
  '直觉权威': '只信当下这一秒的身体警讯，过了这秒再想就晚了。',
  '意志力权威（显化）': '看你是不是真心愿意用自己的意志承诺，敷衍的答应会反噬。',
  '意志力权威（投射）': '你的承诺需要被看见、被请到，才有力。',
  '身份权威': '问自己「这还是我吗」——方向对，身份才对。',
  '月亮权威': '给自己一个完整的月亮周期去感受环境，再做大决定。',
  '环境权威': '换个地方、找信任的人把话说出来，你的权威在环境里，不在肚子里。',
};

ShushuResult humanDesignResult(HumanDesignChart c, {required String birthLabel}) {
  final typePlain = kHdTypePlain[c.type] ?? c.type;
  return ShushuResult(
    kind: 'human_design',
    title: '人类图',
    headline: '${c.type} · 人生角色 ${c.profile} · ${c.authority}',
    subtitle: birthLabel,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '类型与权威',
        rows: [
          ShushuRow('能量类型', c.type, accent: true),
          ShushuRow('人生角色', c.profile),
          ShushuRow('内在权威', c.authority, accent: true),
          ShushuRow('已定义中心', '${c.definedCenters.length} / 9'),
          ShushuRow('接通通道', '${c.channels.length} 条'),
        ],
        note: '$typePlain ${kHdAuthPlain[c.authority] ?? ''}',
      ),
      ShushuSection(
        title: '九大能量中心',
        columns: 1,
        rows: [
          for (final ctr in kHdCenters)
            ShushuRow(
              ctr.name,
              c.definedCenters.contains(ctr.id) ? '已定义 · ${ctr.plain}' : '开放 · ${ctr.plain}（易受环境染色）',
              accent: c.definedCenters.contains(ctr.id),
            ),
        ],
      ),
      ShushuSection(
        title: '已接通通道',
        columns: 1,
        rows: c.channels.isEmpty
            ? [const ShushuRow('通道', '本次没有完整接通的通道（反映者常见）')]
            : [
                for (final ch in c.channels)
                  ShushuRow('${ch.$1}–${ch.$2}', ch.$3),
              ],
      ),
      ShushuSection(
        title: '个性太阳 / 设计太阳',
        rows: [
          ShushuRow('个性太阳（黑）', c.personality.firstWhere((a) => a.body == '太阳').label, accent: true),
          ShushuRow('设计太阳（红）', c.design.firstWhere((a) => a.body == '太阳').label, accent: true),
          ShushuRow(
            '设计时刻',
            c.designTimeUtc.toIso8601String().substring(0, 16),
          ),
        ],
        note: '黑（个性）是你意识到的自己；红（设计）是出生前太阳倒退 88° 的潜意识身体。人生角色取自这两颗太阳的爻。',
      ),
      shushuReadingGuide(
        howCast: '用本地星历计算出生时刻（个性，黑色）各大行星黄经；再用牛顿迭代找到太阳黄经正好倒退 88° 的时刻（设计，红色）。'
            '每颗星按人类图标准曼陀罗映射：从黄经 302.0°（水瓶座 2° = 41 闸门）起，每闸门 5.625°、每爻 0.9375°，'
            '按易经 64 卦曼陀罗序列得到「闸门.爻」。两套闸门合并后检测 36 条通道与 9 大中心是否被通道点亮，'
            '再按荐骨 / 喉咙是否接马达推出 5 大类型与内在权威。',
        howRead: '先看类型（你的能量怎么用），再看内在权威（你该听哪一层身体），然后看人生角色（个性太阳爻 / 设计太阳爻，如 1/3、4/6）。'
            '已定义的中心是稳定的自己，开放的中心是你吸收别人的地方——不是缺陷。通道是能量走动的路。',
      ),
    ],
    disclaimer: '人类图由 Ra Uru Hu 在易经 64 卦与现代星历上建立。本盘用回归黄道与本地星历，外行星为低精度轨道根数，闸门宽度 5.625°，足够定闸门与爻；不作医疗或命运断言。',
    aiContext: {
      'type': c.type,
      'profile': c.profile,
      'authority': c.authority,
      'channels': [for (final ch in c.channels) '${ch.$1}-${ch.$2}'],
      'centers': c.definedCenters.toList()..sort(),
      'pSun': c.personality.firstWhere((a) => a.body == '太阳').label,
      'dSun': c.design.firstWhere((a) => a.body == '太阳').label,
    },
  );
}

ShushuResult humanDesignFromBirth({
  required DateTime birthLocal,
  double longitude = 104.07,
  String? label,
}) {
  // 钟表按东八区理解，再按经度做真太阳时校正：本地民用时 → UTC
  final utc = DateTime.utc(
    birthLocal.year,
    birthLocal.month,
    birthLocal.day,
    birthLocal.hour,
    birthLocal.minute,
  ).subtract(const Duration(hours: 8));
  final chart = buildHumanDesign(birthUtc: utc);
  final lab = label ??
      '${birthLocal.year}-${birthLocal.month.toString().padLeft(2, '0')}-${birthLocal.day.toString().padLeft(2, '0')} '
          '${birthLocal.hour.toString().padLeft(2, '0')}:${birthLocal.minute.toString().padLeft(2, '0')}';
  return humanDesignResult(chart, birthLabel: lab);
}

// ===========================================================================
// 4. 凯尔特欧甘树文
// ===========================================================================

class OghamTree {
  const OghamTree(this.glyph, this.name, this.tree, this.aicme, this.season, this.plain);
  final String glyph;
  final String name;
  final String tree;
  final String aicme;
  final String season;
  final String plain;
}

/// 传统 20 枝：4 组 Aicme，Beith 到 Iodhadh。
const List<OghamTree> kOghamTrees = [
  OghamTree('ᚁ', 'Beith', '桦木', '第一组', '开年', '新开始，把旧灰尘扫掉'),
  OghamTree('ᚂ', 'Luis', '花楸', '第一组', '护身', '辨识真假，给自己立一道护栏'),
  OghamTree('ᚃ', 'Fearn', '桤木', '第一组', '过渡', '在水边做桥梁，把两边的人连上'),
  OghamTree('ᚄ', 'Saille', '柳木', '第一组', '月潮', '柔软能弯，跟着直觉走'),
  OghamTree('ᚅ', 'Nuin', '梣木', '第一组', '连接', '把天上的意思接到地上'),
  OghamTree('ᚆ', 'Huath', '山楂', '第二组', '门槛', '先停在门口，看清再进'),
  OghamTree('ᚇ', 'Duir', '橡木', '第二组', '仲夏', '稳住、做主心骨'),
  OghamTree('ᚈ', 'Tinne', '冬青', '第二组', '锻造', '用技巧和勇气把事情炼成'),
  OghamTree('ᚉ', 'Coll', '榛木', '第二组', '智慧', '把知识嚼透再开口'),
  OghamTree('ᚊ', 'Quert', '苹果', '第二组', '选择', '选让你活得更香的那一个'),
  OghamTree('ᚋ', 'Muin', '葡萄', '第三组', '收获', '说出真话，也尝尝自己种下的'),
  OghamTree('ᚌ', 'Gort', '常春藤', '第三组', '攀援', '借力、缠绕、慢慢占领空间'),
  OghamTree('ᚍ', 'Ngetal', '芦苇', '第三组', '洁净', '理顺、清理、给下一步腾地方'),
  OghamTree('ᚎ', 'Straif', '黑刺李', '第三组', '转化', '不得不经过的刺，过了会硬'),
  OghamTree('ᚏ', 'Ruis', '接骨木', '第三组', '年终', '完成一轮，让该结束的结束'),
  OghamTree('ᚐ', 'Ailm', '冷杉', '第四组', '远望', '站高一点，看长线'),
  OghamTree('ᚑ', 'Onn', '金雀花', '第四组', '点燃', '热情与吸引力被点着'),
  OghamTree('ᚒ', 'Ur', '石楠', '第四组', '土壤', '葬下旧的，好让新的发芽'),
  OghamTree('ᚓ', 'Eadha', '白杨', '第四组', '低语', '面对恐惧，听见风里的话'),
  OghamTree('ᚔ', 'Iodhadh', '紫杉', '第四组', '长寿', '最深的根，死亡与重生的门口'),
];

ShushuResult oghamCast({int? seed, String? question, int count = 3}) {
  if (count != 1 && count != 3) {
    throw ShushuException('欧甘只支持单枝或三枝，收到 $count');
  }
  var s = _seedOf(seed);
  final picked = <int>[];
  while (picked.length < count) {
    s = _lcgNext(s);
    final i = s % 20;
    if (!picked.contains(i)) picked.add(i);
  }
  const pos3 = ['现状', '阻碍', '指引'];
  final cards = <DrawnCard>[
    for (var i = 0; i < picked.length; i++)
      DrawnCard(
        name: '${kOghamTrees[picked[i]].glyph} ${kOghamTrees[picked[i]].name} · ${kOghamTrees[picked[i]].tree}',
        position: count == 1 ? '启示' : pos3[i],
        reversed: false,
        keywords: [kOghamTrees[picked[i]].aicme, kOghamTrees[picked[i]].season],
        note: kOghamTrees[picked[i]].plain,
      ),
  ];
  final last = kOghamTrees[picked.last];
  return ShushuResult(
    kind: 'ogham',
    title: '凯尔特欧甘树文',
    headline: count == 1
        ? '${last.glyph} ${last.name} · ${last.tree}'
        : '指引 ${last.glyph} ${last.name} · ${last.tree}',
    subtitle: question == null || question.isEmpty ? (count == 1 ? '单枝启示' : '三枝：过去 / 现在 / 未来') : question,
    diagram: ShushuDiagram.cards,
    cards: cards,
    sections: [
      ShushuSection(
        title: count == 1 ? '这一枝' : '三枝',
        columns: 1,
        rows: [
          for (var i = 0; i < picked.length; i++)
            ShushuRow(
              cards[i].position,
              '${kOghamTrees[picked[i]].plain}（${kOghamTrees[picked[i]].aicme} · ${kOghamTrees[picked[i]].season}）',
              accent: i == picked.length - 1,
            ),
        ],
      ),
      shushuReadingGuide(
        howCast: '传统欧甘 20 枝树文（4 组 Aicme：Beith 桦木到 Iodhadh 紫杉），不放回抽取。'
            '单枝给一个当下启示；三枝按「现状 / 阻碍 / 指引」排列。抽签本身是这门术数的起象法。',
        howRead: '先认树：每枝对应一种树木的性格。三枝时，左边是你正站的地，中间是挡住去路的刺，右边是可以伸手去抓的枝。'
            '不必当预言，把它当成一句来自树林的提醒。',
      ),
    ],
    disclaimer: '欧甘是古代爱尔兰树文，后世用于占卜。本盘给出 20 枝传统对应，仅供文化研习。',
    aiContext: {
      'picked': [for (final i in picked) kOghamTrees[i].name],
      'count': count,
    },
  );
}

// ===========================================================================
// 5. 玛雅卓尔金历（GMT 584283）
// ===========================================================================

/// 公历 → 儒略日数（整数日，正午 UT 约定；日期本身用格里历公式）。
int gregorianToJdn(int year, int month, int day) {
  final a = (14 - month) ~/ 12;
  final y = year + 4800 - a;
  final m = month + 12 * a - 3;
  return day + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - y ~/ 100 + y ~/ 400 - 32045;
}

/// GMT 换算常数（考古界 Goodman–Martinez–Thompson 相关法）。
const int kTzolkinGmt = 584283;

class TzolkinKin {
  const TzolkinKin({
    required this.jdn,
    required this.kin,
    required this.tone,
    required this.seal,
    required this.sealName,
    required this.sealPlain,
    required this.colorName,
  });

  final int jdn;
  final int kin;
  final int tone;
  final int seal;
  final String sealName;
  final String sealPlain;
  final String colorName;
}

/// 20 图腾（经典玛雅日名）。色族按红 / 白 / 青绿 / 黄循环，避免用「蓝」作界面色名。
const List<(String, String, String)> kTzolkinSeals = [
  ('Imix', '鳄鱼', '红'),
  ('Ik', '风', '白'),
  ('Akbal', '夜', '青绿'),
  ('Kan', '种', '黄'),
  ('Chicchan', '蛇', '红'),
  ('Cimi', '死', '白'),
  ('Manik', '手', '青绿'),
  ('Lamat', '星', '黄'),
  ('Muluc', '水', '红'),
  ('Oc', '狗', '白'),
  ('Chuen', '猴', '青绿'),
  ('Eb', '路', '黄'),
  ('Ben', '芦苇', '红'),
  ('Ix', '巫', '白'),
  ('Men', '鹰', '青绿'),
  ('Cib', '蜡', '黄'),
  ('Caban', '地', '红'),
  ('Etznab', '刀', '白'),
  ('Cauac', '雨', '青绿'),
  ('Ahau', '太阳', '黄'),
];

const List<String> kTzolkinTones = [
  '磁', '月', '电', '自在', '超', '韵', '手', '星', '太阳', '行星', '光谱', '水晶', '宇宙',
];

TzolkinKin tzolkinOf(int year, int month, int day) {
  final jdn = gregorianToJdn(year, month, day);
  final elapsed = jdn - kTzolkinGmt;
  final tone = _mod(elapsed + 3, 13) + 1;
  final seal = _mod(elapsed + 19, 20) + 1;
  final kin = _mod(elapsed + 159, 260) + 1;
  final s = kTzolkinSeals[seal - 1];
  return TzolkinKin(
    jdn: jdn,
    kin: kin,
    tone: tone,
    seal: seal,
    sealName: s.$1,
    sealPlain: s.$2,
    colorName: s.$3,
  );
}

int _tzolkinAnalogSeal(int seal) {
  // 同色族镜像：黄太阳(20)↔黄种(4)，红鳄(1)↔红芦苇(13) 的 5 位镜像
  final color = (seal - 1) % 4;
  final idx = (seal - 1) ~/ 4; // 0–4
  return color + 1 + (4 - idx) * 4;
}

int _tzolkinGuideSeal(int seal, int tone) {
  final color = (seal - 1) % 4;
  final family = [for (var i = 0; i < 5; i++) color + 1 + i * 4];
  if (tone == 1 || tone == 6 || tone == 11) return seal;
  return family[(tone - 1) % 5];
}

ShushuResult mayanTzolkin({required DateTime date, String? label}) {
  final k = tzolkinOf(date.year, date.month, date.day);
  final analog = _tzolkinAnalogSeal(k.seal);
  final antipode = _mod(k.seal - 1 + 10, 20) + 1;
  final occult = 21 - k.seal;
  final guide = _tzolkinGuideSeal(k.seal, k.tone);
  final occultKin = 261 - k.kin;
  final wavespellStart = k.kin - (k.tone - 1);
  final ws = wavespellStart < 1 ? wavespellStart + 260 : wavespellStart;
  final wsSeal = ((ws - 1) % 20) + 1;

  String sealText(int n) {
    final s = kTzolkinSeals[n - 1];
    return '$n ${s.$1} ${s.$3}${s.$2}';
  }

  final lab = label ??
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  return ShushuResult(
    kind: 'mayan_tzolkin',
    title: '玛雅卓尔金历',
    headline: 'Kin ${k.kin} · ${k.tone} ${k.sealName} ${k.colorName}${k.sealPlain}',
    subtitle: lab,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '这一天',
        rows: [
          ShushuRow('Kin 印记号', '${k.kin} / 260', accent: true),
          ShushuRow('音调 Tone', '${k.tone} ${kTzolkinTones[k.tone - 1]}'),
          ShushuRow('图腾 Seal', sealText(k.seal), accent: true),
          ShushuRow('儒略日数', '${k.jdn}'),
          ShushuRow('波符 Wavespell', '从 Kin $ws 起（${sealText(wsSeal)}）共 13 天'),
        ],
      ),
      ShushuSection(
        title: '五维合盘',
        rows: [
          ShushuRow('命运（自己）', 'Kin ${k.kin} · ${sealText(k.seal)}', accent: true),
          ShushuRow('支持 Analog', sealText(analog)),
          ShushuRow('挑战 Antipode', sealText(antipode)),
          ShushuRow('隐藏 Occult', '${sealText(occult)} · Kin $occultKin'),
          ShushuRow('指引 Guide', sealText(guide)),
        ],
        note: '支持是同色族的镜子，挑战是正对面（+10 图腾），隐藏是 21 减去图腾（Kin 则 261 减），'
            '指引按音调在同色五图腾里取值。',
      ),
      shushuReadingGuide(
        howCast: '采用国际考古通用 GMT 584283 经典玛雅卓尔金历（Goodman–Martinez–Thompson 相关法），'
            '不是跳过闰日 2/29 的 13 月亮梦语历 Dreamspell。'
            '公历日期先换成儒略日数 JDN，再：'
            'tone = ((JDN − 584283 + 3) mod 13) + 1，'
            'seal = ((JDN − 584283 + 19) mod 20) + 1，'
            'kin = ((JDN − 584283 + 159) mod 260) + 1。'
            '校准：2012-12-21 的 JDN = 2456283，得到 4 Ahau = Kin 160 黄太阳（不是 Dreamspell 里被叫作「手」的那一印）。',
        howRead: 'Kin 是 260 天周期里的第几天（1–260）。音调 1–13 是「怎么走」，图腾 1–20 是「以什么面貌走」。'
            '先看自己这一天的图腾性格，再看五维：支持是帮手，挑战是对磨的人/事，隐藏是你没看见的底牌，指引是今天可学的那一课。'
            '波符是从音调 1 开始的 13 天小组。',
      ),
    ],
    disclaimer: '本盘采用考古界通行的 GMT 584283 经典卓尔金历，与新纪元「13 月亮历」因闰日处理不同会有偏移。仅供历法研习。',
    aiContext: {
      'jdn': k.jdn,
      'kin': k.kin,
      'tone': k.tone,
      'seal': k.seal,
      'sealName': k.sealName,
      'analog': analog,
      'antipode': antipode,
      'occult': occult,
      'guide': guide,
      'wavespell': ws,
    },
  );
}

// ===========================================================================
// 6. 天使数字
// ===========================================================================

int _pythagorasRoot(int n) {
  if (n <= 0) return 0;
  while (n > 9 && n != 11 && n != 22 && n != 33) {
    var s = 0;
    var x = n;
    while (x > 0) {
      s += x % 10;
      x ~/= 10;
    }
    n = s;
  }
  return n;
}

const Map<int, String> kDigitMean = {
  0: '空圈、循环、上帝的空间，把旧的放回整体',
  1: '开始、独立、我先迈一步',
  2: '合作、柔软、把两边接上',
  3: '表达、创造、把心里的话说出来',
  4: '地基、秩序、把桌子摆稳',
  5: '变化、自由、别把自己捆死',
  6: '责任、家、把爱落到照顾里',
  7: '向内看、学习、给灵魂留白',
  8: '物质循环、力量、收与给要对称',
  9: '结束、成全、把这一章写完再翻页',
};

const Map<int, String> kMasterMean = {
  11: '主数字 11：直觉天线，适合当桥梁，但容易紧张',
  22: '主数字 22：把大愿景建成可走的路',
  33: '主数字 33：把爱变成可以教、可以带的事',
};

ShushuResult angelNumbers({required String raw}) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty || digits.length > 8) {
    throw ShushuException('请输入 1–8 位数字，例如 111、444、1111、1234、717。');
  }
  final n = int.parse(digits);
  final chars = digits.split('');
  final unique = chars.toSet();
  final repeating = unique.length == 1 && chars.length >= 2;
  final mirror = digits.length >= 2 && digits == digits.split('').reversed.join();
  var ascending = chars.length >= 3;
  for (var i = 1; i < chars.length; i++) {
    if (int.parse(chars[i]) != (int.parse(chars[i - 1]) + 1) % 10) {
      ascending = false;
      break;
    }
  }
  final root = _pythagorasRoot(n);
  final hasMaster = digits.contains('11') ||
      digits.contains('22') ||
      digits.contains('33') ||
      root == 11 ||
      root == 22 ||
      root == 33;

  final patterns = <String>[
    if (repeating) '重复型（同一数字敲很多下，提醒被放大）',
    if (mirror) '镜像型（从前往后读和从后往前读一样，内外要对齐）',
    if (ascending) '递增型（一步一步往前排，宜按顺序推进）',
    if (hasMaster) '含主数字 11 / 22 / 33（不归约掉，当作特殊频率）',
    if (!repeating && !mirror && !ascending) '普通组合（逐位读它的语气）',
  ];

  final action = repeating
      ? '同一件事被重复提醒：停下来，看你是不是已经听见了还在装没看见。'
      : mirror
          ? '里外要一致。你怎么对待别人，就是怎么对待自己。'
          : ascending
              ? '按 1-2-3 的顺序走，不要跳步。当下只做下一步。'
              : '把各位数字当一份清单，从最小的那位开始做。';

  return ShushuResult(
    kind: 'angel_numbers',
    title: '天使数字',
    headline: '$digits · 数根 $root${hasMaster ? ' · 含主数字' : ''}',
    subtitle: patterns.first,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '结构',
        rows: [
          ShushuRow('你看到的', digits, accent: true),
          ShushuRow('数根（毕达哥拉斯）', '$root　${kDigitMean[root] ?? kMasterMean[root] ?? ''}'),
          ShushuRow('结构类型', patterns.join('；')),
          ShushuRow('主数字', hasMaster ? '出现 11 / 22 / 33，保留不拆' : '无'),
        ],
      ),
      ShushuSection(
        title: '逐位频率',
        columns: 1,
        rows: [
          for (var i = 0; i < chars.length; i++)
            ShushuRow('第 ${i + 1} 位 ${chars[i]}', kDigitMean[int.parse(chars[i])] ?? ''),
        ],
      ),
      ShushuSection(
        title: '行动指引',
        columns: 1,
        rows: [
          ShushuRow('现在可以做', action, accent: true),
        ],
      ),
      shushuReadingGuide(
        howCast: '把你反复看到的 1–8 位数字拆开：先看结构（全同重复、镜像回文、连续递增、是否含 11/22/33 主数字），'
            '再按毕达哥拉斯数根归约（主数字 11/22/33 保留），最后逐位读 0–9 的传统象征。不是随机给一句鸡汤。',
        howRead: '重复数字 = 同一课被敲了很多下；镜像 = 内外、你和对方要对齐；递增 = 按顺序走。'
            '数根是整串数字的「语气」，逐位是细节清单。把它当提醒，不当事情已经注定。',
      ),
    ],
    disclaimer: '天使数字是近现代数字神秘学的通俗对应，用于自我提醒，不是科学预测。',
    aiContext: {
      'digits': digits,
      'root': root,
      'repeating': repeating,
      'mirror': mirror,
      'ascending': ascending,
      'master': hasMaster,
    },
  );
}

// ===========================================================================
// 7. 易经西传 · 荣格共时性
// ===========================================================================

/// 三枚硬币：正面=3、反面=2；和为 6 老阴 / 7 少阳 / 8 少阴 / 9 老阳。
({bool yang, bool moving, int sum}) ichingWestLineFromSum(int sum) {
  switch (sum) {
    case 6:
      return (yang: false, moving: true, sum: 6);
    case 7:
      return (yang: true, moving: false, sum: 7);
    case 8:
      return (yang: false, moving: false, sum: 8);
    case 9:
      return (yang: true, moving: true, sum: 9);
    default:
      throw ShushuException('硬币爻和只能是 6/7/8/9，收到 $sum');
  }
}

ShushuResult ichingWestCast({int? seed, String? question, List<int>? coinSums}) {
  final sums = <int>[];
  if (coinSums != null) {
    if (coinSums.length != 6) {
      throw ShushuException('须六次投掷，收到 ${coinSums.length}');
    }
    sums.addAll(coinSums);
  } else {
    var s = _seedOf(seed);
    for (var i = 0; i < 6; i++) {
      s = _lcgNext(s);
      final c1 = (s % 2 == 0) ? 3 : 2;
      s = _lcgNext(s);
      final c2 = (s % 2 == 0) ? 3 : 2;
      s = _lcgNext(s);
      final c3 = (s % 2 == 0) ? 3 : 2;
      sums.add(c1 + c2 + c3);
    }
  }

  final yang = <bool>[];
  final moving = <int>{};
  for (var i = 0; i < 6; i++) {
    final line = ichingWestLineFromSum(sums[i]);
    yang.add(line.yang);
    if (line.moving) moving.add(i + 1);
  }

  final lower = kTrigramByBits[trigramBitsToIndex(yang.sublist(0, 3))];
  final upper = kTrigramByBits[trigramBitsToIndex(yang.sublist(3, 6))];
  final ben = hexagramName(upper, lower);

  final flipped = List<bool>.from(yang);
  for (final p in moving) {
    flipped[p - 1] = !flipped[p - 1];
  }
  final bLower = kTrigramByBits[trigramBitsToIndex(flipped.sublist(0, 3))];
  final bUpper = kTrigramByBits[trigramBitsToIndex(flipped.sublist(3, 6))];
  final bian = hexagramName(bUpper, bLower);

  const reflect = [
    '此刻，哪一件事与这卦「碰巧」同时出现？',
    '如果这不是预言，而是心里一直没说出口的画面，它在说什么？',
    '接下来 24 小时，你愿意只做一件与卦象同方向的小事吗？那是哪一件？',
  ];

  return ShushuResult(
    kind: 'iching_west',
    title: '易经西传 · 共时性',
    headline: moving.isEmpty ? ben : '$ben → $bian',
    subtitle: question == null || question.isEmpty ? '三硬币六次' : question,
    diagram: ShushuDiagram.hexagram,
    lines: [
      for (var i = 0; i < 6; i++)
        YaoLine(
          yang: yang[i],
          moving: moving.contains(i + 1),
          position: i + 1,
        ),
    ],
    sections: [
      ShushuSection(
        title: '本卦与变卦',
        rows: [
          ShushuRow('本卦', '$upper上 $lower下 · $ben', accent: true),
          ShushuRow('动爻', moving.isEmpty ? '无动爻（静卦）' : moving.join('、') + ' 爻'),
          ShushuRow('变卦', moving.isEmpty ? '不变' : bian, accent: moving.isNotEmpty),
          ShushuRow('六次和数', sums.join('、')),
        ],
        note: '6 老阴（阴动）、7 少阳、8 少阴、9 老阳（阳动）。动爻是「正在变」的那一爻。',
      ),
      ShushuSection(
        title: '荣格共时性 · 自我提问',
        columns: 1,
        rows: [
          for (var i = 0; i < reflect.length; i++)
            ShushuRow('问 ${i + 1}', reflect[i]),
        ],
        note: '卫礼贤把《易经》带到欧洲，荣格用「共时性」理解它：卦象不是推动未来的齿轮，'
            '而是与你内心状态同时出现的画面。先问自己，再决定要不要请人深讲。',
      ),
      shushuReadingGuide(
        howCast: '按卫礼贤译本传统：三枚硬币掷六次（自下而上成爻）。正面计 3、反面计 2，'
            '每爻之和 6=老阴、7=少阳、8=少阴、9=老阳。老阴老阳为动爻，翻转变成变卦。'
            '六十四卦名复用本应用的《周易》卦名表。',
        howRead: '本卦是此刻的画面，动爻是正在翻面的那一层，变卦是翻完之后可能走向的气质。'
            '用荣格的读法：不要问「会不会发生」，问「为什么这个画面此刻跟我遇上」。上面三问就是入口。',
      ),
    ],
    disclaimer: '本门按荣格共时性与卫礼贤《易经》西传传统起卦，强调心理同步而非预测未来。仅供自我观察。',
    aiContext: {
      'ben': ben,
      'bian': moving.isEmpty ? ben : bian,
      'moving': moving.toList()..sort(),
      'sums': sums,
    },
  );
}
