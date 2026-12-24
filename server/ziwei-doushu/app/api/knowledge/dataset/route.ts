import { NextResponse, type NextRequest } from 'next/server';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { isDatasetId } from '@/lib/knowledge-datasets';

/**
 * GET /api/knowledge/dataset?name=bazi
 *
 * 知识库资料的唯一读取口：
 *  - 只接受五套白名单，拒绝任意路径；
 *  - 优先从数据目录（默认 public/datasets/shushu）读，生产可用
 *    KNOWLEDGE_DATA_DIR 指向只存资料的数据节点挂载目录；
 *  - 如果配置了 KNOWLEDGE_DATA_NODE_URL，只由主服务器私网请求数据节点，
 *    客户端永远拿不到数据节点地址。
 *  - 不在响应里返回服务器路径或环境信息。
 */
export const dynamic = 'force-dynamic';
export const revalidate = 0;

const CACHE_HEADERS = {
  'Cache-Control': 'public, max-age=300, stale-while-revalidate=600',
  'X-Robots-Tag': 'noindex, nofollow',
} as const;

function dataDir(): string {
  return process.env.KNOWLEDGE_DATA_DIR || path.join(process.cwd(), 'public', 'datasets', 'shushu');
}

async function readLocal(name: string): Promise<unknown | null> {
  try {
    const file = path.join(dataDir(), `${name}.json`);
    const text = await readFile(file, 'utf8');
    return JSON.parse(text);
  } catch {
    return null;
  }
}

async function readNode(name: string): Promise<unknown | null> {
  const base = (process.env.KNOWLEDGE_DATA_NODE_URL || '').replace(/\/+$/, '');
  if (!base) return null;
  try {
    const res = await fetch(`${base}/datasets/shushu/${encodeURIComponent(name)}.json`, {
      cache: 'no-store',
      signal: AbortSignal.timeout(2500),
      headers: { accept: 'application/json' },
    });
    if (!res.ok) return null;
    const json = await res.json();
    return json && typeof json === 'object' ? json : null;
  } catch {
    return null;
  }
}

export async function GET(req: NextRequest) {
  const name = (req.nextUrl.searchParams.get('name') || '').trim().toLowerCase();
  if (!isDatasetId(name)) {
    return NextResponse.json({ error: 'unknown_dataset' }, { status: 400, headers: { 'Cache-Control': 'no-store' } });
  }

  const data = (await readNode(name)) || (await readLocal(name));
  if (!data) {
    return NextResponse.json({ error: 'dataset_unavailable' }, { status: 404, headers: { 'Cache-Control': 'no-store' } });
  }
  return NextResponse.json(data, { headers: CACHE_HEADERS });
}
