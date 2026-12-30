import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/core/smart_model_select.dart';
import 'package:mojing_app/state/remote_config.dart';

MjSmartCandidate c(String id, String label) =>
    MjSmartCandidate(id: id, label: label);

final all = <MjSmartCandidate>[
  const MjSmartCandidate(id: '__smart__', label: '智能', smart: true),
  c('claude-opus-4-5|speed4', 'Claude Opus 4.5'),
  c('claude-sonnet-4-5|speed4', 'Claude Sonnet 4.5'),
  c('gpt-6.2-sol|arcabox', 'GPT 6.2 Sol'),
  c('glm-5.4|antdigital', 'GLM 5.4'),
  c('gemini-3.5-flash-lite|gemini', 'Gemini 3.5 Flash Lite'),
  c('deepseek-v4-1-flash-1017|coarena', 'DeepSeek V4.1 Flash 1017'),
  c('deepseek-flash|sensenova', 'DeepSeek V4.1 Flash 0731'),
  c('freecode/free|freecode', 'DeepSeek V4.1 Flash 0731（备用）'),
  c('milionseek/deepseek-v4.1-flash-free|milionseek', 'DeepSeek v4.1 1017（备用）'),
  c('opencode-zen-free/deepseek-v4.1-flash-free|opencode', 'DeepSeek V4.1 Flash 1214'),
  c('opencode-zen-free/big-pickle|opencode', 'Big Pickle'),
  c('glm-4.6v-flash|zhipu-free', 'GLM 4.6V Flash'),
];

final freeOnly = all
    .where((m) =>
        m.smart ||
        smartGroupOf(m.id, MjSmartRules.defaults) == 'deepseek' ||
        smartGroupOf(m.id, MjSmartRules.defaults) == 'other_cn')
    .toList();

const rich = MjSmartUserContext(loggedIn: true, points: 5000, neededPoints: 10);

void main() {
  setUp(MjSmartRuntime.instance.resetForTest);

  test('过滤：智能入口、纯视觉模型、停用模型不参与评分', () {
    final rules = MjSmartRules.parse({
      'disabled': ['opencode-zen-free/big-pickle|opencode'],
    });
    final ranked = rankSmartModels(all,
        scene: MjSmartScene.quick, rules: rules, user: rich);
    final ids = ranked.map((r) => r.id).toList();
    expect(ids, isNot(contains('__smart__')));
    expect(ids.any((id) => id.contains('glm-4.6v-flash')), isFalse);
    expect(ids, isNot(contains('opencode-zen-free/big-pickle|opencode')));
    expect(ranked.length, all.length - 3);
    for (final r in ranked) {
      expect(r.score, inInclusiveRange(0, 100));
    }
  });

  test('群组：清单只含免费群组时，只在免费群组里选', () {
    final ranked = rankSmartModels(freeOnly,
        scene: MjSmartScene.full,
        user: const MjSmartUserContext(loggedIn: false));
    expect(ranked, isNotEmpty);
    for (final r in ranked) {
      expect(['deepseek', 'other_cn'], contains(r.group));
    }
  });

  test('积分：游客 / 低积分时免费高能群组获得加分', () {
    final low = rankSmartModels(all,
        scene: MjSmartScene.quick,
        user: const MjSmartUserContext(loggedIn: true, points: 0));
    final hi = rankSmartModels(all, scene: MjSmartScene.quick, user: rich);
    double gs(List<MjSmartScore> l, String id) =>
        l.firstWhere((r) => r.id == id).groupScore;
    const ds = 'deepseek-v4-1-flash-1017|coarena';
    expect(gs(low, ds), greaterThan(gs(hi, ds)));
    expect(gs(low, 'claude-opus-4-5|speed4'),
        lessThan(gs(hi, 'claude-opus-4-5|speed4')));
  });

  test('积分充足且已解锁高阶群组：详批偏向高阶深度模型', () {
    final ranked =
        rankSmartModels(all, scene: MjSmartScene.full, user: rich);
    expect(['claude', 'chatgpt'], contains(ranked.first.group));
  });

  test('场景：简评偏速度，详批偏深度，排序随场景变化', () {
    final quick =
        rankSmartModels(all, scene: MjSmartScene.quick, user: rich);
    final full = rankSmartModels(all, scene: MjSmartScene.full, user: rich);
    double fit(List<MjSmartScore> l, String id) =>
        l.firstWhere((r) => r.id == id).sceneFit;
    const lite = 'gemini-3.5-flash-lite|gemini';
    const opus = 'claude-opus-4-5|speed4';
    expect(fit(quick, lite), greaterThan(fit(full, lite)));
    expect(fit(full, opus), greaterThan(fit(quick, opus)));
    int pos(List<MjSmartScore> l, String id) =>
        l.indexWhere((r) => r.id == id);
    expect(pos(quick, lite), lessThan(pos(full, lite)));
    // 追问与综合创意也能正常排序
    for (final s in [MjSmartScene.followUp, MjSmartScene.creative]) {
      expect(rankSmartModels(all, scene: s, user: rich), isNotEmpty);
    }
  });

  test('主备：同梯队备用模型排在主模型之后', () {
    final ranked = rankSmartModels(freeOnly,
        scene: MjSmartScene.quick,
        user: const MjSmartUserContext(loggedIn: true, points: 100));
    final ids = ranked.map((r) => r.id).toList();
    final main = ids.indexOf('deepseek-flash|sensenova');
    expect(main, greaterThanOrEqualTo(0));
    expect(ids.indexOf('freecode/free|freecode'), greaterThan(main));
    expect(ids.indexOf('milionseek/deepseek-v4.1-flash-free|milionseek'),
        greaterThan(main));
    expect(ranked.firstWhere((r) => r.id == 'freecode/free|freecode').backup,
        isTrue);
  });

  test('被动冷却：真实失败后降分顺延到下一位，成功或到期后恢复', () {
    final rt = MjSmartRuntime.instance;
    final before =
        rankSmartModels(all, scene: MjSmartScene.full, user: rich);
    final top = before.first.id;
    final second = before[1].id;
    final now = DateTime(2026, 12, 28, 12);
    rt.markFailure(top, now: now);
    final after = rankSmartModels(all,
        scene: MjSmartScene.full,
        user: rich,
        cooldowns: rt.cooldowns,
        now: now.add(const Duration(minutes: 1)));
    expect(after.first.id, second);
    expect(after.firstWhere((r) => r.id == top).cooling, isTrue);
    final expired = rankSmartModels(all,
        scene: MjSmartScene.full,
        user: rich,
        cooldowns: rt.cooldowns,
        now: now.add(const Duration(minutes: 6)));
    expect(expired.first.id, top);
    rt.markSuccess(top);
    final recovered = rankSmartModels(all,
        scene: MjSmartScene.full,
        user: rich,
        cooldowns: rt.cooldowns,
        now: now.add(const Duration(minutes: 1)));
    expect(recovered.first.id, top);
  });

  test('云端动态配置可调整基础分与群组权重，非法字段沿用本地兜底', () {
    final rules = MjSmartRules.parse({
      'baseScores': {'opencode-zen-free/big-pickle|opencode': 100},
      'groups': {
        'other_cn': {'weight': 100},
      },
      'backupPenalty': 'bad',
    });
    expect(rules.backupPenalty, MjSmartRules.defaults.backupPenalty);
    final ranked = rankSmartModels(freeOnly,
        scene: MjSmartScene.quick, rules: rules, user: rich);
    expect(ranked.first.id, 'opencode-zen-free/big-pickle|opencode');
    final cfg = MjRemoteConfig.parse({
      'smartSelect': {'cooldownMinutes': 9},
    });
    expect(cfg.smartRules.cooldownMinutes, 9);
    expect(MjRemoteConfig.parse({'schema': 1}).smartRules.cooldownMinutes,
        MjSmartRules.defaults.cooldownMinutes);
  });

  test('零测活：评分引擎源码不含任何网络调用', () {
    final src = File('lib/core/smart_model_select.dart').readAsStringSync();
    for (final bad in [
      'HttpClient',
      'package:http',
      'getJson',
      'postText',
      'health',
      '/ping',
      'probe',
    ]) {
      expect(src.contains(bad), isFalse, reason: bad);
    }
    final api = File('lib/remote/ai_api.dart').readAsStringSync();
    expect(api.contains('runtime-health'), isFalse);
    expect(api.contains('/api/health'), isFalse);
  });
}
