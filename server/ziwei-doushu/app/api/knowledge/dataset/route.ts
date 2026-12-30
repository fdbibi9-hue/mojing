import { NextResponse, type NextRequest } from 'next/server';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { DATASET_SETS, getDatasetMeta, isDatasetId, type DatasetMeta } from '@/lib/knowledge-datasets';

/**
 * GET /api/knowledge/dataset?list=1             — 返回全部资料目录与分类（优先从数据节点 manifest.json 热读）
 * GET /api/knowledge/dataset?name=<id>          — 返回完整 core + cards + chunks
 * GET /api/knowledge/dataset?name=<id>&q=<关键词> — 按关键词在服务端检索过滤 chunks
 */
export const dynamic = 'force-dynamic';
export const revalidate = 0;

const CACHE_HEADERS = {
  'Cache-Control': 'public, max-age=300, stale-while-revalidate=600',
  'X-Robots-Tag': 'noindex, nofollow',
} as const;

let cachedManifest: { sets: DatasetMeta[]; fetchedAt: number } | null = null;
const MANIFEST_TTL_MS = 60_000;

function dataDir(): string {
  return process.env.KNOWLEDGE_DATA_DIR || path.join(process.cwd(), 'public', 'datasets', 'shushu');
}

function dataNodeBase(): string {
  return (process.env.KNOWLEDGE_DATA_NODE_URL || 'http://10.0.0.20:8088').replace(/\/+$/, '');
}

async function loadDatasetSets(): Promise<DatasetMeta[]> {
  if (cachedManifest && Date.now() - cachedManifest.fetchedAt < MANIFEST_TTL_MS) {
    return cachedManifest.sets;
  }
  const base = dataNodeBase();
  if (base) {
    try {
      const res = await fetch(`${base}/datasets/shushu/manifest.json`, {
        cache: 'no-store',
        signal: AbortSignal.timeout(2000),
        headers: { accept: 'application/json' },
      });
      if (res.ok) {
        const json = (await res.json()) as { datasets?: unknown };
        if (Array.isArray(json.datasets) && json.datasets.length > 0) {
          const sets = json.datasets as DatasetMeta[];
          cachedManifest = { sets, fetchedAt: Date.now() };
          return sets;
        }
      }
    } catch {
      // fallback to local manifest or static DATASET_SETS
    }
  }
  try {
    const text = await readFile(path.join(dataDir(), 'manifest.json'), 'utf8');
    const json = JSON.parse(text) as { datasets?: unknown };
    if (Array.isArray(json.datasets) && json.datasets.length > 0) {
      const sets = json.datasets as DatasetMeta[];
      cachedManifest = { sets, fetchedAt: Date.now() };
      return sets;
    }
  } catch {
    // ignore
  }
  return DATASET_SETS;
}

async function readLocal(name: string): Promise<Record<string, unknown> | null> {
  try {
    const file = path.join(dataDir(), `${name}.json`);
    const text = await readFile(file, 'utf8');
    const json = JSON.parse(text);
    return json && typeof json === 'object' ? (json as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}

async function readNode(name: string): Promise<Record<string, unknown> | null> {
  const base = dataNodeBase();
  if (!base) return null;
  try {
    const res = await fetch(`${base}/datasets/shushu/${encodeURIComponent(name)}.json`, {
      cache: 'no-store',
      signal: AbortSignal.timeout(2500),
      headers: { accept: 'application/json' },
    });
    if (!res.ok) return null;
    const json = await res.json();
    return json && typeof json === 'object' ? (json as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}

export async function GET(req: NextRequest) {
  const listFlag = req.nextUrl.searchParams.get('list');
  const name = (req.nextUrl.searchParams.get('name') || '').trim().toLowerCase();
  const q = (req.nextUrl.searchParams.get('q') || '').trim();
  const allSets = await loadDatasetSets();

  if (listFlag === '1' || listFlag === 'true' || !name) {
    const category = (req.nextUrl.searchParams.get('category') || '').trim();
    const list = category
      ? allSets.filter((d) => d.category === category)
      : allSets;
    return NextResponse.json(
      {
        datasets: list,
        total: list.length,
        categories: ['西玄', '东玄'],
      },
      { headers: CACHE_HEADERS },
    );
  }

  if (!/^[a-z0-9_]+$/.test(name) || !isDatasetId(name, allSets)) {
    return NextResponse.json(
      { error: 'unknown_dataset' },
      { status: 400, headers: { 'Cache-Control': 'no-store' } },
    );
  }

  const data = (await readNode(name)) || (await readLocal(name));
  if (!data) {
    return NextResponse.json(
      { error: 'dataset_unavailable' },
      { status: 404, headers: { 'Cache-Control': 'no-store' } },
    );
  }

  const meta = getDatasetMeta(name, allSets);
  const allChunks = Array.isArray(data.chunks) ? data.chunks : [];

  if (q) {
    const needle = q.toLowerCase();
    const matched = allChunks.filter((c: unknown) => {
      if (!c || typeof c !== 'object') return false;
      const obj = c as Record<string, unknown>;
      const title = String(obj.title ?? '').toLowerCase();
      const text = String(obj.text ?? '').toLowerCase();
      const source = String(obj.source ?? '').toLowerCase();
      return title.includes(needle) || text.includes(needle) || source.includes(needle);
    });
    return NextResponse.json(
      {
        ...data,
        meta,
        query: q,
        totalChunks: allChunks.length,
        matchedCount: matched.length,
        chunks: matched,
      },
      { headers: { 'Cache-Control': 'no-store', 'X-Robots-Tag': 'noindex, nofollow' } },
    );
  }

  return NextResponse.json(
    {
      ...data,
      meta,
      totalChunks: allChunks.length,
    },
    { headers: CACHE_HEADERS },
  );
}
