/**
 * 本地规则解读引擎（local-rules）—— 类型与组装工具。
 *
 * 定位：与 AI 模型解读并行的第二条解读通道。输入=已排定的命盘事实，
 * 输出=本地规则库生成的结构化卡片；全程零外部 API、零网络等待、不消耗
 * 模型额度，上游模型全部不可用时仍可正常出结果。
 *
 * 合规红线：卡片文本只做"性格风格 / 投入方式 / 倾向描述"，由本库模板
 * 静态生成（不经过 LLM），不出现吉凶、婚期、灾祸、财运数额等确定性断言。
 */

export interface LocalCard {
  /** 卡片标题（渲染为正文的【】小节） */
  title: string;
  /** 卡片正文条目 */
  lines: string[];
}

/** 把卡片数组拼成与 AI 解读同风格的文本（前端渲染管线零改动复用） */
export function cardsToMarkdown(cards: LocalCard[], footer?: string): string {
  const parts: string[] = [];
  for (const c of cards) {
    parts.push(`【${c.title}】`);
    for (const l of c.lines) parts.push(l.startsWith('- ') ? l : `- ${l}`);
    parts.push('');
  }
  if (footer) {
    parts.push('【说明】');
    parts.push(`- ${footer}`);
    parts.push('- 以上内容由本地规则引擎依据已排定盘面生成（传统文化研究口径），不依赖 AI 模型；想要更具弹性的人话解读，可切回 AI 模式继续追问。');
    parts.push('- 术数语言仅作传统文化展示与自我观察参考，不构成任何人生决策依据。');
  }
  return parts.join('\n');
}
