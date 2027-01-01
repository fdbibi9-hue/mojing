/// 从命盘自动识别可跳转知识库的关键词。
///
/// 紫微：十四主星按落宫跳《主星落宫》专题，余曜/辅星按关键词检索紫微典籍；
/// 八字：日主、十神、五行、藏干、大运等跳八字资料集检索。
library;

import '../engine/bazi/bazi_engine.dart';
import '../engine/iztro/constants.dart'
    show kEarthlyBranches, kHeavenlyStems, fixIndex;
import '../engine/types.dart';
import 'knowledge.dart';

class ChartKnowledgeTerm {
  const ChartKnowledgeTerm({
    required this.label,
    required this.subtitle,
    required this.kind,
    this.star,
    this.topic,
    this.datasetId,
    this.query,
  });

  final String label;
  final String subtitle;

  /// star = 紫微主星专题；dataset = 典籍检索
  final String kind;
  final String? star;
  final String? topic;
  final String? datasetId;
  final String? query;
}

List<ChartKnowledgeTerm> ziweiKnowledgeTerms(ZiweiChart chart) {
  final main = <String, ChartKnowledgeTerm>{};
  final auxiliary = <String, ChartKnowledgeTerm>{};
  for (final p in chart.palaces) {
    for (final s in p.stars) {
      final name = s.name.trim();
      if (name.isEmpty) continue;
      if (s.type == 'major' && kStarSlug.containsKey(name)) {
        main.putIfAbsent(
          name,
          () => ChartKnowledgeTerm(
            label: name,
            subtitle: '落${p.name} · 主星详解',
            kind: 'star',
            star: name,
            topic: topicKeyForPalaceName(p.name),
          ),
        );
      } else if (s.type != 'major') {
        auxiliary.putIfAbsent(
          name,
          () => ChartKnowledgeTerm(
            label: name,
            subtitle: '紫微知识库',
            kind: 'dataset',
            datasetId: 'ziwei',
            query: name,
          ),
        );
      }
    }
  }
  final out = <ChartKnowledgeTerm>[
    ...main.values,
    ...auxiliary.values,
  ];
  if (out.isEmpty) {
    return const [
      ChartKnowledgeTerm(
        label: '紫微斗数',
        subtitle: '打开紫微资料典籍',
        kind: 'dataset',
        datasetId: 'ziwei',
      ),
    ];
  }
  return out.take(16).toList();
}

List<ChartKnowledgeTerm> baziKnowledgeTerms(BaziChart chart) {
  final mgr = chart.dayMaster;
  final stem = kHeavenlyStems[fixIndex(mgr, 10)];
  final seen = <String>{};
  final out = <ChartKnowledgeTerm>[];
  void add(String label, String query, String subtitle) {
    if (!seen.add(label)) return;
    out.add(
      ChartKnowledgeTerm(
        label: label,
        subtitle: subtitle,
        kind: 'dataset',
        datasetId: 'bazi',
        query: query,
      ),
    );
  }

  add('日主$stem', stem, '日主天干');
  add('五行${chart.dayMasterElement}', chart.dayMasterElement, '五行喜忌');
  for (final p in chart.pillars) {
    final label = p.tenGod.label;
    if (label == '元男' || label == '元女' || label == '日主') continue;
    add(label, label, '十神');
  }
  add('藏干', '藏干', '地支藏干');
  for (final p in chart.pillars) {
    if (p.hiddenStems.isEmpty) continue;
    final b = kEarthlyBranches[fixIndex(p.branch)];
    add('$b藏干', b, '地支藏干');
    break;
  }
  add('大运', '大运', '大运流年');
  add('纳音', '纳音', '六十甲子纳音');
  return out.take(10).toList();
}
