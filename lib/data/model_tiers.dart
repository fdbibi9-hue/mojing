/// 模型分档（7 档）：面向客户端的场景分组；内部评分为服务端排序用，不在这里展示。
/// 与服务端 `data/app-remote-config.json` 的 `modelTiers` 保持一致（2027-01 按名称语义排名）。
library;

class MjModelTier {
  const MjModelTier({
    required this.name,
    required this.seal,
    required this.fit,
    required this.labels,
  });

  final String name;
  final String seal;
  final String fit;
  final List<String> labels;
}

const List<MjModelTier> kModelTiers = [
  MjModelTier(
    name: '旗舰',
    seal: '岳',
    fit: '深度旗舰：复杂格局、多盘合参，最见功力',
    labels: [
      'GPT-6.3 Astra',
      'Claude Opus 4.5',
      'Gemini 4 Neon',
      'GPT-6.2 Sol',
      'Gemini Helium',
      'Hydrogen',
    ],
  ),
  MjModelTier(
    name: '长文',
    seal: '文',
    fit: '长文思辨：完整解读、命书长文与前后对照',
    labels: [
      'GPT-6.1 Sol',
      'Gemini 3.1 Pro',
      'Gemini 2.5 Pro',
      'Claude Sonnet 4.5',
    ],
  ),
  MjModelTier(
    name: '多模',
    seal: '星',
    fit: '多模灵感：跨体系联想与图文并看，思路开阔',
    labels: [
      'Gemini 3.8 Flash',
      'Gemini 3.6 Flash',
      'Gemini 3.1 Flash',
      'Gemini 3 Flash',
      'Gemini 3.5 Flash Lite',
      'Gemini 3.1 Flash Lite',
    ],
  ),
  MjModelTier(
    name: '国学',
    seal: '汉',
    fit: '中文家学：成语典故、古籍语感更贴近中文母语',
    labels: [
      'Qwen 4 Max',
      'Kimi K3.1 Pro',
      'GLM-5.4',
      'GLM-5.3',
      'Kimi K3',
      'MiniMax M4',
      'Qwen 4 35B A3B',
      'Qwen 4 35B',
      'Step 5 Preview',
      'HY-4.1 Flash',
      'GLM-5.3 Flash',
      'Qwen 3.8 27B',
    ],
  ),
  MjModelTier(
    name: '日常',
    seal: '衡',
    fit: '日常主力：均衡稳妥，排盘速读与看盘要点都合适',
    labels: [
      'DeepSeek V4.1 Flash 1017',
      'X DeepSeek V4.1 Flash',
      'DeepSeek V4.1 Flash',
      'Gemma 4 31B',
    ],
  ),
  MjModelTier(
    name: '轻问',
    seal: '轻',
    fit: '快问快答：轻量模型，小占与随手一问更快出字',
    labels: [
      'DeepSeek V4.1 Flash 1214',
      'DeepSeek V4.1 Flash 0731',
      'Qwen 3.8 Flash Next',
      'Claude Haiku 5.5',
      'DeepSeek V4 Flash',
      'MiMo V2.6 Flash',
      'MiniMax M3.1 Flash',
      'GPT-6 Luna',
      'HY-4 Flash',
    ],
  ),
  MjModelTier(
    name: '备用',
    seal: '备',
    fit: '稳线专备：高峰限流或临时故障时自动接续',
    labels: [
      'GPT-6.3 Astra（备用2）',
      'GPT-6.3 Astra（备用）',
      'Gemini 4 Neon（备用）',
      'GPT-6.2 Sol（备用）',
      'GPT-6.1 Sol（备用2）',
      'GPT-6.1 Sol（备用）',
      'Gemini Helium（备用）',
      'Hydrogen（备用）',
      'Gemini 3.1 Pro（备用2）',
      'Gemini 3.1 Pro（备用）',
      'Gemini 3.8 Flash（备用2）',
      'Gemini 3.8 Flash（备用）',
      'Gemini 3.6 Flash（备用）',
      'DeepSeek V4.1 Flash 1214（备用2）',
      'DeepSeek V4.1 Flash 1214（备用）',
      'Gemini 3 Flash（备用2）',
      'Gemini 3 Flash（备用）',
      'DeepSeek V4.1 Flash 1017（备用）',
      'DeepSeek V4.1 Flash 0731（备用）',
      'DeepSeek V4.1 Flash（备用）',
      'Gemini 3.5 Flash Lite（备用）',
      'MiMo V2.6 Flash（备用）',
      'GLM-5.3 Flash（备用）',
      'Qwen 3.8 27B（备用）',
    ],
  ),
];
