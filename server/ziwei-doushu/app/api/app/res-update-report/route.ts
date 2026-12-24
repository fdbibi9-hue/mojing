/**
 * 资源热更 v2 客户端事件上报（fire-and-forget）。
 * 客户端 HttpUpdateReporter 每次只 POST 一条 JSON，本路由追加到按天滚动的
 * JSONL 日志，供运维统计成功率 / 失败类型。不收集任何个人信息，deviceId 为
 * 客户端随机生成的安装 ID。
 *
 * 日志目录可用 RES_REPORT_DIR 覆盖，默认 /var/log/mojing-res。
 */
import { appendFile, mkdir } from 'node:fs/promises';
import path from 'node:path';
import { NextRequest, NextResponse } from 'next/server';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const LOG_DIR = process.env.RES_REPORT_DIR ?? '/var/log/mojing-res';
const EVENTS = new Set(['check', 'success', 'failed', 'rollback', 'reset', 'crash_guard']);
const MAX_BODY_BYTES = 16 * 1024;

function str(v: unknown, max = 64): string | null {
  if (typeof v !== 'string') return null;
  // 去掉控制字符，避免日志行出现不可见字符；长度按字符截断。
  const s = v.replace(/[\u0000-\u001f\u007f]/g, ' ').trim().slice(0, max);
  return s.length > 0 ? s : null;
}

export async function POST(req: NextRequest) {
  const declared = Number(req.headers.get('content-length') ?? '0');
  if (Number.isFinite(declared) && declared > MAX_BODY_BYTES) {
    return NextResponse.json({ ok: false, error: 'payload_too_large' }, { status: 413 });
  }
  let body: Record<string, unknown>;
  try {
    const text = await req.text();
    if (text.length > MAX_BODY_BYTES) {
      return NextResponse.json({ ok: false, error: 'payload_too_large' }, { status: 413 });
    }
    const parsed: unknown = JSON.parse(text);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return NextResponse.json({ ok: false, error: 'bad_json' }, { status: 400 });
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return NextResponse.json({ ok: false, error: 'bad_json' }, { status: 400 });
  }

  const event = str(body.event, 16);
  if (!event || !EVENTS.has(event)) {
    return NextResponse.json({ ok: false, error: 'bad_event' }, { status: 400 });
  }

  const line = JSON.stringify({
    t: new Date().toISOString(),
    event,
    from: str(body.fromVersion),
    to: str(body.toVersion),
    kind: str(body.kind, 8),
    err: str(body.errorKind, 32),
    msg: str(body.message, 300),
    ms: typeof body.durationMs === 'number' && Number.isFinite(body.durationMs)
      ? Math.max(0, Math.min(body.durationMs, 24 * 3600 * 1000))
      : null,
    app: str(body.appVersion, 32),
    os: str(body.platform, 16),
    dev: str(body.deviceId, 40),
    clientTs: str(body.ts, 40),
  });
  const day = new Date().toISOString().slice(0, 10);
  try {
    await mkdir(LOG_DIR, { recursive: true });
    await appendFile(path.join(LOG_DIR, `report-${day}.jsonl`), line + '\n', { encoding: 'utf8', mode: 0o600 });
  } catch (e) {
    console.error('[res-update-report] write failed:', e);
    return NextResponse.json({ ok: false, error: 'storage_unavailable' }, { status: 503 });
  }
  return new NextResponse(null, { status: 204 });
}
