'use client';

/** 从服务器读取价格与积分规则。不缓存，读不到时返回 null，由界面省略具体数字。 */
import { useEffect, useState } from 'react';
import { POINT_RULE_KEYS, pointCost, ruleNumber, type PointRules, type Pricing } from '@/lib/purchase/shared';

type Obj = Record<string, unknown>;
export const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);

export async function fetchFresh(url: string, headers?: Record<string, string>): Promise<Obj> {
  const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
  const timer = setTimeout(() => ctrl?.abort(), 12000);
  try {
    const res = await fetch(url, { cache: 'no-store', headers, signal: ctrl?.signal });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data: unknown = await res.json();
    if (!isObj(data)) throw new Error('bad response');
    return data;
  } finally {
    clearTimeout(timer);
  }
}

export function parsePointRules(raw: unknown): PointRules | null {
  if (!isObj(raw)) return null;
  const out = {} as PointRules;
  for (const key of POINT_RULE_KEYS) {
    const n = ruleNumber(key, raw[key]);
    if (n === null) return null;
    out[key] = n;
  }
  out.verifiedQuick = ruleNumber('verifiedQuick', raw.verifiedQuick) ?? pointCost(out.quick, 1, out.discount);
  out.verifiedFull = ruleNumber('verifiedFull', raw.verifiedFull) ?? pointCost(out.full, 1, out.discount);
  return out;
}

export function parsePricing(raw: unknown): Pricing | null {
  if (!isObj(raw)) return null;
  const pointRules = parsePointRules(raw.pointRules);
  const shopUrl = typeof raw.shopUrl === 'string' && /^https?:\/\//i.test(raw.shopUrl) ? raw.shopUrl : '';
  if (!pointRules || !shopUrl) return null;
  return {
    version: Number(raw.version) || 1,
    currency: typeof raw.currency === 'string' && raw.currency ? raw.currency : 'CNY',
    shopUrl,
    purchaseNote: typeof raw.purchaseNote === 'string' ? raw.purchaseNote.trim() : '',
    pointRules,
  };
}

let inflight: Promise<PointRules | null> | null = null;

/** 同时发起的请求合并为一次，结果不留存。 */
export function fetchPointRules(): Promise<PointRules | null> {
  if (!inflight) {
    inflight = fetchFresh('/api/app/remote-config?only=pricing')
      .then((d) => (isObj(d.pricing) ? parsePointRules(d.pricing.pointRules) : null))
      .catch(() => null)
      .then((r) => { inflight = null; return r; });
  }
  return inflight;
}

/** 切回页面或恢复联网时调用 refresh。返回取消监听的函数。 */
export function onPageResume(refresh: () => void): () => void {
  const onVisible = () => { if (document.visibilityState === 'visible') refresh(); };
  const onShow = (e: PageTransitionEvent) => { if (e.persisted) refresh(); };
  document.addEventListener('visibilitychange', onVisible);
  window.addEventListener('focus', onVisible);
  window.addEventListener('pageshow', onShow);
  window.addEventListener('online', refresh);
  return () => {
    document.removeEventListener('visibilitychange', onVisible);
    window.removeEventListener('focus', onVisible);
    window.removeEventListener('pageshow', onShow);
    window.removeEventListener('online', refresh);
  };
}

export function usePointRules(enabled = true): PointRules | null {
  const [rules, setRules] = useState<PointRules | null>(null);
  useEffect(() => {
    if (!enabled) return;
    let alive = true;
    const load = () => { void fetchPointRules().then((r) => { if (alive && r) setRules(r); }); };
    load();
    const off = onPageResume(load);
    return () => { alive = false; off(); };
  }, [enabled]);
  return rules;
}
