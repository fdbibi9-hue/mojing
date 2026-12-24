/**
 * MBTI 简版测评：20 题，每维 5 题，二选一计分。
 * 只做倾向性描述，不做能力或病理判断。
 */
import type { CalcResult, ShushuInput } from './core';

export const MBTI_QUESTIONS: { q: string; a: string; b: string; dim: 'EI' | 'SN' | 'TF' | 'JP' }[] = [
  { q: '参加完聚会后，你通常', a: '更有精神，还想继续', b: '需要独处恢复', dim: 'EI' },
  { q: '表达想法时，你更习惯', a: '边说边理清', b: '先想清楚再说', dim: 'EI' },
  { q: '遇到新朋友，你多半', a: '主动搭话', b: '等对方先开口', dim: 'EI' },
  { q: '工作日的晚上，你更想', a: '和朋友出去', b: '在家安静待着', dim: 'EI' },
  { q: '思考复杂问题时，你倾向', a: '说出来与人讨论', b: '在心里反复推演', dim: 'EI' },
  { q: '你更相信', a: '亲身经验', b: '直觉预感', dim: 'SN' },
  { q: '学新东西时，你先要', a: '具体的步骤', b: '整体的框架', dim: 'SN' },
  { q: '你更容易注意到', a: '眼前的细节', b: '背后的可能性', dim: 'SN' },
  { q: '描述一件事，你偏向', a: '按事实顺序讲', b: '讲它的意义', dim: 'SN' },
  { q: '你更享受', a: '把已知的事做精', b: '探索没做过的事', dim: 'SN' },
  { q: '做决定时，你先看', a: '逻辑上是否成立', b: '对人的影响', dim: 'TF' },
  { q: '朋友向你倾诉，你多半', a: '帮他想办法', b: '先接住情绪', dim: 'TF' },
  { q: '冲突里你更在意', a: '谁有道理', b: '关系是否受损', dim: 'TF' },
  { q: '评价一个方案，你更看重', a: '是否有效', b: '是否让人舒服', dim: 'TF' },
  { q: '你更容易被说服于', a: '数据与论证', b: '真诚与共情', dim: 'TF' },
  { q: '出行前你通常', a: '做好计划', b: '走到哪算哪', dim: 'JP' },
  { q: '面对截止日期，你多半', a: '提前完成', b: '临近才冲刺', dim: 'JP' },
  { q: '你的桌面与文件', a: '分类整齐', b: '随手放但找得到', dim: 'JP' },
  { q: '计划被临时改变，你', a: '不太舒服', b: '无所谓', dim: 'JP' },
  { q: '你更喜欢', a: '事情有明确结论', b: '保留更多选项', dim: 'JP' },
];

const DESC: Record<string, string> = {
  ISTJ: '务实、可靠、重秩序，习惯把已知的事做到位', ISFJ: '细致、体贴、重承诺，擅长照顾具体的人',
  INFJ: '理想主义而有洞察，关注人的长期成长', INTJ: '独立、结构化，习惯从系统层面解题',
  ISTP: '冷静、动手强，擅长临场解决具体问题', ISFP: '温和、敏感，重视当下的真实体验',
  INFP: '价值驱动、想象力强，在意事情的意义', INTP: '好奇、爱分析，喜欢把原理拆开看',
  ESTP: '行动快、敢试错，擅长抓住现场机会', ESFP: '热情、感染力强，善于带动气氛',
  ENFP: '点子多、共情强，容易被新可能吸引', ENTP: '机敏、爱辩论，擅长找替代方案',
  ESTJ: '果断、重效率，擅长组织与推进', ESFJ: '热心、重关系，擅长协调与照料',
  ENFJ: '有号召力、重成长，擅长带人', ENTJ: '目标导向、掌控力强，擅长搭系统拿结果',
};

export function calcMbti(input: ShushuInput): CalcResult {
  const answers = input.mbti || [];
  if (answers.length < MBTI_QUESTIONS.length) throw new Error(`需要回答全部 ${MBTI_QUESTIONS.length} 题`);

  const score = { E: 0, I: 0, S: 0, N: 0, T: 0, F: 0, J: 0, P: 0 };
  MBTI_QUESTIONS.forEach((q, i) => {
    const left = answers[i] === 0;
    const pair = q.dim.split('') as [string, string];
    score[(left ? pair[0] : pair[1]) as keyof typeof score] += 1;
  });

  const pick = (a: string, b: string) => (score[a as keyof typeof score] >= score[b as keyof typeof score] ? a : b);
  const type = pick('E', 'I') + pick('S', 'N') + pick('T', 'F') + pick('J', 'P');
  const pct = (a: string, b: string) => {
    const total = score[a as keyof typeof score] + score[b as keyof typeof score] || 1;
    return Math.round((score[a as keyof typeof score] / total) * 100);
  };

  const facts = [
    `类型：${type}`,
    `外向 E ${pct('E', 'I')}% / 内向 I ${100 - pct('E', 'I')}%`,
    `实感 S ${pct('S', 'N')}% / 直觉 N ${100 - pct('S', 'N')}%`,
    `思考 T ${pct('T', 'F')}% / 情感 F ${100 - pct('T', 'F')}%`,
    `判断 J ${pct('J', 'P')}% / 知觉 P ${100 - pct('J', 'P')}%`,
    `特征：${DESC[type] || ''}`,
  ].join('\n');

  return {
    method: 'mbti',
    title: type,
    subtitle: `E${pct('E', 'I')} · S${pct('S', 'N')} · T${pct('T', 'F')} · J${pct('J', 'P')}（各维左项占比）`,
    blocks: [
      { type: 'grid', title: '四维倾向', cols: 4, cells: [
        { head: '能量', main: `${pick('E', 'I')} ${pct('E', 'I')}%`, sub: '外向 / 内向' },
        { head: '信息', main: `${pick('S', 'N')} ${pct('S', 'N')}%`, sub: '实感 / 直觉' },
        { head: '决策', main: `${pick('T', 'F')} ${pct('T', 'F')}%`, sub: '思考 / 情感' },
        { head: '节奏', main: `${pick('J', 'P')} ${pct('J', 'P')}%`, sub: '判断 / 知觉' },
      ] },
      { type: 'lines', title: '类型概述', lines: [DESC[type] || ''] },
    ],
    facts,
  };
}
