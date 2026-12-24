/**
 * AI 解读本地记录
 *
 * 只存在浏览器 localStorage，不上传服务器。
 * 每条记录保存一次完整问答（含追问历史），供下次直接打开查看或继续追问。
 * 记录按「解读模块 + 盘面指纹」标记：紫微 / 八字 / 吠陀 / 各术数方法分开；
 * 点开其他盘的记录时只读查看，不把别人的盘面内容载入当前盘。
 */

export type InsightRole = 'user' | 'assistant';

export interface InsightMessage {
  role: InsightRole;
  content: string;
  /** 专题自动提示等不展示给用户的消息 */
  hidden?: boolean;
}

export interface InsightRecord {
  id: string;
  /** 保存时间（毫秒） */
  ts: number;
  /** 模块标识，如 ziwei / bazi / vedic / shushu:tarot */
  scope: string;
  /** 模块中文名，如 紫微 / 八字 / 塔罗 */
  scopeLabel: string;
  /** 盘面指纹：只用于判断「是不是同一张盘」，不含姓名 */
  chartKey: string;
  /** 盘面摘要，列表中展示 */
  chartLabel: string;
  /** 问题或专题摘要 */
  title: string;
  model?: string;
  mode?: string;
  chars: number;
  /** 最后一轮问答的指纹，用于防止重复保存 */
  hash: string;
  messages: InsightMessage[];
}

const STORAGE_KEY = 'zwAiInsightRecords_v1';
const MAX_RECORDS = 60;
const MAX_MESSAGES = 32;

function hashText(text: string): string {
  let h = 5381;
  for (let i = 0; i < text.length; i++) h = ((h << 5) + h + text.charCodeAt(i)) | 0;
  return (h >>> 0).toString(36);
}

function safeString(v: unknown): string {
  return typeof v === 'string' ? v : '';
}

function makeId(ts: number, hash: string): string {
  return `${ts.toString(36)}-${hash.slice(0, 6)}-${Math.random().toString(36).slice(2, 6)}`;
}

/** 从 localStorage 读取；坏数据、旧数据、超额数据一律安全丢弃 */
export function readInsightRecords(): InsightRecord[] {
  if (typeof window === 'undefined') return [];
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return [];
    const data: unknown = JSON.parse(raw);
    if (!Array.isArray(data)) return [];
    const out: InsightRecord[] = [];
    const ids = new Set<string>();
    for (const item of data) {
      if (!item || typeof item !== 'object') continue;
      const r = item as Partial<InsightRecord>;
      if (!r.id || !r.scope || !r.chartKey || !Array.isArray(r.messages)) continue;
      if (ids.has(r.id)) continue;
      const messages: InsightMessage[] = [];
      for (const m of r.messages) {
        if (!m || typeof m !== 'object') continue;
        const role = (m as InsightMessage).role;
        const content = safeString((m as InsightMessage).content);
        if ((role !== 'user' && role !== 'assistant') || !content.trim()) continue;
        messages.push({ role, content, hidden: (m as InsightMessage).hidden === true });
      }
      if (!messages.some((m) => m.role === 'assistant')) continue;
      ids.add(r.id);
      out.push({
        id: r.id,
        ts: Number(r.ts) || 0,
        scope: r.scope,
        scopeLabel: safeString(r.scopeLabel) || r.scope,
        chartKey: r.chartKey,
        chartLabel: safeString(r.chartLabel),
        title: safeString(r.title) || 'AI 解读',
        model: safeString(r.model) || undefined,
        mode: safeString(r.mode) || undefined,
        chars: Number(r.chars) || messages.reduce((n, m) => n + (m.role === 'assistant' ? m.content.length : 0), 0),
        hash: safeString(r.hash),
        messages,
      });
    }
    return out.sort((a, b) => b.ts - a.ts).slice(0, MAX_RECORDS);
  } catch {
    return [];
  }
}

function writeInsightRecords(list: InsightRecord[]): void {
  if (typeof window === 'undefined') return;
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(list.slice(0, MAX_RECORDS)));
  } catch {
    // 配额满或隐私模式：静默失败，不影响解读本身
  }
}

/**
 * 保存一次完成的问答。相同盘、相同问题、相同回答视为重复，只更新时间。
 * 返回最新的完整记录列表，方便 React 直接更新计数。
 */
export function saveInsightRecord(input: {
  scope: string;
  scopeLabel: string;
  chartKey: string;
  chartLabel: string;
  title: string;
  model?: string;
  mode?: string;
  messages: InsightMessage[];
  ts?: number;
}): InsightRecord[] {
  const all = readInsightRecords();
  const messages = input.messages
    .filter((m) => m && m.content && m.content.trim())
    .slice(-MAX_MESSAGES)
    .map((m) => ({ role: m.role, content: m.content, hidden: m.hidden === true }));
  const lastAssistant = [...messages].reverse().find((m) => m.role === 'assistant');
  if (!lastAssistant) return all;

  const lastUser = [...messages].reverse().find((m) => m.role === 'user' && !m.hidden);
  const title = (input.title || lastUser?.content || 'AI 解读').replace(/\s+/g, ' ').trim().slice(0, 48);
  const hash = hashText(`${title}\n${lastAssistant.content}`);
  const existing = all.find((r) => r.scope === input.scope && r.chartKey === input.chartKey && r.hash === hash);
  const ts = input.ts || Date.now();
  const record: InsightRecord = {
    id: existing?.id || makeId(ts, hash),
    ts,
    scope: input.scope,
    scopeLabel: input.scopeLabel,
    chartKey: input.chartKey,
    chartLabel: input.chartLabel,
    title,
    model: input.model,
    mode: input.mode,
    chars: lastAssistant.content.length,
    hash,
    messages,
  };
  const next = [record, ...all.filter((r) => r.id !== record.id)].sort((a, b) => b.ts - a.ts).slice(0, MAX_RECORDS);
  writeInsightRecords(next);
  return next;
}

export function removeInsightRecord(id: string): InsightRecord[] {
  const next = readInsightRecords().filter((r) => r.id !== id);
  writeInsightRecords(next);
  return next;
}

/** 只清空某个模块（如紫微 / 八字），不影响其他模块记录 */
export function clearInsightRecords(scope: string): InsightRecord[] {
  const next = readInsightRecords().filter((r) => r.scope !== scope);
  writeInsightRecords(next);
  return next;
}

// ─── 盘面指纹 / 摘要 ─────────────────────────────────────────

function num(v: unknown): number | null {
  if (typeof v === 'number' && Number.isFinite(v)) return v;
  if (typeof v === 'string' && v.trim() !== '' && Number.isFinite(Number(v))) return Number(v);
  return null;
}

const SHICHEN = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];

export function birthChartKey(info: {
  year?: unknown; month?: unknown; day?: unknown; hour?: unknown;
  gender?: unknown; longitude?: unknown; name?: unknown;
}): string {
  return hashText([
    num(info.year), num(info.month), num(info.day), num(info.hour),
    safeString(info.gender), num(info.longitude),
  ].join('|'));
}

export function birthChartLabel(info: {
  name?: unknown; year?: unknown; month?: unknown; day?: unknown; hour?: unknown;
  gender?: unknown; city?: unknown;
}): string {
  const y = num(info.year), m = num(info.month), d = num(info.day);
  if (!y || !m || !d) return safeString(info.name) || '当前盘';
  const h = num(info.hour);
  const hourText = h !== null && h >= 0 && h <= 23
    ? (h <= 11 ? `${SHICHEN[h]}时` : `${String(h).padStart(2, '0')}:00`)
    : '';
  return [
    safeString(info.name),
    `${y}年${m}月${d}日`,
    safeString(info.city),
    hourText,
    safeString(info.gender) === 'female' ? '女' : safeString(info.gender) === 'male' ? '男' : '',
  ].filter(Boolean).join(' · ');
}

const INPUT_KEY_FIELDS = [
  'method', 'calendar', 'year', 'month', 'day', 'hour', 'minute', 'gender',
  'city', 'longitude', 'seed', 'spread', 'datetime', 'sitting', 'question',
  'variant', 'ji', 'qimenFa', 'lingqianXi', 'xuankongDu', 'xuankongTi',
  'qimenJia', 'qimenPan', 'qigua', 'numbers',
];

/** 排盘输入指纹：不同方法 / 不同盘 / 不同随机种子分开；图片 base64 不参与 */
export function inputChartKey(input: Record<string, unknown>): string {
  const picked: Record<string, unknown> = {};
  for (const k of INPUT_KEY_FIELDS) {
    const v = input[k];
    if (v !== undefined && v !== null && v !== '') picked[k] = v;
  }
  if (input.birthA) picked.birthA = input.birthA;
  if (input.birthB) picked.birthB = input.birthB;
  return hashText(JSON.stringify(picked));
}

export function inputChartLabel(input: Record<string, unknown>, fallback: string): string {
  const y = num(input.year), m = num(input.month), d = num(input.day);
  if (y && m && d) {
    const h = num(input.hour);
    const minute = num(input.minute);
    const time = h !== null
      ? `${String(Math.trunc(h)).padStart(2, '0')}:${String(minute ?? 0).padStart(2, '0')}`
      : '';
    return [
      safeString(input.name),
      `${y}年${m}月${d}日`,
      safeString(input.city),
      time,
      safeString(input.gender) === 'female' ? '女' : safeString(input.gender) === 'male' ? '男' : '',
    ].filter(Boolean).join(' · ');
  }
  const question = safeString(input.question).replace(/\s+/g, ' ').trim();
  return question ? `${fallback} · ${question.slice(0, 28)}` : fallback;
}

export function formatRecordTime(ts: number): string {
  if (!ts) return '';
  const d = new Date(ts);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}
