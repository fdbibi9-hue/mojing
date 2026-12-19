// Optional: Next.js (App Router) endpoint collecting hot-update statistics.
// Place at app/api/app/res-update-report/route.ts in your Next.js server.
// Clients POST UpdateReport JSON (see flutter/mojing_hot_update_core/lib/src/update_reporter.dart).
// It appends one JSON line per event; aggregate with jq / a cron job (see docs/07-服务端与运维.md).
import { appendFile, mkdir } from "node:fs/promises";
import { NextRequest, NextResponse } from "next/server";

const LOG_DIR = process.env.RES_REPORT_DIR ?? "/var/log/mojing-res";
const EVENTS = new Set(["check", "success", "failed", "rollback", "reset", "crash_guard"]);
const str = (v: unknown, max = 64) => (typeof v === "string" ? v.slice(0, max) : null);

export async function POST(req: NextRequest) {
  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return NextResponse.json({ ok: false }, { status: 400 });
  }
  const event = str(body.event, 16);
  if (!event || !EVENTS.has(event)) return NextResponse.json({ ok: false }, { status: 400 });

  const line = JSON.stringify({
    t: new Date().toISOString(),
    event,
    from: str(body.fromVersion),
    to: str(body.toVersion),
    kind: str(body.kind, 8),
    err: str(body.errorKind, 32),
    msg: str(body.message, 300),
    ms: typeof body.durationMs === "number" ? body.durationMs : null,
    app: str(body.appVersion, 32),
    os: str(body.platform, 16),
    dev: str(body.deviceId, 40), // random install id, not personal data
  });
  const day = new Date().toISOString().slice(0, 10);
  await mkdir(LOG_DIR, { recursive: true });
  await appendFile(`${LOG_DIR}/report-${day}.jsonl`, line + "\n");
  return new NextResponse(null, { status: 204 });
}
