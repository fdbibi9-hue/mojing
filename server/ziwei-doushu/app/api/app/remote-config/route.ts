import { fullInterpretPublicConfig } from '@/lib/ai/full-interpret-gate';
/**
 * 客户端远程动态配置（只读、公开）。
 * 数据源：data/app-remote-config.json（模型档位、公告、更新日志、联系方式、提示文案、功能开关），
 * 另附当前请求者可见的实时模型清单（与 /api/models 同一套群组过滤与展示名）。
 * 另附在售套餐 purchasePackages / modelGroupPackages 与 pricing；pricing.pointRules 取自实际扣费配置。
 * 文件缺失或损坏时不返回原有字段，客户端自动回退到内置默认值。
 * 含价格信息，不缓存：Cache-Control: no-store；仍支持 ETag / If-None-Match。
 */
import { createHash } from 'crypto';
import { loadPricing, publicPricingFields, readRemoteConfig } from '@/lib/purchase/catalog';

import { GET as modelsGET } from '../../models/route';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

function readConfig(): Record<string, unknown> {
  let config: Record<string, unknown> = {};
  let broken = false;
  try {
    config = readRemoteConfig() || {};
  } catch {
    broken = true;
  }
  return { ...config, ...publicPricingFields(config, broken) };
}

async function liveModels(req: Request): Promise<unknown[]> {
  try {
    const res = await modelsGET(req);
    if (!res.ok) return [];
    const data = (await res.json()) as { models?: unknown };
    return Array.isArray(data.models) ? data.models : [];
  } catch {
    return [];
  }
}

export async function GET(req: Request): Promise<Response> {
  // 网页上只需要积分说明的地方用 ?only=pricing，省去整份配置。
  if (new URL(req.url).searchParams.get('only') === 'pricing') {
    return Response.json({ pricing: loadPricing() }, { headers: { 'Cache-Control': 'no-store' } });
  }
  const [config, models] = await Promise.all([Promise.resolve(readConfig()), liveModels(req)]);
  const fullInterpret = await fullInterpretPublicConfig();
  const body = JSON.stringify({ ...config, models, fullInterpret });
  const etag = `"${createHash('sha1').update(body).digest('hex').slice(0, 20)}"`;
  const headers: Record<string, string> = {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'public, max-age=60',
    ETag: etag,
  };
  const inm = req.headers.get('if-none-match');
  if (inm && inm.split(',').map((s) => s.trim()).includes(etag)) {
    return new Response(null, { status: 304, headers });
  }
  return new Response(body, { status: 200, headers });
}
