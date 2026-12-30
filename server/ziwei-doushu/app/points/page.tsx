'use client';

/**
 * /points — 积分中心。
 * 套餐、商城地址和积分规则都从服务器读取，页面里不写死价格。
 * 点击购买打开商城完成支付，回到本页刷新余额和价格。
 */
import Link from 'next/link';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import SiteHeader from '@/components/SiteHeader';
import RollingNumber from '@/components/RollingNumber';
import { useAuth } from '@/components/AuthProvider';
import { checkIn, formatPoints, getAccessToken } from '@/lib/client/auth';
import { fetchFresh, isObj, onPageResume, parsePricing } from '@/lib/client/pricing';
import { LIMIT_ONCE_TEXT, costText, discountText, formatRule, type PointRules, type Pricing } from '@/lib/purchase/shared';

type Pack = { id: string; points: number; price: number; tag: string; desc: string; trial: boolean; soldOut: boolean };
type ModelPack = { id: string; title: string; price: number; tag: string; desc: string; groups: string[] };
type Draft = { id: string; packId: string; points: number; price: number; email: string; at: number };
type Loaded<T> = { list: T[]; pricing: Pricing };

const DEFAULT_PACK_ID = 'p3000';
const DRAFT_KEY = 'zw-points-drafts-v1';
const UPDATED_TEXT = '该套餐已更新，请重新选择现在的套餐。';

const str = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
const isTrial = (id: string, limitOnce: unknown) => limitOnce === true || id === 'trial';

function plainModelText(text: string): string {
  return text
    .replace(/\s*模型群组/g, ' 模型')
    .replace(/群组/g, '模型')
    .replace(/国模四组/g, '国产模型四组')
    .replace(/畅享权限/g, '畅享')
    .trim();
}

function parseLoaded<T>(data: Record<string, unknown>, parse: (o: Record<string, unknown>, id: string, price: number) => T | null): Loaded<T> {
  const pricing = parsePricing(data.pricing);
  if (!pricing || !Array.isArray(data.packages)) throw new Error('bad response');
  const list: T[] = [];
  for (const o of data.packages) {
    if (!isObj(o) || o.enabled === false) continue;
    const id = str(o.id);
    const price = Number(o.price);
    if (!id || !Number.isFinite(price) || price <= 0) continue;
    const item = parse(o, id, price);
    if (item) list.push(item);
  }
  return { list, pricing };
}

function parsePack(o: Record<string, unknown>, id: string, price: number): Pack | null {
  const points = Number(o.points);
  if (!Number.isInteger(points) || points <= 0) return null;
  return { id, points, price, tag: str(o.tag), desc: str(o.desc), trial: isTrial(id, o.limitOnce), soldOut: o.soldOut === true };
}

function parseModel(o: Record<string, unknown>, id: string, price: number): ModelPack | null {
  const title = plainModelText(str(o.title));
  if (!title) return null;
  const groups = Array.isArray(o.groups) ? o.groups.filter((g): g is string => typeof g === 'string') : [];
  return { id, title, price, tag: plainModelText(str(o.tag)), desc: plainModelText(str(o.desc)), groups };
}

function defaultPackId(list: Pack[]): string {
  const usable = list.filter((p) => !p.soldOut);
  return (usable.find((p) => p.id === DEFAULT_PACK_ID) || usable.find((p) => !p.trial) || usable[0])?.id || '';
}

function money(price: number, currency = 'CNY'): string {
  return currency === 'CNY' ? `¥${price}` : `${price} ${currency}`;
}

/** 配置里“大约可做几次”的说明按服务器当前的解读价格重算，避免两边对不上。 */
function packDesc(p: Pack, rules: PointRules): string {
  if (!/^大约可做 \d+ 次快速解读，或 \d+ 次完整解读$/.test(p.desc)) return p.desc;
  if (rules.quick <= 0 || rules.full <= 0) return '';
  return `大约可做 ${Math.floor(p.points / rules.quick)} 次快速解读，或 ${Math.floor(p.points / rules.full)} 次完整解读`;
}

const costItem = (name: string, n: number) => `${name}${n > 0 ? ' ' : ''}${costText(n)}`;

function surchargeText(r: PointRules): string {
  if (r.ziweiSurcharge === 1 && r.hemingSurcharge === 1) return '紫微、合盘不加价，和其他解读价格一样。';
  const one = (name: string, n: number) => (n === 1 ? `${name}不加价` : `${name}按 ${formatRule(n)} 倍计算`);
  return `${one('紫微', r.ziweiSurcharge)}，${one('合盘', r.hemingSurcharge)}。`;
}

function openShop(url: string): boolean {
  const native = (window as unknown as { ShushuNative?: { openPurchase?: (u: string) => boolean; openExternal?: (u: string) => boolean } }).ShushuNative;
  if (native?.openPurchase) {
    try { if (native.openPurchase(url)) return true; } catch { /* ignore */ }
  }
  if (native?.openExternal) {
    try { if (native.openExternal(url)) return true; } catch { /* ignore */ }
  }
  const nl = (window as unknown as { Neutralino?: { window?: { create?: (u: string, o?: Record<string, unknown>) => unknown } } }).Neutralino;
  if (nl?.window?.create) {
    try {
      void nl.window.create(url, { title: '积分商城 · 墨荆', width: 1040, height: 900, center: true });
      return true;
    } catch { /* ignore */ }
  }
  try {
    const a = document.createElement('a');
    a.href = url;
    a.target = '_blank';
    a.rel = 'noopener noreferrer';
    document.body.appendChild(a);
    a.click();
    a.remove();
    return true;
  } catch {
    try { window.open(url, '_blank', 'noopener,noreferrer'); return true; } catch { return false; }
  }
}

function readDrafts(): Draft[] {
  try {
    const raw = localStorage.getItem(DRAFT_KEY);
    if (!raw) return [];
    const data = JSON.parse(raw);
    if (!Array.isArray(data)) return [];
    return data.filter((x) => isObj(x) && typeof x.id === 'string').slice(0, 20).map((x) => ({
      id: x.id,
      packId: str(x.packId),
      points: Number(x.points) || 0,
      price: Number(x.price) || 0,
      email: str(x.email),
      at: Number(x.at) || 0,
    }));
  } catch { return []; }
}

function writeDrafts(list: Draft[]) {
  try { localStorage.setItem(DRAFT_KEY, JSON.stringify(list.slice(0, 20))); } catch { /* ignore */ }
}

function findDraftPack(list: Pack[], d: Draft): Pack | undefined {
  return list.find((p) => p.id === d.packId && p.points === d.points && p.price === d.price && !p.soldOut);
}

function LoadState({ failed, onRetry }: { failed: boolean; onRetry: () => void }) {
  if (!failed) return <div className="moon-empty" role="status">正在读取价格…</div>;
  return (
    <div className="moon-points-actions" role="alert">
      <p>价格没有读到，请检查网络后再试一次。</p>
      <button type="button" onClick={onRetry}>重试</button>
    </div>
  );
}

export default function PointsPage() {
  const { user, ready, openPanel, refreshUser } = useAuth();
  const [online, setOnline] = useState(true);
  const [packs, setPacks] = useState<Loaded<Pack> | null>(null);
  const [models, setModels] = useState<Loaded<ModelPack> | null>(null);
  const [packsFailed, setPacksFailed] = useState(false);
  const [modelsFailed, setModelsFailed] = useState(false);
  const [selected, setSelected] = useState('');
  const [drafts, setDrafts] = useState<Draft[]>([]);
  const [notice, setNotice] = useState('');
  const [modelNotice, setModelNotice] = useState('');
  const [busy, setBusy] = useState(false);
  const [bloom, setBloom] = useState('');
  const [awaitingPay, setAwaitingPay] = useState(false);
  const lastPoints = useRef<number | null>(null);
  const loadedOnce = useRef(false);
  const selectedRef = useRef('');
  const loading = useRef(false);
  const alive = useRef(true);

  const choose = useCallback((id: string) => {
    selectedRef.current = id;
    setSelected(id);
  }, []);

  const load = useCallback(async () => {
    if (loading.current) return;
    loading.current = true;
    const token = getAccessToken();
    const headers = token ? { 'x-auth-token': token } : undefined;
    await Promise.all([
      fetchFresh('/api/purchase/packages', headers).then((d) => parseLoaded(d, parsePack)).then((next) => {
        if (!alive.current) return;
        const current = selectedRef.current;
        if (!loadedOnce.current) {
          loadedOnce.current = true;
          choose(defaultPackId(next.list));
        } else if (current && !next.list.some((p) => p.id === current && !p.soldOut)) {
          choose('');
          setNotice(UPDATED_TEXT);
        }
        setPacks(next);
        setPacksFailed(false);
      }).catch(() => { if (alive.current) setPacksFailed(true); }),
      fetchFresh('/api/purchase/model-packages').then((d) => parseLoaded(d, parseModel)).then((next) => {
        if (!alive.current) return;
        setModels(next);
        setModelsFailed(false);
      }).catch(() => { if (alive.current) setModelsFailed(true); }),
    ]);
    loading.current = false;
  }, [choose]);

  const retry = () => {
    setPacksFailed(false);
    setModelsFailed(false);
    void load();
  };

  useEffect(() => {
    alive.current = true;
    void load();
    const off = onPageResume(() => { void load(); });
    return () => { alive.current = false; off(); };
  }, [load]);

  // 登录或退出后重新读取，更新体验装是否已买过。
  const userId = user?.id ?? null;
  const prevUserId = useRef(userId);
  useEffect(() => {
    if (prevUserId.current === userId) return;
    prevUserId.current = userId;
    const t = window.setTimeout(() => { void load(); }, loading.current ? 1500 : 0);
    return () => window.clearTimeout(t);
  }, [userId, load]);

  useEffect(() => {
    setOnline(typeof navigator === 'undefined' ? true : navigator.onLine !== false);
    setDrafts(readDrafts());
    const on = () => { setOnline(true); setNotice('网络已恢复，可以继续购买。'); };
    const off = () => { setOnline(false); setNotice('现在没有网络，可以先记下想买的套餐，联网后再付款。'); };
    window.addEventListener('online', on);
    window.addEventListener('offline', off);
    return () => { window.removeEventListener('online', on); window.removeEventListener('offline', off); };
  }, []);

  useEffect(() => {
    if (!online || !user) return;
    void refreshUser().catch(() => undefined);
  }, [online, user, refreshUser]);

  // 支付在外部商城完成，回到页面/重新可见时主动拉一次余额；支付后 2 分钟内短轮询。
  useEffect(() => {
    if (typeof document === 'undefined') return;
    const sync = () => {
      if (document.visibilityState === 'visible' && online && user) void refreshUser().catch(() => undefined);
    };
    document.addEventListener('visibilitychange', sync);
    const timer = window.setInterval(sync, 15000);
    return () => { document.removeEventListener('visibilitychange', sync); window.clearInterval(timer); };
  }, [online, user, refreshUser]);

  useEffect(() => {
    if (!user) { lastPoints.current = null; return; }
    const now = Number(user.points) || 0;
    const prev = lastPoints.current;
    if (awaitingPay && prev !== null && now > prev) {
      setAwaitingPay(false);
      setNotice(`付款成功，已收到 ${formatPoints(now - prev)} 积分。`);
    }
    lastPoints.current = now;
  }, [user, awaitingPay]);

  useEffect(() => {
    if (!awaitingPay) return;
    const stop = window.setTimeout(() => setAwaitingPay(false), 120000);
    return () => window.clearTimeout(stop);
  }, [awaitingPay]);

  const pricing = packs?.pricing || models?.pricing || null;
  const rules = pricing?.pointRules || null;
  const buyNote = pricing?.purchaseNote || '';
  const currency = pricing?.currency || 'CNY';
  const packList = useMemo(() => packs?.list || [], [packs]);
  const pack = useMemo(() => packList.find((p) => p.id === selected && !p.soldOut) || null, [packList, selected]);
  const combos = (models?.list || []).filter((m) => m.groups.length > 1);
  const singles = (models?.list || []).filter((m) => m.groups.length <= 1);

  const saveDraft = useCallback(() => {
    if (!pack) return;
    const draft: Draft = {
      id: `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`,
      packId: pack.id,
      points: pack.points,
      price: pack.price,
      email: user?.email || '',
      at: Date.now(),
    };
    const next = [draft, ...drafts].slice(0, 20);
    setDrafts(next);
    writeDrafts(next);
    setNotice('已经记下了，联网后可以在页面下方找到。');
  }, [drafts, pack, user]);

  const removeDraft = (id: string) => {
    const next = drafts.filter((d) => d.id !== id);
    setDrafts(next);
    writeDrafts(next);
  };

  const resumeDraft = (d: Draft) => {
    const target = findDraftPack(packList, d);
    if (!target) {
      choose('');
      setNotice(UPDATED_TEXT);
      return;
    }
    choose(target.id);
    setNotice(`已选中 ${target.points} 积分，联网后点购买就行。`);
    document.getElementById('moon-packs-title')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };

  const buy = () => {
    if (!pack || !packs) return;
    if (!online) { saveDraft(); return; }
    const url = packs.pricing.shopUrl;
    if (!openShop(url)) {
      setNotice(`商城没有打开，请在浏览器里打开 ${url}`);
      return;
    }
    setAwaitingPay(true);
    setNotice(packs.pricing.purchaseNote || '商城已打开。付款时请填你注册用的邮箱，付完积分会自动到账，回到这里就能看到。');
  };

  const buyModel = () => {
    if (!models || !models.list.length) return;
    if (!online) { setModelNotice('现在没有网络，联网后才能购买。'); return; }
    const url = models.pricing.shopUrl;
    setModelNotice(openShop(url) ? models.pricing.purchaseNote || '商城已打开。付款时请填你注册用的邮箱。' : `商城没有打开，请在浏览器里打开 ${url}`);
  };

  const doCheckIn = async () => {
    if (!online || busy) return;
    if (!user) { openPanel(); return; }
    setBusy(true);
    try {
      const r = await checkIn();
      setNotice(`签到成功，得到 ${formatPoints(r.amount)} 积分，现在共有 ${formatPoints(r.balance)} 积分。`);
      setBloom(new Date().toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' }));
      window.setTimeout(() => setBloom(''), 2200);
      await refreshUser();
    } catch {
      setNotice('签到没有成功。可能今天已经签过，或者网络不太好。');
    } finally {
      setBusy(false);
    }
  };

  const discount = rules ? discountText(rules.discount) : '';

  const modelCard = (m: ModelPack, size: number) => (
    <div key={m.id} className="moon-pack" style={{ cursor: 'default' }}>
      <small>{m.tag || (m.groups.length > 1 ? '组合' : '单个模型')}</small>
      <b style={{ fontSize: size, lineHeight: 1.3 }}>{m.title}</b>
      <em><strong>{money(m.price, currency)}</strong></em>
      {m.desc && <p>{m.desc}</p>}
    </div>
  );

  return (
    <div className="atl-page moon-points">
      <SiteHeader label="积分" />
      {bloom && (
        <div className="moon-bloom" role="status" aria-live="polite">
          <span className="moon-bloom__star" aria-hidden>{Array.from({ length: 8 }).map((_, i) => <i key={i} />)}</span>
          <b>签到成功</b>
          <small>{bloom}</small>
        </div>
      )}
      <main className="moon-shell">
        <header className="moon-plain-head">
          <h1>积分中心</h1>
          <p>查看和购买积分</p>
        </header>

        <section className="moon-points-hero">
          <div className="moon-points-balance">
            <div className="moon-points-balance__k">我的积分</div>
            <b className={user ? '' : 'is-guest'}><RollingNumber value={user ? formatPoints(user.points) : '登录可见'} /></b>
            <p>{user ? '积分可以用来做解读。没有网络时显示的是上次看到的积分，联网后会自动更新。' : '登录后可以查看积分、签到和积分记录。'}</p>
            <div className="moon-points-balance__actions">
              <button type="button" className="atl-btn atl-btn--jade" onClick={() => openPanel()} style={{ minHeight: 36, padding: '0 14px', fontSize: 10.5 }}>
                {user ? '账户和积分记录' : '登录 / 注册'}
              </button>
              <button type="button" className="atl-btn" onClick={doCheckIn} disabled={!online || busy || !ready} style={{ minHeight: 36, padding: '0 14px', fontSize: 10.5, opacity: !online || busy ? .45 : 1 }}>
                {busy ? '签到中…' : online ? '每日签到' : '联网后才能签到'}
              </button>
            </div>
          </div>

          <aside className="moon-points-side">
            <div className="moon-points-balance__k">网络状态</div>
            <h3>{online ? '已联网，可以购买' : '没有网络'}</h3>
            <p>{online ? buyNote || '购买时会打开购买积分的商城，可以用支付宝或微信付款。付完积分会自动到账。' : '没有网络时可以先记下想买的套餐，联网后才能付款。'}</p>
            <span className="moon-points-side__status"><i />{online ? '付款后自动到账' : '现在不能付款'}</span>
            <button type="button" className="atl-btn atl-btn--ink" onClick={() => setNotice(online ? buyNote || '选好套餐后点“去商城购买”，在商城里选同样的套餐并付款。' : '先记下想买的套餐，联网后在页面下方点“继续”。')} style={{ minHeight: 34, marginTop: 14, fontSize: 10 }}>
              怎么购买
            </button>
          </aside>
        </section>

        <section className="moon-section" style={{ marginTop: 22 }} aria-labelledby="moon-packs-title">
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">01 · 购买积分</div>
              <h2 id="moon-packs-title">积分套餐，<em>按需选择</em></h2>
            </div>
            <p>买一次付一次，不会自动续费。</p>
          </div>

          {!packs ? (
            <LoadState failed={packsFailed} onRetry={retry} />
          ) : (
            <>
              {packsFailed && (
                <div className="moon-points-actions" role="status">
                  <p>没能更新价格，下面是刚才读到的价格。</p>
                  <button type="button" className="ghost" onClick={retry}>重试</button>
                </div>
              )}
              {packList.length === 0 ? (
                <div className="moon-empty">现在暂时没有可以购买的积分套餐。</div>
              ) : (
                <>
                  <div className="moon-pack-grid">
                    {packList.map((p) => {
                      const on = pack?.id === p.id;
                      const desc = packDesc(p, packs.pricing.pointRules);
                      return (
                        <button key={p.id} type="button" className={`moon-pack${on ? ' is-on' : ''}`} onClick={() => choose(p.id)} aria-pressed={on} disabled={p.soldOut} style={p.soldOut ? { opacity: .5, cursor: 'not-allowed' } : undefined}>
                          <small>{p.tag || (p.trial ? '体验' : '积分套餐')}</small>
                          <b>{p.points}<span> 积分</span></b>
                          <em><strong>{money(p.price, currency)}</strong></em>
                          {p.trial && <p><span style={{ fontWeight: 700 }}>{LIMIT_ONCE_TEXT}{p.soldOut ? '，你已买过' : ''}</span></p>}
                          {desc && <p>{desc}</p>}
                        </button>
                      );
                    })}
                  </div>

                  <div className="moon-points-actions">
                    <p>
                      {pack ? (
                        <>已选 <b>{pack.points} 积分</b> · {money(pack.price, currency)}。{online ? buyNote || '点购买后会打开商城，付款时请填你注册用的邮箱。' : '现在没有网络，点一下只会先记下来，不会扣钱。'}</>
                      ) : '请先选择一个套餐。'}
                    </p>
                    <button type="button" onClick={buy} disabled={!pack}>{online ? (buyNote ? '下载墨荆后购买' : '去商城购买') : '先记下来'}</button>
                  </div>
                </>
              )}
            </>
          )}
          {notice && <div className="moon-hot__msg" role="status" style={{ marginTop: 10, color: 'var(--m-purple)' }}>{notice}</div>}
        </section>

        <section className="moon-section" style={{ marginTop: 22 }} aria-labelledby="moon-rules-title">
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">02 · 积分说明</div>
              <h2 id="moon-rules-title">积分怎么用，<em>怎么得</em></h2>
            </div>
            <p>下面是现在的价格。</p>
          </div>

          {!rules ? (
            <LoadState failed={packsFailed && modelsFailed} onRetry={retry} />
          ) : (
            <div className="moon-points-actions">
              <p style={{ lineHeight: 2 }}>
                <b>每次花费：</b>{[costItem('排盘', rules.chart), costItem('本地解读', rules.local), costItem('快速解读', rules.quick), costItem('完整解读', rules.full), costItem('音乐搜索', rules.musicSearchCost)].join('，')}。<br />
                {discount && <><b>验证邮箱后享 {discount}：</b>{costItem('快速解读', rules.verifiedQuick)}，{costItem('完整解读', rules.verifiedFull)}。<br /></>}
                <b>紫微和合盘：</b>{surchargeText(rules)}<br />
                <b>免费领取：</b>每天签到得 {formatRule(rules.checkin)} 积分，新注册送 {formatRule(rules.defaultPoints)} 积分，邀请朋友注册双方各得 {formatRule(rules.referralBonus)} 积分。
              </p>
            </div>
          )}
        </section>

        <section className="moon-section" aria-labelledby="moon-model-groups-title" style={{ marginTop: 22 }}>
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">03 · 解读模型</div>
              <h2 id="moon-model-groups-title">开通更多<em>解读模型</em></h2>
            </div>
            <p>{buyNote || '付款时填的邮箱要和注册邮箱一样，付完会自动开通到你的账号。'}</p>
          </div>

          {!models ? (
            <LoadState failed={modelsFailed} onRetry={retry} />
          ) : models.list.length === 0 ? (
            <div className="moon-empty">现在暂时没有可以开通的解读模型。</div>
          ) : (
            <>
              {combos.length > 0 && (
                <div className="moon-pack-grid" style={{ marginBottom: 12 }}>
                  {combos.map((m) => modelCard(m, 16))}
                </div>
              )}
              {singles.length > 0 && (
                <div className="moon-pack-grid">
                  {singles.map((m) => modelCard(m, 15))}
                </div>
              )}

              <div className="moon-points-actions">
                <p>
                  <b>DeepSeek 默认免费</b>，每个人都能直接用，不用购买。想换别的模型来解读，可以另外开通。
                </p>
                <button type="button" onClick={buyModel}>{buyNote ? '下载墨荆' : '去商城开通'}</button>
              </div>
              {modelNotice && <div className="moon-hot__msg" role="status" style={{ marginTop: 10, color: 'var(--m-purple)' }}>{modelNotice}</div>}
            </>
          )}
        </section>

        <section className="moon-section" aria-labelledby="moon-drafts-title">
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">04 · 待买记录</div>
              <h2 id="moon-drafts-title">记下的套餐</h2>
            </div>
            <p>只存在这台设备上，还没有付款。</p>
          </div>

          <div className="moon-drafts">
            {drafts.length === 0 ? (
              <div className="moon-empty">还没有记录。没有网络时点“先记下来”，就会出现在这里。</div>
            ) : drafts.map((d) => {
              const target = packs ? findDraftPack(packList, d) : undefined;
              const outdated = !!packs && !target;
              return (
                <div key={d.id} className="moon-draft">
                  <div>
                    <b>{outdated ? '以前记下的套餐' : `${d.points} 积分 · ${money(d.price, currency)}`}</b>
                    <span>
                      {[d.at ? new Date(d.at).toLocaleString('zh-CN') : '', d.email].filter(Boolean).join(' · ')}
                    </span>
                    <span>{outdated ? '该套餐已更新，不能再按原来的购买，可以删掉这条记录。' : target ? '还没付款' : '读到价格后才能继续'}</span>
                  </div>
                  <div style={{ display: 'flex', gap: 6 }}>
                    {target && <button type="button" onClick={() => resumeDraft(d)}>继续</button>}
                    <button type="button" onClick={() => removeDraft(d.id)}>删除</button>
                  </div>
                </div>
              );
            })}
          </div>
          <p className="moon-disclaimer">
            积分只能在这里使用，按页面上写的价格扣除。付款、到账和退款以实际订单和客服记录为准。记下的套餐不算订单，也不代表已经付款。
          </p>
          <div className="moon-ledger" style={{ marginTop: 10 }}>
            <Link href="/me"><span>返回“我的”</span><span>→</span></Link>
            {pack && packs && online && (
              <a href={packs.pricing.shopUrl} target="_blank" rel="noopener noreferrer"><span>{buyNote ? '下载墨荆' : '直接打开购买积分的商城'}</span><span>→</span></a>
            )}
          </div>
        </section>
      </main>
    </div>
  );
}
