/// 模型分档（7 档）：只按「适合什么场景」把模型名字分组，
/// 不调整任何思考强度 / 推理预算——选中某档里的某个模型，就还是那个模型本身。
///
/// 与 `ModelPickerButton` 共用；`/api/models` 返回的 label 与这里一一对应，
/// 未来服务端新增模型（未列在档位里）会落到末尾的「其他」组，不丢模型。
library;

class MjModelTier {
  const MjModelTier({
    required this.name,
    required this.seal,
    required this.fit,
    required this.labels,
  });

  /// 档位名（两字，墨金风格）
  final String name;

  /// 一字印章
  final String seal;

  /// 适合什么（一句话，写在档位标题下）
  final String fit;

  /// 该档包含的模型显示名（对应 /api/models 的 label）
  final List<String> labels;
}

const List<MjModelTier> kModelTiers = [
  MjModelTier(
    name: '轻羽',
    seal: '轻',
    fit: '快问快答：一句话小占、随手一问，几秒出字',
    labels: [
      'Gemini 3.5 Flash Lite',
      'Claude Haiku 5.5',
      'DeepSeek V4.1 Flash 0731',
      'DeepSeek V4.1 Flash 1214',
      'Hy4 Flash',
      'Mimo V2.6 Flash',
    ],
  ),
  MjModelTier(
    name: '衡山',
    seal: '衡',
    fit: '日常主力：排盘速读、看盘要点，均衡稳妥',
    labels: ['Qwen 4 Max', 'MiniMax M4', 'DeepSeek V4.1 Flash 1017', 'Qwen 3.8 27B'],
  ),
  MjModelTier(
    name: '长河',
    seal: '长',
    fit: '长文思辨：完整解读、命书长文、前后对照',
    labels: ['Claude Sonnet 4.5', 'GPT 6.3 Astra', 'GPT 6.1 Sol'],
  ),
  MjModelTier(
    name: '重岳',
    seal: '岳',
    fit: '深度旗舰：复杂格局、多盘合参，最见功力',
    labels: ['Claude Opus 4.5', 'GPT 6.2 Sol'],
  ),
  MjModelTier(
    name: '星槎',
    seal: '星',
    fit: '灵感多模：图文并看、跨体系联想，思路开阔',
    labels: ['Gemini 3.8 Flash', 'Gemini 3.6 Flash'],
  ),
  MjModelTier(
    name: '磐石',
    seal: '磐',
    fit: '稳线专备：高峰期限流时的稳定替代通道',
    labels: ['Gemini 4 neon'],
  ),
  MjModelTier(
    name: '汉风',
    seal: '汉',
    fit: '中文家学：成语典故、古籍语感最贴近中文母语',
    labels: ['GLM 5.4', 'Kimi K3.1 Pro', 'GLM 5.3', 'Kimi K3'],
  ),
];

/// 取某个模型所属档位；未收录返回 null（显示在「其他」）。
MjModelTier? tierOfModelLabel(String label) {
  final t = label.trim();
  for (final tier in kModelTiers) {
    if (tier.labels.any((l) => l.toLowerCase() == t.toLowerCase())) {
      return tier;
    }
  }
  return null;
}