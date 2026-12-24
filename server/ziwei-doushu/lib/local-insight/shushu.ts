/**
 * 二级术数 · 本地规则解读（21 门通用）。
 * 数据源：calcShushu 的 facts（计算引擎确定性产出）+ METHOD_NOTES 方法通则。
 * 定位：本地模式=「盘面事实速览 + 方法说明」，是知识库/计算器口径的看盘说明书，
 * 不做解读推断（各门派语义由 AI 模式展开），因此零吉凶风险。
 */
import { calcShushu } from '@/lib/shushu';
import type { ShushuInput } from '@/lib/shushu/core';
import type { LocalCard } from './cards';

/** facts 文本按空行分节，每节做成一张卡 */
export async function localShushuCards(input: ShushuInput): Promise<LocalCard[]> {
  const result = await calcShushu(input);

  const cards: LocalCard[] = [];
  cards.push({
    title: '盘面速览',
    lines: [`${result.title}${result.subtitle ? ` · ${result.subtitle}` : ''}——以下为计算引擎排定的确定性盘面事实。`],
  });

  if (input.method === 'xiangtu') {
    cards.push({
      title: '本地模式说明',
      lines: [
        '本地模式不读取照片像素，只给拍摄自检、相术框架与提问拆解，毫秒级、不消耗模型额度。',
        '要看照片中的具体五官、掌纹与气色，请切到「快速」或「完整」；照片只随那一次视觉解读发送，不落库。',
      ],
    });
  }

  // facts 按【...】小节或空行分块
  const facts: string = result.facts || '';
  const sections = facts
    .split(/\n(?=【)/)
    .map(t => t.trim())
    .filter(Boolean);
  if (sections.length > 1) {
    for (const sec of sections) {
      const nl = sec.indexOf('\n');
      const title = (nl > 0 ? sec.slice(0, nl) : sec.slice(0, 24)).replace(/[【】]/g, '').trim() || '盘面';
      const body = nl > 0 ? sec.slice(nl + 1).trim() : sec;
      const lines = body.split('\n').map(l => l.trim()).filter(Boolean).slice(0, 8);
      if (lines.length) cards.push({ title: `${title}`, lines });
    }
  } else if (facts) {
    cards.push({ title: '盘面事实', lines: facts.split('\n').map(l => l.trim()).filter(Boolean).slice(0, 12) });
  }

  // 方法通则：calcShushu 已把 METHOD_NOTES 附在 facts 尾部，上面分节时已拆成
  // 「方法规则库」卡；此处不再重复追加（避免同一内容出现两遍）。

  // blocks 结构化兜底（facts 为空时）
  if (!facts && result.blocks.length) {
    for (const b of result.blocks.slice(0, 4)) {
      if (b.type === 'kv') cards.push({ title: b.title || '盘面', lines: b.items.slice(0, 8).map(x => `${x.k}：${x.v}`) });
      else if (b.type === 'lines') cards.push({ title: b.title || '说明', lines: b.lines.slice(0, 8) });
      else if (b.type === 'chips') cards.push({ title: b.title || '要点', lines: b.items.slice(0, 10) });
    }
  }

  return cards;
}
