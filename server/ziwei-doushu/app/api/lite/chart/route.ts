/**
 * POST /api/lite/chart — 线上简易版基础排盘（紫微斗数 / 八字），确定性计算，不调用模型，不扣次数。
 */
import { buildLiteBazi, buildLiteZiwei, parseLiteBirth, parseLiteSystem } from '@/lib/lite/birth';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}

export async function POST(req: Request): Promise<Response> {
  let body: { system?: unknown; birth?: unknown };
  try { body = await req.json(); } catch { return json(400, { error: 'invalid_json', message: '请求格式错误' }); }
  const system = parseLiteSystem(body.system);
  if (!system) return json(400, { error: 'bad_system', message: '简易版仅支持紫微斗数与八字排盘' });
  const parsed = parseLiteBirth(body.birth);
  if (!parsed.birth) return json(400, { error: 'bad_birth', message: parsed.error || '出生信息无效' });
  try {
    const view = system === 'ziwei' ? buildLiteZiwei(parsed.birth).view : buildLiteBazi(parsed.birth).view;
    return json(200, { view });
  } catch (e) {
    return json(400, { error: 'chart_failed', message: e instanceof Error ? e.message : '排盘失败' });
  }
}
