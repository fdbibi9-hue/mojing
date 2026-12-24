/**
 * AI 解读内核 · 输出合规与安全过滤（L0 纯函数层，零网络、零模型调用）
 * 规则由原始 upstream.ts 逐字迁移，保证合规口径完全不变。
 */
import SensitiveWordTool from 'sensitive-word-tool';
import { COMPLIANCE_RULES } from '../../content/compliance';

const BAD_UPSTREAM_CONTENT = /go\.toter\.me|开通周卡|开通月卡|限时周卡|免登录直充|可用额度|剩余额度|额度.{0,8}(用完|不足|不够|到期)|余额不足|签到.{0,8}额度|购买.{0,8}(密钥|额度)|No available channel|model_not_found|invalid.{0,8}(api.?key|token)|API.?key.{0,12}(invalid|无效)/i;

export function isBadUpstreamContent(text: string): boolean {
  return BAD_UPSTREAM_CONTENT.test(text);
}

/** ═══ 输出侧合规硬过滤（2026-12 合规整改）════════════════════
 * 平台定位「传统文化研究 + 算法演示 + 娱乐参考」：无论提示词如何约束，
 * 上游模型仍可能被用户提问诱导出吉凶/婚期/灾祸等确定性断言。
 * 此处在 SSE 正文出口（tryModel，全链路唯一出口：紫微/八字/吠陀/合盘/
 * 全部二级共用的快速与完整模式）做硬性词替换，纯内存字符串操作，
 * 不增加任何网络等待，不影响快速解读 30s 目标。 */
export const RISK_RULES: [RegExp, string][] = [
  // 通用合规改写（与知识库展示层共用一份词表）
  ...COMPLIANCE_RULES,
  // 生死健康类（最高优先，整句吞掉）
  [/阳寿[^，。;\n]*|寿元[^，。;\n]*/g, '（该内容已按平台规范过滤）'],
  [/短命|早夭/g, '（该内容已按平台规范过滤）'],
  [/生男生女/g, '家庭话题'],
  // 确定性断言 → 概率化/倾向化
  [/命中注定/g, '传统口诀中的倾向'],
  [/注定要|注定会/g, '按传统口诀倾向于'],
  [/逃不掉|躲不过/g, '难以回避的人生题'],
  [/注定/g, '倾向'],
  [/一定会|必然会|必将会/g, '有可能'],
  [/必会|必定|必将/g, '可能'],
  // 吉凶判定 → 传统术语中性化
  [/大凶之兆/g, '传统术语中需多留意的组合'],
  [/大凶/g, '需多留意（传统术语）'],
  [/大吉大利/g, '较顺利（传统术语）'],
  [/大吉/g, '较顺（传统术语）'],
  [/凶兆|凶相|凶象/g, '需留意的信号（传统术语）'],
  [/吉兆|吉相/g, '积极信号（传统术语）'],
  // 灾祸类 → 波折中性词
  [/血光之灾/g, '健康上的波折'],
  [/破财之灾/g, '财物上的波折'],
  [/灾祸|劫难|有大难/g, '波折'],
  [/有灾|遭灾/g, '有波折'],
  // 婚恋结果预测 → 节奏/磨合
  [/婚期就在/g, '感情节奏的关键期或在'],
  [/哪年能结婚|哪年结婚|何时结婚/g, '感情节奏关键期'],
  [/必然会离婚|定会离婚|必离/g, '相处需要磨合'],
  [/克夫|克妻|克夫克子|克子/g, '传统术语中的相处磨合提示'],
  [/命中你的[婚缘]缘/g, '（已按平台规范过滤）'],
  // 财运数额断言 → 意愿化
  [/必发大财|一定发财/g, '求财动力较强'],
  [/会发大财/g, '有较强求财动力'],
  [/稳赚[不赔]?/g, '（理财须谨慎）'],
];

/** 输出审核器：MIT 许可的 DFA 词库，覆盖广告 / 政治 / 色情 / 暴力四类默认词。
 *  只在服务端出口执行；词表本身不进入客户端包，也不在界面展示。 */
const sensitiveGuard = new SensitiveWordTool({ useDefaultWords: true });

/** 去 AI 味：只做可安全自动执行的句首路标与套话，不动事实、数字、限定词。 */
const DE_AI_RULES: [RegExp, string][] = [
  [/^\s*(值得注意的是|需要指出的是|不难发现|毋庸置疑)[，,：:]\s*/gm, ''],
  [/^\s*(总而言之|综上所述|总的来说|总体而言)[，,：:]\s*/gm, ''],
  [/(换句话说|从某种意义上说|从某种程度上说)[，,]\s*/g, ''],
  [/^\s*(首先|其次|再次|最后)[，,]\s*/gm, ''],
  [/^\s*(让我们|接下来我们)[^。！？\n]{0,12}[。！？]\s*/gm, ''],
];

function applyRiskRules(t: string): string {
  for (const [re, rep] of RISK_RULES) t = t.replace(re, rep);
  for (const [re, rep] of DE_AI_RULES) t = t.replace(re, rep);
  try { t = sensitiveGuard.filter(t); } catch { /* 词库异常时保留合规改写结果 */ }
  return t;
}

/** 流式安全过滤：跨 chunk 缓冲，防止关键词被 SSE 分片从中间截断后漏网。
 *  做法：先对整个 pending 做替换，再切掉尾部 HOLD 字符留下不发——
 *  任何关键词（最长 24 字 < HOLD=32）要么完整落在已发送段前的 pending 内被替换，
 *  要么跨发送边界时必然完整落入留存的 pending 前段，下一轮全段替换兜住。
 *  替换产物（中性词）不会被规则二次命中，重复替换幂等。 */
export function createSafetyFilter(send: (t: string) => void) {
  const HOLD = 32;
  let pending = '';
  return {
    push(t: string) {
      if (!t) return;
      pending += t;
      const filtered = applyRiskRules(pending);
      if (filtered.length <= HOLD) { pending = filtered; return; }
      const cut = filtered.length - HOLD;
      send(filtered.slice(0, cut));
      pending = filtered.slice(cut);
    },
    flush() {
      if (!pending) return;
      const filtered = applyRiskRules(pending);
      pending = '';
      if (filtered) send(filtered);
    },
  };
}

/** 限流重试的间隔（ms）：第 2 次前等 12s、第 3 次前等 25s，拉开节奏避免撞满每分钟额度 */
export const RETRY_DELAYS = [12000, 25000];
