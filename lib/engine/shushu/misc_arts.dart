/// 杂占类：小六壬、姓名五格、MBTI、合盘。
///
/// 这四门算法都短，但都容易"看起来对、其实错"，所以每一条规则都写明出处。
/// 相术与解梦不放这里——它们需要图像或语义理解，本地只能做输入收集，
/// 结论必须由服务器模型给，见 `pages/shushu_workbench_page.dart` 的 AI 分支。
library;

import '../bazi/bazi_engine.dart';
import '../iztro/constants.dart' show fixIndex;
import 'models.dart';

// ===========================================================================
// 一、小六壬
// ===========================================================================

/// 六神
const List<String> kXiaoLiuRen = ['大安', '留连', '速喜', '赤口', '小吉', '空亡'];

/// 六神的简要性味（详细断辞交给 AI）
const Map<String, String> kXiaoLiuRenBrief = {
  '大安': '身未动，事在静中',
  '留连': '事多拖延，反复未决',
  '速喜': '事有速应，宜急不宜缓',
  '赤口': '口舌是非，争讼之象',
  '小吉': '小有和合，渐次得成',
  '空亡': '落空之象，宜退不宜进',
};

/// 小六壬起课：寅上起月、月上起日、日上起时。
///
/// [lunarMonth] 正月为 1；[lunarDay] 初一为 1；[hourBranch] 时辰地支索引。
ShushuResult xiaoLiuRen({
  required int lunarMonth,
  required int lunarDay,
  required int hourBranch,
  required String dateLabel,
}) {
  if (lunarMonth < 1 || lunarMonth > 12) {
    throw ShushuException('月份须 1–12，收到 $lunarMonth');
  }
  if (lunarDay < 1 || lunarDay > 30) {
    throw ShushuException('日须 1–30，收到 $lunarDay');
  }

  final m = fixIndex(lunarMonth - 1, 6);
  final d = fixIndex(m + lunarDay - 1, 6);
  final h = fixIndex(d + fixIndex(hourBranch), 6);

  final monthGod = kXiaoLiuRen[m];
  final dayGod = kXiaoLiuRen[d];
  final hourGod = kXiaoLiuRen[h];

  return ShushuResult(
    kind: 'xiaoliuren',
    title: '小六壬',
    headline: '时落$hourGod',
    subtitle: '月$monthGod · 日$dayGod · 时$hourGod',
    sections: [
      ShushuSection(
        title: '三宫',
        rows: [
          ShushuRow('月宫', '$monthGod · ${kXiaoLiuRenBrief[monthGod]}'),
          ShushuRow('日宫', '$dayGod · ${kXiaoLiuRenBrief[dayGod]}'),
          ShushuRow(
            '时宫',
            '$hourGod · ${kXiaoLiuRenBrief[hourGod]}',
            accent: true,
          ),
        ],
        note: '以时宫断当前事，月宫为背景、日宫为过程。',
      ),
    ],
    disclaimer: '小六壬以农历月日时起课，寅上起月。'
        '各派在"月上起日"的起点上略有分歧，本页取通行法。',
    aiContext: {
      'date': dateLabel,
      'monthGod': monthGod,
      'dayGod': dayGod,
      'hourGod': hourGod,
    },
  );
}

// ===========================================================================
// 二、姓名五格
// ===========================================================================

/// 81 数理中的吉数（通行表）
const Set<int> kLuckyNumbers = {
  1, 3, 5, 6, 7, 8, 11, 13, 15, 16, 17, 18, 21, 23, 24, 25,
  29, 31, 32, 33, 35, 37, 39, 41, 45, 47, 48, 52, 57, 61,
  63, 65, 67, 68, 81,
};

/// 数理 → 五行（1-2 木、3-4 火、5-6 土、7-8 金、9-10 水，超过 10 取尾数）
String elementOfNumber(int n) {
  var v = n % 10;
  if (v == 0) v = 10;
  if (v <= 2) return '木';
  if (v <= 4) return '火';
  if (v <= 6) return '土';
  if (v <= 8) return '金';
  return '水';
}

/// 姓名五格
///
/// **笔画必须由用户输入**：本地不内置笔画字典。
/// 内置字典一旦有错字，用户会拿到错误结论却无从发现；
/// 让用户按自己认可的字典填，至少口径是透明的。
ShushuResult nameWuGe({
  required List<int> surnameStrokes,
  required List<int> givenStrokes,
  required String displayName,
}) {
  if (surnameStrokes.isEmpty) {
    throw ShushuException('姓氏至少一个字');
  }
  if (givenStrokes.isEmpty) {
    throw ShushuException('名至少一个字');
  }
  if ([...surnameStrokes, ...givenStrokes].any((s) => s <= 0)) {
    throw ShushuException('笔画必须为正整数');
  }

  final sSum = surnameStrokes.reduce((a, b) => a + b);
  final gSum = givenStrokes.reduce((a, b) => a + b);

  // 单姓 / 复姓、单名 / 双名，公式不同
  final singleSurname = surnameStrokes.length == 1;
  final singleGiven = givenStrokes.length == 1;

  final tian = singleSurname ? sSum + 1 : sSum;
  final ren = singleSurname
      ? surnameStrokes.first + givenStrokes.first
      : surnameStrokes.last + givenStrokes.first;
  final di = singleGiven ? givenStrokes.first + 1 : gSum;
  final wai = singleSurname && singleGiven
      ? 2
      : (singleSurname ? givenStrokes.last + 1 : gSum + 1);
  final zong = sSum + gSum;

  String mark(int n) => kLuckyNumbers.contains(n % 81 == 0 ? 81 : n % 81)
      ? '吉'
      : '平/凶';

  final rows = <ShushuRow>[
    ShushuRow('天格', '$tian · ${elementOfNumber(tian)} · ${mark(tian)}'),
    ShushuRow('人格', '$ren · ${elementOfNumber(ren)} · ${mark(ren)}', accent: true),
    ShushuRow('地格', '$di · ${elementOfNumber(di)} · ${mark(di)}'),
    ShushuRow('外格', '$wai · ${elementOfNumber(wai)} · ${mark(wai)}'),
    ShushuRow('总格', '$zong · ${elementOfNumber(zong)} · ${mark(zong)}'),
  ];

  final sanCai =
      '${elementOfNumber(tian)}${elementOfNumber(ren)}${elementOfNumber(di)}';

  return ShushuResult(
    kind: 'name',
    title: '姓名五格',
    headline: '$displayName · 三才 $sanCai',
    subtitle: '总格 $zong',
    sections: [
      ShushuSection(title: '五格', rows: rows),
      ShushuSection(
        title: '三才',
        rows: [
          ShushuRow('三才配置', sanCai, accent: true),
          ShushuRow(
            '说明',
            '天人地三才以相生为顺、相克为逆；具体配置的吉凶另有专表。',
          ),
        ],
      ),
    ],
    disclaimer: '笔画以用户所填为准（本地不内置笔画字典，避免错漏无从发现）。'
        '数理吉凶采通行 81 数表，只标吉/平凶，不逐条附断语。',
    aiContext: {
      'name': displayName,
      'tian': tian,
      'ren': ren,
      'di': di,
      'wai': wai,
      'zong': zong,
      'sanCai': sanCai,
    },
  );
}

// ===========================================================================
// 三、MBTI
// ===========================================================================

/// 四个维度
const List<(String, String, String)> kMbtiDims = [
  ('E', 'I', '外倾 / 内倾'),
  ('S', 'N', '实感 / 直觉'),
  ('T', 'F', '思考 / 情感'),
  ('J', 'P', '判断 / 感知'),
];

/// 由四维得分判定类型。
///
/// [scores]：每维一个 −N…+N 的整数，负数偏前一字母、正数偏后一字母。
String mbtiFromScores(List<int> scores) {
  if (scores.length != 4) {
    throw ShushuException('MBTI 需要 4 个维度得分，收到 ${scores.length}');
  }
  final b = StringBuffer();
  for (var i = 0; i < 4; i++) {
    b.write(scores[i] <= 0 ? kMbtiDims[i].$1 : kMbtiDims[i].$2);
  }
  return b.toString();
}

/// MBTI 结果
ShushuResult mbtiResult({
  required List<int> scores,
  required Map<String, String> brief,
}) {
  final type = mbtiFromScores(scores);
  final rows = <ShushuRow>[];
  for (var i = 0; i < 4; i++) {
    final (a, b, label) = kMbtiDims[i];
    final s = scores[i];
    rows.add(
      ShushuRow(
        label,
        '${s <= 0 ? a : b}　（偏 ${s.abs()}）',
        accent: s.abs() >= 3,
      ),
    );
  }

  return ShushuResult(
    kind: 'mbti',
    title: 'MBTI',
    headline: type,
    subtitle: brief[type] ?? '四维倾向组合',
    sections: [
      ShushuSection(title: '四维', rows: rows),
      if (brief[type] != null)
        ShushuSection(
          title: '类型概述',
          rows: [ShushuRow('$type', brief[type]!)],
        ),
    ],
    disclaimer: 'MBTI 是倾向量表而非诊断工具，结果随状态波动。'
        '本页只做倾向计分，不作人格判定。',
    aiContext: {'type': type, 'scores': scores},
  );
}

// ===========================================================================
// 四、合盘（八字层面）
// ===========================================================================

/// 地支六合
const Map<String, String> kLiuHe = {
  '子': '丑', '丑': '子', '寅': '亥', '亥': '寅',
  '卯': '戌', '戌': '卯', '辰': '酉', '酉': '辰',
  '巳': '申', '申': '巳', '午': '未', '未': '午',
};

/// 地支六冲（相隔六位）
const Map<String, String> kLiuChong = {
  '子': '午', '午': '子', '丑': '未', '未': '丑',
  '寅': '申', '申': '寅', '卯': '酉', '酉': '卯',
  '辰': '戌', '戌': '辰', '巳': '亥', '亥': '巳',
};

/// 八字合盘：五行互补 + 日支关系 + 年支关系。
///
/// 只做**可复核的三项**：五行互补度、日支六合/冲、年支六合/冲。
/// 不做"婚配吉凶"结论——那是把统计当命定，越界了。
ShushuResult heMing({
  required BaziChart a,
  required BaziChart b,
  required String labelA,
  required String labelB,
}) {
  // 五行互补：一方所缺，另一方是否偏旺
  double complement(BaziChart x, BaziChart y) {
    var score = 0.0;
    x.elementCounts.forEach((el, v) {
      if (v < 1.0) {
        score += (y.elementCounts[el] ?? 0);
      }
    });
    return score;
  }

  final ca = complement(a, b);
  final cb = complement(b, a);

  final dayRelation = _branchRelation(a.day.branchName, b.day.branchName);
  final yearRelation = _branchRelation(a.year.branchName, b.year.branchName);

  return ShushuResult(
    kind: 'heming',
    title: '合盘',
    headline: '日支$dayRelation',
    subtitle: '$labelA × $labelB',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '两人日主',
        rows: [
          ShushuRow(
            labelA,
            '${a.day.ganZhi} · ${a.dayMasterElement}'
                '（${a.fourPillars.join(' ')}）',
          ),
          ShushuRow(
            labelB,
            '${b.day.ganZhi} · ${b.dayMasterElement}'
                '（${b.fourPillars.join(' ')}）',
          ),
        ],
      ),
      ShushuSection(
        title: '互补度',
        rows: [
          ShushuRow('$labelA 得 $labelB 补', ca.toStringAsFixed(1)),
          ShushuRow('$labelB 得 $labelA 补', cb.toStringAsFixed(1)),
          ShushuRow(
            '偏向',
            ca > cb
                ? '$labelA 更受益'
                : ca < cb
                    ? '$labelB 更受益'
                    : '大致均衡',
            accent: true,
          ),
        ],
        note: '算法：一方某五行偏弱（<1.0）时，累加另一方该五行的权重。'
            '数值是相对量，不是吉凶分数。',
      ),
      ShushuSection(
        title: '支的关系',
        rows: [
          ShushuRow('日支', dayRelation, accent: dayRelation != '无合无冲'),
          ShushuRow('年支', yearRelation),
        ],
        note: '六合主吸引与黏合，六冲主摩擦与变动。'
            '只列关系，不判定好坏——冲也常是互相推动。',
      ),
    ],
    disclaimer: '合盘只做五行互补与支的关系，不做婚配吉凶结论。'
        '两人相处取决于具体处境，命理只提供一种观察角度。',
    aiContext: {
      'a': a.toJson(),
      'b': b.toJson(),
      'dayRelation': dayRelation,
      'yearRelation': yearRelation,
      'complementAB': ca,
      'complementBA': cb,
    },
  );
}

String _branchRelation(String x, String y) {
  if (kLiuHe[x] == y) return '六合';
  if (kLiuChong[x] == y) return '六冲';
  if (x == y) return '同支';
  return '无合无冲';
}
