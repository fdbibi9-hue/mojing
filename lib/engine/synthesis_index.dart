/// 四张指数卡：缘分 / 复合 / 公事 / 朋友。
///
/// 综合页 02 区原本放「紫微卜卦」入口，用户口径改为四个指数——因为卜卦
/// 是「问一件事」，而这里需要的是「一份命盘在四类关系上的底色」，两者不是一回事。
///
/// 指数不是拍脑袋的百分比，而是**宫位强度加权**：
/// 每一类关系指定三到四个宫位与权重，用 `palaceStrength`（本宫 1.0 /
/// 对宫 0.5 / 三方 0.3 + 六吉六煞 + 空宫借星）算出原始分，
/// 再线性映射到 0–100，并列出参与计算的宫位与主星，便于复核。
///
/// 分数是相对量：同一个人不同类别的比较有意义，
/// 跨人比较意义有限——不同命盘的主星分布本来就不可比。
library;

import 'synthesis.dart';
import 'types.dart';

/// 四类关系
enum IndexKind {
  /// 缘分：能不能遇见、遇见了有没有感觉
  affinity,

  /// 复合：断了的能不能接上
  reunion,

  /// 共事：合作、共事、上下级
  business,

  /// 朋友：平辈、同侪、日常往来的支撑
  friend,

  /// 亲情：原生家庭与家族支持
  kinship,

  /// 贵人：长辈、上司与关键机会的引荐
  mentor,
}

extension IndexKindLabel on IndexKind {
  String get label => switch (this) {
        IndexKind.affinity => '缘分指数',
        IndexKind.reunion => '复合指数',
        IndexKind.business => '共事指数',
        IndexKind.friend => '朋友指数',
        IndexKind.kinship => '亲情指数',
        IndexKind.mentor => '贵人指数',
      };

  String get en => switch (this) {
        IndexKind.affinity => 'AFFINITY',
        IndexKind.reunion => 'REUNION',
        IndexKind.business => 'AFFAIRS',
        IndexKind.friend => 'FRIENDSHIP',
        IndexKind.kinship => 'KINSHIP',
        IndexKind.mentor => 'MENTOR',
      };

  String get blurb => switch (this) {
        IndexKind.affinity => '看遇见的质量：夫妻宫的底色、福德的感受力、迁移的场合。',
        IndexKind.reunion => '看断后能否接上：夫妻宫与命宫的拉力，煞忌与化忌的阻力。',
        IndexKind.business => '看共事的顺手程度：官禄的格局、财帛的分账、命宫的主见。',
        IndexKind.friend => '看同侪的支撑：仆役的往来、迁移的场合、兄弟的平辈缘。',
        IndexKind.kinship => '看家人的托举：父母的照拂、兄弟的手足、田宅的安稳。',
        IndexKind.mentor => '看关键时刻的提携：迁移的机缘、官禄的平台、父母与福德的福气。',
      };

  /// 宫位与权重（权重和 = 1.0）
  List<(String, double)> get weights => switch (this) {
        IndexKind.affinity => [('夫妻', 0.45), ('福德', 0.25), ('迁移', 0.15), ('子女', 0.15)],
        IndexKind.reunion => [('夫妻', 0.40), ('命宫', 0.25), ('福德', 0.20), ('迁移', 0.15)],
        IndexKind.business => [('官禄', 0.45), ('财帛', 0.30), ('命宫', 0.25)],
        IndexKind.friend => [('仆役', 0.45), ('迁移', 0.30), ('兄弟', 0.25)],
        IndexKind.kinship => [('父母', 0.35), ('兄弟', 0.35), ('田宅', 0.30)],
        IndexKind.mentor => [('迁移', 0.35), ('官禄', 0.30), ('福德', 0.20), ('父母', 0.15)],
      };
}

/// 指数结果
class IndexResult {
  const IndexResult({
    required this.kind,
    required this.score,
    required this.headline,
    required this.rows,
    required this.note,
  });

  final IndexKind kind;

  /// 0–100
  final int score;
  final String headline;

  /// 每一行：宫位 · 主星 · 分项得分
  final List<({String palace, String stars, int part})> rows;
  final String note;

  String get grade => score >= 80
      ? '厚'
      : score >= 65
          ? '稳'
          : score >= 50
              ? '平'
              : score >= 35
                  ? '薄'
                  : '弱';
}

/// 算一张指数
///
/// 原始分 = Σ 宫位强度 × 权重；再按 `50 + raw × 11` 映射到 0–100。
/// 11 这个系数是这样定的：单宫强度常态落在 −0.5…2.6，
/// 加权后多在 −0.4…2.4，×11 刚好铺满 5…96，不至于人人满分或人人不及格。
IndexResult buildIndex({
  required ZiweiChart chart,
  required IndexKind kind,
}) {
  var raw = 0.0;
  final rows = <({String palace, String stars, int part})>[];

  for (final (name, w) in kind.weights) {
    final p = palaceByName(chart, name);
    if (p == null) continue;
    final s = palaceStrength(chart, p);
    raw += s * w;
    final majors = p.stars
        .where((x) => x.type == 'major')
        .map((x) => '${x.name}${x.brightnessRaw?.label ?? ''}')
        .join('、');
    rows.add((
      palace: name,
      stars: majors.isEmpty ? '空宫（借对宫）' : majors,
      part: (50 + s * 11).round().clamp(5, 98),
    ));
  }

  // 四化的方向性修正：化禄在夫妻/福德，缘分更实；化忌在夫妻，复合更阻
  final hua = flyingHua(chart, palaceByName(chart, '命宫') ?? chart.palaces.first);
  final jiTo = hua.where((h) => h.hua == '忌').map((h) => h.to.name).toSet();
  final luTo = hua.where((h) => h.hua == '禄').map((h) => h.to.name).toSet();
  if (kind == IndexKind.affinity || kind == IndexKind.reunion) {
    if (jiTo.contains('夫妻')) raw -= 0.35;
    if (luTo.contains('夫妻')) raw += 0.30;
    if (jiTo.contains('福德')) raw -= 0.15;
  }
  if (kind == IndexKind.business) {
    if (jiTo.contains('官禄')) raw -= 0.35;
    if (luTo.contains('官禄')) raw += 0.30;
  }
  if (kind == IndexKind.friend) {
    if (jiTo.contains('仆役')) raw -= 0.30;
    if (luTo.contains('仆役')) raw += 0.25;
  }
  if (kind == IndexKind.kinship) {
    if (jiTo.contains('父母')) raw -= 0.30;
    if (luTo.contains('父母')) raw += 0.25;
  }
  if (kind == IndexKind.mentor) {
    if (jiTo.contains('迁移')) raw -= 0.30;
    if (luTo.contains('迁移')) raw += 0.25;
  }

  final score = (50 + raw * 11).round().clamp(5, 98);

  final String topName;
  if (rows.isEmpty) {
    topName = '无宫可算';
  } else {
    var best = rows.first;
    for (final r in rows) {
      if (r.part > best.part) best = r;
    }
    topName = best.palace;
  }

  return IndexResult(
    kind: kind,
    score: score,
    headline: '${kind.label} $score · ${score >= 65 ? '偏厚' : score >= 50 ? '中平' : '偏薄'}（$topName最得力）',
    rows: rows,
    note: '权重：${kind.weights.map((e) => '${e.$1} ${(e.$2 * 100).round()}%').join(' / ')}；'
        '宫位强度含本宫、对宫、三方与六吉六煞，空宫借对宫。'
        '分数是同一个人内部的相对量，不作跨人比较。',
  );
}
