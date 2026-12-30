/** 内置默认套餐：仅在 data/app-remote-config.json 缺少对应字段时使用；模型套餐同时用于旧订单结算识别。 */
import type { ModelGroupPackage, PurchasePackage } from './catalog';

export const DEFAULT_PACKAGES: PurchasePackage[] = [
  { id: 'trial', points: 500, price: '0.01', tag: '体验', title: '500 积分 · 体验装', desc: '每个账号只能买 1 次', limitOnce: true, badge: '每人限购 1 次', shopCode: 'POINTS50TRIAL' },
  { id: 'p3000', points: 300, price: '24.00', tag: '轻量', title: '300 积分', desc: '大约可做 30 次快速解读，或 10 次完整解读', shopCode: 'POINTS30SALE' },
  { id: 'p10000', points: 1000, price: '70.00', tag: '常用', title: '1000 积分', desc: '大约可做 100 次快速解读，或 33 次完整解读', shopCode: 'POINTS100SALE' },
  { id: 'p20000', points: 2000, price: '120.00', tag: '进阶', title: '2000 积分', desc: '大约可做 200 次快速解读，或 66 次完整解读', shopCode: 'POINTS200SALE' },
  { id: 'p50000', points: 5000, price: '250.00', tag: '长期', title: '5000 积分', desc: '大约可做 500 次快速解读，或 166 次完整解读', shopCode: 'POINTS500SALE' },
];

/** 已知模型套餐。即使从配置里删除，已下单的订单仍按这里识别并开通。不要删除条目。 */
export const DEFAULT_MODEL_GROUP_PACKAGES: ModelGroupPackage[] = [
  { id: 'MODEL_ALL_ACCESS', points: 0, price: '88.00', tag: '全模型', title: '全模型畅享权限', desc: '开通全部 10 组付费模型，默认的 DeepSeek 仍然免费', groups: ['chatgpt', 'gemini', 'claude', 'glm', 'qwen', 'hunyuan', 'kimi', 'mimo', 'minimax', 'stepfun'] },
  { id: 'MODEL_CN_FOUR', points: 0, price: '25.00', tag: '国模四组', title: '国模四组套餐', desc: '千问 + Kimi + MiniMax + GLM', groups: ['qwen', 'kimi', 'minimax', 'glm'] },
  { id: 'MODEL_FAMILY_FIVE', points: 0, price: '68.00', tag: '五大模型家族', title: '五大模型家族套餐', desc: 'ChatGPT + Gemini + Claude + Kimi + 千问', groups: ['chatgpt', 'gemini', 'claude', 'kimi', 'qwen'] },
  { id: 'MODEL_GLM_QWEN', points: 0, price: '12.00', tag: '组合', title: 'GLM + 千问 组合', desc: 'GLM 与千问两个群组', groups: ['glm', 'qwen'] },
  { id: 'MODEL_GEMINI_CHATGPT', points: 0, price: '30.00', tag: '组合', title: 'Gemini + ChatGPT 组合', desc: 'Gemini 与 ChatGPT 两个群组', groups: ['gemini', 'chatgpt'] },
  { id: 'MODEL_QWEN', points: 0, price: '8.00', tag: '千问', title: '千问 模型群组', desc: 'Qwen 4 Max、Qwen 3.8 27B', groups: ['qwen'] },
  { id: 'MODEL_HUNYUAN', points: 0, price: '5.00', tag: '混元', title: '混元 模型群组', desc: 'Hy4 Flash（文字 + 手相面相识别）', groups: ['hunyuan'] },
  { id: 'MODEL_KIMI', points: 0, price: '10.00', tag: 'Kimi', title: 'Kimi 模型群组', desc: 'Kimi K3.1 Pro、Kimi K3', groups: ['kimi'] },
  { id: 'MODEL_MIMO', points: 0, price: '5.00', tag: 'Mimo', title: 'Mimo 模型群组', desc: 'Mimo V2.6 Flash（文字 + 手相面相识别）', groups: ['mimo'] },
  { id: 'MODEL_MINIMAX', points: 0, price: '8.00', tag: 'MiniMax', title: 'MiniMax 模型群组', desc: 'MiniMax M4', groups: ['minimax'] },
  { id: 'MODEL_STEPFUN', points: 0, price: '8.00', tag: '阶跃星辰', title: '阶跃星辰 模型群组', desc: 'Step 5 Preview', groups: ['stepfun'] },
  { id: 'MODEL_GLM', points: 0, price: '6.00', tag: 'GLM', title: 'GLM 模型群组', desc: 'GLM-5.4、GLM-5.3（含 GLM-4.6V 视觉）', groups: ['glm'] },
  { id: 'MODEL_CHATGPT', points: 0, price: '20.00', tag: 'ChatGPT', title: 'ChatGPT 模型群组', desc: 'GPT-6.3 Astra、GPT-6.1 Sol、GPT-6.2 Sol', groups: ['chatgpt'] },
  { id: 'MODEL_GEMINI', points: 0, price: '20.00', tag: 'Gemini', title: 'Gemini 模型群组', desc: 'Gemini 4 Neon、3.8 / 3.6 / 3.5 Flash', groups: ['gemini'] },
  { id: 'MODEL_CLAUDE', points: 0, price: '40.00', tag: 'Claude', title: 'Claude 模型群组', desc: 'Claude Opus 4.5、Sonnet 4.5、Haiku 5.5', groups: ['claude'] },
];
