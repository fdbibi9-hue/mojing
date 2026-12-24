'use client';

/** /me — 我的：账户、积分、设备画质、软件与更新、离线资源包。 */
import Link from 'next/link';
import { useEffect, useState } from 'react';
import { confirmEmailCode, resendConfirm } from '@/lib/client/auth';
import SiteHeader from '@/components/SiteHeader';
import RollingNumber from '@/components/RollingNumber';
import AppInfo from '@/components/AppInfo';
import DevicePerfSetting from '@/components/DevicePerfSetting';
import ResourcePackCard from '@/components/ResourcePackCard';
import GlassSettings from '@/components/liquid-glass/GlassSettings';
import { useAuth } from '@/components/AuthProvider';
import { formatPoints } from '@/lib/client/auth';
import { refreshRewardsCache } from '@/lib/client/points';

export default function MePage() {
  const { user, ready, openPanel, signOutLocal, refreshUser } = useAuth();
  const [updateOpen, setUpdateOpen] = useState(false);
  const [perfOpen, setPerfOpen] = useState(false);
  const [glassOpen, setGlassOpen] = useState(false);
  const name = user?.username || user?.firstName || user?.email?.split('@')[0] || '未登录';

  return (
    <div className="atl-page moon-me">
      <SiteHeader label="我的" />
      <main className="moon-shell">
        <header className="moon-plain-head">
          <h1>我的</h1>
          <p>ACCOUNT · DEVICE · LEDGER</p>
        </header>

        <div className="moon-account-grid">
          <section className="moon-passbook" aria-label="账户概览">
            <div className="moon-passbook__top">
              <span className="moon-passbook__seal" aria-hidden>{user ? name.slice(0, 1) : '◈'}</span>
              <div className="moon-passbook__name">
                <b>{ready ? name : '读取账户…'}</b>
                <span>{user?.email || '登录后可同步积分与解读记录'}</span>
              </div>
              <button type="button" onClick={openPanel} className="atl-btn">
                {user ? '账户面板' : '登录 / 注册'}
              </button>
            </div>

            <div className="moon-passbook__points">
              <b className={user ? '' : 'is-guest'}><RollingNumber value={user ? formatPoints(user.points) : '登录可见'} /></b>
              <span>积分余额 / POINTS</span>
            </div>

            <div className="moon-passbook__actions">
              <button type="button" onClick={openPanel}>每日签到 / 流水</button>
            </div>
            {user ? <MeEmailVerifyBlock onVerified={() => void refreshUser()} /> : null}
          </section>

          <aside className="moon-side-card">
            <span className="moon-side-card__k">LOCAL FIRST / 本地优先</span>
            <h3>盘在手机里算。</h3>
            <p>出生资料不上传服务器；排盘、本地解读与人生 K 线都在设备内完成。只有 AI 解读与资料检索需要联网。</p>
            <Link href="/knowledge" className="moon-side-card__link"><span>进入资料总目</span><span>→</span></Link>
          </aside>
        </div>

        <div className="moon-quick-grid">
          <button type="button" className="moon-quick" onClick={() => setUpdateOpen(true)}>
            <span><b>软件与更新</b><span>启动与手动检查均核对安装包版本，点击后跳转系统浏览器下载</span></span>
            <span className="moon-quick__go" aria-hidden>→</span>
          </button>
          <button type="button" className="moon-quick" onClick={() => setPerfOpen(true)}>
            <span><b>系统画质 · 帧率</b><span>按手机系统、芯片与屏幕自动适配，也可手动覆盖</span></span>
            <span className="moon-quick__go" aria-hidden>→</span>
          </button>
          <button type="button" className="moon-quick" onClick={() => setGlassOpen(true)}>
            <span><b>液态玻璃 · 外观</b><span>墨金玻璃、色散、弹性与统一圆角</span></span>
            <span className="moon-quick__go" aria-hidden>→</span>
          </button>
          <Link href="/knowledge" className="moon-quick">
            <span><b>知识库</b><span>十四主星、古籍原典与术数专题资料</span></span>
            <span className="moon-quick__go" aria-hidden>→</span>
          </Link>
        </div>

        <section className="moon-resource-section" aria-labelledby="moon-resource-title">
          <div className="moon-resource-head">
            <h2 id="moon-resource-title">离线资源与应用内更新</h2>
            <span>PACK · HOT UPDATE</span>
          </div>
          <ResourcePackCard />
        </section>

        <div className="moon-ledger">
          <Link href="/terms"><span>服务条款</span><span>→</span></Link>
          <Link href="/privacy"><span>隐私政策</span><span>→</span></Link>
          {user && (
            <button type="button" onClick={() => { signOutLocal(); openPanel(); }}>
              <span>退出登录</span><span>→</span>
            </button>
          )}
        </div>

        <p className="moon-disclaimer">内容仅供传统文化研究与娱乐参考，不构成医疗、投资、法律或重大决策建议。当前客户端 V1.0.18 · MOON LEDGER 16。</p>
      </main>

      {updateOpen && <AppInfo onClose={() => setUpdateOpen(false)} />}
      {perfOpen && <DevicePerfSetting onClose={() => setPerfOpen(false)} />}
      <GlassSettings open={glassOpen} onClose={() => setGlassOpen(false)} />
    </div>
  );
}

/** 「我的」页内嵌邮箱验证码验证卡片：仅验证当前登录账号本人邮箱。 */
function MeEmailVerifyBlock({ onVerified }: { onVerified: () => void }) {
  const { user } = useAuth();
  const [code, setCode] = useState('');
  const [sending, setSending] = useState(false);
  const [verifying, setVerifying] = useState(false);
  const [cooldown, setCooldown] = useState(0);
  const [msg, setMsg] = useState('');
  const [err, setErr] = useState('');

  useEffect(() => {
    if (cooldown <= 0) return;
    const t = window.setTimeout(() => setCooldown((v) => Math.max(0, v - 1)), 1000);
    return () => window.clearTimeout(t);
  }, [cooldown]);

  if (!user) return null;
  const verified = Boolean(user.emailVerifiedAt);

  const send = async () => {
    if (sending || cooldown > 0) return;
    setSending(true);
    setErr('');
    setMsg('');
    try {
      await resendConfirm(user.email);
      setCooldown(60);
      setMsg('验证码已发送到你的邮箱，请查收（含垃圾箱），输入下方 6 位数字。');
    } catch (e) {
      const body = (e as { body?: { errors?: Record<string, unknown> } })?.body;
      const first = body?.errors ? Object.values(body.errors)[0] : '';
      const map: Record<string, string> = {
        codeRateLimited: '发送太频繁，请 60 秒后再试。',
        emailMismatch: '只能验证当前登录账号本人的邮箱。',
        email: '邮箱地址不正确。',
      };
      setErr(map[String(first)] || '发送失败，请稍后重试。');
    } finally {
      setSending(false);
    }
  };

  const confirm = async () => {
    if (!/^\d{6}$/.test(code.trim())) {
      setErr('请输入 6 位数字邮箱验证码。');
      return;
    }
    setVerifying(true);
    setErr('');
    setMsg('');
    try {
      await confirmEmailCode(user.email, code.trim());
      await refreshRewardsCache().catch(() => null);
      setCode('');
      setMsg('邮箱验证成功！积分 9 折已生效。');
      onVerified();
    } catch (e) {
      const body = (e as { body?: { errors?: Record<string, unknown> } })?.body;
      const first = body?.errors ? Object.values(body.errors)[0] : '';
      const map: Record<string, string> = {
        invalidEmailCode: '验证码不正确，请核对 6 位数字。',
        emailCodeExpired: '验证码已过期，请重新发送。',
        emailCodeTooManyAttempts: '错误次数过多，请重新发送验证码。',
        emailMismatch: '只能验证当前登录账号本人的邮箱。',
        code: '验证码不正确，请重新输入。',
      };
      setErr(map[String(first)] || '验证未通过，请检查后重试。');
    } finally {
      setVerifying(false);
    }
  };

  if (verified) {
    return (
      <div style={{ marginTop: 12, padding: '10px 12px', borderRadius: 12, border: '1px solid rgba(52,211,153,0.35)', background: 'rgba(52,211,153,0.08)', fontSize: 12, color: 'var(--tx-2)', textAlign: 'left' }}>
        ✓ 邮箱已验证 · AI 解读积分享 9 折
      </div>
    );
  }

  return (
    <div style={{ marginTop: 12, padding: '12px 13px', borderRadius: 12, border: '1px solid var(--ac-bdr)', background: 'var(--bg-0)', textAlign: 'left' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
        <b style={{ fontSize: 12.5, color: 'var(--tx-1)' }}>邮箱验证码验证</b>
        <span style={{ fontSize: 11, color: 'var(--ac)' }}>验证后积分 9 折</span>
      </div>
      <p style={{ margin: '5px 0 8px', fontSize: 11, color: 'var(--tx-3)', lineHeight: 1.6 }}>
        向当前账号邮箱发送 6 位验证码，输入后完成验证。如有邀请关系，双方奖励同步结算。
      </p>
      <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
        <input
          value={code}
          onChange={(e) => setCode(e.target.value.replace(/[^0-9]/g, '').slice(0, 6))}
          placeholder="6 位验证码"
          inputMode="numeric"
          autoComplete="one-time-code"
          style={{ flex: 1, minWidth: 110, height: 38, padding: '0 10px', borderRadius: 10, border: '1px solid var(--border-soft)', background: 'transparent', color: 'var(--tx-1)', fontSize: 13, letterSpacing: '0.14em' }}
        />
        <button type="button" onClick={() => void send()} disabled={sending || cooldown > 0} className="atl-btn" style={{ height: 38, padding: '0 11px', fontSize: 11.5, opacity: sending || cooldown > 0 ? 0.55 : 1 }}>
          {sending ? '发送中…' : cooldown > 0 ? `${cooldown}s 后重发` : '发送验证码'}
        </button>
        <button type="button" onClick={() => void confirm()} disabled={verifying || code.trim().length !== 6} className="atl-btn" style={{ height: 38, padding: '0 12px', fontSize: 11.5, opacity: verifying || code.trim().length !== 6 ? 0.5 : 1 }}>
          {verifying ? '验证中…' : '验证'}
        </button>
      </div>
      {msg ? <div style={{ marginTop: 7, fontSize: 11.5, color: 'var(--ac)', lineHeight: 1.55 }}>{msg}</div> : null}
      {err ? <div style={{ marginTop: 7, fontSize: 11.5, color: '#f87171', lineHeight: 1.55 }}>{err}</div> : null}
    </div>
  );
}
