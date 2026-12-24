/**
 * 紫微斗数 · 本地规则解读（server）。
 * 输入 ZiweiChart（前端已排定的同一对象），输出结构化卡片；
 * 数据源：palaces 主星/亮度/四化/自化 + detectPatterns 格局名。
 * 文案口径：人格风格与投入方式描述；格局只引名称与中性定位，不引古籍吉凶原文。
 */
import type { ZiweiChart, Palace } from '@/lib/ziwei/types';
import { detectPatterns } from '@/lib/ziwei/patterns';
import type { LocalCard } from './cards';

/** 14 主星：人格速写 + 重点宫位投入风格短语（career=官禄 wealth=财帛 love=夫妻 social=迁移） */
const STAR: Record<string, { persona: string; career: string; wealth: string; love: string; social: string }> = {
  紫微: { persona: '天生的主导气质，喜欢拿主意、有场面感；在意品质与体面，不太习惯被人指挥。', career: '愿意牵头担纲，偏好有掌控力的角色', wealth: '对钱有规划感，偏好体面、确定的安排', love: '在意关系中的位置与被尊重感', social: '在外自带主角光环，社交圈偏高质量' },
  天机: { persona: '脑子转得快，善于分析、出主意，适应力强；兴趣面广，观察细腻，但焦点容易切换。', career: '适合谋而后动，思路型、智囊型的工作方式', wealth: '对进项有研究心态，容易琢磨出旁门小径', love: '容易被有趣的心智交流吸引，想得多', social: '在外机动灵活，人脉靠交流维系' },
  太阳: { persona: '热心外放，愿意操心与付出，存在感强；节奏明快，先做再说，偶尔会把自己烧得太旺。', career: '投入度高，喜欢能被看见的公开型事务', wealth: '出手大方，进项节奏受热情驱动', love: '付出型，喜欢照顾和被需要', social: '到哪里都能热闹起来，圈子广阔' },
  武曲: { persona: '执行力强，认准就干，务实结果导向；表达直接简练，讨厌绕弯子。', career: '硬仗型选手，交付意识强', wealth: '对数字敏感能落地，偏好确定性收益', love: '感情表达偏直给，重行动不重嘴', social: '社交看效率，话不多但能办事' },
  天同: { persona: '随和知足，享受生活质感，天生会给自己松绑；情绪恢复力好，有时显得安逸。', career: '节奏偏从容，擅长把事做顺而非做猛', wealth: '知足常乐型消费观，重体验', love: '温暖放松的伴侣，重家的氛围', social: '人缘温和，朋友觉得好相处' },
  廉贞: { persona: '讲原则也有自己的一套审美，爱憎分明，兴趣常常偏小众；外冷内热。', career: '规则意识强，适合精深型、专业型领域', wealth: '开销有自己的一套逻辑，为爱好舍得', love: '认真且认真到有点较劲，重深度', social: '不混圈子，交朋友挑频道' },
  天府: { persona: '稳字当头，擅长管理与积累，习惯把生活安排得井井有条，天然偏好确定性。', career: '守成型能手，善于理盘子、带流程', wealth: '攒得住，偏好稳中有升的安排', love: '务实的照顾型，重生活秩序', social: '社交圈稳定，熟人多' },
  太阴: { persona: '细腻敏感，情感丰富，重视家庭氛围，审美柔和；喜欢安静的环境充电。', career: '擅长精细活与幕后型事务', wealth: '量入为出，偏爱细水长流', love: '感情深且收着，重视细水长流的亲密', social: '圈子小而深，怕吵闹场合' },
  贪狼: { persona: '好奇心爆棚，兴趣广、多才多艺，社交场合自在会玩；容易同时开很多条线。', career: '点子多路线多，适合开拓型工作', wealth: '进项渠道灵活，也容易分散', love: '吸引力强慢热难，需要新鲜感', social: '场合里如鱼得水，社交段位高' },
  巨门: { persona: '口才好、观察敏锐，喜欢刨根问底；观点鲜明，说话直，接受不了含糊。', career: '靠分析与表达吃饭的工作方式', wealth: '对进项的"为什么"很较真', love: '能聊到一起是第一吸引力', social: '朋友圈以"聊得来"为门槛' },
  天相: { persona: '细致周全，温和讲礼，天生的协调者与补位者；在意平衡，不爱冲突。', career: '辅助与整合型角色里最舒服', wealth: '对钱有礼有节，偏好稳健安排', love: '体贴周到型，重相处质感', social: '谁都不偏，人见人爱的中间人' },
  天梁: { persona: '古道热肠，爱操心、爱给人建议，自带长辈气质，什么事都想兜一把。', career: '照拂型工作方式，适合师长/顾问类事务', wealth: '钱多花在"值得"的人和事上', love: '照顾欲强，容易把伴侣当孩子带', social: '老好人+团宠，长辈缘好' },
  七杀: { persona: '行动果决，喜欢挑战与变化，讨厌拖泥带水；冒险气质浓，喜欢赢的感觉。', career: '攻坚型打法，越难越来劲', wealth: '愿赌服输型出手，波动偏大', love: '热烈直接，不耐磨叽', social: '社会人气质，朋友圈黑白分明' },
  破军: { persona: '求变求新，敢打破常规，习惯先动手再优化；人生总有新开局。', career: '开创型工作方式，适合破旧立新', wealth: '先投入后回收，节奏起伏', love: '要么all in要么重启，不走回头路', social: '哪里有新东西哪里就有他' },
};

const BRIGHTNESS: Record<string, string> = {
  庙: '（庙亮：星性表达充分）', 旺: '（旺：能量偏高）', 得: '（得地：稳定发挥）',
  利: '（利：够用）', 平: '（平：常规输出）', 不: '（不得地：表达打折）', 陷: '（落陷：星性内敛化）',
};

const SIHUA: Record<string, string> = {
  禄: '顺手的领域：该宫所辖事务往往是你最松弛、最容易出成果的舒适区；',
  权: '发力的领域：在该宫所辖事务上喜欢亲力亲为、拿主导权；',
  科: '讲体面的领域：该宫所辖事务你偏好优雅地处理，也容易在这里积累口碑；',
  忌: '钻牛角尖的功课：该宫所辖事务容易让你多思多虑或反复投入，学着与之相处是一门功课。',
};

const PATTERN_NOTE: Record<string, string> = {
  excellent: '传统典籍中评价很高的结构组合；',
  good: '传统典籍称许的结构；',
  neutral: '中性的结构特征；',
  caution: '传统典籍提示"功课较多"的组合——仅表示需要多用心，不代表结果不好。',
};

const MAIN_STAR_KEYS = Object.keys(STAR);

function starLine(palace: Palace, kind: 'career' | 'wealth' | 'love' | 'social'): string {
  const majors = palace.stars.filter(s => s.type === 'major').map(s => s.name);
  if (!majors.length) {
    const borrowed = (palace.borrowedStars || []).filter(n => STAR[n]);
    if (borrowed.length) {
      const head = borrowed.map(n => STAR[n][kind]).filter(Boolean)[0] || '';
      return `空宫借对宫${borrowed.join('、')}——${head}（借宫表达，力量稍柔）`;
    }
    return '空宫无主星：该领域风格弹性大，受大限流年影响变化更明显';
  }
  const known = majors.filter(m => STAR[m]);
  if (!known.length) return `主星 ${majors.join('、')} 坐守（本库未收录该星释义，可切 AI 模式细看）`;
  return `${majors.join('、')}——${known.map(n => STAR[n][kind]).join('；')}`;
}

/** 本地紫微卡片：骨架 / 性格 / 三方四正 / 四化 / 格局 */
export function localZiweiCards(chart: ZiweiChart, topicLabel?: string): LocalCard[] {
  const palaces = chart.palaces || [];
  const nameOf = (p?: Palace) => (p ? p.name : '?');
  const ming = palaces.find(p => p.isMingGong) || palaces[0];
  const byName = (n: string) => palaces.find(p => p.name === n || p.name.includes(n));

  const cards: LocalCard[] = [];
  if (topicLabel) cards.push({ title: `本地速览 · ${topicLabel}`, lines: [`本轮用本地规则引擎解读${topicLabel ? `「${topicLabel}」` : ''}：以下内容全部依据盘面事实与星性释义库生成。`] });

  // ① 命盘骨架
  const mingMajor = (ming?.stars || []).filter(s => s.type === 'major');
  const mingStarStr = mingMajor.length
    ? mingMajor.map(s => `${s.name}${s.brightnessRaw ? BRIGHTNESS[s.brightnessRaw] || '' : ''}`).join('、')
    : `空宫（借对宫${(ming?.borrowedStars || []).join('、') || '无'}）`;
  cards.push({
    title: '命盘骨架',
    lines: [
      `命宫在${ming?.stars ? ['子宫','丑宫','寅宫','卯宫','辰宫','巳宫','午宫','未宫','申宫','酉宫','戌宫','亥宫'][ming.branch] : '?'}：${mingStarStr}`,
      `身宫：${nameOf(palaces.find(p => p.isShenGong))}；命主：${chart.mingZhu || '—'}，身主：${chart.shenZhu || '—'}`,
      `五行局：${chart.wuxingJuName || '—'}（起运节奏与传统文化中大限划分方式相关）`,
    ],
  });

  // ② 性格底色
  const personaLines: string[] = [];
  for (const s of mingMajor) {
    if (STAR[s.name]) personaLines.push(`${s.name}坐命：${STAR[s.name].persona}${s.brightnessRaw === '陷' || s.brightnessRaw === '不' ? '（本盘亮度偏低，上述特征表达偏内敛）' : ''}`);
  }
  if (!mingMajor.length) {
    for (const bn of ming?.borrowedStars || []) {
      if (STAR[bn]) personaLines.push(`命宫空宫、借对宫${bn}论性格：${STAR[bn].persona}（借星表达，性格的呈现更看大限流年）`);
    }
  }
  // 生年四化坐命宫的星
  for (const s of ming?.stars || []) {
    if (s.siHua) personaLines.push(`坐命之星带生年化${s.siHua}：${SIHUA[s.siHua].split('：')[0].replace('的领域', '')}特质融入性格底色`);
  }
  if (!personaLines.length) personaLines.push('命宫无主星也无借星释义，可切 AI 模式做性格细读。');
  cards.push({ title: '性格底色', lines: personaLines });

  // ③ 三方四正
  const cai = byName('财帛') || byName('财');
  const guan = byName('官禄') || byName('事业') || byName('官');
  const qian = byName('迁移') || byName('迁');
  cards.push({
    title: '三方四正',
    lines: [
      `财帛（${nameOf(cai)}）：${cai ? starLine(cai, 'wealth') : '数据缺失'}`,
      `官禄（${nameOf(guan)}）：${guan ? starLine(guan, 'career') : '数据缺失'}`,
      `迁移（${nameOf(qian)}）：${qian ? starLine(qian, 'social') : '数据缺失'}`,
    ],
  });

  // ④ 夫妻宫
  const fu = byName('夫妻') || byName('配偶');
  if (fu) cards.push({
    title: '相处风格（夫妻宫）',
    lines: [`夫妻宫${(fu.stars || []).filter(s => s.type === 'major').map(s => s.name).join('、') || '空宫'}：${starLine(fu, 'love')}`],
  });

  // ⑤ 生年四化
  const sihuaLines: string[] = [];
  for (const p of palaces) {
    for (const s of p.stars || []) {
      if (s.siHua && SIHUA[s.siHua]) sihuaLines.push(`化${s.siHua}入${p.name}（${s.name}）：${SIHUA[s.siHua]}${p.isMingGong ? '——正好落在命宫，性格画像里也有一笔。' : ''}`);
    }
  }
  if (sihuaLines.length) cards.push({ title: '生年四化落宫', lines: sihuaLines });

  // ⑥ 格局速览（只出名称+中性定位，不引吉凶原文）
  try {
    const pats = detectPatterns(chart).slice(0, 6);
    if (pats.length) {
      cards.push({
        title: '格局速览',
        lines: pats.map(p2 => `${p2.name}（${(p2.palaces || []).join('、') || '命宫三方'}）：${PATTERN_NOTE[p2.level] || PATTERN_NOTE.neutral}详见盘中格局说明或切 AI 模式展开。`),
      });
    }
  } catch { /* 格局判定失败不影响本地卡 */ }

  return cards;
}

export const ZIWEI_MAIN_STARS = MAIN_STAR_KEYS;
