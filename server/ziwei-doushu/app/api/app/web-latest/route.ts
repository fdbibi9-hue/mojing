/**
 * 2026-12-17 安全收口：旧 WebView 套壳客户端已退役（安卓端改为 Flutter 原生客户端），
 * 该热更清单接口不再对外提供，统一返回 410。
 */
export const dynamic = 'force-dynamic';

export async function GET() {
  return Response.json(
    {
      error: 'web_client_retired',
      message: '网页 / WebView 套壳客户端已停用，请使用墨荆 Flutter 原生客户端（/api/app/flutter-latest）。',
    },
    {
      status: 410,
      headers: {
        'cache-control': 'no-store, max-age=0',
        'x-robots-tag': 'noindex, nofollow',
      },
    },
  );
}
