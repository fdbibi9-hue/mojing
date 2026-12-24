import { promises as fs } from 'fs';
import path from 'path';

/**
 * 排盘历史记录（云端）。
 * GET  → { items: [...] }  当前账号的历史（最新在前）
 * POST → { ok, count }     追加一条（按 method + at 去重，最多 50 条）
 * 鉴权：x-auth-token → 认证服务 /api/v1/auth/me 取 userId；未登录 401。
 * 存储：data/cast-history/<userId>.json
 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const DIR = path.join(process.cwd(), 'data', 'cast-history');
const MAX = 50;

async function userIdOf(req: Request): Promise<string | null> {
  const token = (req.headers.get('x-auth-token') || '').trim();
  if (!token) return null;
  const base = process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100';
  try {
    const res = await fetch(`${base}/api/v1/auth/me`, {
      headers: { Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(8000),
    });
    if (!res.ok) return null;
    const j: any = await res.json().catch(() => null);
    const id = j?.id ?? j?.user?.id ?? j?.data?.id ?? j?.userId ?? null;
    return id ? String(id) : null;
  } catch {
    return null;
  }
}

function fileOf(id: string): string {
  return path.join(DIR, `${id.replace(/[^A-Za-z0-9_-]/g, '_')}.json`);
}

async function readList(file: string): Promise<any[]> {
  try {
    const raw = await fs.readFile(file, 'utf8');
    const j = JSON.parse(raw);
    return Array.isArray(j) ? j : [];
  } catch {
    return [];
  }
}

export async function GET(req: Request) {
  const id = await userIdOf(req);
  if (!id) return Response.json({ error: 'login_required' }, { status: 401 });
  const items = await readList(fileOf(id));
  return Response.json({ items });
}

export async function POST(req: Request) {
  const id = await userIdOf(req);
  if (!id) return Response.json({ error: 'login_required' }, { status: 401 });

  let body: any = null;
  try {
    body = await req.json();
  } catch {
    return Response.json({ error: 'bad_json' }, { status: 400 });
  }
  const entry = body?.entry ?? body;
  if (!entry || typeof entry !== 'object' || !entry.method) {
    return Response.json({ error: 'bad_entry' }, { status: 400 });
  }
  const clean = {
    method: String(entry.method),
    title: String(entry.title ?? ''),
    headline: String(entry.headline ?? ''),
    input: entry.input && typeof entry.input === 'object' ? entry.input : {},
    at: Number(entry.at) || Date.now(),
  };

  const file = fileOf(id);
  const list = await readList(file);
  const next = [
    clean,
    ...list.filter((e) => !(e && e.method === clean.method && e.at === clean.at)),
  ].slice(0, MAX);

  await fs.mkdir(DIR, { recursive: true });
  await fs.writeFile(file, JSON.stringify(next), 'utf8');
  return Response.json({ ok: true, count: next.length });
}

