'use client';

/**
 * /points — 积分中心（离线优先）。
 *
 * 离线可做的事：查看积分包、余额缓存、保存购买意向、查看本地草稿。
 * 离线不能做的事：真实支付、到账、签到。页面明确标注边界，不把“离线”说成“离线支付”。
 * 联网后：打开直连发卡商城完成支付，回到本页刷新余额。
 */
import Link from 'next/link';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import SiteHeader from '@/components/SiteHeader';
import RollingNumber from '@/components/RollingNumber';
import { useAuth } from '@/components/AuthProvider';
import { checkIn, formatPoints } from '@/lib/client/auth';

type Pack = { id: string; points: number; price: number; list: number; tag: string; desc: string };
type Draft = { id: string; packId: string; points: number; price: number; email: string; at: number };

const PACKS: Pack[] = [
  { id: 'p30', points: 30, price: 24, list: 30, tag: '轻量', desc: '一次快速解读' },
  { id: 'p100', points: 100, price: 70, list: 100, tag: '常用', desc: '一组完整解读' },
  { id: 'p200', points: 200, price: 120, list: 200, tag: '进阶', desc: '合盘与专题一起用' },
  { id: 'p500', points: 500, price: 250, list: 500, tag: '长期', desc: '整月深度使用' },
];

const SHOP_URL = 'https://faka.shushu.cyou/';

type ModelGroupPack = { title: string; price: string; detail: string; tag: string; highlight?: boolean };

const MODEL_SINGLE_PACKS: ModelGroupPack[] = [
  { tag: '千问 · QWEN', title: '千问 模型群组', price: '¥8', detail: 'Qwen 4 Max、Qwen 3.8 27B' },
  { tag: '混元 · HUNYUAN', title: '混元 模型群组', price: '¥5', detail: 'Hy4 Flash（文字 + 手相面相识别）' },
  { tag: 'KIMI', title: 'Kimi 模型群组', price: '¥10', detail: 'Kimi K3.1 Pro、Kimi K3' },
  { tag: 'MIMO', title: 'Mimo 模型群组', price: '¥5', detail: 'Mimo V2.6 Flash（文字 + 手相面相识别）' },
  { tag: 'MINIMAX', title: 'MiniMax 模型群组', price: '¥8', detail: 'MiniMax M4' },
  { tag: 'GLM', title: 'GLM 模型群组', price: '¥6', detail: 'GLM 5.4、GLM 5.3（含 GLM 4.6V 视觉）' },
  { tag: 'CHATGPT', title: 'ChatGPT 模型群组', price: '¥20', detail: 'GPT 6.3 Astra、GPT 6.1 Sol、GPT 6.2 Sol' },
  { tag: 'GEMINI', title: 'Gemini 模型群组', price: '¥20', detail: 'Gemini 4 neon、3.8 / 3.6 / 3.5 Flash' },
  { tag: 'CLAUDE', title: 'Claude 模型群组', price: '¥40', detail: 'Claude Opus 4.5、Sonnet 4.5、Haiku 5.5' },
];

const MODEL_COMBO_PACKS: ModelGroupPack[] = [
  { tag: 'ALL ACCESS · 全模型', title: '全模型畅享权限', price: '¥88', detail: '解锁全部模型群组（含全部 9 个付费群组与默认 DeepSeek，单买合计 ¥122）', highlight: true },
  { tag: '国模四组', title: '国模四组套餐', price: '¥25', detail: '千问 + Kimi + MiniMax + GLM（单买合计 ¥32）', highlight: true },
  { tag: '五大模型家族', title: '五大模型家族套餐', price: '¥68', detail: 'ChatGPT + Gemini + Claude + Kimi + 千问（单买合计 ¥98）', highlight: true },
  { tag: 'GLM + 千问', title: 'GLM + 千问 组合', price: '¥12', detail: 'GLM 与 千问 两个群组（单买合计 ¥14）' },
  { tag: 'GEMINI + CHATGPT', title: 'Gemini + ChatGPT 组合', price: '¥30', detail: 'Gemini 与 ChatGPT 两个群组（单买合计 ¥40）' },
];
const DRAFT_KEY = 'zw-points-drafts-v1';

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
    return Array.isArray(data) ? data.filter((x) => x && typeof x.id === 'string').slice(0, 20) : [];
  } catch { return []; }
}

function writeDrafts(list: Draft[]) {
  try { localStorage.setItem(DRAFT_KEY, JSON.stringify(list.slice(0, 20))); } catch { /* ignore */ }
}

export default function PointsPage() {
  const { user, ready, openPanel, refreshUser } = useAuth();
  const [online, setOnline] = useState(true);
  const [selected, setSelected] = useState('p100');
  const [drafts, setDrafts] = useState<Draft[]>([]);
  const [notice, setNotice] = useState('');
  const [busy, setBusy] = useState(false);
  const [bloom, setBloom] = useState('');
  const [awaitingPay, setAwaitingPay] = useState(false);
  const lastPoints = useRef<number | null>(null);

  useEffect(() => {
    setOnline(typeof navigator === 'undefined' ? true : navigator.onLine !== false);
    setDrafts(readDrafts());
    const on = () => { setOnline(true); setNotice('网络已恢复，可以继续支付或刷新积分。'); };
    const off = () => { setOnline(false); setNotice('当前离线：可以保存购买意向，支付需联网。'); };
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
      setNotice(`支付已到账，+${formatPoints(now - prev)} 积分。系统自动发放，无需人工审核。`);
    }
    lastPoints.current = now;
  }, [user, awaitingPay]);

  useEffect(() => {
    if (!awaitingPay) return;
    const stop = window.setTimeout(() => setAwaitingPay(false), 120000);
    return () => window.clearTimeout(stop);
  }, [awaitingPay]);

  const pack = useMemo(() => PACKS.find((p) => p.id === selected) || PACKS[1], [selected]);

  const saveDraft = useCallback(() => {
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
    setNotice('购买意向已保存在本机。联网后打开积分商城，按所选积分包完成支付。');
  }, [drafts, pack, user]);

  const removeDraft = (id: string) => {
    const next = drafts.filter((d) => d.id !== id);
    setDrafts(next);
    writeDrafts(next);
  };

  const buy = () => {
    if (!online) { saveDraft(); return; }
    if (!openShop(SHOP_URL)) {
      setNotice(`商城没有打开，请手动访问 ${SHOP_URL}`);
      return;
    }
    setAwaitingPay(true);
    setNotice('已打开积分商城。支付时填写注册邮箱；支付成功后积分自动到账，无需人工审核。回到本页会自动刷新余额。');
  };

  const doCheckIn = async () => {
    if (!online || busy) return;
    if (!user) { openPanel(); return; }
    setBusy(true);
    try {
      const r = await checkIn();
      setNotice(`签到成功，+${formatPoints(r.amount)} 积分，当前 ${formatPoints(r.balance)} 分。`);
      setBloom(new Date().toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' }));
      window.setTimeout(() => setBloom(''), 2200);
      await refreshUser();
    } catch {
      setNotice('签到失败：请确认已登录且网络正常。');
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="atl-page moon-points">
      <SiteHeader label="积分" />
      {bloom && (
        <div className="moon-bloom" role="status" aria-live="polite">
          <span className="moon-bloom__star" aria-hidden>{Array.from({ length: 8 }).map((_, i) => <i key={i} />)}</span>
          <b>签到完成</b>
          <small>CHECKED IN · {bloom}</small>
        </div>
      )}
      <main className="moon-shell">
        <header className="moon-plain-head">
          <h1>积分中心</h1>
          <p>POINTS · OFFLINE FIRST</p>
        </header>

        <section className="moon-points-hero">
          <div className="moon-points-balance">
            <div className="moon-points-balance__k">BALANCE / 当前积分</div>
            <b className={user ? '' : 'is-guest'}><RollingNumber value={user ? formatPoints(user.points) : '登录可见'} /></b>
            <p>{user ? '积分用于排盘、快速解读与完整解读。离线时显示本地缓存余额，联网后自动刷新。' : '登录后可查看余额、签到与积分流水。'}</p>
            <div className="moon-points-balance__actions">
              <button type="button" className="atl-btn atl-btn--jade" onClick={() => { if (user) openPanel(); else openPanel(); }} style={{ minHeight: 36, padding: '0 14px', fontSize: 10.5 }}>
                {user ? '账户与流水' : '登录 / 注册'}
              </button>
              <button type="button" className="atl-btn" onClick={doCheckIn} disabled={!online || busy || !ready} style={{ minHeight: 36, padding: '0 14px', fontSize: 10.5, opacity: !online || busy ? .45 : 1 }}>
                {busy ? '签到中…' : online ? '每日签到' : '离线不可签到'}
              </button>
            </div>
          </div>

          <aside className="moon-points-side">
            <div className="moon-points-balance__k">NETWORK / 当前状态</div>
            <h3>{online ? '在线 · 可支付' : '离线 · 可保存意向'}</h3>
            <p>{online ? '支付会跳转发卡商城，支持支付宝 / 微信。支付成功后系统自动发放积分，无需等待人工审核。' : '离线可以浏览积分包、保存购买意向；真实支付必须联网，离线不能到账。'}</p>
            <span className="moon-points-side__status"><i />{online ? '支付成功 · 自动到账' : '本地草稿已启用'}</span>
            <button type="button" className="atl-btn atl-btn--ink" onClick={() => setNotice(online ? '已在线，选择积分包后点击购买。' : '已离线，点击购买会保存意向。')} style={{ minHeight: 34, marginTop: 14, fontSize: 10 }}>
              查看使用边界
            </button>
          </aside>
        </section>

        <section className="moon-section" style={{ marginTop: 22 }} aria-labelledby="moon-packs-title">
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">01 / PACKS</div>
              <h2 id="moon-packs-title">积分包，<em>按需取用</em></h2>
            </div>
            <p>价格与商城同步；折扣包数量有限，以商城库存为准。</p>
          </div>

          <div className="moon-pack-grid">
            {PACKS.map((p) => (
              <button key={p.id} type="button" className={`moon-pack${selected === p.id ? ' is-on' : ''}`} onClick={() => setSelected(p.id)} aria-pressed={selected === p.id}>
                <small>{p.tag} / {p.id.toUpperCase()}</small>
                <b>{p.points}<span> 积分</span></b>
                <em><strong>¥{p.price}</strong> <span style={{ textDecoration: 'line-through', color: 'var(--m-ink-3)' }}>¥{p.list}</span></em>
                <p>{p.desc}</p>
              </button>
            ))}
          </div>

          <div className="moon-points-actions">
            <p>
              已选 <b>{pack.points} 积分</b> · ¥{pack.price}。{online ? '点击购买后跳转商城，支付时填写注册邮箱；支付成功自动到账。' : '当前离线：点击后仅保存购买意向，不发起支付。'}
            </p>
            <button type="button" onClick={buy}>{online ? '打开商城支付' : '保存购买意向'}</button>
            {!online && <button type="button" className="ghost" onClick={() => setNotice('已保存。联网后回到积分中心，打开商城继续支付。')}>说明</button>}
          </div>
          {notice && <div className="moon-hot__msg" style={{ marginTop: 10, color: 'var(--m-purple)' }}>{notice}</div>}
        </section>

        <section className="moon-section" aria-labelledby="moon-model-groups-title" style={{ marginTop: 22 }}>
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">02 / MODEL GROUPS</div>
              <h2 id="moon-model-groups-title">模型群组，<em>按需解锁</em></h2>
            </div>
            <p>购买后自动按下单邮箱发放到已注册账号（下单邮箱须与注册邮箱一致）。</p>
          </div>

          <div className="moon-pack-grid" style={{ marginBottom: 12 }}>
            {MODEL_COMBO_PACKS.map((p) => (
              <div key={p.title} className={`moon-pack${p.highlight ? ' is-on' : ''}`} style={{ cursor: 'default' }}>
                <small>{p.tag}</small>
                <b style={{ fontSize: 16 }}>{p.title}</b>
                <em><strong>{p.price}</strong></em>
                <p>{p.detail}</p>
              </div>
            ))}
          </div>

          <div className="moon-pack-grid">
            {MODEL_SINGLE_PACKS.map((p) => (
              <div key={p.title} className="moon-pack" style={{ cursor: 'default' }}>
                <small>{p.tag}</small>
                <b style={{ fontSize: 15 }}>{p.title}</b>
                <em><strong>{p.price}</strong></em>
                <p>{p.detail}</p>
              </div>
            ))}
          </div>

          <div className="moon-points-actions">
            <p>
              <b>默认已免费开通 DeepSeek</b>：当前所有用户默认只开通 DeepSeek 模型群组（含 DeepSeek 文字与手相面相模型），无需购买 DeepSeek 单品。需要更多模型群组时，在下方打开商城购买对应套餐，或在「我的」选择对应模型。
            </p>
            <button type="button" onClick={() => { if (!openShop(SHOP_URL)) setNotice(`商城没有打开，请手动访问 ${SHOP_URL}`); }}>
              打开模型权限商城
            </button>
          </div>
        </section>

        <section className="moon-section" aria-labelledby="moon-drafts-title">
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">03 / LOCAL DRAFTS</div>
              <h2 id="moon-drafts-title">本机购买意向</h2>
            </div>
            <p>只保存在当前设备，不上传服务器。支付仍以商城订单为准。</p>
          </div>

          <div className="moon-drafts">
            {drafts.length === 0 ? (
              <div className="moon-empty">暂无本机草稿。离线时点击“保存购买意向”会出现在这里。</div>
            ) : drafts.map((d) => (
              <div key={d.id} className="moon-draft">
                <div>
                  <b>{d.points} 积分 · ¥{d.price}</b>
                  <span>{new Date(d.at).toLocaleString('zh-CN')} · {d.email || '未登录邮箱'} · 待联网支付</span>
                </div>
                <div style={{ display: 'flex', gap: 6 }}>
                  <button type="button" onClick={() => { setSelected(d.packId); setNotice('已选中该草稿的积分包，联网后点击购买。'); }}>继续</button>
                  <button type="button" onClick={() => removeDraft(d.id)}>删除</button>
                </div>
              </div>
            ))}
          </div>
          <p className="moon-disclaimer">
            积分为虚拟服务额度，购买后按页面公示价格与规则使用；支付、到账与退款以发卡商城订单及客服记录为准。离线草稿不构成订单，也不代表已支付。
          </p>
          <div className="moon-ledger" style={{ marginTop: 10 }}>
            <Link href="/me"><span>返回我的</span><span>→</span></Link>
              <a href={SHOP_URL} target="_blank" rel="noopener noreferrer"><span>直接打开积分商城</span><span>→</span></a>
          </div>
        </section>
      </main>
    </div>
  );
}
