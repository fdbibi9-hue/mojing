/**
 * 同源认证代理：/api/auth/v1/* → 自带 NestJS 认证服务 /api/v1/*
 *
 * 认证服务只监听服务器 127.0.0.1:3100，不暴露公网。App、Web、Windows exe、
 * Android WebView 都只访问本站同源地址；离线壳由 layout 的 fetch 重写指到站点。
 */
import type { NextRequest } from 'next/server';
import {
  isWebBrowserRequest,
  turnstileConfigured,
  turnstileMessage,
  turnstileTokenFrom,
  verifyTurnstileToken,
} from '@/lib/api/turnstile';

// Web 浏览器端登录 / 注册必须通过 Cloudflare Turnstile；原生 App 请求不带浏览器特征，保持原样。
const TURNSTILE_PROTECTED = new Set(['auth/email/login', 'auth/email/register', 'auth/email/code-login']);

function turnstileReject(status: number, reason: 'missing' | 'invalid' | 'unavailable'): Response {
  return new Response(JSON.stringify({
    status,
    error: reason === 'missing' ? 'turnstile_required' : reason === 'invalid' ? 'turnstile_invalid' : 'turnstile_unavailable',
    errors: { turnstile: reason === 'missing' ? 'turnstileRequired' : reason === 'invalid' ? 'turnstileInvalid' : 'turnstileUnavailable' },
    message: turnstileMessage(reason),
  }), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const AUTH_SERVICE_URL = (process.env.AUTH_SERVICE_URL || 'http://127.0.0.1:3100').replace(/\/+$/, '');

async function proxy(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  const { path } = await ctx.params;
  // 前端固定请求 /api/auth/v1/*，认证服务本身已是 /api/v1/*，这里要去掉重复的 v1。
  const parts = (path || []).filter(Boolean);
  const rest = parts[0] === 'v1' ? parts.slice(1) : parts;
  const joined = rest.join('/').toLowerCase();
  if (joined === 'rewards/music-search-refund') {
    return new Response(JSON.stringify({ error: 'forbidden', message: 'internal endpoint' }), {
      status: 403,
      headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
    });
  }
  const target = `${AUTH_SERVICE_URL}/api/v1/${rest.join('/')}${req.nextUrl.search}`;

  const headers = new Headers(req.headers);
  headers.delete('host');
  headers.delete('content-length');
  headers.delete('connection');
  headers.delete('accept-encoding');

  // Flutter 客户端用 x-auth-token 传 access token；认证服务的 JWT 守卫只认
  // Authorization: Bearer —— 这里补一层转换（已有 Authorization 时不覆盖）。
  if (!headers.get('authorization')) {
    const xToken = (headers.get('x-auth-token') || '').trim();
    if (xToken) headers.set('authorization', `Bearer ${xToken}`);
  }

  let body: ArrayBuffer | undefined;
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    body = await req.arrayBuffer();
  }

  if (req.method === 'POST' && TURNSTILE_PROTECTED.has(joined) && turnstileConfigured() && isWebBrowserRequest(req)) {
    let parsed: unknown = null;
    if (body && body.byteLength > 0) {
      try { parsed = JSON.parse(new TextDecoder().decode(body)); } catch { parsed = null; }
    }
    const action = joined === 'auth/email/register' ? 'register' : 'login';
    const verdict = await verifyTurnstileToken(turnstileTokenFrom(req, parsed), req, action);
    if (!verdict.ok) {
      return turnstileReject(verdict.reason === 'unavailable' ? 503 : 403, verdict.reason);
    }
  }

  let upstream: Response;
  try {
    upstream = await fetch(target, {
      method: req.method,
      headers,
      body,
      redirect: 'manual',
      cache: 'no-store',
    });
  } catch {
    return new Response(JSON.stringify({ message: '认证服务暂时不可用' }), {
      status: 503,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  }

  const outHeaders = new Headers(upstream.headers);
  outHeaders.delete('content-encoding');
  outHeaders.delete('content-length');
  outHeaders.delete('transfer-encoding');
  outHeaders.delete('connection');
  outHeaders.set('Cache-Control', 'no-store');

  return new Response(upstream.body, {
    status: upstream.status,
    statusText: upstream.statusText,
    headers: outHeaders,
  });
}

export async function GET(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  return proxy(req, ctx);
}
export async function POST(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  return proxy(req, ctx);
}
export async function PUT(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  return proxy(req, ctx);
}
export async function PATCH(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  return proxy(req, ctx);
}
export async function DELETE(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  return proxy(req, ctx);
}
export async function OPTIONS(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  return proxy(req, ctx);
}
export async function HEAD(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  return proxy(req, ctx);
}

export const maxDuration = 30;
