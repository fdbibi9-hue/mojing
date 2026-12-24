'use client';

/**
 * v4.0 数据参考：只从服务器按需取一条命盘记录。
 *
 * 客户端安装包不再内置任何 `year-*.jsonl.zst` 年份包，也不再做本机解压。
 * 服务器保留完整 77 年数据，按查询年份建缓存；超过容量预算时返回 503。
 */

import type { V4CachePayload } from '@/lib/client/v4-cache';

const YEAR_MIN = 1950;
const YEAR_MAX = 2026;

export type V4Progress = {
  phase: 'download' | 'extract';
  loaded: number;
  total: number;
  records: number;
};

export type V4YearInfo = {
  year: number;
  bytes: number;
  records: number;
  createdAt: number;
};

type LookupMode = 'server';

function yearKey(year: number, month: number, day: number, hour: number, gender: string): string {
  const p = (n: number) => String(n).padStart(2, '0');
  return `${year}-${p(month)}-${p(day)}-${hour}-${gender}`;
}

export function v4YearSize(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 MB';
  return `${(bytes / 1024 / 1024).toFixed(bytes >= 100 * 1024 * 1024 ? 0 : 1)} MB`;
}

export async function lookupV4Local(
  year: number,
  month: number,
  day: number,
  hour: number,
  gender: string,
  onProgress?: (p: V4Progress) => void,
): Promise<{ data: V4CachePayload; mode: LookupMode }> {
  const key = yearKey(year, month, day, hour, gender);
  onProgress?.({ phase: 'download', loaded: 0, total: 0, records: 0 });

  if (!Number.isFinite(year) || year < YEAR_MIN || year > YEAR_MAX) {
    return {
      data: {
        found: false,
        k: key,
        c: {},
        error: `该出生年份不在数据参考范围内（${YEAR_MIN}–${YEAR_MAX}）`,
      },
      mode: 'server',
    };
  }

  const qs = new URLSearchParams({
    year: String(year),
    month: String(month),
    day: String(day),
    hour: String(hour),
    gender,
  });

  let res: Response;
  try {
    res = await fetch(`/api/v4/lookup?${qs.toString()}`, { cache: 'no-store' });
  } catch {
    throw new Error('无法连接服务器，请检查网络后重试。本地排盘和本地解读仍可使用。');
  }

  let json: unknown = null;
  try {
    json = await res.json();
  } catch {
    throw new Error(`服务器返回异常（HTTP ${res.status}）`);
  }

  const body = (json ?? {}) as Partial<V4CachePayload> & { error?: string; unavailable?: boolean };

  if (res.status === 503 || body.unavailable) {
    return {
      data: {
        found: false,
        k: key,
        c: {},
        error: body.error || '数据量超出当前服务器容量，暂时无法使用',
      },
      mode: 'server',
    };
  }

  if (!res.ok) {
    throw new Error(body.error || `服务器返回异常（HTTP ${res.status}）`);
  }

  if (typeof body.found !== 'boolean') {
    throw new Error('服务器返回的数据格式不正确');
  }

  return { data: body as V4CachePayload, mode: 'server' };
}

/**
 * 服务端模式下客户端不再保存整年解压文件。
 * 保留这些导出是为了兼容积分面板里的“清理解压年份”旧入口。
 */
export async function listV4Years(): Promise<V4YearInfo[]> {
  return [];
}

export async function deleteV4Year(_year: number): Promise<void> {
  void _year;
}

export async function clearV4Years(): Promise<void> {}

export function onV4StoreChange(_fn: () => void): () => void {
  void _fn;
  return () => {};
}
