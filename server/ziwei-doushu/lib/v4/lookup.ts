/**
 * 数据参考 开源解读数据参考读取层（服务端专用）
 *
 * 数据来源：https://github.com/Renhuai123/ziwei-doushu
 * Release `数据参考-13d`，674,976 张命盘 × 13 维 = 8,774,688 段解读，
 * 解压后 56.6 GB，压缩后 161 MB（77 个 year-YYYY.jsonl.zst）。
 *
 * 设计（v4 按需解压，不落地）：
 * - 原始 .zst 常驻 `data/数据参考/raw/`，不预先展开 56.6 GB；
 * - 每次查询只对目标年份的 .zst 做流式解压，边解边找目标键，找到即停；
 * - 不写 cache/、不建全年索引、不保留解压文件；内存只留最近 24 条命盘记录，进程重启即清；
 * - 兼容旧版本留下的 cache/index：查询时顺手删除，释放磁盘。
 *
 * 键格式（与数据参考完全一致）：`YYYY-MM-DD-时辰序号0..11-性别`
 * 例：`1990-01-01-0-male`。`hour` 是时辰地支索引（子=0…亥=11），不是钟点。
 *
 * 许可：数据参考 CC BY 4.0，可商用，须保留来源标注（见 V4_SOURCE）。
 * 注意：解读中引用的倪师原话不在数据授权范围内（CC BY-NC-SA 4.0，禁商用）。
 */
import fs from 'node:fs';
import path from 'node:path';
import { Readable } from 'node:stream';
import { spawn } from 'node:child_process';
import { readYearCacheRecord, cleanupV4Cache } from './year-cache';

export { cleanupV4Cache };

export const V4_TOPICS = [
  ['overview', '命格总览'],
  ['personality', '性格'],
  ['love', '感情'],
  ['career', '事业'],
  ['wealth', '财运'],
  ['health', '健康'],
  ['family', '兄弟'],
  ['children', '子女'],
  ['move', '迁移'],
  ['friends', '人际'],
  ['home', '田宅'],
  ['spirit', '福德'],
  ['parents', '父母'],
] as const;

export type V4TopicKey = (typeof V4_TOPICS)[number][0];

export const V4_SOURCE = {
  title: '紫微斗数开源解读数据参考',
  charts: 674976,
  readings: 8774688,
  dims: 13,
  release: '数据参考-13d',
  generatedAt: '2026-10-15',
  license: 'CC BY 4.0（须保留来源标注）',
  repo: 'https://github.com/Renhuai123/ziwei-doushu',
  author: '王多鱼AI',
  attribution:
    '本项目使用了「紫微斗数开源解读数据参考」（674,976 张命盘 × 13 维） 来源：https://github.com/Renhuai123/ziwei-doushu 作者：王多鱼AI',
} as const;

export interface V4Birth {
  year: number;
  month: number;
  day: number;
  /** 时辰地支索引 0–11（子=0 … 亥=11），不是钟点 */
  hour: number;
  gender: 'male' | 'female';
}

export interface V4Record {
  k: string;
  y: number;
  m: number;
  d: number;
  h: number;
  g: 'male' | 'female';
  /** 命宫第一颗主星；命宫无主星时为 null */
  ms: string | null;
  /** 各维字数 */
  t?: Record<string, number>;
  /** 13 维解读正文（Markdown） */
  c: Record<string, string>;
  /** 本次记录来自游戏 VPS 还是本机兜底 */
  src?: 'vps' | 'local';
}

const DATA_DIR = (process.env.V4_DATA_DIR || path.resolve(process.cwd(), '..', 'data', 'v4.0')).trim();
// 全量数据主副本在游戏 VPS（C 线），主服务器只做流式取用与兜底。
// 设为空字符串可强制关闭远端，改用本机 V4_DATA_DIR。
const REMOTE_BASE = (process.env.V4_REMOTE_BASE ?? 'https://dl2.shushu.cyou/download/v4/raw').trim().replace(/\/+$/, '');
const RAW_DIR = path.join(DATA_DIR, 'raw');
const LEGACY_CACHE_DIR = path.join(DATA_DIR, 'cache');
const LEGACY_INDEX_DIR = path.join(DATA_DIR, 'index');

function resolveZstd(): string {
  const env = (process.env.ZSTD_BIN || '').trim();
  if (env) return env;
  // 便携工具链随项目一起走：<项目目录>/../bin/zstd.exe，搬家不用改配置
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
const rawPath = (year: number) => path.join(RAW_DIR, `year-${year}.jsonl.zst`);
const legacyJsonlPath = (year: number) => path.join(LEGACY_CACHE_DIR, `year-${year}.jsonl`);
const legacyIndexPath = (year: number) => path.join(LEGACY_INDEX_DIR, `year-${year}.json`);

/** 构造数据参考键：YYYY-MM-DD-时辰序号-性别 */
export function v4Key(b: V4Birth): string {
  const mm = String(b.month).padStart(2, '0');
  const dd = String(b.day).padStart(2, '0');
  return `${b.year}-${mm}-${dd}-${b.hour}-${b.gender}`;
}

export function isValidV4Birth(b: V4Birth): boolean {
  return (
    Number.isInteger(b.year) &&
    b.year >= 1950 &&
    b.year <= 2026 &&
    Number.isInteger(b.month) &&
    b.month >= 1 &&
    b.month <= 12 &&
    Number.isInteger(b.day) &&
    b.day >= 1 &&
    b.day <= 31 &&
    Number.isInteger(b.hour) &&
    b.hour >= 0 &&
    b.hour <= 11 &&
    (b.gender === 'male' || b.gender === 'female')
  );
}

/** 只在内存里保留少量刚查过的命盘，方便追问；不落盘。 */
const RECORD_CACHE_MAX = 24;
const recordCache = new Map<string, V4Record>();
/** 同一个键并发查询只解压一次。 */
const inflight = new Map<string, Promise<V4Record | null>>();

function rememberRecord(key: string, rec: V4Record) {
  if (recordCache.size >= RECORD_CACHE_MAX) {
    const first = recordCache.keys().next().value;
    if (first) recordCache.delete(first);
  }
  recordCache.set(key, rec);
}

/** 删除旧版本留下的整年解压文件 / 索引，避免继续占 700 MB×年。 */
function removeLegacyYear(year: number) {
  for (const p of [legacyJsonlPath(year), legacyIndexPath(year)]) {
    try {
      fs.rmSync(p, { force: true });
    } catch {
      /* ignore */
    }
  }
}

/**
 * 流式解压某年的 .zst，边解边按行找目标键；找到立即杀掉 zstd，不写任何文件。
 * 目标键在文件中大致按日期排序，平均只需扫到一半。
 */
function readRecordFromArchive(year: number, key: string): Promise<V4Record | null> {
  const raw = rawPath(year);
  if (!fs.existsSync(raw)) return Promise.resolve(null);

  // 旧版本的 cache 只有 raw 在时才删；raw 缺失时保留 cache 作为最后兜底（本函数仍会因无 raw 返回 null）。
  removeLegacyYear(year);

  return new Promise<V4Record | null>((resolve) => {
    let child: ReturnType<typeof spawn>;
    try {
      child = spawn(ZSTD_BIN, ['-d', '-c', '--long=27', raw], {
        stdio: ['ignore', 'pipe', 'ignore'],
      });
    } catch {
      resolve(null);
      return;
    }

    let settled = false;
    let pending = Buffer.alloc(0);
    let timer: NodeJS.Timeout | null = null;

    const finish = (rec: V4Record | null) => {
      if (settled) return;
      settled = true;
      if (timer) clearTimeout(timer);
      try {
        child.kill('SIGKILL');
      } catch {
        /* ignore */
      }
      resolve(rec);
    };

    timer = setTimeout(() => finish(null), 25_000);

    child.on('error', () => finish(null));
    child.on('close', () => finish(null));

    const stdout = child.stdout;
    if (!stdout) {
      finish(null);
      return;
    }

    stdout.on('data', (chunk: Buffer) => {
      if (settled) return;
      pending = Buffer.from(pending.length ? Buffer.concat([pending, chunk]) : chunk);

      for (;;) {
        const nl = pending.indexOf(0x0a);
        if (nl < 0) break;
        const line = pending.subarray(0, nl);
        pending = Buffer.from(pending.subarray(nl + 1));
        if (line.length < 16 || !line.includes(key)) continue;
        const text = line.toString('utf8');
        const m = /"k"\s*:\s*"([^"]+)"/.exec(text);
        if (!m || m[1] !== key) continue;
        try {
          finish(JSON.parse(text) as V4Record);
        } catch {
          finish(null);
        }
        return;
      }

      // 防御异常超长行：只保留尾部，避免内存无限增长。
      if (pending.length > 4 * 1024 * 1024) {
        pending = Buffer.from(pending.subarray(-1024 * 1024));
      }
    });
  });
}

/** 从游戏 VPS 拉取目标年份压缩包，流式解压并在内存中按 key 查找；不落盘。 */
function readRecordFromRemote(year: number, key: string): Promise<V4Record | null> {
  if (!REMOTE_BASE) return Promise.resolve(null);
  const url = `${REMOTE_BASE}/year-${year}.jsonl.zst`;
  return new Promise<V4Record | null>((resolve) => {
    let child: ReturnType<typeof spawn> | null = null;
    let settled = false;
    let pending = Buffer.alloc(0);
    let timer: NodeJS.Timeout | null = null;
    let reader: Readable | null = null;

    const finish = (rec: V4Record | null) => {
      if (settled) return;
      settled = true;
      if (timer) clearTimeout(timer);
      try { reader?.destroy(); } catch { /* ignore */ }
      try { child?.kill('SIGKILL'); } catch { /* ignore */ }
      resolve(rec);
    };

    timer = setTimeout(() => finish(null), 25_000);
    fetch(url, { cache: 'no-store', signal: AbortSignal.timeout(20_000) })
      .then((res) => {
        if (settled) return;
        if (!res.ok || !res.body) {
          finish(null);
          return;
        }
        child = spawn(ZSTD_BIN, ['-d', '-c'], { stdio: ['pipe', 'pipe', 'ignore'] });
        child.on('error', () => finish(null));
        child.on('close', () => finish(null));
        const stdout = child.stdout;
        const stdin = child.stdin;
        if (!stdout || !stdin) {
          finish(null);
          return;
        }
        stdin.on('error', () => finish(null));
        reader = Readable.fromWeb(res.body as any);
        reader.on('error', () => finish(null));
        reader.pipe(stdin);
        stdout.on('data', (chunk: Buffer) => {
          if (settled) return;
          pending = Buffer.from(pending.length ? Buffer.concat([pending, chunk]) : chunk);
          for (;;) {
            const nl = pending.indexOf(0x0a);
            if (nl < 0) break;
            const line = pending.subarray(0, nl);
            pending = Buffer.from(pending.subarray(nl + 1));
            if (line.length < 16 || !line.includes(key)) continue;
            const text = line.toString('utf8');
            const m = /"k"\s*:\s*"([^"]+)"/.exec(text);
            if (!m || m[1] !== key) continue;
            try {
              const rec = JSON.parse(text) as V4Record;
              rec.src = 'vps';
              finish(rec);
            } catch {
              finish(null);
            }
            return;
          }
          if (pending.length > 4 * 1024 * 1024) {
            pending = Buffer.from(pending.subarray(-1024 * 1024));
          }
        });
      })
      .catch(() => finish(null));
  });
}

/** 按出生信息查询 数据参考 记录；查不到或年份不在数据参考范围返回 null */
export async function lookupV4(b: V4Birth): Promise<V4Record | null> {
  if (!isValidV4Birth(b)) return null;
  const key = v4Key(b);
  const cached = recordCache.get(key);
  if (cached) return cached;

  const running = inflight.get(key);
  if (running) return running;

  const job = readRecordFromRemote(b.year, key)
    .catch(() => null)
    .then(async (remoteRec) => {
      if (remoteRec) return remoteRec;
      // 游戏 VPS 不通或目标年份未命中时，才用本机缓存 / 本机压缩包兜底。
      const cachedRec = await readYearCacheRecord(b.year, key).catch(() => null);
      if (cachedRec) return { ...cachedRec, src: 'local' as const };
      const localRec = await readRecordFromArchive(b.year, key);
      return localRec ? { ...localRec, src: 'local' as const } : null;
    })
    .then((rec) => {
      if (rec) rememberRecord(key, rec);
      return rec;
    })
    .catch(() => null)
    .finally(() => inflight.delete(key));

  inflight.set(key, job);
  return job;
}

/**
 * 把 数据参考 记录压成给大模型的参考块。
 * 命格总览给足，其余 12 维只取开头（结论通常在最前），避免 3 万字全文撑爆上下文。
 */
export function buildV4Reference(
  rec: V4Record,
  opts?: { overviewMax?: number; otherMax?: number; full?: boolean },
): string {
  // 完整解读：13 维全部原文，不做节选；快速/合盘等仍按各自预算截取
  const overviewMax = opts?.full ? Number.POSITIVE_INFINITY : (opts?.overviewMax ?? 2600);
  const otherMax = opts?.full ? Number.POSITIVE_INFINITY : (opts?.otherMax ?? 180);
  const clip = (s: string | undefined, n: number) => {
    const t = (s || '').replace(/\r/g, '').trim();
    return t.length > n ? `${t.slice(0, n)}…` : t;
  };

  const lines: string[] = [
    '【数据参考（674,976 盘 × 13 维，倪师《天纪》体系确定性生成，非 AI）】',
    `数据参考键：${rec.k}；命宫第一主星：${rec.ms ?? '无主星（空宫）'}`,
    rec.src === 'vps' ? '数据通道：游戏 VPS 全量数据（77 年）' : '数据通道：本机兜底数据',
    '口径提示：该数据参考生成于 2026-10-15，亮度为旧默认「现代修正 v2」，与本盘展示的《斗数全书》亮度可能有细微差异；一切以【命盘事实】为准。可引用其结论，但须以本盘实际星曜、宫位、四化为依据。',
    '',
    opts?.full ? '—— 十三维完整原文（全量，不节选）——' : '—— 命格总览（原文）——',
    clip(rec.c.overview, overviewMax),
    '',
  ];

  if (!opts?.full) lines.push('—— 其余十二维（节选开头）——');

  for (const [key, label] of V4_TOPICS) {
    if (key === 'overview') continue;
    lines.push(`${label}：${clip(rec.c[key], otherMax)}`);
  }
  return lines.join('\n');
}
