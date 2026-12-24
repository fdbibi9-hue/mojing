/**
 * 运行层暂时停用状态：只读当前进程内被临时停用的模型。
 * 请求失败即进入暂时停用层；每天北京时间 09:00 统一清空并按评分重排。
 * 门禁：x-probe-key（PROBE_KEY 只在服务器 env）。
 * POST 手动清空停用层。
 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { timingSafeEqual } from 'node:crypto';
import { clearRuntimeDisabled, runtimeDisabledSnapshot, isModelTemporarilyDisabled, recoveredTopSnapshot, nextDailyResetMs } from '@/lib/ai/runtime-health';
import { TEXT_DISPLAY_IDS, VISION_ORDER, dynamicTopIds } from '@/lib/ai/model-policy';
import { architectureMetadata } from '@/lib/ai/core/config';
import { aiGlobalRateLimiter } from '@/lib/ai/core/ratelimit';

function normalizeKey(s: string): string {
  let v = s.trim();
  if (/[\u0080-\u00FF]/.test(v)) {
    try {
      const fixed = Buffer.from(v, 'latin1').toString('utf8');
      if (fixed && !fixed.includes('\uFFFD')) v = fixed;
    } catch { /* keep original */ }
  }
  return v.replace(/！/g, '!').trim();
}

function denied(req: Request): Response | null {
  const expected = normalizeKey(process.env.PROBE_KEY || '');
  if (!expected) return Response.json({ error: 'PROBE_KEY 未配置' }, { status: 503 });
  const url = new URL(req.url);
  const provided = normalizeKey(req.headers.get('x-probe-key') || url.searchParams.get('key') || '');
  const a = Buffer.from(provided);
  const b = Buffer.from(expected);
  if (a.length === b.length && timingSafeEqual(a, b)) return null;
  return Response.json({ error: 'forbidden: 需要探测密钥（x-probe-key）' }, { status: 403 });
}

function layersOf(ids: string[]) {
  const unique = [...new Set(ids)];
  const enabled: string[] = [];
  const standby: string[] = [];
  for (const id of unique) {
    if (isModelTemporarilyDisabled(id)) standby.push(id);
    else enabled.push(id);
  }
  return { enabled, standby };
}

function snapshot() {
  const disabled = runtimeDisabledSnapshot();
  const textIds = [...dynamicTopIds(), ...TEXT_DISPLAY_IDS];
  return {
    disabled,
    count: disabled.length,
    updatedAt: new Date().toISOString(),
    nextResetAt: new Date(nextDailyResetMs()).toISOString(),
    resetPolicy: '每天北京时间 09:00 清空临时停用层（仅记录真实用户请求成败，全程零测活）',
    architecture: architectureMetadata(),
    rateLimit: aiGlobalRateLimiter.snapshot(),
    recovered: recoveredTopSnapshot(),
    layers: {
      text: layersOf(textIds),
      vision: layersOf([...VISION_ORDER]),
    },
  };
}

export async function GET(req: Request): Promise<Response> {
  const gate = denied(req);
  if (gate) return gate;
  return Response.json(snapshot(), { headers: { 'Cache-Control': 'no-store' } });
}

export async function POST(req: Request): Promise<Response> {
  const gate = denied(req);
  if (gate) return gate;
  let scope = new URL(req.url).searchParams.get('scope') || '';
  try {
    const b = (await req.json().catch(() => null)) as { scope?: string } | null;
    if (b?.scope) scope = b.scope;
  } catch { /* ignore */ }
  if (scope === 'rate') aiGlobalRateLimiter.resetAll();
  else if (scope === 'all') { clearRuntimeDisabled(); aiGlobalRateLimiter.resetAll(); }
  else clearRuntimeDisabled();
  return Response.json({ ok: true, scope: scope || 'models', ...snapshot() }, { headers: { 'Cache-Control': 'no-store' } });
}
