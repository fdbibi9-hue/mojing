export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { authUser, catalogUnavailable, countPaidTrial, loadCatalog, payConfigured, type Catalog } from '@/lib/purchase/mpay';

export async function GET(req: Request): Promise<Response> {
  let catalog: Catalog;
  try {
    catalog = loadCatalog();
  } catch (e) {
    return catalogUnavailable(e);
  }
  const { user } = await authUser(req);
  const used = new Set<string>();
  if (user) {
    for (const p of catalog.packages) {
      if (!p.limitOnce) continue;
      try {
        if ((await countPaidTrial(user.id, p.id)) > 0) used.add(p.id);
      } catch { /* 表未建时忽略 */ }
    }
  }
  return Response.json(
    {
      packages: catalog.packages.map((p) => ({ ...p, soldOut: used.has(p.id) })),
      pricing: catalog.pricing,
      payMethods: [
        { id: 'alipay', name: '支付宝' },
        { id: 'wxpay', name: '微信支付' },
      ],
      configured: payConfigured(),
      loggedIn: Boolean(user),
      balance: user?.points ?? null,
    },
    { headers: { 'Cache-Control': 'no-store' } },
  );
}
