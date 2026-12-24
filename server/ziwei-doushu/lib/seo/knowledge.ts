/**
 * SEO 知识页 — 数据 helper
 *
 * 14 主星 × 13 topic = 182 个独立 SEO URL
 * 每页都是 STAR_DB 中对应字段的 4 段 markers（一句话定调/核心论断/命盘依据/经典出处）
 */

import { STAR_DB } from '@/lib/ziwei/db-analysis';
import type { TopicKey } from '@/lib/ziwei/db-analysis';
import { TOPIC_PALACE_NAME, TOPIC_LABEL } from '@/lib/ziwei/db-analysis';

export const ALL_STARS = [
  '紫微', '天机', '太阳', '武曲', '天同', '廉贞', '天府',
  '太阴', '贪狼', '巨门', '天相', '天梁', '七杀', '破军',
];

// 主星名 ↔ 拼音 slug 映射（URL 用 slug，避免中文 URL 在 Vercel/CDN 上的边界问题）
export const STAR_TO_SLUG: Record<string, string> = {
  '紫微': 'ziwei',
  '天机': 'tianji',
  '太阳': 'taiyang',
  '武曲': 'wuqu',
  '天同': 'tiantong',
  '廉贞': 'lianzhen',
  '天府': 'tianfu',
  '太阴': 'taiyin',
  '贪狼': 'tanlang',
  '巨门': 'jumen',
  '天相': 'tianxiang',
  '天梁': 'tianliang',
  '七杀': 'qisha',
  '破军': 'pojun',
};

export const SLUG_TO_STAR: Record<string, string> = Object.fromEntries(
  Object.entries(STAR_TO_SLUG).map(([k, v]) => [v, k])
);

export const ALL_TOPICS: TopicKey[] = [
  'overview', 'personality', 'love', 'career', 'wealth', 'health',
  'family', 'children', 'move', 'friends', 'home', 'spirit', 'parents',
];

interface StarContent {
  mingGong: string;
  personality: string;
  xiongDi?: string;
  fuQi: string;
  ziNv?: string;
  caiBo: string;
  jiE: string;
  qianYi?: string;
  jiaoYou?: string;
  guanLu: string;
  tianZhai?: string;
  fuDe?: string;
  fuMu?: string;
}

const TOPIC_TO_FIELD: Record<TopicKey, keyof StarContent> = {
  overview:    'mingGong',
  personality: 'personality',
  love:        'fuQi',
  career:      'guanLu',
  wealth:      'caiBo',
  health:      'jiE',
  family:      'xiongDi' as keyof StarContent,
  children:    'ziNv' as keyof StarContent,
  move:        'qianYi' as keyof StarContent,
  friends:     'jiaoYou' as keyof StarContent,
  home:        'tianZhai' as keyof StarContent,
  spirit:      'fuDe' as keyof StarContent,
  parents:     'fuMu' as keyof StarContent,
};

interface ParsedContent {
  dingdiao: string;
  lundian: string;
  yiju: string;
  chuchu: string;
  raw: string;
  hasMarkers: boolean;
}

function parseStarContent(content: string): ParsedContent {
  const out: ParsedContent = { dingdiao: '', lundian: '', yiju: '', chuchu: '', raw: content, hasMarkers: false };
  if (!content) return out;
  if (!content.includes('**【一句话定调】**') && !content.includes('**【核心论断】**')) {
    out.lundian = content;
    return out;
  }
  out.hasMarkers = true;
  const re = /\*\*【([^】]+)】\*\*/g;
  const parts: { name: string; markerEnd: number; start: number }[] = [];
  let m: RegExpExecArray | null;
  while ((m = re.exec(content)) !== null) {
    parts.push({ name: m[1], start: m.index, markerEnd: m.index + m[0].length });
  }
  for (let i = 0; i < parts.length; i++) {
    const p = parts[i];
    const end = i + 1 < parts.length ? parts[i + 1].start : content.length;
    const text = content.slice(p.markerEnd, end).trim();
    if (p.name === '一句话定调') out.dingdiao = text;
    else if (p.name === '核心论断') out.lundian = text;
    else if (p.name === '命盘依据') out.yiju = text;
    else if (p.name === '经典出处') out.chuchu = text;
  }
  return out;
}

export interface KnowledgeData {
  star: string;
  topic: TopicKey;
  topicLabel: string;
  palaceName: string;
  parsed: ParsedContent;
  exists: boolean;
}

export function getKnowledge(star: string, topic: TopicKey): KnowledgeData {
  const profile = STAR_DB[star] as StarContent | undefined;
  const field = TOPIC_TO_FIELD[topic];
  const content = profile && field ? (profile[field] as string | undefined) ?? '' : '';
  return {
    star,
    topic,
    topicLabel: TOPIC_LABEL[topic],
    palaceName: TOPIC_PALACE_NAME[topic],
    parsed: parseStarContent(content),
    exists: Boolean(content),
  };
}

/**
 * 生成所有 14×13 组合（用于 generateStaticParams）。
 *
 * 不能按 data.exists 过滤：开源版 STAR_DB 为空，过滤后会生成 0 条静态路由，
 * App 内点任何主星都会 404。详情页用古籍原文对照兜底，182 个 URL 全部预渲染。
 */
export function getAllKnowledgeRoutes() {
  const routes: { star: string; slug: string; topic: TopicKey }[] = [];
  for (const star of ALL_STARS) {
    for (const topic of ALL_TOPICS) {
      routes.push({ star, slug: STAR_TO_SLUG[star], topic });
    }
  }
  return routes;
}

/** 主星属性简介（用于 SEO 页"了解 XX 星"section） */
export const STAR_BRIEF_SEO: Record<string, string> = {
  '紫微': '紫微为北斗主星，象征统筹、秩序与责任。落命主多有领导意识，适合在团队中承担组织与决策角色。',
  '天机': '天机为智慧与变通之星，象征思考、策划与应变。落命主反应灵活，适合研究、参谋与策划类工作。',
  '太阳': '太阳为光明与名誉之星，象征公开、担当与传播。落命主坦率热心，适合公共服务、教育与传媒方向。',
  '武曲': '武曲为执行与理财之星，象征务实、决断与资源管理。落命主做事果断，适合实业、金融与项目执行。',
  '天同': '天同为和缓与享受之星，象征亲和、松弛与生活感。落命主性情温和，重视生活品质与人际舒适度。',
  '廉贞': '廉贞为才艺与规范之星，象征多才、边界与自我要求。落命主多才多艺，情感表达丰富，适合需要专业规范的领域。',
  '天府': '天府为库藏与稳重之星，象征积累、保守与秩序。落命主稳重端正，善于管理资源与长期规划。',
  '太阴': '太阴为细腻与积累之星，象征内敛、审美与照顾。落命主情感细腻，重视家庭氛围与生活质感。',
  '贪狼': '贪狼为才艺与社交之星，象征好奇、表达与连接。落命主兴趣广泛，社交能力强，适合创意与传播方向。',
  '巨门': '巨门为表达与辨析之星，象征口才、研究与合作边界。落命主表达清晰，适合法律、教育、传媒与研究工作。',
  '天相': '天相为辅助与规范之星，象征协作、公正与服务。落命主忠厚稳重，适合行政、法务与协调类工作。',
  '天梁': '天梁为经验与照拂之星，象征长辈缘、专业与化解。落命主乐于助人，适合法律、医学、教育、公益等专业领域。',
  '七杀': '七杀为行动与突破之星，象征果断、执行与担当。落命主刚毅独立，适合公共安全、工程、创业等需要执行力的领域。',
  '破军': '破军为变革与开创之星，象征重组、创新与试错。落命主敢于尝试，适合技术、创意与转型项目。',
};
