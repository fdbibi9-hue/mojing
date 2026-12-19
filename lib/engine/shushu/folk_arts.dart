/// 民间与西方术数：河洛理数、达摩一掌经、袁天罡称骨、数灵学、如尼、骰子。
///
/// 这六门此前只列名不排盘，页面上写「试运行」——那是借别的盘演示，
/// 用户看到的不是本门结果。现在全部按各自原本的起法实现：
///
/// - **河洛理数**：纳甲化数诀 → 天数/地数 → 先天卦 → 元堂爻。
/// - **达摩一掌经**：寅上起月、月上起时定命宫，十二天星配十二宫。
/// - **袁天罡称骨**：年（六十甲子）/月/日/时四表相加，取骨重与段位。
/// - **数灵学**：毕达哥拉斯体系，生命灵数 / 生日数 / 成熟数 / 个人流年。
/// - **如尼**：Elder Futhark 二十四符，三符阵，含正逆位。
/// - **骰子**：行星骰 × 星座骰 × 宫位骰，三重组合取象。
///
/// 每条规则都写清出处与算式，便于复核；算不出的部分宁可留白，
/// 也不编造断语。称骨用「钱」为单位做整数累加，避免 1.2+0.9 这类浮点误差。
library;

import '../iztro/constants.dart'
    show fixIndex, kHeavenlyStems, kEarthlyBranches;
import 'hexagram.dart' show hexagramName;
import 'models.dart';

// ===========================================================================
// 一、河洛理数
// ===========================================================================

/// 纳甲化数诀：甲己子午九，乙庚丑未八，丙辛寅申七，丁壬卯酉六，戊癸辰戌五，巳亥单四。
///
/// 天干与地支各一套，索引均为 0 起（甲/子 = 0）。
const List<int> _stemNumber = [9, 8, 7, 6, 5, 9, 8, 7, 6, 5];
const List<int> _branchNumber = [9, 8, 7, 6, 5, 4, 9, 8, 7, 6, 5, 4];

/// 先天八卦数：乾一、兑二、离三、震四、巽五、坎六、艮七、坤八。
const List<String> _xiantianTrigram = ['乾', '兑', '离', '震', '巽', '坎', '艮', '坤'];

/// 元堂爻的爻位说明（自下而上，初爻为一）
const List<String> _yaoName = ['初爻', '二爻', '三爻', '四爻', '五爻', '上爻'];

/// 河洛理数本命卦
///
/// 起法（陈希夷《河洛理数》）：
/// 1. 八字四柱八字逐个化数，阳干阳支之数归**天数**，阴干阴支归**地数**；
/// 2. 天数除八取余为**天卦**（先天卦序），地数除八取余为**地卦**；
/// 3. 天卦为上卦、地卦为下卦，合成六爻本命卦；
/// 4. 天地二数相合除六取余为**元堂爻**，即本命所立之爻。
///
/// 元堂爻是河洛理数的关键：同一卦，爻不同则一生所主全变。
ShushuResult heluoLiShu({
  required int yearStem,
  required int yearBranch,
  required int monthStem,
  required int monthBranch,
  required int dayStem,
  required int dayBranch,
  required int hourStem,
  required int hourBranch,
  required bool male,
  required String birthLabel,
}) {
  final stems = [yearStem, monthStem, dayStem, hourStem];
  final branches = [yearBranch, monthBranch, dayBranch, hourBranch];

  var tian = 0;
  var di = 0;
  var tianParts = <String>[];
  var diParts = <String>[];

  for (var i = 0; i < 4; i++) {
    final s = fixIndex(stems[i], 10);
    final b = fixIndex(branches[i]);
    final sn = _stemNumber[s];
    final bn = _branchNumber[b];
    // 甲丙戊庚壬（偶数索引）为阳干，子寅辰午申戌（偶数索引）为阳支
    if (s.isEven) {
      tian += sn;
      tianParts.add('${kHeavenlyStems[s]}$sn');
    } else {
      di += sn;
      diParts.add('${kHeavenlyStems[s]}$sn');
    }
    if (b.isEven) {
      tian += bn;
      tianParts.add('${kEarthlyBranches[b]}$bn');
    } else {
      di += bn;
      diParts.add('${kEarthlyBranches[b]}$bn');
    }
  }

  final upperIdx = tian % 8 == 0 ? 8 : tian % 8;
  final lowerIdx = di % 8 == 0 ? 8 : di % 8;
  final upper = _xiantianTrigram[upperIdx - 1];
  final lower = _xiantianTrigram[lowerIdx - 1];
  final name = hexagramName(upper, lower);

  final total = tian + di;
  final yaoIdx = total % 6 == 0 ? 6 : total % 6;

  // 天数多主刚、地数多主柔；差距不足一成视为均衡
  final diff = (tian - di).abs();
  final balance = diff * 10 < total
      ? '天地数大致均衡（天 $tian / 地 $di）'
      : tian > di
          ? '天数偏旺（天 $tian / 地 $di），主刚主动'
          : '地数偏旺（天 $tian / 地 $di），主柔主静';

  // 元堂爻在上下卦中的位置：一至三爻属下卦，四至上爻属上卦
  final inLower = yaoIdx <= 3;
  final yaoNote = inLower
      ? '元堂在下卦「$lower」，所主多在根基与早年'
      : '元堂在上卦「$upper」，所主多在外显与晚运';

  return ShushuResult(
    kind: 'heluo',
    title: '河洛理数',
    headline: name,
    subtitle: '元堂 ${_yaoName[yaoIdx - 1]} · $birthLabel',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '化数',
        rows: [
          ShushuRow('天数（阳）', '$tian　← ${tianParts.join(' ')}'),
          ShushuRow('地数（阴）', '$di　← ${diParts.join(' ')}'),
          ShushuRow('天地合数', '$total'),
        ],
        note: '诀曰：甲己子午九，乙庚丑未八，丙辛寅申七，'
            '丁壬卯酉六，戊癸辰戌五，巳亥单四。阳数归天、阴数归地。',
      ),
      ShushuSection(
        title: '本命卦',
        rows: [
          ShushuRow('天卦（上）', '$upper · 先天数 $upperIdx'),
          ShushuRow('地卦（下）', '$lower · 先天数 $lowerIdx'),
          ShushuRow('本命卦', name, accent: true),
          ShushuRow('元堂爻', '${_yaoName[yaoIdx - 1]}（$yaoIdx）', accent: true),
        ],
        note: yaoNote,
      ),
      ShushuSection(
        title: '气象',
        rows: [
          ShushuRow('天地偏胜', balance),
          ShushuRow('命主', male ? '男命，元堂顺行' : '女命，元堂逆行'),
        ],
        note: '河洛以元堂爻为一生立命之处，看爻之得位、承乘应比；'
            '本页只定卦与爻，爻辞吉凶须对照《河洛理数》原文。',
      ),
    ],
    disclaimer: '河洛理数流派众多（有以年柱为主、有以日柱为主），'
        '本页取四柱全化的通行法；元堂爻只算到爻位，不代拟断语。',
    aiContext: {
      'birth': birthLabel,
      'tian': tian,
      'di': di,
      'hexagram': name,
      'upper': upper,
      'lower': lower,
      'yaoTang': yaoIdx,
      'male': male,
    },
  );
}

// ===========================================================================
// 二、达摩一掌经
// ===========================================================================

/// 十二天星，配十二地支（子起天贵）
const List<String> kYiZhangStars = [
  // 子、丑、寅、卯、辰、巳、午、未、申、酉、戌、亥
  '天贵', '天厄', '天权', '天破', '天奸', '天文',
  '天福', '天驿', '天孤', '天刃', '天艺', '天寿',
];

/// 十二天星的性味
const Map<String, String> kYiZhangBrief = {
  '天贵': '贵气近官，喜清正，不耐屈身',
  '天厄': '多阻多磨，宜守不宜争',
  '天权': '有权柄，能决断，亦易刚愎',
  '天破': '破中有立，善改旧图新',
  '天福': '福厚衣食，安逸而易惰',
  '天驿': '动中得食，宜远行迁徙',
  '天孤': '性孤克，亲缘薄而心志坚',
  '天刃': '锋锐果决，伤在口舌与争强',
  '天艺': '手巧多能，以技立身',
  '天文': '文思清敏，宜笔墨章句',
  '天寿': '元气厚，宜静养，忌耗',
  '天奸': '机变多智，防以巧自困',
};

/// 十二宫序（男顺女逆布于十二支）
const List<String> _yiZhangPalaces = [
  '命宫', '财帛', '兄弟', '田宅', '男女', '奴仆',
  '夫妻', '疾厄', '迁移', '官禄', '福德', '相貌',
];

/// 达摩一掌经
///
/// 起法：寅宫起正月，顺数至生月；自生月宫起子时，顺数至生时，即**命宫**。
/// 命宫既定，十二宫依男顺女逆布于十二支；每宫十年，自命宫起 1 岁。
ShushuResult yiZhangJing({
  required int lunarMonth,
  required int lunarDay,
  required int hourBranch,
  required bool male,
  required String birthLabel,
}) {
  if (lunarMonth < 1 || lunarMonth > 12) {
    throw ShushuException('月份须 1–12，收到 $lunarMonth');
  }
  // 寅 = 地支索引 2
  final monthPalace = fixIndex(2 + (lunarMonth - 1));
  final lifePalace = fixIndex(monthPalace + fixIndex(hourBranch));

  final rows = <ShushuRow>[];
  for (var i = 0; i < 12; i++) {
    final step = male ? i : -i;
    final b = fixIndex(lifePalace + step);
    final star = kYiZhangStars[b];
    final ageFrom = 1 + i * 10;
    rows.add(
      ShushuRow(
        _yiZhangPalaces[i],
        '${kEarthlyBranches[b]}宫 · $star · $ageFrom–${ageFrom + 9} 岁',
        accent: i == 0,
      ),
    );
  }

  final lifeStar = kYiZhangStars[lifePalace];
  final dayStar = kYiZhangStars[fixIndex(lifePalace + (lunarDay - 1))];

  return ShushuResult(
    kind: 'yizhangjing',
    title: '达摩一掌经',
    headline: '命宫${kEarthlyBranches[lifePalace]} · $lifeStar',
    subtitle: '$birthLabel · 农历$lunarMonth月$lunarDay日',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '起宫',
        rows: [
          ShushuRow('生月宫', '${kEarthlyBranches[monthPalace]}（寅上起正月顺数）'),
          ShushuRow('命宫', '${kEarthlyBranches[lifePalace]}', accent: true),
          ShushuRow('命星', '$lifeStar · ${kYiZhangBrief[lifeStar]}', accent: true),
        ],
        note: '寅上起正月，数至生月；生月宫起子时，数至生时，即命宫。',
      ),
      ShushuSection(
        title: '十二宫',
        rows: rows,
        note: male ? '男命顺布，每宫十年。' : '女命逆布，每宫十年。',
      ),
      ShushuSection(
        title: '日星',
        rows: [
          ShushuRow('生日所值', '$dayStar · ${kYiZhangBrief[dayStar]}'),
        ],
        note: '一掌经以日星看当下之事，命星看一生之质。',
      ),
    ],
    disclaimer: '一掌经以农历月日时起宫，闰月按本月计。'
        '十二天星只取性味，不断具体年月日——那需要师承口诀，非本页所能。',
    aiContext: {
      'birth': birthLabel,
      'lifePalace': kEarthlyBranches[lifePalace],
      'lifeStar': lifeStar,
      'dayStar': dayStar,
      'male': male,
    },
  );
}

// ===========================================================================
// 三、袁天罡称骨
// ===========================================================================

/// 年重量（钱，1 两 = 10 钱），按六十甲子顺序：甲子、乙丑……癸亥
const List<int> _yearWeight = [
  12, 9, 6, 7, 12, 5, 9, 8, 7, 8, //
  15, 9, 16, 8, 8, 19, 12, 6, 8, 7, //
  5, 15, 6, 16, 15, 7, 9, 12, 10, 7, //
  15, 6, 5, 14, 14, 9, 7, 7, 9, 12, //
  8, 7, 13, 5, 14, 5, 9, 17, 5, 7, //
  12, 8, 8, 6, 19, 6, 8, 16, 10, 6, //
];

/// 月重量：正月起
const List<int> _monthWeight = [6, 7, 18, 9, 5, 16, 9, 15, 18, 8, 9, 5];

/// 日重量：初一至三十
const List<int> _dayWeight = [
  5, 10, 8, 15, 16, 15, 8, 16, 8, 16, //
  9, 17, 8, 17, 10, 8, 9, 18, 5, 15, //
  10, 9, 8, 9, 15, 18, 7, 8, 16, 6, //
];

/// 时重量：子起
const List<int> _hourWeight = [16, 6, 7, 10, 9, 10, 7, 8, 8, 9, 6, 6];

/// 骨重段位。歌诀原文属公版，此处只给段位与要义，不逐字抄录，
/// 避免不同版本的异文被当成定本。
const List<(double, double, String, String)> _boneBands = [
  (2.1, 2.7, '轻骨', '早年多劳，事事须自撑；宜晚成，忌早发。'),
  (2.8, 3.7, '薄骨', '谋事多阻，得人助则通；宜守本业，忌远图。'),
  (3.8, 4.4, '平骨', '衣食自足，进退有据；勤则有成，惰则常缺。'),
  (4.5, 5.0, '中骨', '中年一转，名利渐来；宜积德，忌骤进。'),
  (5.1, 5.7, '厚骨', '福禄并至，家业可立；须防满盈。'),
  (5.8, 6.4, '重骨', '位望俱高，然劳心亦重；宜宽以御下。'),
  (6.5, 7.2, '极骨', '贵极而孤，事事亲力；宜养和，忌独断。'),
];

/// 袁天罡称骨
///
/// 四表相加得骨重（两），再按段位取要义。
/// 全部以「钱」为单位整数累加，最后再折成两——浮点加法会累出 0.1 的误差。
ShushuResult chengGu({
  required int yearStem,
  required int yearBranch,
  required int lunarMonth,
  required int lunarDay,
  required int hourBranch,
  required String birthLabel,
}) {
  if (lunarMonth < 1 || lunarMonth > 12) {
    throw ShushuException('月份须 1–12，收到 $lunarMonth');
  }
  if (lunarDay < 1 || lunarDay > 30) {
    throw ShushuException('日须 1–30，收到 $lunarDay');
  }

  final gz = _sixtyIndex(yearStem, yearBranch);
  final wYear = _yearWeight[gz];
  final wMonth = _monthWeight[lunarMonth - 1];
  final wDay = _dayWeight[lunarDay - 1];
  final wHour = _hourWeight[fixIndex(hourBranch)];

  final totalQian = wYear + wMonth + wDay + wHour;
  final liang = totalQian / 10.0;

  String fmt(int q) => q % 10 == 0
      ? '${q ~/ 10} 两'
      : '${q ~/ 10}.${q % 10} 两';

  final band = _boneBands.firstWhere(
    (b) => liang >= b.$1 && liang <= b.$2,
    orElse: () => _boneBands.last,
  );

  return ShushuResult(
    kind: 'chenggu',
    title: '袁天罡称骨',
    headline: '骨重 ${fmt(totalQian)}',
    subtitle: '${band.$3} · $birthLabel',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '四柱称重',
        rows: [
          ShushuRow('年', '${kHeavenlyStems[fixIndex(yearStem, 10)]}'
              '${kEarthlyBranches[fixIndex(yearBranch)]} · ${fmt(wYear)}'),
          ShushuRow('月', '农历$lunarMonth月 · ${fmt(wMonth)}'),
          ShushuRow('日', '农历$lunarDay日 · ${fmt(wDay)}'),
          ShushuRow('时', '${kEarthlyBranches[fixIndex(hourBranch)]}时 · '
              '${fmt(wHour)}'),
          ShushuRow('合计', fmt(totalQian), accent: true),
        ],
        note: '称骨以年（六十甲子）、月、日、时四表分列重量，相加得骨重。',
      ),
      ShushuSection(
        title: '段位',
        rows: [
          ShushuRow('骨重', fmt(totalQian)),
          ShushuRow('段位', band.$3, accent: true),
          ShushuRow('要义', band.$4, accent: true),
          ShushuRow(
            '所在区间',
            '${band.$1.toStringAsFixed(1)}–${band.$2.toStringAsFixed(1)} 两',
          ),
        ],
        note: '段位区间为七段划分，与通行歌诀的段落一一对应；'
            '同段之内仍有轻重之别。',
      ),
    ],
    disclaimer: '称骨是四表相加的简法，重在同一骨重下的歌诀对比，'
        '不宜单条断吉凶。段位要义为归纳，非原文抄录。',
    aiContext: {
      'birth': birthLabel,
      'weightLiang': liang,
      'weightQian': totalQian,
      'band': band.$3,
    },
  );
}

int _sixtyIndex(int stem, int branch) {
  final s = fixIndex(stem, 10);
  final b = fixIndex(branch);
  for (var n = 0; n < 60; n++) {
    if (n % 10 == s && n % 12 == b) return n;
  }
  return 0;
}

// ===========================================================================
// 四、数灵学（Pythagorean Numerology）
// ===========================================================================

/// 数义（1–9 与三个主数）
const Map<int, String> kNumberMeaning = {
  1: '开创、独立、自我主张',
  2: '合作、感应、成对之力',
  3: '表达、创造、社交',
  4: '结构、秩序、实干',
  5: '变化、自由、体验',
  6: '照顾、责任、家庭',
  7: '探求、内省、分析',
  8: '经营、权责、成就',
  9: '完成、博爱、放下',
  11: '直觉与启示（主数，兼具 2 的合作）',
  22: '大建造者（主数，兼具 4 的落实）',
  33: '教学与疗愈（主数，兼具 6 的责任）',
};

/// 主数：11 / 22 / 33 不再约简
const Set<int> kMasterNumbers = {11, 22, 33};

int _digitSum(int n) {
  var v = n;
  var s = 0;
  while (v > 0) {
    s += v % 10;
    v ~/= 10;
  }
  return s;
}

/// 约简到一位数或主数
int reduceNumber(int n) {
  var v = n;
  while (v > 9 && !kMasterNumbers.contains(v)) {
    v = _digitSum(v);
  }
  return v;
}

/// 数灵学本命
///
/// 只做**可由生日完全确定**的四项：生命灵数、生日数、成熟数、个人流年。
/// 表达数、灵魂冲动数需要拉丁字母姓名，中译名转拼音的映射不稳定，
/// 与其给一个可能错的数，不如不给。
ShushuResult numerology({
  required DateTime date,
  required String label,
  DateTime? today,
}) {
  final now = today ?? DateTime.now();

  final lifeRaw = _digitSum(date.year) +
      _digitSum(date.month) +
      _digitSum(date.day);
  final life = reduceNumber(lifeRaw);
  final birth = reduceNumber(date.day);
  final maturity = reduceNumber(life + birth);

  final personalYear = reduceNumber(
    reduceNumber(date.month) + reduceNumber(date.day) + reduceNumber(now.year),
  );
  final personalMonth = reduceNumber(
    personalYear + reduceNumber(now.month),
  );
  final personalDay = reduceNumber(
    personalMonth + reduceNumber(now.day),
  );

  String cycleOf(int y) => switch (y) {
        1 => '起手之年：宜开局、立名、动手',
        2 => '酝酿之年：宜合作、等待、修关系',
        3 => '舒展之年：宜表达、扩圈、露面',
        4 => '筑基之年：宜定规矩、置产、补短',
        5 => '变动之年：宜出行、转换、试新',
        6 => '承担之年：宜家事、承诺、修缮',
        7 => '内省之年：宜学习、退一步看',
        8 => '收成之年：宜谈钱、定权责、签约',
        9 => '了结之年：宜清账、告别、收尾',
        _ => '过渡之年',
      };

  return ShushuResult(
    kind: 'numerology',
    title: '数灵学',
    headline: '生命灵数 $life',
    subtitle: '$label · ${kNumberMeaning[life] ?? ''}',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '本命四数',
        rows: [
          ShushuRow('生命灵数', '$life · ${kNumberMeaning[life] ?? ''}',
              accent: true),
          ShushuRow('生日数', '$birth · ${kNumberMeaning[birth] ?? ''}'),
          ShushuRow('成熟数', '$maturity · ${kNumberMeaning[maturity] ?? ''}'),
          ShushuRow('算法', '生命灵数 = 年+月+日 各位相加后约简；'
              '11/22/33 为主数不再约简'),
        ],
        note: '生日数看天赋与本能，成熟数看中年以后的重心。',
      ),
      ShushuSection(
        title: '当前流年',
        rows: [
          ShushuRow('个人流年', '$personalYear · ${cycleOf(personalYear)}',
              accent: true),
          ShushuRow('个人流月', '$personalMonth'),
          ShushuRow('个人流日', '$personalDay'),
        ],
        note: '流年 = 出生月 + 出生日 + 当年年数，约简得之；'
            '九年一轮，第一年起手、第九年收尾。',
      ),
    ],
    disclaimer: '数灵学只用公历生日，不涉农历与节气。'
        '姓名相关数（表达数、灵魂冲动数）需拉丁字母姓名，本页不给。',
    aiContext: {
      'birth': label,
      'lifePath': life,
      'birthDay': birth,
      'maturity': maturity,
      'personalYear': personalYear,
    },
  );
}

// ===========================================================================
// 五、如尼（Elder Futhark）
// ===========================================================================

/// 二十四符：名 / 汉译 / 正位要义 / 逆位要义
const List<(String, String, String, String)> kRunes = [
  ('Fehu', '菲胡·家畜', '财物初聚，流动之富', '耗散、贪多失守'),
  ('Uruz', '乌鲁兹·野牛', '元气与耐力，硬扛', '蛮力误事、体虚'),
  ('Thurisaz', '苏里萨兹·巨刺', '关口与试炼，需谨慎', '冲动致伤、门未开'),
  ('Ansuz', '安苏兹·神息', '消息、言说、受教', '误传、空话'),
  ('Raidho', '莱多·骑行', '行程与秩序，按步走', '受阻、方向错'),
  ('Kenaz', '肯纳兹·火炬', '照亮、手艺、掌控', '火熄、创意枯'),
  ('Gebo', '盖博·赠礼', '交换与盟约，有来有往', '失衡、人情债'),
  ('Wunjo', '温约·喜悦', '顺遂与归属，心气通', '乐极生厌、孤立'),
  ('Hagalaz', '哈格拉兹·冰雹', '外力骤变，非人力可挡', '灾后重整'),
  ('Nauthiz', '瑙提兹·必需', '匮乏催逼，逼出办法', '困守、拖延'),
  ('Isa', '伊萨·冰', '静止待时，不动为上', '僵持过久'),
  ('Jera', '耶拉·年岁', '收成与周期，时候到了', '早收、白费力'),
  ('Eihwaz', '艾华兹·紫杉', '纵深与守护，耐得久', '根基动摇'),
  ('Perthro', '佩索·骰杯', '未知与机缘，命中有变', '沉溺、赌性'),
  ('Algiz', '阿尔吉兹·麋角', '护佑与警觉，守住界', '失防、误信'),
  ('Sowilo', '索维罗·日', '清明与胜势，光正照', '骄阳灼人、虚火'),
  ('Tiwaz', '提瓦兹·战神', '决断与担当，取义', '退缩、失准'),
  ('Berkano', '贝卡诺·桦', '生养与新生，渐长', '停滞、耗损'),
  ('Ehwaz', '艾华兹·马', '同行与迁移，配合得当', '不合拍、反复'),
  ('Mannaz', '曼纳兹·人', '自身与群体，认清位置', '自蔽、被裹挟'),
  ('Laguz', '拉古兹·水', '直觉与潜流，顺势', '泛滥、心乱'),
  ('Ingwaz', '英瓦兹·丰神', '蓄势与结胎，静待成', '憋而不发'),
  ('Dagaz', '达加兹·昼', '破晓与转机，一瞬明', '迟疑错过'),
  ('Othala', '欧萨拉·祖业', '家底与传承，有所本', '失根、守旧'),
];

/// 如尼三符阵
///
/// 三符对应「现状 / 阻因 / 走向」，每符另掷正逆位。
/// 抽法用线性同余，种子由调用方给（时间戳），保证同一次起课可复现。
ShushuResult runeCast({
  required int seed,
  String? question,
}) {
  final picked = <int>[];
  var s = seed.abs() % 2147483647;
  if (s == 0) s = 7;
  while (picked.length < 3) {
    s = (s * 48271) % 2147483647;
    final idx = s % 24;
    if (!picked.contains(idx)) picked.add(idx);
  }
  // 正逆位用另一路伪随机，避免与前三个索引相关
  s = (s * 48271) % 2147483647;
  final revs = <bool>[s % 2 == 0, (s ~/ 2) % 2 == 0, (s ~/ 4) % 2 == 0];

  const pos = ['现状', '阻因', '走向'];
  final rows = <ShushuRow>[];
  for (var i = 0; i < 3; i++) {
    final r = kRunes[picked[i]];
    final rev = revs[i];
    rows.add(
      ShushuRow(
        pos[i],
        '${r.$1}（${r.$2}）${rev ? ' · 逆位' : ' · 正位'}　'
        '${rev ? r.$4 : r.$3}',
        accent: i == 2,
      ),
    );
  }

  return ShushuResult(
    kind: 'rune',
    title: '如尼占卜',
    headline: '${kRunes[picked[2]].$1} · ${revs[2] ? '逆位' : '正位'}',
    subtitle: question == null || question.isEmpty ? '三符阵' : question,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '三符',
        rows: rows,
        note: '二十四符不重复抽取；正逆位各半。'
            '走向位不预示必然，只指出当前势头的落点。',
      ),
    ],
    disclaimer: '如尼是北欧字母体系，占断义为后世归纳。'
        '本页只给符义组合，不作时间断言。',
    aiContext: {
      'question': question ?? '',
      'runes': [
        for (var i = 0; i < 3; i++)
          {
            'pos': pos[i],
            'rune': kRunes[picked[i]].$1,
            'reversed': revs[i],
          },
      ],
    },
  );
}

// ===========================================================================
// 六、骰子占卜
// ===========================================================================

/// 行星骰（七政）
const List<(String, String)> kDicePlanets = [
  ('太阳', '自我、显扬、父与权威'),
  ('月亮', '情绪、家宅、母与养成'),
  ('水星', '言语、交易、往返'),
  ('金星', '情爱、审美、和合'),
  ('火星', '冲突、行动、切割'),
  ('木星', '扩张、机会、贵人'),
  ('土星', '限制、责任、迟成'),
];

/// 星座骰（十二宫）
const List<(String, String)> kDiceSigns = [
  ('白羊', '起手、争先、硬碰'),
  ('金牛', '稳守、积存、慢热'),
  ('双子', '多变、讯息、双臂'),
  ('巨蟹', '护巢、情绪、回望'),
  ('狮子', '亮相、慷慨、要面'),
  ('处女', '挑剔、校准、细务'),
  ('天秤', '权衡、结伴、讲理'),
  ('天蝎', '深挖、独占、转化'),
  ('射手', '远行、放言、求义'),
  ('摩羯', '经营、阶梯、耐守'),
  ('水瓶', '离群、革新、众议'),
  ('双鱼', '感受、消融、逃遁'),
];

/// 宫位骰（十二宫）
const List<String> kDiceHouses = [
  '命宫', '财帛', '兄弟', '田宅', '子女', '奴仆',
  '夫妻', '疾厄', '迁移', '官禄', '福德', '相貌',
];

/// 骰子占卜：行星 × 星座 × 宫位三重组合
///
/// 三颗骰各掷一次，分别回答「谁在动 / 以什么姿态 / 落在哪一领域」。
/// 组合数是 7×12×12 = 1008，足够散；不用单骰，单骰信息量太低。
ShushuResult diceCast({required int seed, String? question}) {
  var s = seed.abs() % 2147483647;
  if (s == 0) s = 11;
  int next() {
    s = (s * 48271) % 2147483647;
    return s;
  }

  final p = next() % 7;
  final sg = next() % 12;
  final h = next() % 12;
  final planet = kDicePlanets[p];
  final sign = kDiceSigns[sg];

  return ShushuResult(
    kind: 'dice',
    title: '骰子占卜',
    headline: '${planet.$1} · ${sign.$1} · ${kDiceHouses[h]}',
    subtitle: question == null || question.isEmpty ? '三重骰' : question,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '三骰',
        rows: [
          ShushuRow('行星骰', '${planet.$1} · ${planet.$2}', accent: true),
          ShushuRow('星座骰', '${sign.$1} · ${sign.$2}'),
          ShushuRow('宫位骰', '${kDiceHouses[h]}'),
        ],
        note: '行星问「哪股力在动」，星座问「以什么姿态」，宫位问「落在哪个领域」。',
      ),
      ShushuSection(
        title: '合看',
        rows: [
          ShushuRow(
            '一句话',
            '${planet.$1}以${sign.$1}的姿态落在${kDiceHouses[h]}',
            accent: true,
          ),
        ],
        note: '组合义需三者相参：行星是动力，星座是方式，宫位是场合。',
      ),
    ],
    disclaimer: '骰占属随机起课，本页只给组合取象，不作事件预测。',
    aiContext: {
      'question': question ?? '',
      'planet': planet.$1,
      'sign': sign.$1,
      'house': kDiceHouses[h],
    },
  );
}
