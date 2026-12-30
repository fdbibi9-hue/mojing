/**
 * 西玄术数扩展引擎：
 * - runes（北欧卢恩 24 符文 Elder Futhark）
 * - numerology（毕达哥拉斯生命灵数与卡巴拉生命之树）
 * - astro_dice（占星骰子三维速断）
 */
import { type CalcResult, type ShushuInput, parseDT, dtText } from './core';

function seededRng(seed: number): () => number {
  let s = (seed >>> 0) || 0x9e3779b9;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function makeSeed(input: ShushuInput, salt: number): number {
  if (typeof input.seed === 'number' && Number.isFinite(input.seed)) {
    return (Math.floor(input.seed) ^ salt) >>> 0;
  }
  const dt = parseDT(input.datetime);
  const q = (input.question || '').trim();
  let h = (dt.y * 37 + dt.mo * 101 + dt.d * 313 + dt.h * 997 + dt.mi * 17 + salt) >>> 0;
  for (let i = 0; i < q.length; i++) {
    h = (Math.imul(h, 31) + q.charCodeAt(i)) >>> 0;
  }
  if (input.numbers?.length) {
    for (const n of input.numbers) h = (Math.imul(h, 33) + (n | 0)) >>> 0;
  }
  return h || 1;
}

// ── 1. 北欧卢恩 24 符文（Elder Futhark） ────────────────────────────────────

interface RuneDef {
  id: number;
  symbol: string;
  name: string;
  zh: string;
  aett: string;
  reversible: boolean;
  up: string;
  rev: string;
}

const RUNES: RuneDef[] = [
  { id: 1, symbol: 'ᚠ', name: 'Fehu', zh: '财富', aett: '弗雷组', reversible: true, up: '资源启动、收获丰盛、价值流动', rev: '暂缓消耗、检视资金漏损' },
  { id: 2, symbol: 'ᚢ', name: 'Uruz', zh: '原力', aett: '弗雷组', reversible: true, up: '生命力旺盛、突破瓶颈、体能恢复', rev: '避免精力透支、先休整再发力' },
  { id: 3, symbol: 'ᚦ', name: 'Thurisaz', zh: '荆棘', aett: '弗雷组', reversible: true, up: '果断立界、清除阻碍、借势防御', rev: '忌冲动硬碰、宜三思后行' },
  { id: 4, symbol: 'ᚨ', name: 'Ansuz', zh: '讯息', aett: '弗雷组', reversible: true, up: '贵人指点、灵感通达、沟通顺畅', rev: '核对细节、防止误解与信息偏差' },
  { id: 5, symbol: 'ᚱ', name: 'Raidho', zh: '旅程', aett: '弗雷组', reversible: true, up: '步调顺畅、推进项目、利出行搬迁', rev: '行程微调、放慢节奏重排优先级' },
  { id: 6, symbol: 'ᚲ', name: 'Kenaz', zh: '火炬', aett: '弗雷组', reversible: true, up: '看清真相、创意闪光、技艺精进', rev: '灵感暂钝、宜换视角复盘' },
  { id: 7, symbol: 'ᚷ', name: 'Gebo', zh: '馈赠', aett: '弗雷组', reversible: false, up: '平等互惠、合作双赢、良缘馈赠', rev: '平等互惠、合作双赢' },
  { id: 8, symbol: 'ᚹ', name: 'Wunjo', zh: '喜悦', aett: '弗雷组', reversible: true, up: '顺心达成、团队融洽、阶段丰盈', rev: '调适期待、勿因小波折气馁' },
  { id: 9, symbol: 'ᚺ', name: 'Hagalaz', zh: '冰雹', aett: '海姆达尔组', reversible: false, up: '外部变局洗礼、破旧立新之机', rev: '外部变局洗礼、破旧立新之机' },
  { id: 10, symbol: 'ᚾ', name: 'Nauthiz', zh: '磨砺', aett: '海姆达尔组', reversible: true, up: '聚焦刚需、以自律克制换取韧性', rev: '放下焦虑强求、量力而行' },
  { id: 11, symbol: 'ᛁ', name: 'Isa', zh: '寒冰', aett: '海姆达尔组', reversible: false, up: '暂且静观、冻结等待更佳窗口', rev: '暂且静观、冻结等待更佳窗口' },
  { id: 12, symbol: 'ᛃ', name: 'Jera', zh: '丰收', aett: '海姆达尔组', reversible: false, up: '顺时而获、长期积累迎来兑现', rev: '顺时而获、长期积累迎来兑现' },
  { id: 13, symbol: 'ᛇ', name: 'Eihwaz', zh: '紫杉', aett: '海姆达尔组', reversible: false, up: '深层守护、穿越转型、以柔韧胜', rev: '深层守护、穿越转型、以柔韧胜' },
  { id: 14, symbol: 'ᛈ', name: 'Perthro', zh: '机缘', aett: '海姆达尔组', reversible: true, up: '隐藏线索浮现、迎来意外转机', rev: '局势未明前保留底牌、勿轻举妄动' },
  { id: 15, symbol: 'ᛉ', name: 'Algiz', zh: '护佑', aett: '海姆达尔组', reversible: true, up: '直觉敏锐、边界稳固、逢凶化吉', rev: '加固个人边界、防范过度消耗' },
  { id: 16, symbol: 'ᛊ', name: 'Sowilo', zh: '太阳', aett: '海姆达尔组', reversible: false, up: '明朗胜利、信心照亮、清晰决断', rev: '明朗胜利、信心照亮、清晰决断' },
  { id: 17, symbol: 'ᛏ', name: 'Tiwaz', zh: '决断', aett: '提尔组', reversible: true, up: '坚守原则、勇敢担当、竞争取胜', rev: '避免优柔或固执、重估胜率' },
  { id: 18, symbol: 'ᛒ', name: 'Berkano', zh: '新生', aett: '提尔组', reversible: true, up: '新计划孕育、温和疗愈、稳步成长', rev: '循序渐进、给项目更多孵化时间' },
  { id: 19, symbol: 'ᛖ', name: 'Ehwaz', zh: '协行', aett: '提尔组', reversible: true, up: '信任伙伴、默契推进、顺势提速', rev: '对齐双方步调、先沟通再行动' },
  { id: 20, symbol: 'ᛗ', name: 'Mannaz', zh: '人本', aett: '提尔组', reversible: true, up: '清晰自我认知、善借社群同盟之力', rev: '跳出孤立内耗、主动寻求外援' },
  { id: 21, symbol: 'ᛚ', name: 'Laguz', zh: '水流', aett: '提尔组', reversible: true, up: '顺势而为、直觉灵动、情绪滋养', rev: '厘清情绪与事实、避免盲从感性' },
  { id: 22, symbol: 'ᛜ', name: 'Ingwaz', zh: '种子', aett: '提尔组', reversible: false, up: '阶段圆满收尾、新势能静待破土', rev: '阶段圆满收尾、新势能静待破土' },
  { id: 23, symbol: 'ᛞ', name: 'Dagaz', zh: '黎明', aett: '提尔组', reversible: false, up: '拨云见日、关键转折、崭新周期', rev: '拨云见日、关键转折、崭新周期' },
  { id: 24, symbol: 'ᛟ', name: 'Othala', zh: '根基', aett: '提尔组', reversible: true, up: '稳固家业、盘活既有经验与资源', rev: '放下过时惯性、更新底层方法' },
];

const RUNE_SPREADS: Record<string, { label: string; positions: string[] }> = {
  single: { label: '单符文 · 今日启示', positions: ['核心指引'] },
  norns: { label: '三符文 · 诺伦时间阵', positions: ['过去成因 (Urd)', '当下课题 (Verdandi)', '未来走向 (Skuld)'] },
  cross: { label: '五符文 · 十字深度阵', positions: ['核心现状', '阻碍与考验', '助力与资源', '潜意识根基', '结果与建议'] },
};

export function calcRunes(input: ShushuInput): CalcResult {
  const spreadKey = input.spread && RUNE_SPREADS[input.spread] ? input.spread : 'norns';
  const spread = RUNE_SPREADS[spreadKey];
  const rng = seededRng(makeSeed(input, 0x52554e45));

  const pool = [...RUNES];
  const drawn = spread.positions.map((pos) => {
    const idx = Math.floor(rng() * pool.length);
    const rune = pool.splice(idx, 1)[0];
    const reversed = rune.reversible && rng() < 0.35;
    return { pos, rune, reversed };
  });

  const summaryLine = drawn
    .map((d) => `${d.rune.symbol} ${d.rune.zh}(${d.reversed ? '逆位' : '正位'})`)
    .join(' · ');

  const facts = [
    `牌阵：${spread.label}`,
    input.question ? `所问：${input.question}` : '',
    '【符文落位】',
    ...drawn.map((d) => `  ${d.pos}：${d.rune.symbol} ${d.rune.name}（${d.rune.zh} · ${d.rune.aett} · ${d.reversed ? '逆位' : '正位'}）— ${d.reversed ? d.rune.rev : d.rune.up}`),
  ].filter(Boolean).join('\n');

  return {
    method: 'runes',
    title: `卢恩符文 · ${spread.label}`,
    subtitle: summaryLine,
    blocks: [
      {
        type: 'grid',
        title: spread.label,
        cols: drawn.length === 1 ? 1 : drawn.length === 3 ? 3 : 2,
        cells: drawn.map((d) => ({
          head: d.pos,
          main: `${d.rune.symbol} ${d.rune.zh}`,
          sub: `${d.rune.name} · ${d.reversed ? '逆位' : '正位'}`,
          accent: !d.reversed,
        })),
      },
      {
        type: 'lines',
        title: '符文逐位断语',
        lines: drawn.map((d) => `${d.pos}｜${d.rune.symbol} ${d.rune.zh}（${d.reversed ? '逆位' : '正位'}）：${d.reversed ? d.rune.rev : d.rune.up}`),
      },
    ],
    facts,
  };
}

// ── 2. 毕达哥拉斯生命灵数与卡巴拉生命之树 ──────────────────────────────────

function digitSum(n: number): number {
  return String(Math.abs(n)).split('').reduce((acc, ch) => acc + (Number(ch) || 0), 0);
}

function reduceLifePath(n: number): number {
  let cur = n;
  while (cur > 9 && cur !== 11 && cur !== 22 && cur !== 33) {
    cur = digitSum(cur);
  }
  return cur;
}

function reduce1to9(n: number): number {
  let cur = n;
  while (cur > 9) cur = digitSum(cur);
  return cur || 9;
}

const LIFE_PATH_INFO: Record<number, { archetype: string; strengths: string; lesson: string; sephirah: string }> = {
  1: { archetype: '开创者', strengths: '独立自主、破局执行、目标明确', lesson: '学会倾听与协作，避免独断', sephirah: '1 Kether（王冠 · 源头意志）' },
  2: { archetype: '协作者', strengths: '细腻敏锐、外交调和、深度共情', lesson: '建立清晰边界，避免过度迎合', sephirah: '2 Chokmah（智慧 · 灵感连结）' },
  3: { archetype: '表达者', strengths: '创意丰沛、沟通感染力、乐观灵动', lesson: '聚焦深耕，把灵感转化为作品', sephirah: '3 Binah（理解 · 结构塑形）' },
  4: { archetype: '建构者', strengths: '踏实可靠、系统秩序、长期主义', lesson: '保持适度弹性，接纳新变化', sephirah: '4 Chesed（慈悲 · 稳健扩张）' },
  5: { archetype: '探索者', strengths: '自由适应、跨界学习、敢于试错', lesson: '沉淀核心护城河，忌过度分散', sephirah: '5 Geburah（严厉 · 边界自律）' },
  6: { archetype: '守护者', strengths: '责任担当、审美疗愈、凝聚团队', lesson: '先滋养自己，避免过度操心', sephirah: '6 Tiphareth（美 · 核心平衡）' },
  7: { archetype: '求道者', strengths: '深度思考、逻辑洞察、直觉研究', lesson: '走出象牙塔，与现实温情互动', sephirah: '7 Netzach（胜利 · 情感恒心）' },
  8: { archetype: '掌局者', strengths: '资源整合、商业判断、权责担当', lesson: '兼顾长期公义，勿唯短期结果论', sephirah: '8 Hod（荣耀 · 理性秩序）' },
  9: { archetype: '大爱者', strengths: '宏大格局、艺术共情、慈悲视野', lesson: '学会现实落地与果断断舍离', sephirah: '9 Yesod（基础 · 潜意识显化）' },
  11: { archetype: '大师数 11/2 · 直觉启迪者', strengths: '高频直觉、先锋创意、公众启发力', lesson: '稳住情绪重心，脚踏实地兑现灵感', sephirah: '2 Chokmah × 1 Kether（高频启迪）' },
  22: { archetype: '大师数 22/4 · 宏图建筑师', strengths: '将宏大愿景化为稳固现实系统的超级实干力', lesson: '拆解大目标为可执行阶段，避免完美主义内耗', sephirah: '4 Chesed × 10 Malkuth（大器显化）' },
  33: { archetype: '大师数 33/6 · 大爱导师', strengths: '深层疗愈、以身作则、滋养众人的精神感召', lesson: '量力而行，不背负超载的拯救者压力', sephirah: '6 Tiphareth（慈悲与美之合）' },
};

const PERSONAL_YEAR_TIPS: Record<number, string> = {
  1: '流年 1（开局播种年）：利启动新赛道、立新规与大胆破冰。',
  2: '流年 2（蓄力合作年）：利谈合作、修关系与耐心打磨细节。',
  3: '流年 3（表达破圈年）：利创意输出、内容曝光与社交拓展。',
  4: '流年 4（夯实地基年）：利建制度、攒积蓄、体检与长期投入。',
  5: '流年 5（跃迁变化年）：利出行、跳槽、跨界与主动迭代。',
  6: '流年 6（责任归属年）：利婚恋家庭、置业与稳固核心团队。',
  7: '流年 7（内省精进年）：利深造考证、战略复盘与独自打磨。',
  8: '流年 8（收获掌局年）：利升职变现、谈大单与扩大影响力。',
  9: { toString: () => '' } as unknown as string,
};
PERSONAL_YEAR_TIPS[9] = '流年 9（收官清仓年）：利结案复盘、断舍离旧局，为新周期腾空间。';

export function calcNumerology(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const rawTotal = digitSum(dt.y) + digitSum(dt.mo) + digitSum(dt.d);
  const lifePath = reduceLifePath(rawTotal);
  const birthdayNum = reduce1to9(dt.d);
  const nowYear = new Date().getFullYear();
  const personalYear = reduce1to9(digitSum(dt.mo) + digitSum(dt.d) + digitSum(nowYear));
  const info = LIFE_PATH_INFO[lifePath] || LIFE_PATH_INFO[reduce1to9(lifePath)];
  const yearTip = PERSONAL_YEAR_TIPS[personalYear] || '';

  const facts = [
    `出生日期：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')}`,
    `生命路径数：${lifePath}（${info.archetype}）`,
    `先天生日数：${birthdayNum}　${nowYear}流年数：${personalYear}`,
    `卡巴拉生命之树对应：${info.sephirah}`,
    `核心天赋：${info.strengths}`,
    `成长功课：${info.lesson}`,
    `当年流年节奏：${yearTip}`,
  ].join('\n');

  return {
    method: 'numerology',
    title: `生命灵数 ${lifePath} · ${info.archetype}`,
    subtitle: `${nowYear} 流年数 ${personalYear} · 生日数 ${birthdayNum}`,
    blocks: [
      {
        type: 'kv',
        title: '灵数核心参数',
        items: [
          { k: '生命路径数', v: `${lifePath}（${info.archetype}）` },
          { k: '先天生日数', v: String(birthdayNum) },
          { k: `${nowYear} 流年数`, v: `第 ${personalYear} 年` },
          { k: '生命之树对应', v: info.sephirah },
        ],
      },
      {
        type: 'lines',
        title: '原型与流年速览',
        lines: [
          `核心天赋：${info.strengths}`,
          `成长功课：${info.lesson}`,
          yearTip,
        ],
      },
    ],
    facts,
  };
}

// ── 3. 占星骰子（12 行星/南北交 × 12 星座 × 12 宫位） ────────────────────

const DICE_PLANETS = [
  { name: '太阳', sym: '☉', theme: '核心焦点、自信展现、显性权责', domicile: ['狮子'], exalt: ['白羊'] },
  { name: '月亮', sym: '☽', theme: '情绪需求、安全感、日常照顾与直觉', domicile: ['巨蟹'], exalt: ['金牛'] },
  { name: '水星', sym: '☿', theme: '沟通协商、信息合同、学习与短途事务', domicile: ['双子', '处女'], exalt: ['处女'] },
  { name: '金星', sym: '♀', theme: '关系和谐、审美价值、人缘与小确幸财运', domicile: ['金牛', '天秤'], exalt: ['双鱼'] },
  { name: '火星', sym: '♂', theme: '行动推进、竞争魄力、需要果断发力', domicile: ['白羊', '天蝎'], exalt: ['摩羯'] },
  { name: '木星', sym: '♃', theme: '贵人扩张、宏观机遇、顺势放大', domicile: ['射手', '双鱼'], exalt: ['巨蟹'] },
  { name: '土星', sym: '♄', theme: '现实考验、长期责任、稳扎稳打', domicile: ['摩羯', '水瓶'], exalt: ['天秤'] },
  { name: '天王星', sym: '♅', theme: '突发变量、打破常规、独立革新', domicile: ['水瓶'], exalt: [] },
  { name: '海王星', sym: '♆', theme: '灵感共情、愿景遐想、宜核实边界', domicile: ['双鱼'], exalt: [] },
  { name: '冥王星', sym: '♇', theme: '深层转化、核心资源重组、彻底决断', domicile: ['天蝎'], exalt: [] },
  { name: '北交点', sym: '☊', theme: '顺势成长的新方向，值得勇敢迈进', domicile: [], exalt: [] },
  { name: '南交点', sym: '☋', theme: '熟悉惯性与过往经验，宜借力勿恋旧', domicile: [], exalt: [] },
];

const DICE_SIGNS = [
  { name: '白羊', style: '直接果断、先做再调' },
  { name: '金牛', style: '稳健务实、重质感与回报' },
  { name: '双子', style: '灵活多线、善沟通收集信息' },
  { name: '巨蟹', style: '温和守护、重情绪与归属感' },
  { name: '狮子', style: '大方自信、敢于走到台前' },
  { name: '处女', style: '细致务实、重流程与细节优化' },
  { name: '天秤', style: '平衡协调、重契约与体面合作' },
  { name: '天蝎', style: '专注深刻、直击本质与资源绑定' },
  { name: '射手', style: '乐观宏观、眼光长远与探索拓展' },
  { name: '摩羯', style: '克制自律、重长期结果与结构' },
  { name: '水瓶', style: '独立理性、跳出框架寻求新解' },
  { name: '双鱼', style: '包容直觉、柔和流动与艺术灵感' },
];

const DICE_HOUSES = [
  { num: 1, name: '第1宫 · 自我与起跑', area: '个人立场、外在状态与主动权' },
  { num: 2, name: '第2宫 · 财富与价值', area: '现金流、薪酬定价与可支配资源' },
  { num: 3, name: '第3宫 · 沟通与学习', area: '谈判消息、文书细节与日常奔波' },
  { num: 4, name: '第4宫 · 家庭与根基', area: '原生家庭、居所安全感与后方大本营' },
  { num: 5, name: '第5宫 · 恋爱与创意', area: '情感互动、才华展示与愉悦投入' },
  { num: 6, name: '第6宫 · 工作与健康', area: '日常流程、团队协作与作息保养' },
  { num: 7, name: '第7宫 · 伴侣与合作', area: '一对一关系、商业合伙与契约对象' },
  { num: 8, name: '第8宫 · 深层与偏财', area: '他人资源、合作分红、信任与心理蜕变' },
  { num: 9, name: '第9宫 · 远行与进阶', area: '进修出国、长远规划与跨地域机会' },
  { num: 10, name: '第10宫 · 事业与名望', area: '职权晋升、社会成就与公众口碑' },
  { num: 11, name: '第11宫 · 社群与人脉', area: '朋友贵人、团队愿景与圈层杠杆' },
  { num: 12, name: '第12宫 · 潜意识与幕后', area: '幕后筹备、独处沉淀与隐性因素' },
];

export function calcAstroDice(input: ShushuInput): CalcResult {
  const rng = seededRng(makeSeed(input, 0x44494345));
  const planet = DICE_PLANETS[Math.floor(rng() * DICE_PLANETS.length)];
  const sign = DICE_SIGNS[Math.floor(rng() * DICE_SIGNS.length)];
  const house = DICE_HOUSES[Math.floor(rng() * DICE_HOUSES.length)];

  const dignity = planet.domicile.includes(sign.name)
    ? '入庙（能量顺畅强旺）'
    : planet.exalt.includes(sign.name)
      ? '入旺（易得助力加持）'
      : '中性落座（依现实策略调适）';

  const sentence = `${planet.name}（${planet.theme}）以${sign.name}座「${sign.style}」的方式，显化在${house.name}（${house.area}）。`;
  const nowStr = dtText(parseDT(input.datetime));

  const facts = [
    `起骰时间：${nowStr}`,
    input.question ? `所问：${input.question}` : '',
    `三维组合：${planet.sym} ${planet.name} × ${sign.name}座 × ${house.name}`,
    `行星状态：${dignity}`,
    `一句话速断：${sentence}`,
  ].filter(Boolean).join('\n');

  return {
    method: 'astro_dice',
    title: `占星骰子 · ${planet.name} × ${sign.name}座 × 第${house.num}宫`,
    subtitle: dignity,
    blocks: [
      {
        type: 'grid',
        title: '三维骰象',
        cols: 3,
        cells: [
          { head: '行星 · 主题', main: `${planet.sym} ${planet.name}`, sub: planet.theme, accent: true },
          { head: '星座 · 方式', main: `${sign.name}座`, sub: sign.style },
          { head: '宫位 · 领域', main: `第${house.num}宫`, sub: house.area },
        ],
      },
      {
        type: 'lines',
        title: '三维速断',
        lines: [
          `尊贵状态：${dignity}`,
          `综合句式：${sentence}`,
        ],
      },
    ],
    facts,
  };
}
