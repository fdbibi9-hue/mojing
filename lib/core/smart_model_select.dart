/// 纯评分无测活智能选模：群组感知 + 多维评分 + 主备梯度 + 被动失败冷却。
///
/// 全程零测活：本文件只做纯本地计算，不发任何网络请求；
/// 冷却只来自真实用户解读请求的成功 / 失败结果（被动记录），
/// 绝不发起任何测试对话或连通性检测。
///
/// 全部评分权重、场景比例、群组权重、主备递减惩罚、冷却时长、推荐理由文案与
/// 选模面板展示参数均可通过服务端 `/api/app/remote-config` 的 `smartSelect`
/// 字段云端热更新，本地保留完整兜底（[MjSmartRules.defaults]）。
library;

/// 使用场景。
enum MjSmartScene {
  /// 简评（快速解读）：偏重速度与流畅稳定
  quick('quick', '简评'),

  /// 详批（完整解读）：偏重长文深度与古文 / 术数推理
  full('full', '详批'),

  /// 追问 / 日常：偏重响应流畅与上下文连贯
  followUp('followUp', '追问'),

  /// 综合创意 / 西玄等术数：偏重表达丰富与跨体系联想
  creative('creative', '综合创意');

  const MjSmartScene(this.key, this.label);
  final String key;
  final String label;

  static MjSmartScene fromKey(String key) =>
      MjSmartScene.values.firstWhere((s) => s.key == key, orElse: () => quick);
}

/// 参与评分的一个模型（来自服务端按群组过滤后的 `/api/models` 清单）。
class MjSmartCandidate {
  const MjSmartCandidate({
    required this.id,
    required this.label,
    this.smart = false,
    this.enabled = true,
  });

  final String id;
  final String label;
  final bool smart;
  final bool enabled;
}

/// 用户当前状态（只读本地已知信息，不额外联网）。
class MjSmartUserContext {
  const MjSmartUserContext({
    this.loggedIn = false,
    this.points,
    this.neededPoints,
  });

  final bool loggedIn;

  /// 当前积分余额；未知为 null
  final double? points;

  /// 本次解读所需积分；未知为 null
  final double? neededPoints;

  /// 游客或积分不足以支付本次解读：免费高能群组获得实用加分。
  bool get lowPoints {
    if (!loggedIn) return true;
    final p = points;
    if (p == null) return false;
    final need = neededPoints ?? 0;
    return p <= 0 || (need > 0 && p < need);
  }
}

/// 标准化模型展示名：清理杂乱前缀/后缀（例如绝不展示「抗截断」三字）。
String normalizeModelDisplayLabel(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return s;
  s = s
      .replaceAll(RegExp(r'抗截断[\-\s_·]*'), '')
      .replaceAll(RegExp(r'[\-\s_·]*抗截断'), '')
      .replaceAll('抗截断', '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
  return s.isEmpty ? raw.trim() : s;
}

/// 解析模型备用顺位：0 = 主力模型，1 = （备用），2 = （备用2），3 = （备用3）…
int parseBackupRank(String id, String label) {
  final m = RegExp(r'[（(]\s*备用(\d*)\s*[）)]').firstMatch(label);
  if (m != null) {
    final digits = m.group(1) ?? '';
    if (digits.isEmpty) return 1;
    final n = int.tryParse(digits) ?? 1;
    return n < 1 ? 1 : n;
  }
  if (label.contains('备用')) return 1;
  if (id.startsWith('freecode/') || id.startsWith('milionseek/')) return 1;
  return 0;
}

/// 单个模型的评分结果。
class MjSmartScore {
  const MjSmartScore({
    required this.id,
    required this.label,
    required this.group,
    required this.groupName,
    required this.score,
    required this.base,
    required this.sceneFit,
    required this.groupScore,
    required this.backup,
    required this.cooling,
    this.backupRank = 0,
    this.reason = '',
    this.tags = const [],
  });

  final String id;
  final String label;
  final String group;
  final String groupName;

  /// 综合评分 0–100
  final int score;
  final double base;
  final double sceneFit;
  final double groupScore;
  final bool backup;
  final bool cooling;

  /// 备用顺位：0 为主力，1 为（备用），2 为（备用2），以此类推
  final int backupRank;

  /// 面向用户的中文推荐理由（如「详批长文优选」「免费群组优选」）
  final String reason;

  /// 精炼中文标签列表（群组、推荐理由、主力/备用/暂避）
  final List<String> tags;

  /// 评分摘要，如「综合 94 分 · 详批长文优选」
  String get summary =>
      reason.isEmpty ? '综合 $score 分 · $groupName 群组' : '综合 $score 分 · $reason';

  /// 展示用短说明，如「DeepSeek 群组 · 备用」
  String get note {
    final b = backupRank >= 2
        ? ' · 备用$backupRank'
        : (backup ? ' · 备用' : '');
    final cool = cooling ? ' · 暂避' : '';
    return '$groupName 群组$b$cool';
  }
}

/// 按群组归类后的评分分组（用于模型选择面板折叠展示）。
class MjSmartRankedGroup {
  const MjSmartRankedGroup({
    required this.group,
    required this.groupName,
    required this.tier,
    required this.topScore,
    required this.items,
  });

  final String group;
  final String groupName;
  final String tier;
  final int topScore;
  final List<MjSmartScore> items;
}

class MjSmartGroupRule {
  const MjSmartGroupRule(this.name, this.weight, this.tier);
  final String name;

  /// 群组权重 0–100
  final double weight;

  /// free / standard / premium
  final String tier;
}

class MjSmartTrait {
  const MjSmartTrait(this.speed, this.depth, this.classic, this.stability);
  final double speed;
  final double depth;
  final double classic;
  final double stability;
}

/// 智能选模规则（支持云端 `smartSelect` 全量热更新）。
class MjSmartRules {
  const MjSmartRules({
    required this.enabled,
    required this.cooldownMinutes,
    required this.cooldownPenalty,
    required this.backupPenalty,
    this.backupStepPenalty = 2,
    required this.defaultBaseScore,
    required this.weights,
    required this.sceneMix,
    required this.freeGroups,
    required this.groups,
    required this.modelGroups,
    required this.baseScores,
    required this.traits,
    required this.visionOnly,
    required this.disabled,
    required this.lowPointsFreeBonus,
    required this.lowPointsPremiumPenalty,
    required this.richPremiumBonus,
    this.topPreviewCount = 5,
    this.defaultExpandedGroups = 2,
    this.groupOrder = const [],
    this.reasonLabels = defaultReasonLabels,
  });

  final bool enabled;
  final int cooldownMinutes;
  final double cooldownPenalty;
  final double backupPenalty;

  /// 第 2、第 3 备用顺位每递增一档的额外微调扣分
  final double backupStepPenalty;
  final double defaultBaseScore;

  /// 场景 → {base, scene, group} 三项权重
  final Map<String, Map<String, double>> weights;

  /// 场景 → {speed, depth, classic, stability} 混合比例
  final Map<String, Map<String, double>> sceneMix;
  final List<String> freeGroups;
  final Map<String, MjSmartGroupRule> groups;
  final Map<String, String> modelGroups;
  final Map<String, double> baseScores;
  final Map<String, MjSmartTrait> traits;
  final List<String> visionOnly;
  final List<String> disabled;
  final double lowPointsFreeBonus;
  final double lowPointsPremiumPenalty;
  final double richPremiumBonus;

  /// 选模面板「智能推荐」可展开预览的前 N 名顺位数量（3–8）
  final int topPreviewCount;

  /// 选模面板默认展开的高分群组数（1–6）
  final int defaultExpandedGroups;

  /// 可选的群组展示先后顺序（空则按群组内最高分降序自动排）
  final List<String> groupOrder;

  /// 可云端热更新的推荐理由文案
  final Map<String, String> reasonLabels;

  static const Map<String, String> defaultReasonLabels = {
    'quick': '简评流畅优选',
    'full': '详批长文优选',
    'followUp': '追问连贯优选',
    'creative': '创意表达优选',
    'free': '免费群组优选',
    'primary': '高分主力优选',
    'backup': '顺位备用通道',
    'cooling': '暂避冷却中',
  };

  static const MjSmartRules defaults = MjSmartRules(
    enabled: true,
    cooldownMinutes: 5,
    cooldownPenalty: 30,
    backupPenalty: 4,
    backupStepPenalty: 2,
    defaultBaseScore: 62,
    weights: {
      'quick': {'base': 0.35, 'scene': 0.40, 'group': 0.25},
      'full': {'base': 0.42, 'scene': 0.38, 'group': 0.20},
      'followUp': {'base': 0.30, 'scene': 0.45, 'group': 0.25},
      'creative': {'base': 0.38, 'scene': 0.40, 'group': 0.22},
    },
    sceneMix: {
      'quick': {'speed': 0.55, 'stability': 0.35, 'depth': 0.10},
      'full': {'depth': 0.60, 'classic': 0.30, 'stability': 0.10},
      'followUp': {'speed': 0.60, 'stability': 0.30, 'depth': 0.10},
      'creative': {'depth': 0.45, 'classic': 0.35, 'speed': 0.20},
    },
    freeGroups: ['deepseek', 'other_cn'],
    groups: {
      'claude': MjSmartGroupRule('Claude', 92, 'premium'),
      'chatgpt': MjSmartGroupRule('ChatGPT', 90, 'premium'),
      'kimi': MjSmartGroupRule('Kimi', 84, 'standard'),
      'glm': MjSmartGroupRule('GLM', 84, 'standard'),
      'qwen': MjSmartGroupRule('千问', 78, 'standard'),
      'gemini': MjSmartGroupRule('Gemini', 77, 'standard'),
      'minimax': MjSmartGroupRule('MiniMax', 76, 'standard'),
      'deepseek': MjSmartGroupRule('DeepSeek', 74, 'free'),
      'other_cn': MjSmartGroupRule('其他模型', 70, 'free'),
      'mimo': MjSmartGroupRule('Mimo', 68, 'standard'),
      'hunyuan': MjSmartGroupRule('混元', 68, 'standard'),
    },
    modelGroups: {
      'kimi-k3.1-pro|antdigital': 'kimi',
      'qwen4-max|antdigital': 'qwen',
      'minimax-m4|antdigital': 'minimax',
      'glm-5.4|antdigital': 'glm',
      '@cf/qwen/qwen3.8-27b|cloudflare': 'qwen',
      'claude-opus-4-5|speed4': 'claude',
      'claude-sonnet-4-5|speed4': 'claude',
      'claude-haiku-5-5|xxs': 'claude',
      '抗截断-gemini-4-neon|77625': 'gemini',
      'gemini-3.8-flash|gemini': 'gemini',
      'gemini-3.6-flash|gemini': 'gemini',
      'gemini-3.5-flash-lite|gemini': 'gemini',
      'deepseek-v4-1-flash-1017|coarena': 'deepseek',
      'deepseek-flash|sensenova': 'deepseek',
      'opencode-zen-free/deepseek-v4.1-flash-free|opencode': 'deepseek',
      'freecode/free|freecode': 'deepseek',
      'milionseek/deepseek-v4.1-flash-free|milionseek': 'deepseek',
      'opencode-zen-free/mimo-v2.6-flash-free|opencode': 'mimo',
      'opencode-zen-free/hy4-flash-free|opencode': 'hunyuan',
      'glm-5.3|sensenova': 'glm',
      'kimi-k3|sensenova': 'kimi',
      'gpt-6.3-astra|arcabox': 'chatgpt',
      'gpt-6.1-sol|arcabox': 'chatgpt',
      'gpt-6.2-sol|arcabox': 'chatgpt',
      'opencode-zen-free/big-pickle|opencode': 'other_cn',
      'opencode-zen-free/iceman-free|opencode': 'other_cn',
      'opencode-zen-free/nemotron-3.5-super-vl-free|opencode': 'other_cn',
      'opencode-zen-free/nemotron-3.5-lightning-free|opencode': 'other_cn',
      'opencode-zen-free/flint-v1.1-free|opencode': 'other_cn',
    },
    baseScores: {
      'claude-opus-5-5|turborouter': 98,
      'claude-opus-5|turborouter': 97,
      'gpt-6.3-astra|arcabox': 97,
      'claude-fable-5-2|turborouter': 96,
      'claude-opus-4-8|turborouter': 96,
      'gpt-6.2-sol|arcabox': 96,
      'gpt-6.3-astra|turborouter': 96,
      'gpt-6.3-astra|xingchi': 96,
      'gpt-6.3-astra|xxs': 96,
      '抗截断-gemini-4-neon|77625': 96,
      'claude-fable-5-1|turborouter': 95,
      'claude-opus-4-7|turborouter': 95,
      'gemini-4-neon|77625': 95,
      'gpt-6.2-sol|turborouter': 95,
      'gpt-6.2-sol|xxs': 95,
      'claude-fable-5|turborouter': 94,
      'claude-opus-4-6|turborouter': 94,
      'gemini-4-h|77625': 94,
      'gpt-6.2-astra|turborouter': 94,
      'claude-opus-4-5|speed4': 93,
      'gpt-6-sol|turborouter': 93,
      'gpt-6.1-sol|arcabox': 93,
      '抗截断-gemini-4-h|77625': 93,
      'claude-sonnet-5-5|turborouter': 92,
      'gemini-helium|77625': 92,
      'gpt-6-1-sol|turborouter': 92,
      'gpt-6-astra|turborouter': 92,
      'gpt-6.1-sol|xingchi': 92,
      'gpt-6.1-sol|xxs': 92,
      'claude-sonnet-5|turborouter': 91,
      'glm-5.4|antdigital': 91,
      '抗截断-gemini-helium|77625': 91,
      'claude-sonnet-4-6|turborouter': 90,
      'gemini-3.8-flash|gemini': 90,
      'kimi-k3.1-pro|antdigital': 90,
      'claude-sonnet-4-5|speed4': 89,
      'gemini-3.8-flash|77625': 89,
      'qwen4-max|antdigital': 89,
      '抗截断-gemini-3.8-flash|77625': 89,
      'gemini-3.6-flash|gemini': 88,
      'gpt-5.6-sol|turborouter': 88,
      'gpt-6-1-terra|turborouter': 88,
      'minimax-m4|antdigital': 88,
      'opencode-zen-free/deepseek-v4.1-flash-free|opencode': 88,
      'DeepSeek-V4.1-Flash|amd_radeon': 87,
      'deepseek-v4-1-flash-1017|coarena': 87,
      'deepseek-v4.1-flash-1214|xxs': 87,
      'gemini-3.1-pro|77625': 87,
      'gemini-3.6-flash|77625': 87,
      'glm-5.3|sensenova': 87,
      'kimi-k3|sensenova': 87,
      'deepseek-flash|sensenova': 86,
      'deepseek-v4.1-flash|turborouter': 86,
      'gemini-3.1-pro|speed4': 86,
      'x-deepseek-v4.1-flash|77625': 86,
      '抗截断-gemini-3.1-pro|77625': 86,
      '0z-deepseek-v4.1-flash|77625': 85,
      'deepseek-v4.1-flash|speed4': 85,
      'freecode/free|freecode': 85,
      'claude-haiku-5-5|xxs': 84,
      'milionseek/deepseek-v4.1-flash-free|milionseek': 84,
      'claude-haiku-5-5|turborouter': 83,
      'gemini-3.1-flash|77625': 83,
      'gpt-5.6-terra|turborouter': 83,
      'Qwen4-35B-A3B|amd_radeon': 82,
      'gemini-3.5-flash-lite|gemini': 82,
      'gpt-6-luna|turborouter': 82,
      'qwen4-35b|xxs': 82,
      'gemini-2.5-pro|speed4': 81,
      'gemini-3-flash|77625': 81,
      'gemini-3.5-flash-lite|77625': 81,
      'gpt-6-luna|xxs': 81,
      'DeepSeek-V4-Flash|amd_radeon': 80,
      'gemini-3-flash|speed4': 80,
      'step-5-preview|xxs': 80,
      '抗截断-gemini-3-flash|77625': 80,
      'GLM-5.3-Flash|amd_radeon': 78,
      'Hy4.1-flash|amd_radeon': 78,
      'Qwen3.8-Flash-Next|amd_radeon': 78,
      'claude-haiku-4-5|turborouter': 78,
      'gpt-5.6-luna|turborouter': 78,
      'minimax-m3.1-flash|xxs': 78,
      'glm-5.3-flash|xxs': 77,
      '@cf/qwen/qwen3.8-27b|cloudflare': 76,
      'gemini-3.1-flash-lite|77625': 76,
      'opencode-zen-free/hy4-flash-free|opencode': 76,
      'opencode-zen-free/mimo-v2.6-flash-free|opencode': 76,
      'MiMo-V2.6-Flash|amd_radeon': 75,
      'Qwen3.8-27B|amd_radeon': 75,
      'Gemma-4-31B-IT|amd_radeon': 72,
    },
    traits: {
      'claude-opus-4-5|speed4': MjSmartTrait(55, 98, 88, 86),
      'claude-sonnet-4-5|speed4': MjSmartTrait(66, 95, 86, 88),
      'gpt-6.2-sol|arcabox': MjSmartTrait(60, 94, 80, 82),
      'gpt-6.3-astra|arcabox': MjSmartTrait(64, 92, 80, 82),
      'gpt-6.1-sol|arcabox': MjSmartTrait(66, 88, 78, 82),
      'kimi-k3.1-pro|antdigital': MjSmartTrait(68, 88, 92, 84),
      'kimi-k3|sensenova': MjSmartTrait(72, 82, 90, 82),
      'glm-5.4|antdigital': MjSmartTrait(72, 84, 94, 84),
      'glm-5.3|sensenova': MjSmartTrait(76, 78, 92, 82),
      'qwen4-max|antdigital': MjSmartTrait(74, 84, 86, 84),
      'minimax-m4|antdigital': MjSmartTrait(76, 82, 82, 84),
      'opencode-zen-free/deepseek-v4.1-flash-free|opencode':
          MjSmartTrait(84, 78, 82, 86),
      'deepseek-v4-1-flash-1017|coarena': MjSmartTrait(86, 74, 80, 84),
      'deepseek-flash|sensenova': MjSmartTrait(88, 72, 80, 84),
      'freecode/free|freecode': MjSmartTrait(84, 70, 78, 78),
      'milionseek/deepseek-v4.1-flash-free|milionseek':
          MjSmartTrait(84, 70, 78, 78),
      'gemini-3.8-flash|gemini': MjSmartTrait(84, 76, 70, 82),
      'gemini-3.6-flash|gemini': MjSmartTrait(86, 72, 68, 82),
      'gemini-3.5-flash-lite|gemini': MjSmartTrait(94, 58, 62, 82),
      'claude-haiku-5-5|xxs': MjSmartTrait(90, 70, 74, 86),
      '抗截断-gemini-4-neon|77625': MjSmartTrait(74, 76, 70, 92),
      'opencode-zen-free/hy4-flash-free|opencode': MjSmartTrait(88, 64, 72, 78),
      'opencode-zen-free/mimo-v2.6-flash-free|opencode':
          MjSmartTrait(88, 62, 70, 78),
      '@cf/qwen/qwen3.8-27b|cloudflare': MjSmartTrait(80, 64, 74, 76),
      'opencode-zen-free/big-pickle|opencode': MjSmartTrait(80, 66, 66, 76),
      'opencode-zen-free/nemotron-3.5-super-vl-free|opencode':
          MjSmartTrait(78, 66, 62, 76),
      'opencode-zen-free/iceman-free|opencode': MjSmartTrait(80, 64, 62, 76),
      'opencode-zen-free/nemotron-3.5-lightning-free|opencode':
          MjSmartTrait(86, 60, 60, 76),
      'opencode-zen-free/flint-v1.1-free|opencode':
          MjSmartTrait(82, 60, 60, 74),
    },
    visionOnly: ['glm-4.6v-flash'],
    disabled: [],
    lowPointsFreeBonus: 12,
    lowPointsPremiumPenalty: 6,
    richPremiumBonus: 6,
    topPreviewCount: 5,
    defaultExpandedGroups: 2,
    groupOrder: [],
    reasonLabels: defaultReasonLabels,
  );

  /// 用云端 `smartSelect` 覆盖本地默认；缺失或非法字段逐项沿用默认。
  static MjSmartRules parse(dynamic raw, {MjSmartRules base = defaults}) {
    if (raw is! Map) return base;
    final j = Map<String, dynamic>.from(raw);
    double num_(dynamic v, double d) =>
        v is num ? v.toDouble() : (v is String ? double.tryParse(v) ?? d : d);
    Map<String, double> nums(dynamic v, Map<String, double> d) {
      if (v is! Map) return d;
      final out = Map<String, double>.from(d);
      v.forEach((k, val) {
        final n = num_(val, double.nan);
        if (!n.isNaN) out['$k'] = n;
      });
      return out;
    }

    Map<String, Map<String, double>> nested(
        dynamic v, Map<String, Map<String, double>> d) {
      if (v is! Map) return d;
      final out = {
        for (final e in d.entries) e.key: Map<String, double>.from(e.value)
      };
      v.forEach((k, val) {
        if (val is Map) out['$k'] = nums(val, out['$k'] ?? const {});
      });
      return out;
    }

    List<String> strs(dynamic v, List<String> d) => v is List
        ? [for (final x in v) '$x'.trim()].where((s) => s.isNotEmpty).toList()
        : d;

    final groups = Map<String, MjSmartGroupRule>.from(base.groups);
    if (j['groups'] is Map) {
      (j['groups'] as Map).forEach((k, v) {
        if (v is! Map) return;
        final old = groups['$k'];
        groups['$k'] = MjSmartGroupRule(
          v['name'] is String && (v['name'] as String).isNotEmpty
              ? v['name'] as String
              : (old?.name ?? '$k'),
          num_(v['weight'], old?.weight ?? 70),
          v['tier'] is String ? v['tier'] as String : (old?.tier ?? 'standard'),
        );
      });
    }
    final modelGroups = Map<String, String>.from(base.modelGroups);
    if (j['modelGroups'] is Map) {
      (j['modelGroups'] as Map).forEach((k, v) {
        if (v is String && v.isNotEmpty) modelGroups['$k'] = v;
      });
    }
    final traits = Map<String, MjSmartTrait>.from(base.traits);
    if (j['traits'] is Map) {
      (j['traits'] as Map).forEach((k, v) {
        if (v is! Map) return;
        final old = traits['$k'] ?? const MjSmartTrait(75, 75, 75, 80);
        traits['$k'] = MjSmartTrait(
          num_(v['speed'], old.speed),
          num_(v['depth'], old.depth),
          num_(v['classic'], old.classic),
          num_(v['stability'], old.stability),
        );
      });
    }
    final reasonLabels = Map<String, String>.from(base.reasonLabels);
    if (j['reasonLabels'] is Map) {
      (j['reasonLabels'] as Map).forEach((k, v) {
        if (v is String && v.trim().isNotEmpty) reasonLabels['$k'] = v.trim();
      });
    }

    return MjSmartRules(
      enabled: j['enabled'] is bool ? j['enabled'] as bool : base.enabled,
      cooldownMinutes:
          num_(j['cooldownMinutes'], base.cooldownMinutes.toDouble())
              .round()
              .clamp(1, 60),
      cooldownPenalty: num_(j['cooldownPenalty'], base.cooldownPenalty),
      backupPenalty: num_(j['backupPenalty'], base.backupPenalty),
      backupStepPenalty: num_(j['backupStepPenalty'], base.backupStepPenalty),
      defaultBaseScore: num_(j['defaultBaseScore'], base.defaultBaseScore),
      weights: nested(j['weights'], base.weights),
      sceneMix: nested(j['sceneMix'], base.sceneMix),
      freeGroups: strs(j['freeGroups'], base.freeGroups),
      groups: groups,
      modelGroups: modelGroups,
      baseScores: nums(j['baseScores'], base.baseScores),
      traits: traits,
      visionOnly: strs(j['visionOnly'], base.visionOnly),
      disabled: strs(j['disabled'], base.disabled),
      lowPointsFreeBonus:
          num_(j['lowPointsFreeBonus'], base.lowPointsFreeBonus),
      lowPointsPremiumPenalty:
          num_(j['lowPointsPremiumPenalty'], base.lowPointsPremiumPenalty),
      richPremiumBonus: num_(j['richPremiumBonus'], base.richPremiumBonus),
      topPreviewCount:
          num_(j['topPreviewCount'], base.topPreviewCount.toDouble())
              .round()
              .clamp(3, 8),
      defaultExpandedGroups: num_(
              j['defaultExpandedGroups'], base.defaultExpandedGroups.toDouble())
          .round()
          .clamp(1, 6),
      groupOrder: strs(j['groupOrder'], base.groupOrder),
      reasonLabels: reasonLabels,
    );
  }
}

String _bare(String id) {
  final i = id.indexOf('|');
  return i < 0 ? id : id.substring(0, i);
}

double? _lookup(Map<String, double> m, String id) => m[id] ?? m[_bare(id)];

/// 模型所属群组：云端 / 本地映射优先，否则按名称推断。
String smartGroupOf(String id, MjSmartRules rules) {
  final hit = rules.modelGroups[id] ?? rules.modelGroups[_bare(id)];
  if (hit != null && hit.isNotEmpty) return hit;
  final m = _bare(id).toLowerCase();
  if (m.contains('gpt')) return 'chatgpt';
  if (m.contains('claude')) return 'claude';
  if (m.contains('gemini') || m.contains('gemma')) return 'gemini';
  if (m.contains('deepseek')) return 'deepseek';
  if (m.contains('glm')) return 'glm';
  if (m.contains('qwen')) return 'qwen';
  if (m.contains('kimi')) return 'kimi';
  if (m.contains('minimax')) return 'minimax';
  if (m.contains('mimo')) return 'mimo';
  if (RegExp(r'(^|[/_-])hy[34]').hasMatch(m) || m.contains('hunyuan')) {
    return 'hunyuan';
  }
  return 'other_cn';
}

/// 纯元数据特征推断：当新接入模型尚未配置显式 traits 时，按名称层级与所属群组自动推算四维能力。
MjSmartTrait inferSmartTrait(
  String id,
  String label,
  String group,
  double baseScore,
) {
  final s = '${_bare(id)} $label'.toLowerCase();
  double speed = 76;
  double depth = (baseScore * 0.92).clamp(58, 95);
  double classic = 74;
  double stability = 82;

  switch (group) {
    case 'claude':
      depth += 6;
      classic += 8;
      stability += 4;
      break;
    case 'chatgpt':
      depth += 5;
      classic += 4;
      stability += 2;
      break;
    case 'glm':
    case 'kimi':
      classic += 14;
      depth += 3;
      break;
    case 'qwen':
    case 'deepseek':
      classic += 10;
      speed += 4;
      break;
    case 'gemini':
      speed += 6;
      depth += 2;
      break;
    case 'minimax':
      classic += 6;
      speed += 2;
      break;
    default:
      break;
  }

  if (s.contains('opus') || s.contains('ultra')) {
    speed -= 16;
    depth += 12;
    classic += 4;
  } else if (s.contains('sonnet') ||
      s.contains('pro') ||
      s.contains('max') ||
      s.contains('astra')) {
    speed -= 8;
    depth += 8;
    classic += 3;
  } else if (s.contains('sol')) {
    speed -= 6;
    depth += 7;
  } else if (s.contains('lite') ||
      s.contains('haiku') ||
      s.contains('luna') ||
      s.contains('mini') ||
      RegExp(r'\b[12]b\b').hasMatch(s)) {
    speed += 14;
    depth -= 10;
    stability += 2;
  } else if (s.contains('flash')) {
    speed += 10;
    depth -= 3;
  }

  return MjSmartTrait(
    speed.clamp(45, 98).toDouble(),
    depth.clamp(50, 98).toDouble(),
    classic.clamp(55, 96).toDouble(),
    stability.clamp(68, 95).toDouble(),
  );
}

bool _isVisionOnly(MjSmartCandidate c, MjSmartRules rules) {
  final bare = _bare(c.id).toLowerCase();
  for (final v in rules.visionOnly) {
    if (bare == v.toLowerCase() || c.id.toLowerCase() == v.toLowerCase()) {
      return true;
    }
  }
  return bare.contains('4.6v') || c.label.toLowerCase().contains('4.6v');
}

String _reasonFor({
  required MjSmartScene scene,
  required MjSmartRules rules,
  required bool isFree,
  required bool lowPoints,
  required int backupRank,
  required bool cooling,
  required double sceneFit,
  required double base,
}) {
  final labels = rules.reasonLabels;
  String pick(String key, String fallback) => labels[key] ?? fallback;
  if (cooling) return pick('cooling', '暂避冷却中');
  if (lowPoints && isFree) return pick('free', '免费群组优选');
  if (backupRank > 0) {
    final baseBackup = pick('backup', '顺位备用通道');
    return backupRank >= 2 ? '$baseBackup（顺位$backupRank）' : baseBackup;
  }
  if (sceneFit >= 78) {
    return switch (scene) {
      MjSmartScene.quick => pick('quick', '简评流畅优选'),
      MjSmartScene.full => pick('full', '详批长文优选'),
      MjSmartScene.followUp => pick('followUp', '追问连贯优选'),
      MjSmartScene.creative => pick('creative', '创意表达优选'),
    };
  }
  if (base >= 85) return pick('primary', '高分主力优选');
  return switch (scene) {
    MjSmartScene.quick => pick('quick', '简评流畅优选'),
    MjSmartScene.full => pick('full', '详批长文优选'),
    MjSmartScene.followUp => pick('followUp', '追问连贯优选'),
    MjSmartScene.creative => pick('creative', '创意表达优选'),
  };
}

/// 过滤 + 纯多维评分 + 降序排序。纯本地计算，零网络，零测活。
List<MjSmartScore> rankSmartModels(
  List<MjSmartCandidate> models, {
  required MjSmartScene scene,
  MjSmartRules rules = MjSmartRules.defaults,
  MjSmartUserContext user = const MjSmartUserContext(),
  Map<String, DateTime> cooldowns = const {},
  DateTime? now,
}) {
  final t = now ?? DateTime.now();
  final visibleGroups = <String>{};
  final pool = <MjSmartCandidate>[];
  for (final m in models) {
    if (m.smart || m.id.isEmpty || m.id == '__smart__') continue;
    if (!m.enabled) continue;
    if (rules.disabled.contains(m.id) || rules.disabled.contains(_bare(m.id))) {
      continue;
    }
    if (_isVisionOnly(m, rules)) continue;
    pool.add(m);
    visibleGroups.add(smartGroupOf(m.id, rules));
  }
  final hasPremium =
      visibleGroups.any((g) => rules.groups[g]?.tier == 'premium');
  final low = user.lowPoints;
  final w = rules.weights[scene.key] ?? rules.weights['quick'] ?? const {};
  final mix = rules.sceneMix[scene.key] ?? rules.sceneMix['quick'] ?? const {};
  final wb = w['base'] ?? 0.4,
      ws = w['scene'] ?? 0.35,
      wg = w['group'] ?? 0.25;
  final wsum = (wb + ws + wg) <= 0 ? 1.0 : (wb + ws + wg);

  final out = <(int, MjSmartScore)>[];
  for (final (i, m) in pool.indexed) {
    final cleanLabel = normalizeModelDisplayLabel(m.label);
    final g = smartGroupOf(m.id, rules);
    final gr = rules.groups[g];
    final isFree = rules.freeGroups.contains(g) || gr?.tier == 'free';
    final base = (_lookup(rules.baseScores, m.id) ?? rules.defaultBaseScore)
        .clamp(0, 100)
        .toDouble();
    final tr = rules.traits[m.id] ??
        rules.traits[_bare(m.id)] ??
        inferSmartTrait(m.id, cleanLabel, g, base);
    final parts = {
      'speed': tr.speed,
      'depth': tr.depth,
      'classic': tr.classic,
      'stability': tr.stability,
    };
    var fit = 0.0, msum = 0.0;
    mix.forEach((k, v) {
      final p = parts[k];
      if (p != null && v > 0) {
        fit += p * v;
        msum += v;
      }
    });
    fit = msum > 0 ? fit / msum : 75;
    var gs = gr?.weight ?? 70;
    if (low) {
      gs += isFree ? rules.lowPointsFreeBonus : 0;
      gs -= gr?.tier == 'premium' ? rules.lowPointsPremiumPenalty : 0;
    } else if (hasPremium && gr?.tier == 'premium') {
      gs += rules.richPremiumBonus;
    }
    gs = gs.clamp(0, 100).toDouble();
    var score = (wb * base + ws * fit + wg * gs) / wsum;
    final backupRank = parseBackupRank(m.id, cleanLabel);
    final backup = backupRank > 0;
    if (backupRank > 0) {
      score -= rules.backupPenalty + (backupRank - 1) * rules.backupStepPenalty;
    }
    final until = cooldowns[m.id];
    final cooling = until != null && until.isAfter(t);
    if (cooling) score -= rules.cooldownPenalty;

    final groupName = gr?.name ?? g;
    final reason = _reasonFor(
      scene: scene,
      rules: rules,
      isFree: isFree,
      lowPoints: low,
      backupRank: backupRank,
      cooling: cooling,
      sceneFit: fit,
      base: base,
    );
    final tags = <String>[
      '$groupName 群组',
      if (isFree) '免费',
      if (cooling)
        '暂避'
      else if (backupRank >= 2)
        '备用$backupRank'
      else if (backupRank == 1)
        '备用'
      else
        '主力',
    ];

    out.add((
      i,
      MjSmartScore(
        id: m.id,
        label: cleanLabel,
        group: g,
        groupName: groupName,
        score: score.clamp(0, 100).round(),
        base: base,
        sceneFit: fit,
        groupScore: gs,
        backup: backup,
        cooling: cooling,
        backupRank: backupRank,
        reason: reason,
        tags: tags,
      ),
    ));
  }
  out.sort((a, b) {
    final c = b.$2.score.compareTo(a.$2.score);
    if (c != 0) return c;
    final d = b.$2.base.compareTo(a.$2.base);
    if (d != 0) return d;
    // 同分时主力先于备用，备用顺位越小越靠前
    final br = a.$2.backupRank.compareTo(b.$2.backupRank);
    if (br != 0) return br;
    return a.$1.compareTo(b.$1);
  });
  return [for (final e in out) e.$2];
}

/// 将已按评分降序排好的模型按群组归类，群组间按云端 `groupOrder` 或组内最高分降序排。
List<MjSmartRankedGroup> groupRankedByGroup(
  List<MjSmartScore> ranked,
  MjSmartRules rules,
) {
  final buckets = <String, List<MjSmartScore>>{};
  for (final item in ranked) {
    buckets.putIfAbsent(item.group, () => []).add(item);
  }
  final out = <MjSmartRankedGroup>[];
  buckets.forEach((g, items) {
    if (items.isEmpty) return;
    final gr = rules.groups[g];
    out.add(MjSmartRankedGroup(
      group: g,
      groupName: gr?.name ?? items.first.groupName,
      tier: gr?.tier ?? 'standard',
      topScore: items.first.score,
      items: items,
    ));
  });
  final order = rules.groupOrder;
  out.sort((a, b) {
    if (order.isNotEmpty) {
      final ia = order.indexOf(a.group);
      final ib = order.indexOf(b.group);
      if (ia >= 0 && ib >= 0 && ia != ib) return ia.compareTo(ib);
      if (ia >= 0 && ib < 0) return -1;
      if (ia < 0 && ib >= 0) return 1;
    }
    final sc = b.topScore.compareTo(a.topScore);
    if (sc != 0) return sc;
    return b.items.length.compareTo(a.items.length);
  });
  return out;
}

/// 被动运行时状态：模型清单缓存 + 真实请求失败冷却。不发任何网络请求。
class MjSmartRuntime {
  MjSmartRuntime._();
  static final MjSmartRuntime instance = MjSmartRuntime._();

  List<MjSmartCandidate> models = const [];
  String? modelsToken;
  DateTime? modelsAt;
  MjSmartUserContext user = const MjSmartUserContext();

  /// 当前生效的评分规则（由远程配置服务在应用新配置时写入）
  MjSmartRules rules = MjSmartRules.defaults;
  double? quickCost;
  double? fullCost;

  /// 按本次解读档位给出用户状态（详批用完整档价格判断积分是否充足）。
  MjSmartUserContext userFor({required bool full}) {
    final need = full ? fullCost : quickCost;
    return MjSmartUserContext(
      loggedIn: user.loggedIn,
      points: user.points,
      neededPoints: need ?? user.neededPoints,
    );
  }

  final Map<String, DateTime> _cooldownUntil = {};

  Map<String, DateTime> get cooldowns => Map.unmodifiable(_cooldownUntil);

  void rememberModels(List<MjSmartCandidate> list, String? token) {
    if (list.isEmpty) return;
    models = List.unmodifiable(list);
    modelsToken = token;
    modelsAt = DateTime.now();
  }

  bool cacheFresh(String? token,
          {Duration ttl = const Duration(minutes: 10)}) =>
      models.isNotEmpty &&
      modelsToken == token &&
      modelsAt != null &&
      DateTime.now().difference(modelsAt!) < ttl;

  /// 真实请求失败 / 超时：短暂冷却（被动降级，非测活）。
  void markFailure(String id,
      {MjSmartRules rules = MjSmartRules.defaults, DateTime? now}) {
    if (id.isEmpty) return;
    _cooldownUntil[id] =
        (now ?? DateTime.now()).add(Duration(minutes: rules.cooldownMinutes));
  }

  /// 真实请求成功：自动恢复。
  void markSuccess(String id) => _cooldownUntil.remove(id);

  void resetForTest() {
    models = const [];
    modelsToken = null;
    modelsAt = null;
    user = const MjSmartUserContext();
    rules = MjSmartRules.defaults;
    quickCost = null;
    fullCost = null;
    _cooldownUntil.clear();
  }
}
