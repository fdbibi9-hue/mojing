export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

/** 支付完成后的浏览器回跳页：提示用户回到墨荆 App 查看余额。 */
export async function GET(): Promise<Response> {
  const html = `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>支付结果 · 墨荆</title>
<style>
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#12100e;color:#efe6d2;font-family:system-ui,-apple-system,"PingFang SC","Microsoft YaHei",sans-serif}
.card{padding:36px 28px;max-width:340px;text-align:center;border:1px solid rgba(200,169,106,.35);border-radius:18px;background:#1a1612}
h1{font-size:20px;margin:0 0 12px;font-weight:600;color:#e8c987;letter-spacing:1px}
p{margin:8px 0;font-size:14px;line-height:1.8;color:#b8ad98}
</style></head><body><div class="card">
<h1>支付已完成</h1>
<p>请回到「墨荆」App 的充值页面，</p>
<p>订单状态会自动刷新，积分自动到账。</p>
</div></body></html>`;
  return new Response(html, { status: 200, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' } });
}