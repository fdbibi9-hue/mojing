/**
 * 吠陀占星（Jyotish）· 本地规则解读（server）。
 * 输入已排定的 VedicChart，直接取盘面事实出卡片；不调用 AI、不重新排盘。
 * 口径：上升/月亮/九曜落宫/瑜伽/大运只做风格与课题描述，不做吉凶断言。
 */
import type { VedicChart } from '@/lib/vedic';
import type { LocalCard } from './cards';

const SIGN_TRAIT: Record<string, string> = {
  白羊: '直接、启动快，遇事先行动再修正，竞争心与开创力强。',
  金牛: '稳、重感官与安全感，节奏偏慢但耐力好，认定的事不易改。',
  双子: '信息型选手，好奇心强、反应快，擅长沟通与多线并行。',
  巨蟹: '情感与保护欲强，重视家与归属，判断常跟着安全感走。',
  狮子: '外放、重尊严与舞台感，愿意承担，也希望被看见。',
  处女: '细致、重秩序与方法，擅长拆解问题，容易对自己要求过高。',
  天秤: '重关系与平衡，审美好、会协调，做决定时容易反复权衡。',
  天蝎: '深水型，洞察与专注力强，爱憎分明，擅长处理复杂局面。',
  射手: '向外扩张型，重意义与自由，乐观、爱探索，不耐琐碎。',
  摩羯: '结构型，重责任与长期积累，能扛压，节奏稳但偏保守。',
  水瓶: '抽离型，重理念与独立，思路跳脱，不喜欢被传统框住。',
  双鱼: '感受型，共情与想象力强，边界感偏弱，适合创作与疗愈。',
};

const HOUSE_THEME: Record<number, string> = {
  1: '自我形象与人生方向',
  2: '资源、语言与家庭积累',
  3: '学习、表达与行动半径',
  4: '家庭、居所与内在安全感',
  5: '创造、子女与自我表现',
  6: '健康、日常与解决问题',
  7: '伴侣、合作与对外关系',
  8: '变化、深度与共享资源',
  9: '信念、远行与师长缘',
  10: '事业、社会角色与公众成绩',
  11: '圈子、收益与长期愿景',
  12: '休息、隐退与内在整合',
};

const PLANET_KEY: Record<string, string> = {
  太阳: '自我、权威与父亲议题',
  月亮: '情绪、心智与母亲议题',
  火星: '行动力、竞争与勇气',
  水星: '思维、沟通与学习',
  木星: '扩张、智慧与机遇',
  金星: '关系、审美与享受',
  土星: '责任、限制与磨炼',
  罗睺: '执念、突变与世俗欲望',
  计都: '出离、顿悟与放手',
};

const DASHA_THEME: Record<string, string> = {
  太阳: '自我定位与权威关系成为主线，适合建立个人招牌',
  月亮: '情绪与家庭议题被放大，节奏宜柔，重身心照顾',
  火星: '行动与竞争加速，适合推进硬任务，注意别硬碰硬',
  水星: '学习、表达、交易活跃，靠信息与沟通拿结果',
  木星: '扩张与机会期，适合进修、远行、把盘子做大',
  金星: '关系、审美与享受抬头，合作与内容表达更顺',
  土星: '责任与结构期，慢工出细活，熬得住就有沉淀',
  罗睺: '欲望与变量增多，容易上头，适合试新但要留后手',
  计都: '收束与转向期，适合减法、复盘与内在整理',
};

function currentPeriod(chart: VedicChart, now = new Date()) {
  const iso = now.toISOString().slice(0, 10);
  for (const maha of chart.dasha.sequence) {
    if (iso >= maha.start && iso < maha.end) {
      const antar = maha.sub.find(s => iso >= s.start && iso < s.end) ?? null;
      return { maha, antar };
    }
  }
  return null;
}

function planetLine(name: string, p?: { sign: string; house: number; nakshatra: string; dignity?: string; retrograde?: boolean }) {
  if (!p) return `${name}：盘面未提供`;
  const flags = [p.dignity || '', p.retrograde ? '逆行' : ''].filter(Boolean).join('·');
  return `${name}（${PLANET_KEY[name] || '个人课题'}）落第 ${p.house} 宫 ${p.sign}座${flags ? `（${flags}）` : ''}：这股能量主要用在「${HOUSE_THEME[p.house] || '人生整合'}」。`;
}

export function localVedicCards(chart: VedicChart, topicLabel?: string): LocalCard[] {
  const cards: LocalCard[] = [];
  if (topicLabel) {
    cards.push({
      title: `本地速览 · ${topicLabel}`,
      lines: [`本轮用本地规则引擎回看「${topicLabel}」：以下内容全部依据已排定的吠陀盘事实生成，不经过 AI。`],
    });
  }

  const byName = new Map(chart.planets.map(p => [p.name, p]));
  const moon = byName.get('月亮');
  const lagna = chart.lagna;

  cards.push({
    title: '上升与外在风格',
    lines: [
      `上升 ${lagna.sign}座 ${lagna.degStr} · ${lagna.nakshatra}宿第 ${lagna.pada} 分 · 星座主星 ${lagna.lord}。`,
      `外在气质：${SIGN_TRAIT[lagna.sign] || '按上升星座的风格展开。'}`,
      `上升主星 ${lagna.lord} 落第 ${byName.get(lagna.lord)?.house ?? '—'} 宫，人生重心会向「${HOUSE_THEME[byName.get(lagna.lord)?.house ?? 1]}」倾斜。`,
    ],
  });

  if (moon) {
    cards.push({
      title: '月亮与情绪底色',
      lines: [
        `月亮 ${moon.sign}座第 ${moon.house} 宫 · ${moon.nakshatra}宿第 ${moon.pada} 分。`,
        `情绪安全感来自「${HOUSE_THEME[moon.house]}」这一块；${SIGN_TRAIT[moon.sign] || ''}`,
        `月亮宿宿主 ${chart.dasha.moonNakshatraLord}，也是 Vimshottari 大运的起运星。`,
      ],
    });
  }

  const dasha = chart.dasha;
  const cur = currentPeriod(chart);
  const dashaLines: string[] = [
    `月亮宿：${dasha.moonNakshatra}（宿主 ${dasha.moonNakshatraLord}），出生时余额 ${dasha.balanceYears} 年。`,
  ];
  if (cur) {
    dashaLines.push(`当前大运：${cur.maha.lord}（${cur.maha.start} → ${cur.maha.end}）——${DASHA_THEME[cur.maha.lord] || '按该主星的课题展开'}。`);
    if (cur.antar) {
      dashaLines.push(`当前小运：${cur.antar.lord}（${cur.antar.start} → ${cur.antar.end}），是本轮大运里的阶段重点。`);
    }
  } else {
    dashaLines.push('当前日期不在已排出的大运区间内，可核对出生时间后再看。');
  }
  cards.push({ title: '当前大运', lines: dashaLines });

  cards.push({
    title: '九曜落宫',
    lines: ['太阳', '月亮', '火星', '水星', '木星', '金星', '土星', '罗睺', '计都']
      .map(n => planetLine(n, byName.get(n)))
      .filter(Boolean),
  });

  const tenth = chart.houses.find(h => h.house === 10);
  if (tenth) {
    cards.push({
      title: '事业与 D10 分盘',
      lines: [
        `本命第 10 宫：${tenth.sign}座 · 宫主 ${tenth.lord}${tenth.occupants.length ? ` · 入驻 ${tenth.occupants.join('、')}` : ''}。`,
        `D10 事业分盘：${chart.dashamsha.map(d => `${d.name}→${d.sign}`).join('；')}。`,
        `事业课题集中在「${HOUSE_THEME[10]}」，宫主 ${tenth.lord} 的状态决定发力的方式。`,
      ],
    });
  }

  if (chart.yogas.length) {
    cards.push({
      title: '盘面瑜伽',
      lines: chart.yogas.slice(0, 8).map(y => `${y.name}：${y.detail}`),
    });
  }

  cards.push({
    title: '读盘提示',
    lines: [
      '吠陀用恒星黄道，星座与西洋占星相差约 24°（岁差），属体系差异，不是算错。',
      '本地卡只看盘面结构与倾向，不涉及具体事件时间与吉凶判断；需要展开可切「快速 / 完整」让 AI 结合资料细读。',
    ],
  });

  return cards;
}
