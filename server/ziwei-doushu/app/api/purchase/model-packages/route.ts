export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

import { authUser, catalogUnavailable, getModelGroups, loadCatalog, payConfigured, type Catalog } from '@/lib/purchase/mpay';

export async function GET(req: Request): Promise<Response> {
  let catalog: Catalog;
  try {
    catalog = loadCatalog();
  } catch (e) {
    return catalogUnavailable(e);
  }
  const { user } = await authUser(req);
  let groups: string[] = ['deepseek'];
  if (user) {
    try {
      groups = await getModelGroups(user.id);
    } catch { /* 忽略查询异常 */ }
  }
  return Response.json(
    {
      packages: catalog.modelPackages,
      pricing: catalog.pricing,
      groups,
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
