/**
 * GET /api/shushu/calc — 返回支持的术数方法清单（含分组与关联知识库 ID）
 * POST /api/shushu/calc — 术数排盘（确定性，不调用模型），向后兼容追加 highlights / summary / datasetId
 */
import { METHOD_MAP, type ShushuInput } from '@/lib/shushu/core';
import { calcShushu } from '@/lib/shushu';
import { clientIp, rateLimited, tooManyRequests } from '@/lib/api/rate-limit';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const METHOD_DATASET: Record<string, string> = {
  tarot: 'tarot',
  lenormand: 'lenormand',
  astrology: 'western_astro',
  runes: 'runes',
  numerology: 'numerology',
  astro_dice: 'astro_dice',
  qimen: 'qimen',
  liuyao: 'liuyao',
  meihua: 'meihua',
  huangli: 'zeji',
  huangji: 'huangji',
  xiangshu: 'face',
  xiangtu: 'face',
};

const METHOD_HIGHLIGHTS: Record<string, string[]> = {
  tarot: [
    '牌阵位置优先于单牌：先读大阿卡纳标定的阶段主题，再看小阿卡纳四元素（火行动力/水情感/风思辨/土现实）的轻重分布。',
    '逆位代表能量受阻、延迟或向内沉淀，并非绝对凶兆；可查阅《塔罗 78 牌与经典牌阵》核对宫廷牌与牌阵断法。',
  ],
  lenormand: [
    '雷诺曼重「双牌与多牌组合语法」：左牌作核心事件主语，右牌作修饰或结果，先定吉凶中性基调再连句。',
    '九宫格以中心第 5 牌为焦点，横看主线、竖看当下、四角定氛围；可查阅《雷诺曼 36 牌全解》。',
  ],
  astrology: [
    '本命盘先抓上升与命主星，再看日月落座与容许度最小的紧密相位，结合行星庙旺落陷判断发力顺逆。',
    '合盘重日月步调与土星承诺，行运推运重木星扩张与土星定型周期；可查阅《古典与现代西洋占星》。',
  ],
  runes: [
    '古弗萨克 24 符文分弗雷（资源）、海姆达尔（试炼）、提尔（成就）三组；无逆位符文需借相邻符文定强弱。',
    '诺伦三阵按「过去成因 → 当下课题 → 顺势走向」阅读；可查阅《北欧卢恩 24 符文》。',
  ],
  numerology: [
    '生命路径数定底层天赋与功课，大师数 11/22/33 兼具高频潜能与更高落地要求；流年数标定九年大周期的当年节奏。',
    '可对照卡巴拉生命之树十质点定位当下课题；详见《生命灵数与卡巴拉生命之树》。',
  ],
  astro_dice: [
    '占星骰子一句话公式：【行星】以【星座】的方式，显化在【宫位】领域；行星入庙/入旺时能量更顺畅。',
    '遇土星/海王星/冥王星先检视现实瓶颈与信息边界；详见《占星骰子三维速断》。',
  ],
  qimen: [
    '看盘顺序：日干（求测人）→ 时干（所测之事）→ 专门用神（生门财/开门事业/六合合作）。',
    '三吉门（休生开）配吉星吉神主顺遂，逢空亡、入墓、击刑、五不遇时宜缓进。',
  ],
  liuyao: [
    '以用神为纲、月建日辰定旺衰、动爻变爻定成败与应期。',
    '原神发动生用神主吉，忌神发动克用神防阻，旺空出空即应。',
  ],
  meihua: [
    '无动爻为体（自身）、有动爻为用（所测之事），用生体或比和主顺，用克体防阻。',
    '互卦看过程曲折，变卦定最终走势，兼参节气卦气旺衰。',
  ],
  daliuren: [
    '三传定事态起承转合（初传发端、中传经过、末传归宿），四课察人我关系。',
    '重看天乙贵人与年命落宫，吉将临旺地则谋事得助。',
  ],
  jinkou: ['以人元、贵神、将神、地分四位生克定吉凶，用爻得生旺主事成。'],
  taiyi: ['主客算与计神定宏观局势与进退节奏，重势不重细碎琐事。'],
  xiaoliuren: ['大安守稳、留连慢行、速喜得信、赤口防争、小吉顺遂、空亡宜静。'],
};

export async function GET() {
  const methods = Object.values(METHOD_MAP).map((m) => ({
    id: m.id,
    name: m.name,
    desc: m.desc,
    group: m.group,
    datasetId: METHOD_DATASET[m.id] || null,
  }));
  return new Response(JSON.stringify({ methods, total: methods.length }), {
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'public, max-age=300' },
  });
}

export async function POST(req: Request) {
  if (rateLimited(clientIp(req), 60)) return tooManyRequests();

  let body: ShushuInput;
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'invalid JSON body' }), { status: 400 });
  }
  if (!body?.method || !METHOD_MAP[body.method]) {
    return new Response(JSON.stringify({ error: '未知术数方法' }), { status: 400 });
  }

  try {
    const result = await calcShushu(body);
    const highlights = METHOD_HIGHLIGHTS[body.method] || [
      '已按传统历法与确定性规则完成排盘，可结合知识库典籍或手动发起 AI 深度解读。',
    ];
    const datasetId = METHOD_DATASET[body.method] || null;
    const summary = `${result.title}${result.subtitle ? ` · ${result.subtitle}` : ''}`;
    return new Response(JSON.stringify({ result, highlights, summary, datasetId }), {
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  } catch (e) {
    return new Response(JSON.stringify({ error: e instanceof Error ? e.message : '排盘失败' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }
}
