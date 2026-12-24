/**
 * 二级术数 · 本地规则解读（纯展示层）。
 *
 * 输入是已经由 calcShushu 排定的 CalcResult，不包含任何计算器依赖；
 * 客户端可以直接引用，断网也能把盘面事实整理成本地解读。
 */
import type { LocalCard } from './cards';

type ShushuBlock = {
  type: string;
  title?: string;
  items?: { k: string; v: string }[] | string[];
  lines?: string[];
};

export type ShushuViewResult = {
  title: string;
  subtitle?: string;
  facts?: string;
  blocks?: ShushuBlock[];
};

/** facts 文本按空行/【】分节，每节做成一张卡；方法通则也在此拆出。 */
export function localShushuCardsFromResult(result: ShushuViewResult, method?: string): LocalCard[] {
  const cards: LocalCard[] = [];
  cards.push({
    title: '盘面速览',
    lines: [`${result.title}${result.subtitle ? ` · ${result.subtitle}` : ''}——以下为计算引擎排定的确定性盘面事实。`],
  });

  if (method === 'xiangtu') {
    cards.push({
      title: '本地模式说明',
      lines: [
        '本地模式不读取照片像素，只给拍摄自检、相术框架与提问拆解，毫秒级、不消耗模型额度。',
        '要看照片中的具体五官、掌纹与气色，请切到「快速」或「完整」；照片只随那一次视觉解读发送，不落库。',
      ],
    });
  }

  const facts = result.facts || '';
  const sections = facts
    .split(/\n(?=【)/)
    .map((t) => t.trim())
    .filter(Boolean);
  if (sections.length > 1) {
    for (const sec of sections) {
      const nl = sec.indexOf('\n');
      const title = (nl > 0 ? sec.slice(0, nl) : sec.slice(0, 24)).replace(/[【】]/g, '').trim() || '盘面';
      const body = nl > 0 ? sec.slice(nl + 1).trim() : sec;
      const lines = body.split('\n').map((l) => l.trim()).filter(Boolean).slice(0, 8);
      if (lines.length) cards.push({ title: `${title}`, lines });
    }
  } else if (facts) {
    cards.push({ title: '盘面事实', lines: facts.split('\n').map((l) => l.trim()).filter(Boolean).slice(0, 12) });
  }

  if (!facts && result.blocks?.length) {
    for (const b of result.blocks.slice(0, 4)) {
      if (b.type === 'kv' && Array.isArray(b.items)) {
        const items = b.items.filter((x): x is { k: string; v: string } => typeof x === 'object' && x !== null && 'k' in x);
        if (items.length) cards.push({ title: b.title || '盘面', lines: items.slice(0, 8).map((x) => `${x.k}：${x.v}`) });
      }
      else if (b.type === 'lines' && Array.isArray(b.lines)) cards.push({ title: b.title || '说明', lines: b.lines.slice(0, 8) });
      else if (b.type === 'chips' && Array.isArray(b.items)) {
        const items = b.items.filter((x): x is string => typeof x === 'string');
        if (items.length) cards.push({ title: b.title || '要点', lines: items.slice(0, 10) });
      }
    }
  }

  return cards;
}
