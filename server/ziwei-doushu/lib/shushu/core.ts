/**
 * 术数中心 · 通用类型与注册表
 * 所有方法返回统一的 CalcResult，前端用同一套渲染器展示。
 */

export type Block =
  | { type: 'kv'; title?: string; items: { k: string; v: string }[] }
  | { type: 'grid'; title?: string; cols?: number; cells: { head: string; main: string; sub?: string; accent?: boolean }[] }
  | { type: 'lines'; title?: string; lines: string[] }
  | { type: 'chips'; title?: string; items: string[] }
  | { type: 'table'; title?: string; head: string[]; rows: string[][] }
  | { type: 'text'; title?: string; text: string };

export interface CalcResult {
  method: string;
  title: string;
  subtitle?: string;
  blocks: Block[];
  /** 给模型的盘面事实（只含已算出的字段） */
  facts: string;
}

export type ShushuInput = {
  method: string;
  /** 本地时间 YYYY-MM-DDTHH:mm */
  datetime?: string;
  gender?: 'male' | 'female';
  question?: string;
  numbers?: number[];
  spread?: string;
  /** 坐向（24 山名，如 子山午向 填 子） */
  sitting?: string;
  /** 出生城市（西洋占星取经纬度） */
  city?: string;
  /** 卜卦问事类别（紫微卜卦用） */
  category?: string;
  /** 卜卦地经度（可选；不传时按 city 取） */
  longitude?: number;
  /** 随机起盘的种子：同一种子重算得到同一盘，保证展示与解读一致 */
  seed?: number;
  /** 太乙古法：0统宗 1金镜 2淘金歌 3太乙局 */
  variant?: string;
  /** 太乙计法：0年 1月 2日 3时 4分 */
  ji?: string;
  /** 奇门定局法：chaibu=拆补，futou=符头 */
  qimenFa?: string;
  /** 黄历择日：宜事项（选了即进入择日模式） */
  xuanriItem?: string;
  /** 向后扫描天数（1-120） */
  xuanriDays?: number;
  /** 面相手相图片识别：data URL（JPEG/PNG/WebP，≤4MB） */
  image?: string;
  /** 面相 face / 手相 hand */
  xiangKind?: string;
  /** 灵签签系：guanyin（观音100）/ ssgw（三山国王41） */
  lingqianXi?: string;
  /** 玄空兼向度数（0-15，用于判定 正向 / 兼向 / 出卦） */
  xuankongDu?: number;
  /** 玄空起星方式：正向 none / 兼向替卦 ti */
  xuankongTi?: string;
  /** 奇门五家：年家 nian / 月家 yue / 日家 ri / 时家 shi / 刻家 ke */
  qimenJia?: string;
  /** 奇门盘式：转盘 zhuan / 飞盘 fei */
  qimenPan?: string;
  /** 六爻起卦法：coin 铜钱 / time 时间 / number 数字 / manual 手动 */
  qigua?: string;
  birthA?: { datetime: string; gender: 'male' | 'female' };
  birthB?: { datetime: string; gender: 'male' | 'female' };
  pillars?: string[];
  mbti?: number[];
};

export type FieldKey = 'datetime' | 'gender' | 'numbers' | 'spread' | 'sitting' | 'city' | 'twobirth' | 'pillars' | 'mbti' | 'question';

export interface MethodDef {
  id: string;
  name: string;
  desc: string;
  group: string;
  needs: FieldKey[];
}

export const METHODS: MethodDef[] = [
  { id: 'liuyao', name: '六爻', desc: '铜钱起卦、纳甲装卦、世应与动变', group: '占卜', needs: ['datetime', 'question', 'numbers'] },
  { id: 'meihua', name: '梅花易数', desc: '时间/数字起卦、体用生克、互变卦', group: '占卜', needs: ['datetime', 'question', 'numbers'] },
  { id: 'xiaoliuren', name: '小六壬', desc: '月日时三传、六宫落点', group: '占卜', needs: ['datetime', 'question'] },
  { id: 'qimen', name: '奇门遁甲', desc: '时家奇门，拆补 / 符头两派定局', group: '三式', needs: ['datetime', 'question'] },
  { id: 'daliuren', name: '大六壬', desc: '月将加时、四课三传、十二天将', group: '三式', needs: ['datetime', 'question'] },
  { id: 'tarot', name: '塔罗', desc: '78 张牌、单张/三张/凯尔特十字', group: '牌卡', needs: ['spread', 'question'] },
  { id: 'lenormand', name: '雷诺曼', desc: '36 张牌、单张/三张/九宫格', group: '牌卡', needs: ['spread', 'question'] },
  { id: 'huangli', name: '黄历择日', desc: '传统历法知识：干支、节气、二十八宿', group: '择日', needs: ['datetime'] },
  { id: 'bazhai', name: '八宅 · 飞星', desc: '传统八宅演示：命卦与紫白飞星', group: '风水', needs: ['datetime', 'gender'] },
  { id: 'wuyun', name: '五运六气', desc: '中运、司天在泉、主客六气', group: '运气', needs: ['datetime'] },
  { id: 'astrology', name: '西洋占星', desc: '本命盘、宫位、相位、四元素', group: '星象', needs: ['datetime', 'gender'] },
  { id: 'dream', name: '周公解梦', desc: '梦境意象与情绪的趣味联想，不作吉凶预测', group: '其他', needs: ['question'] },
  { id: 'mbti', name: 'MBTI', desc: '20 题四维倾向测评', group: '其他', needs: ['mbti'] },
  { id: 'xuankong', name: '玄空宅盘', desc: '坐向、运盘、山星与向星', group: '风水', needs: ['datetime', 'sitting'] },
  { id: 'jinkou', name: '金口诀', desc: '四课取象：人元 / 贵神 / 将神 / 地分', group: '三式', needs: ['datetime', 'numbers', 'question'] },
  { id: 'huangji', name: '皇极经世', desc: '元会运世的时间框架', group: '其他', needs: ['datetime'] },
  { id: 'qizheng', name: '七政四余 · 命盘', desc: '四柱命主、十一曜、二十八宿与十二宫，以出生时刻立命', group: '星象', needs: ['datetime', 'city'] },
  { id: 'qizheng-bu', name: '七政四余 · 卜卦', desc: '月将加时、卯上安命，十二宫逆布，占问当下', group: '占卜', needs: ['datetime', 'city', 'question'] },
  { id: 'xiangshu', name: '相术', desc: '按文字描述取象：三停五岳、掌纹三线', group: '其他', needs: ['question'] },
  { id: 'xiangtu', name: '面相手相（图片）', desc: '上传照片，视觉模型趣味取象（仅当次识别）', group: '其他', needs: ['question'] },
  { id: 'taiyi', name: '太乙神数', desc: '统宗 / 金镜 / 淘金歌 / 太乙局，四法五计', group: '三式', needs: ['datetime', 'question'] },
  { id: 'runes', name: '北欧卢恩', desc: '古弗萨克 24 符文、单符文/诺伦三阵/五符文十字阵', group: '西玄', needs: ['spread', 'question'] },
  { id: 'numerology', name: '生命灵数', desc: '毕达哥拉斯路径数、大师数 11/22/33、流年数与卡巴拉十质点', group: '西玄', needs: ['datetime'] },
  { id: 'astro_dice', name: '占星骰子', desc: '12 行星/南北交 × 12 星座 × 12 宫位三维速断', group: '西玄', needs: ['datetime', 'question'] },
  { id: 'lingqian', name: '灵签', desc: '观音100 / 关帝100 / 黄大仙99 / 三山国王41·61，五套签谱', group: '牌卡', needs: ['question', 'numbers'] },
];

export const METHOD_MAP: Record<string, MethodDef> = Object.fromEntries(METHODS.map((m) => [m.id, m]));

export const STEMS = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
export const BRANCHES = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
export const ELEM_OF_STEM: Record<string, string> = {
  甲: '木', 乙: '木', 丙: '火', 丁: '火', 戊: '土', 己: '土', 庚: '金', 辛: '金', 壬: '水', 癸: '水',
};
export const ELEM_OF_BRANCH: Record<string, string> = {
  子: '水', 丑: '土', 寅: '木', 卯: '木', 辰: '土', 巳: '火', 午: '火', 未: '土', 申: '金', 酉: '金', 戌: '土', 亥: '水',
};
export const GENERATES: Record<string, string> = { 木: '火', 火: '土', 土: '金', 金: '水', 水: '木' };
export const CONTROLS: Record<string, string> = { 木: '土', 土: '水', 水: '火', 火: '金', 金: '木' };

export const CITY_COORDS: Record<string, { lat: number; lon: number; tz: string }> = {
  北京: { lat: 39.9042, lon: 116.4074, tz: 'Asia/Shanghai' },
  上海: { lat: 31.2304, lon: 121.4737, tz: 'Asia/Shanghai' },
  广州: { lat: 23.1291, lon: 113.2644, tz: 'Asia/Shanghai' },
  深圳: { lat: 22.5431, lon: 114.0579, tz: 'Asia/Shanghai' },
  成都: { lat: 30.5728, lon: 104.0668, tz: 'Asia/Shanghai' },
  杭州: { lat: 30.2741, lon: 120.1551, tz: 'Asia/Shanghai' },
  武汉: { lat: 30.5928, lon: 114.3055, tz: 'Asia/Shanghai' },
  西安: { lat: 34.3416, lon: 108.9398, tz: 'Asia/Shanghai' },
  重庆: { lat: 29.563, lon: 106.5516, tz: 'Asia/Shanghai' },
  南京: { lat: 32.0603, lon: 118.7969, tz: 'Asia/Shanghai' },
  天津: { lat: 39.3434, lon: 117.3616, tz: 'Asia/Shanghai' },
  香港: { lat: 22.3193, lon: 114.1694, tz: 'Asia/Hong_Kong' },
  台北: { lat: 25.033, lon: 121.5654, tz: 'Asia/Taipei' },
  新加坡: { lat: 1.3521, lon: 103.8198, tz: 'Asia/Singapore' },
  东京: { lat: 35.6762, lon: 139.6503, tz: 'Asia/Tokyo' },
  纽约: { lat: 40.7128, lon: -74.006, tz: 'America/New_York' },
  伦敦: { lat: 51.5074, lon: -0.1278, tz: 'Europe/London' },
};

export function parseDT(s?: string): { y: number; mo: number; d: number; h: number; mi: number } {
  if (s && /^\d{4}-\d{2}-\d{2}/.test(s)) {
    const [date, time] = s.split('T');
    const [y, mo, d] = date.split('-').map(Number);
    const [h, mi] = (time || '12:00').split(':').map(Number);
    return { y, mo, d, h: h || 0, mi: mi || 0 };
  }
  const n = new Date();
  return { y: n.getFullYear(), mo: n.getMonth() + 1, d: n.getDate(), h: n.getHours(), mi: n.getMinutes() };
}

export function dtText(t: { y: number; mo: number; d: number; h: number; mi: number }) {
  return `${t.y}-${String(t.mo).padStart(2, '0')}-${String(t.d).padStart(2, '0')} ${String(t.h).padStart(2, '0')}:${String(t.mi).padStart(2, '0')}`;
}

/** 五行关系：a 对 b */
export function relation(a: string, b: string): '同' | '生' | '克' | '被生' | '被克' {
  if (a === b) return '同';
  if (GENERATES[a] === b) return '生';
  if (CONTROLS[a] === b) return '克';
  if (GENERATES[b] === a) return '被生';
  return '被克';
}

export function branchRelation(a: string, b: string): string[] {
  const out: string[] = [];
  const ia = BRANCHES.indexOf(a), ib = BRANCHES.indexOf(b);
  if ((ia - ib + 12) % 12 === 6) out.push('冲');
  if (['子丑', '寅亥', '卯戌', '辰酉', '巳申', '午未'].some((p) => p === a + b || p === b + a)) out.push('合');
  if (['子未', '丑午', '寅巳', '卯辰', '申亥', '酉戌'].some((p) => p === a + b || p === b + a)) out.push('害');
  if (a === b && ['辰', '午', '酉', '亥'].includes(a)) out.push('自刑');
  return out;
}
