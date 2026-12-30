/**
 * 模型标准展示名（2026-12-27 统一标准化）。
 * 只影响面向用户/运维面板的展示名称；发给上游 API 的真实 model ID 一律不变。
 * 键为裸模型 ID（不含「|来源」）。同源/同类模型用「(来源)」后缀区分，保证展示名唯一。
 */
export const MODEL_DISPLAY_LABELS: Record<string, string> = {
  // DeepSeek
  'deepseek-v4-1-flash-1017': 'DeepSeek V4.1 Flash 1017',
  'deepseek-flash': 'DeepSeek V4.1 Flash 0731',
  'opencode-zen-free/deepseek-v4.1-flash-free': 'DeepSeek V4.1 Flash 1214',
  'freecode/free': 'DeepSeek V4.1 Flash 0731（备用）',
  'milionseek/deepseek-v4.1-flash-free': 'DeepSeek v4.1 1017（备用）',
  // Claude
  'claude-opus-4-5': 'Claude Opus 4.5',
  'claude-sonnet-4-5': 'Claude Sonnet 4.5',
  'claude-haiku-5-5': 'Claude Haiku 5.5',
  // Gemini
  '抗截断-gemini-4-neon': 'Gemini 4 Neon',
  'gemini-3.8-flash': 'Gemini 3.8 Flash',
  'gemini-3.6-flash': 'Gemini 3.6 Flash',
  'gemini-3.5-flash-lite': 'Gemini 3.5 Flash Lite',
  // GPT
  'gpt-6.1-sol': 'GPT-6.1 Sol',
  'gpt-6.2-sol': 'GPT-6.2 Sol',
  'gpt-6.3-astra': 'GPT-6.3 Astra',
  // Qwen
  'qwen4-max': 'Qwen 4 Max',
  '@cf/qwen/qwen3.8-27b': 'Qwen 3.8 27B',
  // Kimi
  'kimi-k3.1-pro': 'Kimi K3.1 Pro',
  'kimi-k3': 'Kimi K3',
  // GLM
  'glm-5.4': 'GLM-5.4',
  'glm-5.3': 'GLM-5.3',
  'glm-4.6v-flash': 'GLM-4.6V Flash',
  // MiniMax / MiMo / Hunyuan
  'minimax-m4': 'MiniMax M4',
  'opencode-zen-free/mimo-v2.6-flash-free': 'MiMo V2.6 Flash',
  'opencode-zen-free/hy4-flash-free': 'HY-4 Flash',
  // 其他模型（OpenCode 免费）
  'opencode-zen-free/big-pickle': 'Big Pickle',
  'opencode-zen-free/iceman-free': 'Iceman',
  'opencode-zen-free/nemotron-3.5-super-vl-free': 'Nemotron 3.5 Super VL',
  'opencode-zen-free/nemotron-3.5-lightning-free': 'Nemotron 3.5 Lightning',
  'opencode-zen-free/flint-v1.1-free': 'Flint V1.1',
  // AMD Radeon
  'DeepSeek-V4.1-Flash': 'DeepSeek V4.1 Flash 1214（备用）',
  'DeepSeek-V4-Flash': 'DeepSeek V4 Flash',
  'Gemma-4-31B-IT': 'Gemma 4 31B',
  'GLM-5.3-Flash': 'GLM-5.3 Flash',
  'Hy4.1-flash': 'HY-4.1 Flash',
  'MiMo-V2.6-Flash': 'MiMo V2.6 Flash（备用）',
  'MiniCPM5-2B': 'MiniCPM 5 2B',
  'MiniCPM-V-4.7-1B': 'MiniCPM-V 4.7 1B',
  'MiniCPM-V-4.7-35B-A3B': 'MiniCPM-V 4.7 35B A3B',
  'Muse-Glimmer-1.5-30B': 'Muse Glimmer 1.5 30B',
  'Qwen3.8-27B': 'Qwen 3.8 27B（备用）',
  'Qwen3.8-Flash-Next': 'Qwen 3.8 Flash Next',
  'Qwen4-35B-A3B': 'Qwen 4 35B A3B',
  'ROCm-Handbook-27B': 'ROCm Handbook 27B',
  // 星驰 API（与 Arcabox 同名模型，裸 ID 相同，故用「模型|来源」复合键区分展示名）
  'gpt-6.1-sol|xingchi': 'GPT-6.1 Sol（备用）',
  'gpt-6.3-astra|xingchi': 'GPT-6.3 Astra（备用）',
  // TurboRouter（与其他渠道裸 ID 相同的模型用「模型|来源」复合键区分展示名）
  'claude-haiku-4-5': 'Claude Haiku 4.5',
  'claude-sonnet-5-5': 'Claude Sonnet 5.5',
  'claude-opus-5': 'Claude Opus 5',
  'gpt-6-sol': 'GPT-6 Sol',
  'gpt-6-astra': 'GPT-6 Astra',
  'claude-opus-4-8': 'Claude Opus 4.8',
  'gpt-6-1-terra': 'GPT-6.1 Terra',
  'gpt-6-luna': 'GPT-6 Luna',
  'claude-fable-5': 'Claude Fable 5',
  'gpt-6.2-sol|turborouter': 'GPT-6.2 Sol（备用）',
  'gpt-6.2-astra': 'GPT-6.2 Astra',
  'gpt-6.3-astra|turborouter': 'GPT-6.3 Astra（备用2）',
  'claude-opus-5-5': 'Claude Opus 5.5',
  'claude-fable-5-2': 'Claude Fable 5.2',
  'gpt-6-1-sol': 'GPT-6.1 Sol（备用2）',
  'claude-fable-5-1': 'Claude Fable 5.1',
  'claude-sonnet-4-6': 'Claude Sonnet 4.6',
  'claude-opus-4-7': 'Claude Opus 4.7',
  'claude-haiku-5-5|turborouter': 'Claude Haiku 5.5（备用）',
  'deepseek-v4.1-flash|turborouter': 'DeepSeek V4.1 Flash',
  'claude-opus-4-6': 'Claude Opus 4.6',
  'gpt-5.6-terra': 'GPT-5.6 Terra',
  'gpt-5.6-luna': 'GPT-5.6 Luna',
  'claude-sonnet-5': 'Claude Sonnet 5',
  'gpt-5.6-sol': 'GPT-5.6 Sol',
  // 77625 / Speed4 / XXS 全量接入（跨渠道同名裸 ID 一律用「模型|来源」复合键，避免影响原渠道展示名）
  '0z-deepseek-v4.1-flash|77625': 'DeepSeek V4.1 Flash（备用）',
  '77625|77625': '77625',
  'gemini-3-flash|77625': 'Gemini 3 Flash',
  'gemini-3.1-flash|77625': 'Gemini 3.1 Flash',
  'gemini-3.1-flash-lite|77625': 'Gemini 3.1 Flash Lite',
  'gemini-3.1-pro|77625': 'Gemini 3.1 Pro',
  'gemini-3.5-flash-lite|77625': 'Gemini 3.5 Flash Lite（备用）',
  'gemini-3.6-flash|77625': 'Gemini 3.6 Flash（备用）',
  'gemini-3.8-flash|77625': 'Gemini 3.8 Flash（备用）',
  'gemini-4-h|77625': 'Gemini 4 H',
  'gemini-4-neon|77625': 'Gemini 4 Neon（备用）',
  'gemini-helium|77625': 'Gemini Helium',
  'sensenova-6.9-flash|77625': 'SenseNova 6.9 Flash',
  'x-deepseek-v4.1-flash|77625': 'X DeepSeek V4.1 Flash',
  '抗截断-gemini-3-flash|77625': 'Gemini 3 Flash（备用2）',
  '抗截断-gemini-3.1-pro|77625': 'Gemini 3.1 Pro（备用2）',
  '抗截断-gemini-3.8-flash|77625': 'Gemini 3.8 Flash（备用2）',
  '抗截断-gemini-4-h|77625': 'Gemini 4 H（备用）',
  '抗截断-gemini-helium|77625': 'Gemini Helium（备用）',
  '入梦 Flash|speed4': '入梦 Flash',
  'deepseek-v4.1-flash|speed4': 'DeepSeek V4.1 Flash（备用2）',
  'gemini-3-flash|speed4': 'Gemini 3 Flash（备用）',
  'gemini-2.5-pro|speed4': 'Gemini 2.5 Pro',
  'gemini-3.1-pro|speed4': 'Gemini 3.1 Pro（备用）',
  'agnes-3-flash|xxs': 'Agnes 3 Flash',
  'deepseek-v4.1-flash-1214|xxs': 'DeepSeek V4.1 Flash 1214（备用2）',
  'glm-5.3-flash|xxs': 'GLM-5.3 Flash（备用）',
  'gpt-6-luna|xxs': 'GPT-6 Luna（备用）',
  'gpt-6.1-sol|xxs': 'GPT-6.1 Sol（备用3）',
  'gpt-6.2-sol|xxs': 'GPT-6.2 Sol（备用2）',
  'gpt-6.3-astra|xxs': 'GPT-6.3 Astra（备用3）',
  'minimax-m3.1-flash|xxs': 'MiniMax M3.1 Flash',
  'qwen4-35b|xxs': 'Qwen 4 35B',
  'step-5-preview|xxs': 'Step 5 Preview',
  'subq-savant-1.4|xxs': 'SubQ Savant 1.4',
};

/**
 * 标准展示名；未收录的模型返回 undefined，由调用方走原有兜底。
 * 优先按「模型|来源」复合键查找（用于不同渠道的同名裸 ID 各自命名），再按裸模型 ID 查找。
 */
export function modelDisplayLabel(model: string, source?: string): string | undefined {
  const raw = String(model || '').trim();
  if (!raw) return undefined;
  const bare = raw.includes('|') ? raw.slice(0, raw.indexOf('|')) : raw;
  const src = raw.includes('|') ? raw.slice(raw.indexOf('|') + 1) : String(source || '').trim();
  if (src) {
    const hit = MODEL_DISPLAY_LABELS[`${bare}|${src}`];
    if (hit) return hit;
  }
  return MODEL_DISPLAY_LABELS[bare];
}
