/**
 * 「最近排盘」记忆存储
 *
 * 设计：所有逻辑拆成不依赖 React / DOM 的纯函数（historyKey / makeLabel / upsertHistory /
 * bumpHistory / removeHistory / parseHistory / serializeHistory / timeAgo），
 * useHistory 只负责 localStorage 读写与状态；纯函数由 scripts/regression/history.test.ts 直接断言。
 *
 * 去重键必须包含省市与经度：紫微排盘按真太阳时定时辰，同一钟表时间换个城市可能落到不同时辰，
 * 是两张不同的盘，不能合并成一条记录。
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import type { BirthFormState } from '@/components/BirthForm';
import { calcTrueSolarBranch } from './share';

export const HISTORY_STORAGE_KEY = 'ziwei_history';
export const HISTORY_MAX = 10;

const SHICHEN_NAMES = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];

export interface HistoryEntry {
  /** 稳定 id，删除 / 打开都按它定位 */
  id: string;
  /** 人类可读摘要，列表直接显示 */
  label: string;
  form: BirthFormState;
  /** 第一次排盘时间 */
  createdAt: number;
  /** 最近一次排盘 / 点开时间，MRU 排序依据 */
  usedAt: number;
  /** 累计排盘次数 */
  times: number;
}

/** 兼容旧版本存储（只有 savedAt 字段） */
interface LegacyHistoryEntry {
  id?: string;
  label?: string;
  form?: Partial<BirthFormState>;
  savedAt?: number;
  createdAt?: number;
  usedAt?: number;
  times?: number;
}

// ─── 纯函数 ───────────────────────────────────────────────

/** 把任意来源（localStorage / URL / 手工构造）的数据收敛成可用的 BirthFormState，缺关键字段返回 null */
export function normalizeForm(raw: unknown): BirthFormState | null {
  if (!raw || typeof raw !== 'object') return null;
  const f = raw as Record<string, unknown>;
  const str = (v: unknown, dft = ''): string => (typeof v === 'string' ? v : typeof v === 'number' ? String(v) : dft);
  const year = str(f.year);
  const month = str(f.month);
  const day = str(f.day);
  if (!year || !month || !day) return null;

  const longitudeRaw = typeof f.longitude === 'number' ? f.longitude : Number(f.longitude);
  const form: BirthFormState = {
    name: str(f.name),
    year,
    month,
    day,
    clockHour: str(f.clockHour, '8'),
    clockMinute: str(f.clockMinute, '0'),
    unknownTime: f.unknownTime === true,
    province: str(f.province),
    city: str(f.city),
    longitude: Number.isFinite(longitudeRaw) && Math.abs(longitudeRaw) <= 180 ? longitudeRaw : 120,
    gender: f.gender === 'female' ? 'female' : 'male',
  };
  return form;
}

/** 去重键：日期 + 性别 + 时辰 + 地点（真太阳时受经度影响）+ 是否不详 */
export function historyKey(form: BirthFormState): string {
  return [
    form.year, form.month, form.day,
    form.gender,
    form.unknownTime ? 'unknown' : `${form.clockHour}:${form.clockMinute}`,
    form.province, form.city, form.longitude,
  ].join('|');
}

/** 列表显示文案：姓名 · 年月日 · 城市 · 时辰 · 性别 */
export function makeLabel(form: BirthFormState): string {
  let shichen = '时辰不详';
  if (!form.unknownTime) {
    const h = parseInt(form.clockHour, 10);
    const mi = parseInt(form.clockMinute, 10);
    const branch = calcTrueSolarBranch(
      Number.isFinite(h) ? h : 0,
      Number.isFinite(mi) ? mi : 0,
      form.longitude,
    );
    shichen = `${SHICHEN_NAMES[branch] ?? '子'}时`;
  }
  return [
    form.name,
    `${form.year}年${form.month}月${form.day}日`,
    form.city || form.province,
    shichen,
    form.gender === 'male' ? '男' : '女',
  ].filter(Boolean).join(' · ');
}

export function makeId(now = Date.now()): string {
  return `${now.toString(36)}${Math.random().toString(36).slice(2, 8)}`;
}

function byMru(list: HistoryEntry[]): HistoryEntry[] {
  return [...list].sort((a, b) => b.usedAt - a.usedAt || b.createdAt - a.createdAt);
}

/** 排盘成功后调用：已存在则置顶并刷新表单，否则新增；总数截到 HISTORY_MAX */
export function upsertHistory(
  list: HistoryEntry[],
  form: BirthFormState,
  opts: { now?: number; id?: string } = {},
): HistoryEntry[] {
  const now = opts.now ?? Date.now();
  const key = historyKey(form);
  const label = makeLabel(form);
  const found = list.find(e => historyKey(e.form) === key);

  if (found) {
    const updated: HistoryEntry = { ...found, form, label, usedAt: now, times: found.times + 1 };
    return byMru([updated, ...list.filter(e => e.id !== found.id)]).slice(0, HISTORY_MAX);
  }
  const entry: HistoryEntry = {
    id: opts.id ?? makeId(now),
    label, form, createdAt: now, usedAt: now, times: 1,
  };
  return byMru([entry, ...list]).slice(0, HISTORY_MAX);
}

/** 从列表里点进去：只把 usedAt 推到最新，不动 form */
export function bumpHistory(list: HistoryEntry[], id: string, now = Date.now()): HistoryEntry[] {
  const found = list.find(e => e.id === id);
  if (!found) return list;
  return byMru(list.map(e => (e.id === id ? { ...e, usedAt: now, times: e.times + 1 } : e)));
}

export function removeHistory(list: HistoryEntry[], id: string): HistoryEntry[] {
  return list.filter(e => e.id !== id);
}

/** 容忍脏数据：JSON 坏掉 / 结构不符 / 旧字段，一律跳过或就地升级，绝不抛错 */
export function parseHistory(raw: unknown): HistoryEntry[] {
  if (typeof raw !== 'string' || !raw) return [];
  let data: unknown;
  try { data = JSON.parse(raw); } catch { return []; }
  if (!Array.isArray(data)) return [];

  const out: HistoryEntry[] = [];
  const seen = new Set<string>();
  const seenIds = new Set<string>();
  for (const item of data as LegacyHistoryEntry[]) {
    if (!item || typeof item !== 'object') continue;
    const form = normalizeForm(item.form);
    if (!form) continue;
    const key = historyKey(form);
    if (seen.has(key)) continue; // 同一张盘只留一条（取列表中靠前的 usedAt）
    seen.add(key);

    const legacy = item.savedAt;
    const createdAt = typeof item.createdAt === 'number' && Number.isFinite(item.createdAt)
      ? item.createdAt : (typeof legacy === 'number' && Number.isFinite(legacy) ? legacy : Date.now());
    const usedAt = typeof item.usedAt === 'number' && Number.isFinite(item.usedAt) ? item.usedAt : createdAt;
    const times = typeof item.times === 'number' && Number.isFinite(item.times) && item.times > 1
      ? Math.floor(item.times) : 1;

    // id 重复会让「删除 / 置顶」误伤多条，重新生成一个
    let id = typeof item.id === 'string' && item.id ? item.id : makeId(usedAt);
    while (seenIds.has(id)) id = makeId(usedAt);
    seenIds.add(id);

    out.push({
      id,
      label: typeof item.label === 'string' && item.label ? item.label : makeLabel(form),
      form, createdAt, usedAt, times,
    });
  }
  return byMru(out).slice(0, HISTORY_MAX);
}

export function serializeHistory(list: HistoryEntry[]): string {
  return JSON.stringify(byMru(list).slice(0, HISTORY_MAX));
}

/** 相对时间：刚刚 / N 分钟前 / N 小时前 / 昨天 / N 天前 / YYYY-MM-DD */
export function timeAgo(ts: number, now = Date.now()): string {
  if (!Number.isFinite(ts) || ts > now) return '刚刚';
  const min = Math.floor((now - ts) / 60000);
  if (min < 1) return '刚刚';
  if (min < 60) return `${min} 分钟前`;
  const hour = Math.floor(min / 60);
  if (hour < 24) return `${hour} 小时前`;
  const day = Math.floor(hour / 24);
  if (day === 1) return '昨天';
  if (day < 30) return `${day} 天前`;
  const d = new Date(ts);
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

// ─── storage（服务端渲染 / 隐私模式下静默降级）────────────

function getStore(): Storage | null {
  try {
    if (typeof window === 'undefined') return null;
    const s = window.localStorage;
    return s && typeof s.getItem === 'function' ? s : null;
  } catch {
    return null;
  }
}

export function loadHistory(): HistoryEntry[] {
  const s = getStore();
  if (!s) return [];
  let raw: string | null = null;
  try { raw = s.getItem(HISTORY_STORAGE_KEY); } catch { return []; }
  return parseHistory(raw);
}

export function persistHistory(list: HistoryEntry[]): void {
  const s = getStore();
  if (!s) return;
  try { s.setItem(HISTORY_STORAGE_KEY, serializeHistory(list)); } catch { /* 配额满 / 隐私模式，静默 */ }
}

// ─── hook ─────────────────────────────────────────────────

export interface UseHistoryResult {
  history: HistoryEntry[];
  /** localStorage 已读取完毕；在此之前 history 数组的空白不代表「没排过盘」 */
  ready: boolean;
  /** 排盘成功后记录，返回最新列表 */
  saveForm: (form: BirthFormState) => HistoryEntry[];
  /** 点进去：置顶 + 计数，返回该条目（找不到返回 null） */
  open: (id: string) => HistoryEntry | null;
  remove: (id: string) => void;
  clear: () => void;
}

export function useHistory(): UseHistoryResult {
  const [history, setHistory] = useState<HistoryEntry[]>([]);
  const [ready, setReady] = useState(false);
  const ref = useRef<HistoryEntry[]>([]);

  useEffect(() => {
    const loaded = loadHistory();
    ref.current = loaded;
    setHistory(loaded);
    setReady(true);
  }, []);

  const apply = useCallback((next: HistoryEntry[]) => {
    ref.current = next;
    setHistory(next);
    persistHistory(next);
    return next;
  }, []);

  const saveForm = useCallback((form: BirthFormState) => {
    return apply(upsertHistory(ref.current, form));
  }, [apply]);

  const open = useCallback((id: string) => {
    const entry = ref.current.find(e => e.id === id) ?? null;
    if (entry) apply(bumpHistory(ref.current, id));
    return entry;
  }, [apply]);

  const remove = useCallback((id: string) => {
    apply(removeHistory(ref.current, id));
  }, [apply]);

  const clear = useCallback(() => {
    apply([]);
  }, [apply]);

  return { history, ready, saveForm, open, remove, clear };
}
