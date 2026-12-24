/**
 * v4 年度按需解压缓存（服务端）
 *
 * 目标：
 * - 原始 `year-YYYY.jsonl.zst` 常驻服务端，不预展开 56GB；
 * - 某个年份第一次被查询时，才把该年解压到临时缓存目录，并建立 key → [offset, length] 索引；
 * - 同一年的后续查询直接按偏移读取单条记录；
 * - 缓存按「最后一次访问」计时，默认 1 小时未用自动删除；
 * - 最多保留 3 个年份，超限按 LRU 删除；磁盘不足 1.5GB 时退化为原来的流式解压，不写盘。
 *
 * 临时目录默认在系统临时目录，进程重启/机器重启后自然清空；所有文件名都来自校验过的 1950–2026 年份。
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import type { V4Record } from './lookup';

const CACHE_ROOT = (process.env.V4_CACHE_DIR || path.join(os.tmpdir(), 'ziwei-v4-year-cache')).trim();
const TTL_MS = Math.max(1_000, Number(process.env.V4_CACHE_TTL_MS) || 60 * 60 * 1_000);
const MAX_YEARS = Math.max(1, Number(process.env.V4_CACHE_MAX_YEARS) || 3);
const MIN_FREE_BYTES = 1.5 * 1024 * 1024 * 1024;
const TOTAL_BUDGET_BYTES = 35 * 1024 * 1024 * 1024;
const YEAR_EST_BYTES = 750 * 1024 * 1024;

const YEAR_MIN = 1950;
const YEAR_MAX = 2026;
const INDEX_VERSION = 1;

type Span = [offset: number, length: number];

type CachedYear = {
  year: number;
  dataPath: string;
  indexPath: string;
  map: Map<string, Span>;
};

type IndexFile = {
  v: number;
  year: number;
  bytes: number;
  records: number;
  createdAt: number;
  map: Record<string, Span>;
};

const memo = new Map<number, CachedYear>();
const inflight = new Map<number, Promise<CachedYear | null>>();
let cleanupTimer: NodeJS.Timeout | null = null;

function resolveZstd(): string {
  const env = (process.env.ZSTD_BIN || '').trim();
  if (env) return env;
  for (const p of [
    path.resolve(process.cwd(), '..', 'bin', 'zstd.exe'),
    path.resolve(process.cwd(), '..', 'bin', 'zstd'),
  ]) {
    try {
      if (fs.existsSync(p)) return p;
    } catch {
      /* ignore */
    }
  }
  return 'zstd';
}

const ZSTD_BIN = resolveZstd();

function dataDir(): string {
  return (process.env.V4_DATA_DIR || path.resolve(process.cwd(), '..', 'data', 'v4.0')).trim();
}

function rawPath(year: number): string {
  return path.join(dataDir(), 'raw', `year-${year}.jsonl.zst`);
}

function dataPath(year: number): string {
  return path.join(CACHE_ROOT, `year-${year}.jsonl`);
}

function indexPath(year: number): string {
  return path.join(CACHE_ROOT, `year-${year}.idx.json`);
}

function ensureCacheDir(): void {
  fs.mkdirSync(CACHE_ROOT, { recursive: true, mode: 0o700 });
}

function freeBytes(): number {
  try {
    const st = fs.statfsSync(CACHE_ROOT);
    return Number(st.bavail) * Number(st.bsize);
  } catch {
    return 0;
  }
}

function touch(file: string): void {
  try {
    const now = new Date();
    fs.utimesSync(file, now, now);
  } catch {
    /* ignore */
  }
}

function removeYear(year: number): void {
  memo.delete(year);
  for (const p of [dataPath(year), indexPath(year)]) {
    try {
      fs.rmSync(p, { force: true });
    } catch {
      /* ignore */
    }
  }
}

function listCachedYears(): { year: number; mtime: number; size: number }[] {
  let names: string[] = [];
  try {
    names = fs.readdirSync(CACHE_ROOT);
  } catch {
    return [];
  }
  const out: { year: number; mtime: number; size: number }[] = [];
  for (const name of names) {
    const m = /^year-(\d{4})\.jsonl$/.exec(name);
    if (!m) continue;
    try {
      const st = fs.statSync(path.join(CACHE_ROOT, name));
      out.push({ year: Number(m[1]), mtime: st.mtimeMs, size: st.size });
    } catch {
      /* ignore */
    }
  }
  return out;
}

/** 删除超过 TTL 未访问的年份；同时清理中断留下的 .part 文件。 */
export function cleanupV4Cache(now = Date.now()): number {
  let removed = 0;
  for (const item of listCachedYears()) {
    if (now - item.mtime > TTL_MS) {
      removeYear(item.year);
      removed++;
    }
  }
  try {
    for (const name of fs.readdirSync(CACHE_ROOT)) {
      if (!name.includes('.part-')) continue;
      const p = path.join(CACHE_ROOT, name);
      try {
        if (now - fs.statSync(p).mtimeMs > 10 * 60 * 1_000) fs.rmSync(p, { force: true });
      } catch {
        /* ignore */
      }
    }
  } catch {
    /* ignore */
  }
  return removed;
}

function ensureCleanupTimer(): void {
  if (cleanupTimer) return;
  cleanupTimer = setInterval(() => cleanupV4Cache(), 60 * 1_000);
  cleanupTimer.unref?.();
}

function evictForRoom(keepYear: number): void {
  const years = listCachedYears().sort((a, b) => a.mtime - b.mtime);
  while (years.length >= MAX_YEARS) {
    const victim = years.shift();
    if (!victim) break;
    if (victim.year === keepYear) continue;
    removeYear(victim.year);
  }
}

function readIndex(year: number): Map<string, Span> | null {
  try {
    const raw = fs.readFileSync(indexPath(year), 'utf8');
    const idx = JSON.parse(raw) as IndexFile;
    if (idx?.v !== INDEX_VERSION || idx.year !== year || !idx.map) return null;
    const map = new Map<string, Span>();
    for (const [key, span] of Object.entries(idx.map)) {
      if (Array.isArray(span) && span.length === 2 && Number.isFinite(span[0]) && Number.isFinite(span[1])) {
        map.set(key, [span[0], span[1]]);
      }
    }
    return map;
  } catch {
    return null;
  }
}

/** 读取仍然新鲜的年缓存；过期的顺手删除。 */
function freshYear(year: number): CachedYear | null {
  const d = dataPath(year);
  const i = indexPath(year);
  if (!fs.existsSync(d) || !fs.existsSync(i)) return null;
  try {
    const st = fs.statSync(d);
    if (Date.now() - st.mtimeMs > TTL_MS) {
      removeYear(year);
      return null;
    }
  } catch {
    return null;
  }
  const map = readIndex(year);
  if (!map) {
    removeYear(year);
    return null;
  }
  touch(d);
  touch(i);
  const entry = { year, dataPath: d, indexPath: i, map };
  memo.set(year, entry);
  return entry;
}

function buildYear(year: number): Promise<CachedYear | null> {
  const existing = inflight.get(year);
  if (existing) return existing;
  const task = buildYearInner(year).finally(() => inflight.delete(year));
  inflight.set(year, task);
  return task;
}

function buildYearInner(year: number): Promise<CachedYear | null> {
  if (year < YEAR_MIN || year > YEAR_MAX) return Promise.resolve(null);
  const raw = rawPath(year);
  if (!fs.existsSync(raw)) return Promise.resolve(null);

  ensureCacheDir();
  ensureCleanupTimer();
  cleanupV4Cache();
  evictForRoom(year);
  if (freeBytes() < MIN_FREE_BYTES) return Promise.resolve(null);

  const d = dataPath(year);
  const i = indexPath(year);
  const stamp = `${process.pid}-${Date.now()}-${Math.random().toString(16).slice(2)}`;
  const tempData = `${d}.part-${stamp}`;
  const tempIndex = `${i}.part-${stamp}`;

  return new Promise<CachedYear | null>((resolve) => {
    let child: ReturnType<typeof spawn>;
    try {
      child = spawn(ZSTD_BIN, ['-d', '-c', '--long=27', raw], {
        stdio: ['ignore', 'pipe', 'ignore'],
      });
    } catch {
      resolve(null);
      return;
    }

    const out = fs.createWriteStream(tempData, { flags: 'w', mode: 0o600 });
    const map = new Map<string, Span>();
    let carry = Buffer.alloc(0);
    let total = 0;
    let settled = false;
    let timer: NodeJS.Timeout | null = null;

    const cleanupPartial = () => {
      for (const p of [tempData, tempIndex]) {
        try {
          fs.rmSync(p, { force: true });
        } catch {
          /* ignore */
        }
      }
    };

    const finish = (ok: boolean) => {
      if (settled) return;
      settled = true;
      if (timer) clearTimeout(timer);
      try {
        child.kill('SIGKILL');
      } catch {
        /* ignore */
      }
      out.end(() => {
        if (!ok || map.size === 0) {
          cleanupPartial();
          resolve(null);
          return;
        }
        try {
          fs.renameSync(tempData, d);
          const index: IndexFile = {
            v: INDEX_VERSION,
            year,
            bytes: total,
            records: map.size,
            createdAt: Date.now(),
            map: Object.fromEntries(map),
          };
          fs.writeFileSync(tempIndex, JSON.stringify(index), { mode: 0o600 });
          fs.renameSync(tempIndex, i);
          const entry: CachedYear = { year, dataPath: d, indexPath: i, map };
          memo.set(year, entry);
          resolve(entry);
        } catch {
          cleanupPartial();
          resolve(null);
        }
      });
    };

    timer = setTimeout(() => finish(false), 120_000);
    timer.unref?.();

    out.on('error', () => finish(false));
    child.on('error', () => finish(false));
    child.on('close', (code) => finish(code === 0));

    if (!child.stdout) {
      finish(false);
      return;
    }

    child.stdout.on('data', (chunk: Buffer) => {
      if (settled) return;
      total += chunk.length;
      if (!out.write(chunk)) {
        child.stdout?.pause();
        out.once('drain', () => child.stdout?.resume());
      }

      const combined = carry.length ? Buffer.concat([carry, chunk]) : chunk;
      const base = total - combined.length;
      let pos = 0;
      for (;;) {
        const nl = combined.indexOf(0x0a, pos);
        if (nl < 0) break;
        if (nl > pos) {
          const text = combined.toString('utf8', pos, nl);
          const m = /"k"\s*:\s*"([^"]+)"/.exec(text);
          if (m) map.set(m[1], [base + pos, nl - pos]);
        }
        pos = nl + 1;
      }
      carry = Buffer.from(combined.subarray(pos));
    });
  });
}

/** 确保某年缓存存在；返回 null 表示无法缓存，调用方应回退流式解压。 */
export async function ensureYearCache(year: number): Promise<CachedYear | null> {
  if (year < YEAR_MIN || year > YEAR_MAX) return null;
  const memoized = memo.get(year);
  if (memoized && fs.existsSync(memoized.dataPath) && fs.existsSync(memoized.indexPath)) {
    try {
      const age = Date.now() - fs.statSync(memoized.dataPath).mtimeMs;
      if (age <= TTL_MS) {
        touch(memoized.dataPath);
        touch(memoized.indexPath);
        return memoized;
      }
    } catch {
      /* fall through */
    }
    removeYear(year);
  }
  return freshYear(year) ?? buildYear(year);
}

/** 从年度缓存中读取一条记录；缓存不可用返回 null。 */
export async function readYearCacheRecord(year: number, key: string): Promise<V4Record | null> {
  const entry = await ensureYearCache(year);
  if (!entry) return null;
  const span = entry.map.get(key);
  if (!span) return null;

  let fd: number | null = null;
  try {
    fd = fs.openSync(entry.dataPath, 'r');
    const buf = Buffer.allocUnsafe(span[1]);
    fs.readSync(fd, buf, 0, span[1], span[0]);
    return JSON.parse(buf.toString('utf8')) as V4Record;
  } catch {
    removeYear(year);
    return null;
  } finally {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch {
        /* ignore */
      }
    }
  }
}

export function v4CacheInfo(): { root: string; ttlMs: number; maxYears: number; years: number[] } {
  return {
    root: CACHE_ROOT,
    ttlMs: TTL_MS,
    maxYears: MAX_YEARS,
    years: listCachedYears().map((x) => x.year),
  };
}

/** 估算服务器总数据量；超过 35GB 总预算时 API 应返回“暂时无法使用”。 */
export function v4Capacity(): {
  budgetBytes: number;
  usedBytes: number;
  freeBytes: number;
  projectedBytes: number;
  available: boolean;
  reason?: string;
} {
  try {
    const st = fs.statfsSync('/');
    const bsize = Number(st.bsize);
    const used = (Number(st.blocks) - Number(st.bfree)) * bsize;
    const free = Number(st.bavail) * bsize;
    const projected = used + YEAR_EST_BYTES;
    return {
      budgetBytes: TOTAL_BUDGET_BYTES,
      usedBytes: used,
      freeBytes: free,
      projectedBytes: projected,
      available: projected <= TOTAL_BUDGET_BYTES,
      reason:
        projected > TOTAL_BUDGET_BYTES
          ? `数据量预计 ${(projected / 1024 ** 3).toFixed(1)}GB，超过 35GB 安全上限，暂时无法使用`
          : undefined,
    };
  } catch {
    return {
      budgetBytes: TOTAL_BUDGET_BYTES,
      usedBytes: 0,
      freeBytes: 0,
      projectedBytes: 0,
      available: false,
      reason: '无法读取服务器磁盘容量，暂时无法使用',
    };
  }
}

// 进程启动即开始巡检；即使没有新请求，过期缓存也会在 1 小时内被清掉。
ensureCleanupTimer();
