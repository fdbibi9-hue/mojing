/// 六爻纳甲、梅花易数、卜卦、灵签。
///
/// 四门共用一套「八卦 → 六十四卦」底座：
/// - 八卦按**先天二进制**编号：乾7 兑6 离5 震4 巽3 坎2 艮1 坤0（阳爻记 1，自下而上）；
/// - 六十四卦名用「上卦+下卦」二维表，避免洛书/先天序混用导致错卦。
///
/// 六爻纳甲移植的是京房八宫体系：八宫卦序 → 世应 → 纳甲 → 六亲 → 六神。
/// 这套东西错一步全盘皆错，所以每一步都写清依据。
library;

import '../iztro/constants.dart' show fixIndex;
import 'models.dart';

// ===========================================================================
// 一、八卦与六十四卦
// ===========================================================================

/// 八卦二进制 → 名称（索引即 [trigramBitsToIndex] 的结果）
const List<String> kTrigramByBits = [
  '坤', '艮', '坎', '巽', '震', '离', '兑', '乾',
];

/// 六十四卦名：key = 上卦+下卦（如 '乾乾' → 乾为天）
///
/// 表格来源为通行《周易》卦名，按上卦行、下卦列排列。
const Map<String, String> kHexagramNames = {
  // 上卦 乾
  '乾乾': '乾为天', '乾兑': '天泽履', '乾离': '天火同人', '乾震': '天雷无妄',
  '乾巽': '天风姤', '乾坎': '天水讼', '乾艮': '天山遁', '乾坤': '天地否',
  // 上卦 兑
  '兑乾': '泽天夬', '兑兑': '兑为泽', '兑离': '泽火革', '兑震': '泽雷随',
  '兑巽': '泽风大过', '兑坎': '泽水困', '兑艮': '泽山咸', '兑坤': '泽地萃',
  // 上卦 离
  '离乾': '火天大有', '离兑': '火泽睽', '离离': '离为火', '离震': '火雷噬嗑',
  '离巽': '火风鼎', '离坎': '火水未济', '离艮': '火山旅', '离坤': '火地晋',
  // 上卦 震
  '震乾': '雷天大壮', '震兑': '雷泽归妹', '震离': '雷火丰', '震震': '震为雷',
  '震巽': '雷风恒', '震坎': '雷水解', '震艮': '雷山小过', '震坤': '雷地豫',
  // 上卦 巽
  '巽乾': '风天小畜', '巽兑': '风泽中孚', '巽离': '风火家人', '巽震': '风雷益',
  '巽巽': '巽为风', '巽坎': '风水涣', '巽艮': '风山渐', '巽坤': '风地观',
  // 上卦 坎
  '坎乾': '水天需', '坎兑': '水泽节', '坎离': '水火既济', '坎震': '水雷屯',
  '坎巽': '水风井', '坎坎': '坎为水', '坎艮': '水山蹇', '坎坤': '水地比',
  // 上卦 艮
  '艮乾': '山天大畜', '艮兑': '山泽损', '艮离': '山火贲', '艮震': '山雷颐',
  '艮巽': '山风蛊', '艮坎': '山水蒙', '艮艮': '艮为山', '艮坤': '山地剥',
  // 上卦 坤
  '坤乾': '地天泰', '坤兑': '地泽临', '坤离': '地火明夷', '坤震': '地雷复',
  '坤巽': '地风升', '坤坎': '地水师', '坤艮': '地山谦', '坤坤': '坤为地',
};

/// 取卦名
String hexagramName(String upper, String lower) =>
    kHexagramNames['$upper$lower'] ?? '$upper$lower卦';

/// 京房八宫：每宫八卦，顺序为
/// 本宫、一世、二世、三世、四世、五世、游魂、归魂。
const Map<String, List<String>> kEightPalaces = {
  '乾': ['乾为天', '天风姤', '天山遁', '天地否', '风地观', '山地剥', '火地晋', '火天大有'],
  '坎': ['坎为水', '水泽节', '水雷屯', '水火既济', '泽火革', '雷火丰', '地火明夷', '地水师'],
  '艮': ['艮为山', '山火贲', '山天大畜', '山泽损', '火泽睽', '天泽履', '风泽中孚', '风山渐'],
  '震': ['震为雷', '雷地豫', '雷水解', '雷风恒', '地风升', '水风井', '泽风大过', '泽雷随'],
  '巽': ['巽为风', '风天小畜', '风火家人', '风雷益', '天雷无妄', '火雷噬嗑', '山雷颐', '山风蛊'],
  '离': ['离为火', '火山旅', '火风鼎', '火水未济', '山水蒙', '风水涣', '天水讼', '天火同人'],
  '坤': ['坤为地', '地雷复', '地泽临', '地天泰', '雷天大壮', '泽天夬', '水天需', '水地比'],
  '兑': ['兑为泽', '泽水困', '泽地萃', '泽山咸', '水山蹇', '地山谦', '雷山小过', '雷泽归妹'],
};

/// 八宫卦序 → 世爻位置（自下而上 1–6）
const List<int> _palaceShiPositions = [6, 1, 2, 3, 4, 5, 4, 3];

/// 宫五行
const Map<String, String> kPalaceElement = {
  '乾': '金', '兑': '金', '离': '火', '震': '木',
  '巽': '木', '坎': '水', '艮': '土', '坤': '土',
};

/// 纳甲表：八卦 → [内卦三爻, 外卦三爻] 的干支
const Map<String, List<String>> kNaJia = {
  '乾': ['甲子', '甲寅', '甲辰', '壬午', '壬申', '壬戌'],
  '坎': ['戊寅', '戊辰', '戊午', '戊申', '戊戌', '戊子'],
  '艮': ['丙辰', '丙午', '丙申', '丙戌', '丙子', '丙寅'],
  '震': ['庚子', '庚寅', '庚辰', '庚午', '庚申', '庚戌'],
  '巽': ['辛丑', '辛亥', '辛酉', '辛未', '辛巳', '辛卯'],
  '离': ['己卯', '己丑', '己亥', '己酉', '己未', '己巳'],
  '坤': ['乙未', '乙巳', '乙卯', '癸丑', '癸亥', '癸酉'],
  '兑': ['丁巳', '丁卯', '丁丑', '丁亥', '丁酉', '丁未'],
};

/// 地支五行
const Map<String, String> kBranchElement = {
  '子': '水', '丑': '土', '寅': '木', '卯': '木', '辰': '土', '巳': '火',
  '午': '火', '未': '土', '申': '金', '酉': '金', '戌': '土', '亥': '水',
};

/// 五行生：木→火→土→金→水→木
const Map<String, String> kGenerates = {
  '木': '火', '火': '土', '土': '金', '金': '水', '水': '木',
};

/// 五行克：木克土、土克水、水克火、火克金、金克木
const Map<String, String> kOvercomes = {
  '木': '土', '土': '水', '水': '火', '火': '金', '金': '木',
};

/// 六亲：以宫五行为「我」
String relationOf(String palaceElement, String lineElement) {
  if (palaceElement == lineElement) return '兄弟';
  if (kGenerates[palaceElement] == lineElement) return '子孙';
  if (kOvercomes[palaceElement] == lineElement) return '妻财';
  if (kOvercomes[lineElement] == palaceElement) return '官鬼';
  return '父母';
}

/// 六神（按日干起，自初爻向上）
const List<String> kSixBeasts = ['青龙', '朱雀', '勾陈', '腾蛇', '白虎', '玄武'];

/// 日干 → 初爻六神索引
int beastStartOf(int dayStem) {
  const table = [0, 0, 1, 1, 2, 3, 4, 4, 5, 5];
  return table[fixIndex(dayStem, 10)];
}

// ===========================================================================
// 二、六爻纳甲
// ===========================================================================

/// 一次六爻排盘
class SixYaoCast {
  const SixYaoCast({
    required this.name,
    required this.palace,
    required this.palaceElement,
    required this.shiPosition,
    required this.yingPosition,
    required this.lines,
    required this.movingPositions,
    required this.changedName,
  });

  final String name;
  final String palace;
  final String palaceElement;
  final int shiPosition;
  final int yingPosition;
  final List<YaoLine> lines;
  final List<int> movingPositions;

  /// 变卦名（无动爻时为空）
  final String changedName;
}

/// 六爻排盘。
///
/// [yangLines]：自下而上 6 个布尔值（true=阳）
/// [moving]：动爻位置集合（1–6）
/// [dayStem]：日干索引，用于起六神
SixYaoCast castSixYao({
  required List<bool> yangLines,
  required Set<int> moving,
  required int dayStem,
  required String questionDateLabel,
}) {
  if (yangLines.length != 6) {
    throw ShushuException('六爻需要 6 个爻位，收到 ${yangLines.length}');
  }

  final lower = kTrigramByBits[
      trigramBitsToIndex([yangLines[0], yangLines[1], yangLines[2]])];
  final upper = kTrigramByBits[
      trigramBitsToIndex([yangLines[3], yangLines[4], yangLines[5]])];
  final name = hexagramName(upper, lower);

  // 定宫、定世应
  var palace = '乾';
  var shiPos = 6;
  var found = false;
  for (final entry in kEightPalaces.entries) {
    final idx = entry.value.indexOf(name);
    if (idx >= 0) {
      palace = entry.key;
      shiPos = _palaceShiPositions[idx];
      found = true;
      break;
    }
  }
  if (!found) {
    // 理论上 64 卦全在八宫内；覆盖不全说明表有缺口，必须显式报错
    throw ShushuException('八宫表未收录 $name，卦名表可能有缺口');
  }

  final yingPos = fixIndex(shiPos - 1 + 3, 6) + 1;
  final el = kPalaceElement[palace] ?? '土';

  // 纳甲：下卦取内三爻、上卦取外三爻
  final lowerNaJia = kNaJia[lower]!;
  final upperNaJia = kNaJia[upper]!;
  final ganZhiOfLine = <String>[
    lowerNaJia[0], lowerNaJia[1], lowerNaJia[2],
    upperNaJia[3], upperNaJia[4], upperNaJia[5],
  ];

  final beastStart = beastStartOf(dayStem);
  final lines = <YaoLine>[];
  for (var i = 0; i < 6; i++) {
    final gz = ganZhiOfLine[i];
    final branch = gz.substring(1, 2);
    final lineEl = kBranchElement[branch] ?? '土';
    lines.add(
      YaoLine(
        yang: yangLines[i],
        moving: moving.contains(i + 1),
        position: i + 1,
        ganZhi: gz,
        relation: relationOf(el, lineEl),
        beast: kSixBeasts[fixIndex(beastStart + i, 6)],
      ),
    );
  }

  // 变卦：动爻取反
  String changedName = '';
  if (moving.isNotEmpty) {
    final flipped = List<bool>.from(yangLines);
    for (final p in moving) {
      flipped[p - 1] = !flipped[p - 1];
    }
    final l2 = kTrigramByBits[
        trigramBitsToIndex([flipped[0], flipped[1], flipped[2]])];
    final u2 = kTrigramByBits[
        trigramBitsToIndex([flipped[3], flipped[4], flipped[5]])];
    changedName = hexagramName(u2, l2);
  }

  return SixYaoCast(
    name: name,
    palace: palace,
    palaceElement: el,
    shiPosition: shiPos,
    yingPosition: yingPos,
    lines: lines,
    movingPositions: moving.toList()..sort(),
    changedName: changedName,
  );
}

/// 摇钱起卦：三枚铜钱，字为阳、背为阴。
///
/// 一背两字 = 单（阳）；两背一字 = 拆（阴）；三背 = 重（阳动）；三字 = 交（阴动）。
/// 由「背面数」得到该爻阴阳与是否动。
({bool yang, bool moving}) lineFromCoins(int backs) {
  switch (backs) {
    case 0:
      return (yang: false, moving: true); // 三字：交（阴动）
    case 1:
      return (yang: true, moving: false); // 一背：单（阳）
    case 2:
      return (yang: false, moving: false); // 两背：拆（阴）
    default:
      return (yang: true, moving: true); // 三背：重（阳动）
  }
}

/// 组装成 `ShushuResult`
ShushuResult sixYaoResult({
  required SixYaoCast cast,
  required String dateLabel,
}) {
  final movingText = cast.movingPositions.isEmpty
      ? '静卦'
      : '动爻 ${cast.movingPositions.join('、')}';

  return ShushuResult(
    kind: 'liuyao',
    title: '六爻纳甲',
    headline: cast.changedName.isEmpty
        ? '${cast.name} · 静卦'
        : '${cast.name} 之 ${cast.changedName}',
    subtitle: '$movingText · ${cast.palace}宫（${cast.palaceElement}）',
    diagram: ShushuDiagram.hexagram,
    lines: cast.lines,
    sections: [
      ShushuSection(
        title: '卦体',
        rows: [
          ShushuRow('本卦', cast.name, accent: true),
          ShushuRow('变卦', cast.changedName.isEmpty ? '无（静卦）' : cast.changedName),
          ShushuRow('所属宫', '${cast.palace}宫 · ${cast.palaceElement}'),
          ShushuRow('世应', '世${cast.shiPosition}爻 / 应${cast.yingPosition}爻'),
        ],
      ),
      ShushuSection(
        title: '六爻纳甲',
        columns: 1,
        rows: [
          for (var i = 5; i >= 0; i--)
            ShushuRow(
              '${i + 1}爻${cast.lines[i].moving ? '（动）' : ''}',
              '${cast.lines[i].yang ? '▅▅▅▅▅' : '▅▅ ▅▅'}  '
                  '${cast.lines[i].ganZhi} · ${cast.lines[i].relation} · '
                  '${cast.lines[i].beast}',
              accent: cast.lines[i].moving,
            ),
        ],
      ),
    ],
    disclaimer: '纳甲采京房八宫体系，六神按日干起。'
        '断卦仍要看用神旺衰与日月建，本页只出盘面，不作吉凶断言。',
    aiContext: {
      'date': dateLabel,
      'hexagram': cast.name,
      'changed': cast.changedName,
      'palace': '${cast.palace}宫',
      'shi': cast.shiPosition,
      'ying': cast.yingPosition,
      'moving': cast.movingPositions,
      'lines': cast.lines.map((l) => l.toJson()).toList(),
    },
  );
}

// ===========================================================================
// 三、梅花易数
// ===========================================================================

/// 梅花易数起卦（时间起卦法）。
///
/// 上卦 =（年支数 + 月 + 日）÷ 8 取余
/// 下卦 =（年支数 + 月 + 日 + 时支数）÷ 8 取余
/// 动爻 =（年支数 + 月 + 日 + 时支数）÷ 6 取余
///
/// 余 0 按 8 或 6 计（取坤、取上爻）。
ShushuResult meihuaByTime({
  required int yearBranch,
  required int lunarMonth,
  required int lunarDay,
  required int hourBranch,
  required String dateLabel,
}) {
  if (lunarMonth < 1 || lunarMonth > 12) {
    throw ShushuException('农历月份须 1–12，收到 $lunarMonth');
  }
  if (lunarDay < 1 || lunarDay > 30) {
    throw ShushuException('农历日须 1–30，收到 $lunarDay');
  }

  final yearNum = fixIndex(yearBranch) + 1;
  final hourNum = fixIndex(hourBranch) + 1;

  final upSum = yearNum + lunarMonth + lunarDay;
  final lowSum = upSum + hourNum;

  final upIdx = upSum % 8 == 0 ? 8 : upSum % 8;
  final lowIdx = lowSum % 8 == 0 ? 8 : lowSum % 8;
  final movePos = lowSum % 6 == 0 ? 6 : lowSum % 6;

  // 先天卦数：乾1 兑2 离3 震4 巽5 坎6 艮7 坤8
  const numberToTrigram = ['坤', '乾', '兑', '离', '震', '巽', '坎', '艮'];
  final upName = numberToTrigram[upIdx % 8];
  final lowName = numberToTrigram[lowIdx % 8];

  final benName = hexagramName(upName, lowName);

  // 动爻在下卦（1–3）则下卦为用，反之为体
  final bodyIsLower = movePos > 3;
  final bodyName = bodyIsLower ? lowName : upName;
  final useName = bodyIsLower ? upName : lowName;

  // 互卦：取二三四爻为下、三四五爻为上
  final bits = <bool>[
    for (var i = 0; i < 3; i++) _trigramBits(lowName)[i],
    for (var i = 0; i < 3; i++) _trigramBits(upName)[i],
  ];
  final huLower = kTrigramByBits[
      trigramBitsToIndex([bits[1], bits[2], bits[3]])];
  final huUpper = kTrigramByBits[
      trigramBitsToIndex([bits[2], bits[3], bits[4]])];
  final huName = hexagramName(huUpper, huLower);

  // 变卦：动爻取反
  final flipped = List<bool>.from(bits);
  flipped[movePos - 1] = !flipped[movePos - 1];
  final bLower = kTrigramByBits[
      trigramBitsToIndex([flipped[0], flipped[1], flipped[2]])];
  final bUpper = kTrigramByBits[
      trigramBitsToIndex([flipped[3], flipped[4], flipped[5]])];
  final bianName = hexagramName(bUpper, bLower);

  const trigramElement = {
    '乾': '金', '兑': '金', '离': '火', '震': '木',
    '巽': '木', '坎': '水', '艮': '土', '坤': '土',
  };
  final bodyEl = trigramElement[bodyName]!;
  final useEl = trigramElement[useName]!;

  String relation;
  if (bodyEl == useEl) {
    relation = '体用比和';
  } else if (kGenerates[useEl] == bodyEl) {
    relation = '用生体';
  } else if (kGenerates[bodyEl] == useEl) {
    relation = '体生用';
  } else if (kOvercomes[useEl] == bodyEl) {
    relation = '用克体';
  } else {
    relation = '体克用';
  }

  return ShushuResult(
    kind: 'meihua',
    title: '梅花易数',
    headline: '$benName · 动$movePos爻',
    subtitle: '体$bodyName（$bodyEl） 用$useName（$useEl） · $relation',
    diagram: ShushuDiagram.hexagram,
    lines: [
      for (var i = 0; i < 6; i++)
        YaoLine(
          yang: bits[i],
          moving: i + 1 == movePos,
          position: i + 1,
        ),
    ],
    sections: [
      ShushuSection(
        title: '四卦',
        rows: [
          ShushuRow('本卦', benName, accent: true),
          ShushuRow('互卦', huName),
          ShushuRow('变卦', bianName),
          ShushuRow('动爻', '第 $movePos 爻'),
        ],
      ),
      ShushuSection(
        title: '体用',
        rows: [
          ShushuRow('体卦', '$bodyName · $bodyEl'),
          ShushuRow('用卦', '$useName · $useEl'),
          ShushuRow('生克', relation, accent: true),
        ],
        note: '体卦为己、用卦为事。体宜旺相、不宜受克；'
            '体生用为泄气，用生体为得助。',
      ),
    ],
    disclaimer: '梅花以时间起卦，重体用生克与卦气旺衰。'
        '本页给卦与生克关系，不断具体事应。',
    aiContext: {
      'date': dateLabel,
      'ben': benName,
      'hu': huName,
      'bian': bianName,
      'movePos': movePos,
      'body': '$bodyName($bodyEl)',
      'use': '$useName($useEl)',
      'relation': relation,
    },
  );
}

/// 取三爻二进制（自下而上）
List<bool> _trigramBits(String name) {
  final idx = kTrigramByBits.indexOf(name);
  final v = idx < 0 ? 0 : idx;
  return [for (var i = 0; i < 3; i++) (v & (1 << i)) != 0];
}

// ===========================================================================
// 四、灵签
// ===========================================================================

/// 签等
enum LingQianGrade {
  shangShang('上上'),
  shang('上吉'),
  zhong('中平'),
  xia('下下');

  const LingQianGrade(this.label);
  final String label;
}

/// 抽签结果（签文正文走服务器，本地只定签号与签等）
class LingQianDraw {
  const LingQianDraw({
    required this.number,
    required this.grade,
    required this.method,
  });

  /// 第几签（1–100，不同签筒总数不同，由调用方传入上限）
  final int number;
  final LingQianGrade grade;

  /// 抽签方式说明
  final String method;

  Map<String, dynamic> toJson() => {
        'number': number,
        'grade': grade.label,
        'method': method,
      };
}

/// 由种子抽签。
///
/// [total] 签筒总数；[seed] 用时间或用户操作生成的种子。
/// 签等按 1:3:4:2 的比例分布（上上 10%、上吉 30%、中平 40%、下下 20%），
/// 这是常见的签筒配比，不用均匀分布——均匀会让"上上签"过于廉价。
LingQianDraw drawLingQian({
  required int total,
  required int seed,
  String method = '心念专注后点击抽取',
}) {
  if (total <= 0) {
    throw ShushuException('签筒总数必须大于 0，收到 $total');
  }
  final n = (seed.abs() % total) + 1;
  final r = (seed.abs() ~/ 7) % 10;
  final grade = r < 1
      ? LingQianGrade.shangShang
      : r < 4
          ? LingQianGrade.shang
          : r < 8
              ? LingQianGrade.zhong
              : LingQianGrade.xia;
  return LingQianDraw(number: n, grade: grade, method: method);
}
