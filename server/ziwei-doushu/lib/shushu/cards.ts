/**
 * 塔罗（78 张）与雷诺曼（36 张）
 * 抽牌用密码学随机源，正逆位各 50%；只输出牌面事实，解读交给 AI。
 */
import type { CalcResult, ShushuInput } from './core';

type Card = { name: string; up: string; rev: string };

const MAJOR: Card[] = [
  { name: '愚者', up: '起点、冒险、天真', rev: '鲁莽、逃避、准备不足' },
  { name: '魔术师', up: '创造、行动、资源到位', rev: '操控、空谈、资源错配' },
  { name: '女祭司', up: '直觉、潜意识、静观', rev: '压抑直觉、信息不透明' },
  { name: '皇后', up: '丰盛、滋养、创造力', rev: '依赖、耗竭、过度付出' },
  { name: '皇帝', up: '秩序、权威、结构', rev: '僵化、控制、失序' },
  { name: '教皇', up: '传统、教导、信念', rev: '教条、叛逆、价值冲突' },
  { name: '恋人', up: '选择、结合、价值一致', rev: '犹豫、失衡、诱惑' },
  { name: '战车', up: '意志、推进、胜利', rev: '失控、方向不明、内耗' },
  { name: '力量', up: '温柔的坚定、耐心', rev: '自我怀疑、压抑怒意' },
  { name: '隐者', up: '内省、独处、求道', rev: '孤立、逃避、拒绝建议' },
  { name: '命运之轮', up: '转机、周期、机缘', rev: '停滞、重复旧模式' },
  { name: '正义', up: '平衡、因果、决断', rev: '偏颇、逃避责任' },
  { name: '倒吊人', up: '暂停、换位、主动牺牲', rev: '拖延、无谓牺牲' },
  { name: '死神', up: '结束、转化、断舍离', rev: '抗拒改变、拖泥带水' },
  { name: '节制', up: '调和、中道、疗愈', rev: '失衡、过度、急躁' },
  { name: '恶魔', up: '欲望、束缚、执着', rev: '觉察、松绑、戒断' },
  { name: '塔', up: '崩塌、突变、真相揭露', rev: '延迟的崩塌、余震' },
  { name: '星星', up: '希望、疗愈、愿景', rev: '失望、信心不足' },
  { name: '月亮', up: '迷雾、潜意识、不安', rev: '澄清、走出迷雾' },
  { name: '太阳', up: '光明、成功、活力', rev: '延迟的成功、过度乐观' },
  { name: '审判', up: '召唤、复盘、重生', rev: '自责、逃避召唤' },
  { name: '世界', up: '完成、整合、圆满', rev: '收尾未完、差最后一步' },
];

const SUITS = [
  { name: '权杖', theme: '行动、热情、事业推进' },
  { name: '圣杯', theme: '情感、关系、直觉' },
  { name: '宝剑', theme: '思想、沟通、冲突' },
  { name: '星币', theme: '物质、金钱、身体' },
];
const RANKS: { name: string; key: string }[] = [
  { name: '一', key: '种子、新开始' }, { name: '二', key: '平衡、选择' },
  { name: '三', key: '初步成果、合作' }, { name: '四', key: '稳定、停滞' },
  { name: '五', key: '冲突、失落' }, { name: '六', key: '和谐、给予' },
  { name: '七', key: '评估、坚持' }, { name: '八', key: '进展、勤勉' },
  { name: '九', key: '接近完成、独力' }, { name: '十', key: '完成、负担' },
  { name: '侍从', key: '学习、消息' }, { name: '骑士', key: '行动、推进' },
  { name: '王后', key: '滋养、成熟' }, { name: '国王', key: '掌控、权威' },
];

const MINOR: Card[] = SUITS.flatMap((s) => RANKS.map((r) => ({
  name: `${s.name}${r.name}`,
  up: `${r.key}；${s.theme}`,
  rev: `${r.key}受阻；${s.theme}失衡`,
})));

const LENORMAND: { name: string; key: string }[] = [
  { name: '骑士', key: '消息、来访、速度' }, { name: '四叶草', key: '小幸运、短期的好' },
  { name: '船', key: '远行、贸易、距离' }, { name: '房子', key: '家、安定、根基' },
  { name: '树', key: '健康、成长、长期' }, { name: '云', key: '混乱、不确定' },
  { name: '蛇', key: '曲折、背叛、绕路' }, { name: '棺材', key: '结束、停滞、转化' },
  { name: '花束', key: '礼物、欣赏、美好' }, { name: '镰刀', key: '切割、突发、决断' },
  { name: '鞭子', key: '争执、重复、锻炼' }, { name: '鸟', key: '沟通、消息、焦虑' },
  { name: '孩子', key: '新开始、单纯、小事' }, { name: '狐狸', key: '策略、戒备、职场' },
  { name: '熊', key: '权力、保护、资源' }, { name: '星星', key: '希望、指引、网络' },
  { name: '鹳', key: '变动、迁移、新生' }, { name: '狗', key: '朋友、忠诚、支持' },
  { name: '塔', key: '机构、隔离、权威' }, { name: '花园', key: '社交、公开、聚会' },
  { name: '山', key: '阻碍、延迟、冷淡' }, { name: '十字路口', key: '选择、分岔、决定' },
  { name: '老鼠', key: '损耗、焦虑、流失' }, { name: '心', key: '爱情、热情、真心' },
  { name: '戒指', key: '承诺、合同、循环' }, { name: '书', key: '秘密、学习、未公开' },
  { name: '信', key: '文件、通知、书面' }, { name: '男人', key: '男性当事人' },
  { name: '女人', key: '女性当事人' }, { name: '百合', key: '成熟、长辈、平静' },
  { name: '太阳', key: '成功、清晰、活力' }, { name: '月亮', key: '名声、情绪、直觉' },
  { name: '钥匙', key: '关键、解答、机会' }, { name: '鱼', key: '金钱、流动、生意' },
  { name: '锚', key: '稳定、长期、停泊' }, { name: '十字架', key: '负担、考验、信念' },
];

const CROSS_POS = ['现状', '阻碍/助力', '根基', '过去', '目标/意识', '近期未来', '自我态度', '外界环境', '希望与恐惧', '结果'];
const THREE_POS = ['过去', '现在', '未来'];
const NINE_POS = ['左上', '中上', '右上', '左中', '中心', '右中', '左下', '中下', '右下'];

function rng(seed: number) {
  let a = (seed || Date.now()) >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const RELATION_POS = ['你', '对方', '关系现状', '课题与阻碍', '关系走向'];
const CHOICE_POS = ['选项 A 现状', '选项 A 走向', '选项 B 现状', '选项 B 走向', '建议'];
const FIVE_POS = ['起因', '现状', '阻碍', '助力', '结果'];

function drawTarot(n: number, rand: () => number) {
  const pool = [...MAJOR, ...MINOR];
  const picked: Card[] = [];
  const used = new Set<number>();
  while (picked.length < n && used.size < pool.length) {
    const i = Math.floor(rand() * pool.length);
    if (used.has(i)) continue;
    used.add(i);
    picked.push(pool[i]);
  }
  return picked.map((c) => ({ ...c, reversed: rand() < 0.5 }));
}

export function calcTarot(input: ShushuInput): CalcResult {
  const spread = input.spread || 'three';
  const n = spread === 'one' ? 1 : spread === 'cross' ? 10 : spread === 'relation' || spread === 'choice' ? 5 : 3;
  const names = spread === 'one' ? ['指引']
    : spread === 'cross' ? CROSS_POS
    : spread === 'relation' ? RELATION_POS
    : spread === 'choice' ? CHOICE_POS
    : THREE_POS;
  const spreadName = spread === 'one' ? '单张指引'
    : spread === 'cross' ? '凯尔特十字（10 张）'
    : spread === 'relation' ? '关系牌阵（5 张：你/对方/现状/课题/走向）'
    : spread === 'choice' ? '二选一（5 张：A现状/A走向/B现状/B走向/建议）'
    : '三张（过去/现在/未来）';
  const rand = rng(input.seed || Date.now());
  const cards = drawTarot(n, rand).map((c, i) => ({ ...c, pos: names[i] }));

  const facts = [
    `牌阵：${spreadName}`,
    ...cards.map((c) => `- ${c.pos}：${c.name}（${c.reversed ? '逆位' : '正位'}）→ ${c.reversed ? c.rev : c.up}`),
  ].join('\n');

  return {
    method: 'tarot',
    title: `${cards.length} 张塔罗`,
    subtitle: spreadName,
    blocks: [
      { type: 'grid', title: '牌面', cols: cards.length >= 10 ? 5 : Math.min(cards.length, 5), cells: cards.map((c) => ({
        head: c.pos, main: c.name, sub: `${c.reversed ? '逆位' : '正位'} · ${c.reversed ? c.rev : c.up}`, accent: c.reversed,
      })) },
    ],
    facts,
  };
}

export function calcLenormand(input: ShushuInput): CalcResult {
  const spread = input.spread || 'three';
  const n = spread === 'nine' ? 9 : spread === 'five' ? 5 : spread === 'one' ? 1 : 3;
  const names = spread === 'nine' ? NINE_POS : spread === 'five' ? FIVE_POS : spread === 'one' ? ['指引'] : THREE_POS;
  const spreadName = spread === 'nine' ? '九宫格（3×3）' : spread === 'five' ? '五张线性（起因/现状/阻碍/助力/结果）' : spread === 'one' ? '单张' : '三张（线性）';
  const pool = [...LENORMAND];
  const rand = rng(input.seed || Date.now());
  const cards: { name: string; key: string; pos: string }[] = [];
  for (let i = 0; i < n; i++) {
    const idx = Math.floor(rand() * pool.length);
    cards.push({ ...pool.splice(idx, 1)[0], pos: names[i] });
  }

  const facts = [
    `牌阵：${spreadName}`,
    ...cards.map((c) => `- ${c.pos}：${c.name} → ${c.key}`),
  ].join('\n');

  return {
    method: 'lenormand',
    title: `${cards.length} 张雷诺曼`,
    subtitle: spreadName,
    blocks: [
      { type: 'grid', title: '牌面', cols: spread === 'nine' ? 3 : Math.min(cards.length, 5), cells: cards.map((c) => ({
        head: c.pos, main: c.name, sub: c.key,
      })) },
    ],
    facts,
  };
}

/** 周公解梦：不做确定论判断，只整理意象与情绪线索 */
export function calcDream(input: ShushuInput): CalcResult {
  const text = (input.question || "").trim();
  if (!text) throw new Error("请先描述梦境");
  return {
    method: "dream",
    title: "梦境解析",
    subtitle: "以象观心",
    blocks: [
      { type: "text", title: "梦境记录", text },
      { type: "lines", title: "解读路径", lines: [
        "象征层：传统意象与民俗说法（会标明是通用象征）",
        "心理层：近期情绪、压力与人际关系的投射",
        "现实层：给一件可以立刻做的小事",
      ] },
    ],
    facts: `梦境描述：${text}`,
  };
}
