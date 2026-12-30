/**
 * 二级术数 · 本地规则解读（21 门通用）。
 * v2.4.3 升级：为高频术数补充经典断语速查卡。
 */
import { calcShushu } from '@/lib/shushu';
import type { ShushuInput } from '@/lib/shushu/core';
import type { LocalCard } from './cards';

const CLASSICAL_TIPS: Record<string, string[]> = {
  tarot: [
    '牌阵位置优先于单牌：先读大阿卡纳标定的阶段主题，再看小阿卡纳四元素分布。',
    '逆位代表能量受阻、延迟或内化，并非绝对凶兆；可查阅数据服《塔罗 78 牌与经典牌阵》。',
  ],
  lenormand: [
    '雷诺曼重双牌与多牌组合语法：左牌主语、右牌修饰，先定吉凶基调再连句。',
  ],
  astrology: [
    '本命盘先抓上升与命主星，再看日月落座、庙旺落陷与容许度最小的紧密相位。',
  ],
  runes: [
    '古弗萨克 24 符文按三组与正逆位解象，诺伦三阵重「成因→当下→走向」连贯脉络。',
  ],
  numerology: [
    '生命路径数定底层天赋与功课，流年数定当年九年周期节奏，可对照卡巴拉十质点。',
  ],
  astro_dice: [
    '占星骰子三维公式：【行星】以【星座】的方式显化在【宫位】，入庙/入旺加分。',
  ],
  qimen: [
    '三吉门（休、生、开）临日干或用神宫且得旺相，主顺遂得助；伤、死、惊门逢克或空亡宜守不宜急攻。',
    '求财重看生门与甲子戊，合作看六合，事业看开门，切记避开五不遇时与击刑入墓之象。',
  ],
  liuyao: [
    '断卦以用神为纲、月建日辰为提纲：原神发动生用主事成，忌神发动克用需防阻滞。',
    '用神旬空若旺相则为待时之象，出空填实之日可应；动爻化回头生则后劲足，化回头克则防变数。',
  ],
  meihua: [
    '体卦为己、用卦为事：用生体主得外力相助，体用比和主合作顺遂，体克用费力可成，用克体防阻耗。',
    '互卦主过程演变，变卦定终局归宿，结合起卦时令五行旺衰综合研判。',
  ],
  daliuren: [
    '初传主开端、中传主经过、末传主结局；四课辨人我生克，天乙贵人临旺地多得关键助力。',
  ],
  xiaoliuren: [
    '大安利守成、留连防拖延、速喜利捷报、赤口防口舌、小吉主顺和、空亡宜静待时机。',
  ],
};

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

  if (!facts && result.blocks.length) {
    for (const b of result.blocks.slice(0, 4)) {
      if (b.type === 'kv') cards.push({ title: b.title || '盘面', lines: b.items.slice(0, 8).map(x => `${x.k}：${x.v}`) });
      else if (b.type === 'lines') cards.push({ title: b.title || '说明', lines: b.lines.slice(0, 8) });
      else if (b.type === 'chips') cards.push({ title: b.title || '要点', lines: b.items.slice(0, 10) });
    }
  }

  const tips = CLASSICAL_TIPS[input.method];
  if (tips?.length) {
    cards.push({ title: '经典断语速查', lines: tips });
  }

  return cards;
}
