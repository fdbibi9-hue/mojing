import { NextResponse, type NextRequest } from 'next/server';

/**
 * 生产入口收敛为「App 后端 + 安装包」：
 * - 只放行 /api/*（排盘、AI、v4 数据集、音乐）
 * - 只放行 app-version.json 与带版本号的 APK / Windows zip
 * - 其它网页、静态资源、旧后台入口一律 404
 *
 * 页面源码保留在仓库里，仅用于构建离线 App；服务器不再对外提供网站。
 */
const ALLOWED_FILE = /^\/(?:shushu-yanxi(?:-[0-9]+(?:\.[0-9]+)*)?\.apk|shushu-ops(?:-[0-9]+(?:\.[0-9]+)*)?\.apk|shushu-yanxi-win(?:-[0-9]+(?:\.[0-9]+)*)?\.zip|app-version\.json)$/;
// 邮件里的验证 / 重置链接需要在普通浏览器打开，只放行这两个页面。
const ALLOWED_PAGE = /^\/auth\/(?:confirm|reset)\/?$/;
const APP_ORIGINS = new Set([
  'appassets.local',
  'appassets.androidplatform.net',
  'shushu.cyou',
  'www.shushu.cyou',
  'faka.shushu.cyou',
]);

function isAllowedOrigin(origin: string): boolean {
  if (!origin) return false;
  try {
    const u = new URL(origin);
    const host = u.hostname.toLowerCase();
    if (APP_ORIGINS.has(host)) return true;
    if (host === '127.0.0.1' || host === 'localhost' || host === '[::1]') return true;
  } catch {
    return false;
  }
  return false;
}

function clientAddress(req: NextRequest): string {
  return (req.headers.get('x-forwarded-for') || '').split(',')[0].trim()
    || req.headers.get('x-real-ip')
    || '-';
}

function logApi(req: NextRequest, path: string): void {
  // 只记录路径，不记录 query/body/Authorization，避免生辰与密钥进入日志。
  const ua = (req.headers.get('user-agent') || '-').slice(0, 160).replace(/[\r\n"]/g, '');
  console.log(`[api-access] ${new Date().toISOString()} ${req.method} ${path} ip=${clientAddress(req)} ua="${ua}"`);
}

function corsHeaders(origin: string): Headers {
  const cors = new Headers();
  cors.set('Access-Control-Allow-Origin', origin);
  cors.set('Vary', 'Origin');
  cors.set('Access-Control-Allow-Methods', 'GET,POST,PUT,PATCH,DELETE,OPTIONS');
  cors.set(
    'Access-Control-Allow-Headers',
    'content-type,x-api-key,authorization,x-requested-with,x-auth-token,x-request-id,x-client-version,x-app-version,x-platform,x-ziwei-client',
  );
  cors.set('Access-Control-Allow-Private-Network', 'true');
  cors.set('Access-Control-Allow-Credentials', 'true');
  cors.set('Access-Control-Max-Age', '86400');
  return cors;
}

export function middleware(req: NextRequest) {
  // 本地设计预览：生产构建仍只放行 API 与安装包，不会因此暴露网页。
  if (process.env.NODE_ENV === 'development' || process.env.ZW_PREVIEW === '1') return NextResponse.next();

  const path = req.nextUrl.pathname;
  const origin = req.headers.get('origin') || '';
  const allow = isAllowedOrigin(origin);

  // App 后端：只保留 API；CORS 仅对 App 壳/本机来源开放。
  if (path.startsWith('/api/')) {
    logApi(req, path);
    if (req.method === 'OPTIONS') {
      console.log(
        `[api-cors] ${path} origin=${origin || '-'} acrm=${req.headers.get('access-control-request-method') || '-'} acrh=${req.headers.get('access-control-request-headers') || '-'}`,
      );
      return new NextResponse(null, { status: 204, headers: allow ? corsHeaders(origin) : undefined });
    }
    const res = NextResponse.next();
    if (allow) corsHeaders(origin).forEach((v, k) => res.headers.set(k, v));
    res.headers.set('X-Robots-Tag', 'noindex, nofollow');
    return res;
  }

  // 安装包与更新清单：App 更新器需要跨源读取，保留 CORS。
  if (ALLOWED_FILE.test(path)) {
    const res = NextResponse.next();
    if (allow) corsHeaders(origin).forEach((v, k) => res.headers.set(k, v));
    res.headers.set('X-Robots-Tag', 'noindex, nofollow');
    // 跨源 <a download> 会被浏览器忽略；服务端补 Content-Disposition，
    // 浏览器/WebView2 直接下载时也能拿到带版本号的文件名。
    const file = path.split('/').pop() || '';
    if (/\.(apk|zip)$/i.test(file)) {
      res.headers.set('Content-Disposition', `attachment; filename="${file}"`);
    }
    return res;
  }

  if (ALLOWED_PAGE.test(path)) {
    return NextResponse.next();
  }

  return new NextResponse('Not Found', {
    status: 404,
    headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'Cache-Control': 'no-store',
      'X-Robots-Tag': 'noindex, nofollow',
    },
  });
}

export const config = { matcher: '/:path*' };
