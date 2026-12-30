import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/core/smart_model_select.dart';
import 'package:mojing_app/remote/ai_api.dart';
import 'package:mojing_app/state/remote_config.dart';

MjSmartCandidate _c(String id, String label) =>
    MjSmartCandidate(id: id, label: label);

const _rich = MjSmartUserContext(loggedIn: true, points: 5000, neededPoints: 10);

void main() {
  setUp(MjSmartRuntime.instance.resetForTest);

  test('标准化命名：绝不展示「抗截断」字样，且 AiModel.fromJson 自动清理', () {
    expect(normalizeModelDisplayLabel('Gemini 3 Flash 抗截断'), 'Gemini 3 Flash');
    expect(normalizeModelDisplayLabel('抗截断-gemini-4-neon'), 'gemini-4-neon');
    expect(normalizeModelDisplayLabel('Gemini 3.1 Pro（备用）'), 'Gemini 3.1 Pro（备用）');
    final m = AiModel.fromJson({
      'id': '抗截断-gemini-3-flash|77625',
      'label': 'Gemini 3 Flash 抗截断',
    });
    expect(m.label.contains('抗截断'), isFalse);
    expect(m.label, 'Gemini 3 Flash');
  });

  test('主备递减梯度：主力 >（备用）>（备用2）>（备用3）', () {
    expect(parseBackupRank('gpt-6.1-sol|arcabox', 'GPT-6.1 Sol'), 0);
    expect(parseBackupRank('gpt-6.1-sol|xingchi', 'GPT-6.1 Sol（备用）'), 1);
    expect(parseBackupRank('gpt-6-1-sol|turborouter', 'GPT-6.1 Sol（备用2）'), 2);
    expect(parseBackupRank('gpt-6.1-sol|xxs', 'GPT-6.1 Sol（备用3）'), 3);

    final rules = MjSmartRules.parse({
      'baseScores': {
        'gpt-6.1-sol|arcabox': 88,
        'gpt-6.1-sol|xingchi': 88,
        'gpt-6-1-sol|turborouter': 88,
        'gpt-6.1-sol|xxs': 88,
      },
      'backupPenalty': 4,
      'backupStepPenalty': 2,
    });
    final ranked = rankSmartModels(
      [
        _c('gpt-6.1-sol|xxs', 'GPT-6.1 Sol（备用3）'),
        _c('gpt-6-1-sol|turborouter', 'GPT-6.1 Sol（备用2）'),
        _c('gpt-6.1-sol|xingchi', 'GPT-6.1 Sol（备用）'),
        _c('gpt-6.1-sol|arcabox', 'GPT-6.1 Sol'),
      ],
      scene: MjSmartScene.full,
      rules: rules,
      user: _rich,
    );
    expect(ranked.map((r) => r.backupRank).toList(), [0, 1, 2, 3]);
    expect(ranked[0].score, greaterThan(ranked[1].score));
    expect(ranked[1].score, greaterThan(ranked[2].score));
    expect(ranked[2].score, greaterThan(ranked[3].score));
  });

  test('纯元数据特征推断：未配置 traits 的新模型按规格与群组区分场景适配度', () {
    final pro = inferSmartTrait('gemini-3.1-pro|77625', 'Gemini 3.1 Pro', 'gemini', 84);
    final lite = inferSmartTrait('gemini-3.1-flash-lite|77625', 'Gemini 3.1 Flash Lite', 'gemini', 72);
    expect(pro.depth, greaterThan(lite.depth));
    expect(lite.speed, greaterThan(pro.speed));

    final rankedQuick = rankSmartModels(
      [
        _c('gemini-3.1-pro|77625', 'Gemini 3.1 Pro'),
        _c('gemini-3.1-flash-lite|77625', 'Gemini 3.1 Flash Lite'),
      ],
      scene: MjSmartScene.quick,
      user: _rich,
    );
    final rankedFull = rankSmartModels(
      [
        _c('gemini-3.1-pro|77625', 'Gemini 3.1 Pro'),
        _c('gemini-3.1-flash-lite|77625', 'Gemini 3.1 Flash Lite'),
      ],
      scene: MjSmartScene.full,
      user: _rich,
    );
    expect(rankedFull.first.id, 'gemini-3.1-pro|77625');
    expect(
      rankedQuick.firstWhere((r) => r.id.contains('lite')).sceneFit,
      greaterThan(rankedFull.firstWhere((r) => r.id.contains('lite')).sceneFit),
    );
  });

  test('中文推荐理由与按群组折叠排序', () {
    final ranked = rankSmartModels(
      [
        _c('claude-opus-4-5|speed4', 'Claude Opus 4.5'),
        _c('glm-5.4|antdigital', 'GLM 5.4'),
        _c('deepseek-v4-1-flash-1017|coarena', 'DeepSeek V4.1 Flash 1017'),
      ],
      scene: MjSmartScene.full,
      user: _rich,
    );
    expect(ranked.first.summary, contains('综合'));
    expect(ranked.first.summary, contains('分'));
    expect(ranked.first.reason, isNotEmpty);
    expect(ranked.first.tags, isNotEmpty);

    final grouped = groupRankedByGroup(ranked, MjSmartRules.defaults);
    expect(grouped.length, 3);
    expect(grouped.first.topScore, greaterThanOrEqualTo(grouped[1].topScore));

    final orderedRules = MjSmartRules.parse({
      'groupOrder': ['deepseek', 'glm', 'claude'],
    });
    final groupedOrdered = groupRankedByGroup(ranked, orderedRules);
    expect(groupedOrdered.map((g) => g.group).toList(), ['deepseek', 'glm', 'claude']);
  });

  test('云端热更新：smartSelect 新增展示与理由配置项均可热生效', () {
    final cfg = MjRemoteConfig.parse({
      'smartSelect': {
        'backupStepPenalty': 3,
        'topPreviewCount': 6,
        'defaultExpandedGroups': 3,
        'groupOrder': ['claude', 'chatgpt', 'deepseek'],
        'reasonLabels': {
          'full': '深度命理长文首选',
          'free': '零积分免费畅用',
        },
      },
    });
    final r = cfg.smartRules;
    expect(r.backupStepPenalty, 3);
    expect(r.topPreviewCount, 6);
    expect(r.defaultExpandedGroups, 3);
    expect(r.groupOrder, ['claude', 'chatgpt', 'deepseek']);
    expect(r.reasonLabels['full'], '深度命理长文首选');
    expect(r.reasonLabels['free'], '零积分免费畅用');
    // 未覆盖项保留默认
    expect(r.reasonLabels['quick'], MjSmartRules.defaultReasonLabels['quick']);
  });

  test('零测活红线：选模面板源码也不含任何测活逻辑', () {
    final picker = File('lib/widgets/model_picker.dart').readAsStringSync();
    for (final bad in ['/chat/completions', 'runtime-health', '/api/health', 'probe']) {
      expect(picker.contains(bad), isFalse, reason: bad);
    }
  });
}
