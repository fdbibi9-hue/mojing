'use client';

/**
 * 账户面板：注册 / 登录 / 邮箱验证提示 / 忘记密码 / 积分与签到 / 邀请码。
 * 不接第三方账号，只连自有 /api/auth 代理。
 */
import { useCallback, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import {
  AuthError,
  checkIn,
  clearSession,
  formatPoints,
  me,
  confirmEmailCode,
  forgotPassword,
  ledger,
  login,
  loginWithEmailCode,
  logout,
  referral,
  redeemCode,
  register,
  resendConfirm,
  resetPasswordCode,
  rewards,
  sendLoginCode,
  fetchRegisterCaptcha,
  type AuthUser,
  type PointTransaction,
  type RewardsSummary,
} from '@/lib/client/auth';
import { cacheRewardsSummary, refreshRewardsCache } from '@/lib/client/points';
import { usePointRules } from '@/lib/client/pricing';
import { describeCosts, discountText, formatRule, pointCost } from '@/lib/purchase/shared';
import { clearV4Cache, listV4Cache, onV4CacheChange, removeV4Cache, removeV4CacheByPrefix, v4CacheSize, type V4CachedRecord } from '@/lib/client/v4-cache';
import { clearV4Years, deleteV4Year, listV4Years, onV4StoreChange, v4YearSize, type V4YearInfo } from '@/lib/client/v4-local';

/** 客户端不展示完整登录邮箱，避免管理员账号前缀出现在界面。 */
function maskEmail(value: string): string {
  const [local, domain] = value.split('@');
  if (!local) return value;
  return `${local.slice(0, 1)}***${domain ? `@${domain}` : ''}`;
}

type Mode = 'email' | 'login' | 'register' | 'forgot' | 'verify' | 'reset';
type Props = {
  open: boolean;
  onClose: () => void;
  user: AuthUser | null;
  onUserChange: (u: AuthUser | null) => void;
  /** 登录门禁：全屏强制登录，不能关闭。 */
  locked?: boolean;
};

type AppVersion = {
  versionCode?: number;
  versionName?: string;
  apkUrl?: string;
  winUrl?: string;
  winVersion?: string;
  notes?: string;
};

function openInBrowser(url: string): boolean {
  if (!url) return false;
  const native = (window as unknown as { ShushuNative?: { openExternal?: (u: string) => boolean } }).ShushuNative;
  if (native?.openExternal) {
    try {
      if (native.openExternal(url)) return true;
    } catch { /* fall through */ }
  }
  const nl = (window as unknown as { Neutralino?: { os?: { open?: (u: string) => void | Promise<void> } } }).Neutralino;
  if (nl?.os?.open) {
    try {
      void nl.os.open(url);
      return true;
    } catch { /* fall through */ }
  }
  try {
    const a = document.createElement('a');
    a.href = url;
    a.target = '_blank';
    a.rel = 'noopener noreferrer';
    a.style.display = 'none';
    document.body.appendChild(a);
    a.click();
    a.remove();
    return true;
  } catch {
    try { window.open(url, '_blank', 'noopener,noreferrer'); return true; } catch { return false; }
  }
}

const QQ_GROUP = '586147774';
const ADMIN_QQ = '2629932694';

const LEDGER_LABEL: Record<string, string> = {
  checkin: '每日签到',
  referral_bonus: '邀请好友奖励',
  register_bonus: '新用户注册礼',
  email_verified: '邮箱验证礼',
  chart: '排盘消耗',
  local_reading: '本地解读',
  local: '本地解读',
  ai_quick: 'AI 快速解读',
  ai_full: 'AI 完整解读',
  redeem: '积分充值',
  purchase: '积分充值',
  refund: '退款返还',
  admin_adjustment: '管理员调整',
  heming_chart: '双人合盘 · 排盘',
  ai_heming: '双人合盘 · AI 解读',
  heming_quick: '双人合盘 · 快速解读',
  heming_full: '双人合盘 · 完整解读',
  ziwei_quick: '紫微斗数 · 快速解读',
  ziwei_full: '紫微斗数 · 完整解读',
  bazi_quick: '四柱八字 · 快速解读',
  bazi_full: '四柱八字 · 完整解读',
  vedic_quick: '吠陀占星 · 快速解读',
  vedic_full: '吠陀占星 · 完整解读',
  music: '音乐服务',
  music_search: '音乐搜索',
  checkin_bonus: '每日签到',
  signin: '每日签到',
  invite_bonus: '邀请好友奖励',
  recharge: '积分充值',
  ai_interpret: 'AI 解读',
  ai: 'AI 解读',
};
function ledgerLabel(t: PointTransaction): string {
  const meta = (t.metadata || {}) as Record<string, unknown>;
  const note = typeof meta.note === 'string' ? meta.note.trim() : '';
  if (note && /[\u4e00-\u9fff]/.test(note) && !/[A-Za-z]{2,}/.test(note)) return note;
  const key = String(t.type || '').trim().toLowerCase();
  if (LEDGER_LABEL[key]) return LEDGER_LABEL[key];
  if (key.startsWith('ai_')) return 'AI 解读';
  if (key.startsWith('music')) return '音乐服务';
  if (key.startsWith('heming')) return '双人合盘';
  if (key.startsWith('admin')) return '管理员调整';
  if (key.startsWith('refund')) return '退款返还';
  if (key.startsWith('purchase') || key.startsWith('order')) return '积分充值';
  return t.amount >= 0 ? '获得积分' : '使用积分';
}

function errMessage(e: unknown): string {
  if (e instanceof AuthError) {
    const body = e.body as { message?: unknown; errors?: Record<string, unknown> } | null;
    if (body?.errors && typeof body.errors === 'object') {
      const first = Object.values(body.errors)[0];
      if (typeof first === 'string') {
        const map: Record<string, string> = {
          emailNotConfirmed: '账号未完成激活，请联系管理员或改用密码登录。',
          captchaInvalid: '人机验证答案不正确，请重新作答。',
          captchaExpired: '人机验证已过期，请换一题后作答。',
          captchaRequired: '请先完成人机验证（填写算式答案）。',
          captchaRateLimited: '题目刷新太频繁，请稍等几秒再点「换一题」。',
          registerRateLimited: '注册尝试太频繁，请 10 分钟后再试。',
          emailMismatch: '只能验证当前登录账号本人的邮箱。',
          emailAlreadyExists: '这个邮箱已经注册过了，请直接登录。',
          incorrectEmailOrPassword: '用户名/邮箱或密码不正确。',
          usernameAlreadyExists: '这个用户名已经被占用了。',
          pendingReview: '账号已通过邮箱验证，正在等待管理员审核；激活后即可登录。',
          accountBanned: '账号已被拉黑，请联系管理员。',
          reviewRejected: '注册审核未通过，请联系管理员。',
          invalidEmailCode: '验证码不正确，请检查后重试。',
          emailCodeExpired: '验证码已过期，请重新获取。',
          emailCodeTooManyAttempts: '验证码错误次数过多，请重新获取。',
          codeRateLimited: '发送太频繁，请 60 秒后再试。',
          username: '用户名需为 2-24 位中文、字母、数字、下划线或短横线。',
          invalidInviteCode: '邀请码无效或已停用。',
          alreadyExists: '这个邮箱已经注册过了。',
          email: '邮箱格式不正确。',
          password: '密码至少 8 位。',
          inviteCode: '请填写邀请码。',
          invalidRedemptionCode: '兑换码无效或已停用。',
          redemptionCodeExpired: '兑换码已过期。',
          redemptionCodeAlreadyUsed: '这个兑换码你已经用过了。',
          redemptionCodeExhausted: '这个兑换码已经被用完。',
        };
        return map[first] || first;
      }
    }
    if (body?.message === 'Service Unavailable' || e.status === 503) {
      return '认证服务还没有启动，请稍后再试。';
    }
    return e.message;
  }
  return e instanceof Error ? e.message : String(e);
}

function fmt(ts: string): string {
  try {
    return new Date(ts).toLocaleString('zh-CN', { month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' });
  } catch {
    return '';
  }
}

export default function AuthPanel({ open, onClose, user, onUserChange, locked = false }: Props) {
  const router = useRouter();
  const [mode, setMode] = useState<Mode>('login');
  const [identifier, setIdentifier] = useState('');
  const [loginEmail, setLoginEmail] = useState('');
  const [loginCode, setLoginCode] = useState('');
  const [loginCodeSent, setLoginCodeSent] = useState(false);
  const [loginCodeBusy, setLoginCodeBusy] = useState(false);
  const [loginCooldown, setLoginCooldown] = useState(0);
  const [username, setUsername] = useState('');
  const [email, setEmail] = useState('');
  const [pendingEmail, setPendingEmail] = useState('');
  const [emailCode, setEmailCode] = useState('');
  const [accountCode, setAccountCode] = useState('');
  const [verifyBusy, setVerifyBusy] = useState(false);
  const [sendCodeBusy, setSendCodeBusy] = useState(false);
  const [codeCooldown, setCodeCooldown] = useState(0);
  const [newPassword, setNewPassword] = useState('');
  const [newPassword2, setNewPassword2] = useState('');
  const [password, setPassword] = useState('');
  const [password2, setPassword2] = useState('');
  const [inviteCode, setInviteCode] = useState('');
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const [error, setError] = useState('');
  const [loadError, setLoadError] = useState('');

  const [summary, setSummary] = useState<RewardsSummary | null>(null);
  const [invite, setInvite] = useState<{ code: string; usedCount: number; active: boolean; bonus: number } | null>(null);
  const [tx, setTx] = useState<PointTransaction[]>([]);
  const [dataLoading, setDataLoading] = useState(false);
  const [redeemInput, setRedeemInput] = useState('');
  const [redeeming, setRedeeming] = useState(false);
  const [captcha, setCaptcha] = useState<{ token: string; question: string } | null>(null);
  const [captchaBusy, setCaptchaBusy] = useState(false);
  const [captchaInput, setCaptchaInput] = useState('');
  const [downloads, setDownloads] = useState<V4CachedRecord[]>([]);
  const [years, setYears] = useState<V4YearInfo[]>([]);
  const [cacheBusy, setCacheBusy] = useState(false);
  const [ver, setVer] = useState<AppVersion | null>(null);
  const [currentVer, setCurrentVer] = useState('');
  const [updateHint, setUpdateHint] = useState('');

  useEffect(() => {
    if (!open) return;
    setError('');
    setNotice('');
    setLoadError('');
    if (!user) {
      try {
        const q = new URLSearchParams(window.location.search);
        const inv = q.get('invite') || '';
        if (inv) {
          setInviteCode(inv);
          setMode('register');
        }
      } catch { /* ignore */ }
    }
  }, [open, user]);

  const pointRules = usePointRules(open);
  const accountSummary = user ? summary : null;
  const discountLabel = discountText(accountSummary?.discountRate ?? pointRules?.discount);
  const checkinReward = accountSummary?.checkinPoints ?? pointRules?.checkin;
  const inviteReward = invite?.bonus ?? accountSummary?.referralBonus ?? pointRules?.referralBonus;
  const baseCosts = accountSummary?.basePricing || accountSummary?.pricing || pointRules;
  const costRate = accountSummary?.emailVerified && discountLabel ? Number(accountSummary.discountRate) : 1;
  const costSummary = baseCosts
    ? describeCosts({
      chart: pointCost(Number(baseCosts.chart) || 0, 1, costRate),
      local: pointCost(Number(baseCosts.local) || 0, 1, costRate),
      quick: pointCost(Number(baseCosts.quick) || 0, 1, costRate),
      full: pointCost(Number(baseCosts.full) || 0, 1, costRate),
    })
    : '各项价格请在积分中心查看';

  const loadAccount = useCallback(async () => {
    if (!user) return;
    setDataLoading(true);
    setLoadError('');
    try {
      const [s, r, l] = await Promise.allSettled([rewards(), referral(), ledger(12)]);
      if (s.status === 'fulfilled') {
        setSummary(s.value);
        cacheRewardsSummary(s.value);
      }
      if (r.status === 'fulfilled') setInvite(r.value);
      if (l.status === 'fulfilled') setTx(l.value);

      const failures = [s, r, l].filter((item) => item.status === 'rejected') as PromiseRejectedResult[];
      if (failures.length) {
        const authFailure = failures.find((item) => item.reason instanceof AuthError && item.reason.status === 401);
        if (authFailure) {
          clearSession();
          onUserChange(null);
          setLoadError('登录已过期，请重新登录后再签到。');
          return;
        }
        if (r.status === 'rejected') {
          setLoadError('邀请码加载失败，点右侧“重试”再加载一次。');
        } else if (s.status === 'rejected') {
          setLoadError('积分加载失败，点“刷新积分”重试。');
        } else {
          setLoadError('积分流水加载失败，其他数据已更新。');
        }
      }
    } finally {
      setDataLoading(false);
    }
  }, [user, onUserChange]);

  useEffect(() => {
    if (open && user) void loadAccount();
  }, [open, user, loadAccount]);

  const refreshDownloads = useCallback(async () => {
    const [y, d] = await Promise.all([listV4Years(), listV4Cache()]);
    setYears(y);
    setDownloads(d);
  }, []);

  useEffect(() => {
    if (!open) return;
    void refreshDownloads();
    const offCache = onV4CacheChange(() => { void refreshDownloads(); });
    const offStore = onV4StoreChange(() => { void refreshDownloads(); });
    return () => { offCache(); offStore(); };
  }, [open, refreshDownloads]);

  useEffect(() => {
    if (!open) return;
    let cancelled = false;
    try {
      const native = (window as unknown as { ShushuNative?: { getAppVersion?: () => string } }).ShushuNative;
      if (native?.getAppVersion) {
        const info = JSON.parse(native.getAppVersion()) as { versionName?: string };
        if (info?.versionName) setCurrentVer(info.versionName);
      }
    } catch { /* ignore */ }
    const base = (window as unknown as { __ZW_API_BASE__?: string }).__ZW_API_BASE__ || 'http://203.0.113.10/zw-api';
    fetch(base.replace(/\/$/, '') + '/app-version.json?t=' + Date.now(), { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error('HTTP ' + r.status))))
      .then((d: AppVersion) => { if (!cancelled) setVer(d); })
      .catch(() => { if (!cancelled) setUpdateHint('暂时无法获取版本信息，可能处于离线状态。'); });
    return () => { cancelled = true; };
  }, [open]);

  const deleteDownload = async (k: string) => {
    setCacheBusy(true);
    await removeV4Cache(k);
    await refreshDownloads();
    setCacheBusy(false);
  };

  const deleteYear = async (year: number) => {
    setCacheBusy(true);
    await deleteV4Year(year);
    await removeV4CacheByPrefix(`${year}-`);
    await refreshDownloads();
    setCacheBusy(false);
  };

  const clearDownloads = async () => {
    if (!years.length && !downloads.length) return;
    if (!window.confirm(`清理本地解读记录？将删除 ${downloads.length} 条记录。`)) return;
    setCacheBusy(true);
    await clearV4Years();
    await clearV4Cache();
    await refreshDownloads();
    setCacheBusy(false);
  };

  const refreshCaptcha = useCallback(async () => {
    setCaptchaBusy(true);
    setCaptchaInput('');
    try {
      const c = await fetchRegisterCaptcha();
      setCaptcha({ token: c.token, question: c.question });
    } catch {
      setCaptcha(null);
    } finally {
      setCaptchaBusy(false);
    }
  }, []);

  useEffect(() => {
    if (open && mode === 'register') refreshCaptcha();
  }, [open, mode, refreshCaptcha]);

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && !locked) onClose();
    };
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open, onClose, locked]);

  const submitLogin = async () => {
    if (busy) return;
    setError('');
    setNotice('');
    if (!identifier.trim() || !password) {
      setError('请填写用户名和密码。');
      return;
    }
    setBusy(true);
    try {
      const session = await login(identifier.trim(), password);
      onUserChange(session.user);
      setPassword('');
      setNotice('登录成功。');
    } catch (e) {
      setError(errMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const sendEmailLoginCode = async () => {
    if (loginCodeBusy || loginCooldown > 0) return;
    setError('');
    setNotice('');
    const target = loginEmail.trim();
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(target)) {
      setError('请先填写正确的注册邮箱。');
      return;
    }
    if (/\.local$/i.test(target)) {
      setMode('login');
      setIdentifier(target.split('@')[0] || '');
      setError('这是本地管理账号，不能收邮件验证码；已切到「密码登录」，请用账号密码登录。');
      return;
    }
    setLoginCodeBusy(true);
    try {
      const r = await sendLoginCode(target);
      setLoginCodeSent(true);
      setLoginCooldown(r.message === 'verification_code_sent' ? 60 : 0);
      const minutes = r.expiresMinutes || 15;
      setNotice(
        r.message === 'verification_code_sent'
          ? `验证码已发送到 ${target}，${minutes} 分钟内有效。`
          : `如果 ${target} 已注册，验证码会在 1 分钟内送达；没收到请检查垃圾邮件。`,
      );
    } catch (e) {
      setError(errMessage(e));
    } finally {
      setLoginCodeBusy(false);
    }
  };

  const submitEmailLogin = async () => {
    if (busy) return;
    setError('');
    setNotice('');
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(loginEmail.trim())) {
      setError('请先填写正确的注册邮箱。');
      return;
    }
    if (!/^\d{6}$/.test(loginCode.trim())) {
      setError('请输入邮件里的 6 位验证码。');
      return;
    }
    setBusy(true);
    try {
      const session = await loginWithEmailCode(loginEmail.trim(), loginCode.trim());
      onUserChange(session.user);
      setLoginCode('');
      setNotice('验证成功，已进入积分账户。');
    } catch (e) {
      setError(errMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const submitRegister = async () => {
    if (busy) return;
    setError('');
    setNotice('');
    if (!username.trim() || !email.trim() || !password) {
      setError('用户名、邮箱、密码都要填写。');
      return;
    }
    if (!/^[A-Za-z0-9_\u4e00-\u9fa5-]{2,24}$/.test(username.trim())) {
      setError('用户名需为 2-24 位中文、字母、数字、下划线或短横线。');
      return;
    }
    if (!captcha?.token) {
      setError('人机验证题目尚未加载成功，请点击「换一题」重试。');
      void refreshCaptcha();
      return;
    }
    if (!captchaInput.trim()) {
      setError('请填写人机验证算式的答案。');
      return;
    }
    if (password.length < 8) {
      setError('密码至少 8 位。');
      return;
    }
    if (password !== password2) {
      setError('两次输入的密码不一致。');
      return;
    }
    if (!inviteCode.trim()) {
      setError('请填写邀请码，邀请码为必填项。');
      return;
    }
    setBusy(true);
    try {
      const session = await register({ email: email.trim(), username: username.trim(), password, inviteCode: inviteCode.trim().toUpperCase(), captchaToken: captcha.token, captchaAnswer: captchaInput.trim() });
      let nextUser = session.user;
      // 注册响应里的 user 字段不含积分/邮箱验证时间，登录后补拉一次 /auth/me。
      try {
        nextUser = await me();
      } catch {
        nextUser = { ...session.user, points: pointRules?.defaultPoints ?? (Number(session.user.points) || 0) };
      }
      onUserChange(nextUser);
      setPassword('');
      setPassword2('');
      setNotice(`注册成功，已直接登录。${discountLabel ? `可稍后在「我的账户」验证邮箱，解读积分享 ${discountLabel}。` : ''}`);
      if (locked) onClose();
    } catch (e) {
      setError(errMessage(e));
      void refreshCaptcha();
    } finally {
      setBusy(false);
    }
  };

  const submitForgot = async () => {
    if (busy) return;
    setError('');
    setNotice('');
    if (!email.trim()) {
      setError('请先填写邮箱。');
      return;
    }
    setBusy(true);
    try {
      await forgotPassword(email.trim());
      setPendingEmail(email.trim());
      setEmailCode('');
      setMode('reset');
      setNotice(`如果这个邮箱已注册，验证码已发送到 ${email.trim()}。`);
    } catch (e) {
      setError(errMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const submitVerify = async () => {
    if (busy) return;
    setError('');
    setNotice('');
    if (!/^\d{6}$/.test(emailCode.trim())) {
      setError('请输入邮件里的 6 位验证码。');
      return;
    }
    setBusy(true);
    try {
      await confirmEmailCode(pendingEmail, emailCode.trim());
      setMode('login');
      setIdentifier(username.trim() || pendingEmail);
      setPassword('');
      setPassword2('');
      setNotice('邮箱验证成功；账号进入人工审核，管理员在运维面板激活后即可登录。');
    } catch (e) {
      setError(errMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const submitReset = async () => {
    if (busy) return;
    setError('');
    setNotice('');
    if (!/^\d{6}$/.test(emailCode.trim())) {
      setError('请输入邮件里的 6 位验证码。');
      return;
    }
    if (newPassword.length < 8) {
      setError('新密码至少 8 位。');
      return;
    }
    if (newPassword !== newPassword2) {
      setError('两次输入的新密码不一致。');
      return;
    }
    setBusy(true);
    try {
      await resetPasswordCode(pendingEmail, emailCode.trim(), newPassword);
      setMode('login');
      setIdentifier('');
      setPassword('');
      setNewPassword('');
      setNewPassword2('');
      setEmailCode('');
      setNotice('密码已重置，请用新密码登录。');
    } catch (e) {
      setError(errMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const doCheckIn = async () => {
    if (busy || !user) return;
    setError('');
    setNotice('');
    setBusy(true);
    try {
      const r = await checkIn();
      setNotice(`签到成功，+${formatPoints(r.amount)} 积分，当前 ${formatPoints(r.balance)} 分。`);
      onUserChange({ ...user, points: r.balance });
      await loadAccount();
    } catch (e) {
      if (e instanceof AuthError && e.status === 409) setNotice('今天已经签到过了，明天再来。');
      else if (e instanceof AuthError && e.status === 401) {
        clearSession();
        onUserChange(null);
        setLoadError('登录已过期，请重新登录后再签到。');
      } else setError(errMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const sendAccountCode = async () => {
    if (!user || sendCodeBusy || codeCooldown > 0) return;
    setSendCodeBusy(true);
    setError('');
    setNotice('');
    try {
      await resendConfirm(user.email);
      setNotice(`验证码已发送到 ${maskEmail(user.email)}，15 分钟内有效。`);
      setCodeCooldown(60);
    } catch (e) {
      setError(errMessage(e));
    } finally {
      setSendCodeBusy(false);
    }
  };

  const verifyAccountEmail = async () => {
    if (!user || verifyBusy || sendCodeBusy) return;
    if (!/^\d{6}$/.test(accountCode.trim())) {
      setError('请输入邮件里的 6 位验证码。');
      return;
    }
    setVerifyBusy(true);
    setError('');
    setNotice('');
    try {
      await confirmEmailCode(user.email, accountCode.trim());
      const next = await me().catch(() => ({ ...user, emailVerifiedAt: new Date().toISOString() }));
      onUserChange(next);
      setAccountCode('');
      const refreshed = await refreshRewardsCache().catch(() => null);
      if (refreshed) setSummary(refreshed);
      const label = discountText(refreshed?.discountRate ?? pointRules?.discount);
      setNotice(label ? `邮箱验证成功，之后解读的积分消耗自动打 ${label}。` : '邮箱验证成功。');
    } catch (e) {
      setError(errMessage(e));
    } finally {
      setVerifyBusy(false);
    }
  };

  useEffect(() => {
    if (codeCooldown <= 0 && loginCooldown <= 0) return;
    const timer = window.setInterval(() => {
      setCodeCooldown((v) => Math.max(0, v - 1));
      setLoginCooldown((v) => Math.max(0, v - 1));
    }, 1000);
    return () => window.clearInterval(timer);
  }, [codeCooldown, loginCooldown]);

  const doLogout = async () => {
    setBusy(true);
    try {
      await logout();
    } finally {
      onUserChange(null);
      setBusy(false);
      onClose();
    }
  };

  const copyInvite = async () => {
    if (!invite?.code) return;
    try {
      await navigator.clipboard.writeText(invite.code);
      setNotice('邀请码已复制。');
    } catch {
      setNotice(invite.code);
    }
  };

  const inputStyle: React.CSSProperties = {
    width: '100%',
    padding: '11px 13px',
    borderRadius: 12,
    border: '1px solid var(--border-medium)',
    background: 'var(--bg-0)',
    color: 'var(--tx-1)',
    fontSize: 14,
    outline: 'none',
  };
  const labelStyle: React.CSSProperties = {
    display: 'block',
    fontSize: 11.5,
    letterSpacing: '0.12em',
    color: 'var(--tx-3)',
    marginBottom: 5,
  };
  const primaryBtn: React.CSSProperties = {
    width: '100%',
    padding: '12px 14px',
    borderRadius: 13,
    border: 'none',
    cursor: busy ? 'wait' : 'pointer',
    background: 'var(--ac)',
    color: '#1a1204',
    fontSize: 14,
    fontWeight: 700,
    letterSpacing: '0.08em',
    opacity: busy ? 0.6 : 1,
  };

  if (!open) return null;

  return (
    <>
      <div
        onClick={locked ? undefined : onClose}
        aria-hidden="true"
        style={{
          position: 'fixed', inset: 0, zIndex: 1100,
          background: 'rgba(5,8,18,0.78)', backdropFilter: 'blur(8px)',
          cursor: locked ? 'default' : 'pointer',
        }}
      />
      <div
        role="dialog"
        aria-modal="true"
        aria-label="账户与积分"
        style={{
          position: 'fixed', zIndex: 1101,
          left: '50%', top: '50%', transform: 'translate(-50%, -50%)',
          width: 'min(460px, calc(100vw - 24px))',
          maxHeight: 'min(86vh, 760px)',
          overflowY: 'auto',
          borderRadius: 22,
          border: '1px solid var(--border-medium)',
          background: 'var(--bg-1)',
          boxShadow: '0 24px 80px rgba(0,0,0,0.45)',
          padding: '20px 20px 18px',
        }}
      >
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, marginBottom: 16 }}>
          <div>
            <div style={{ fontSize: 15, letterSpacing: '0.18em', color: 'var(--tx-1)', fontWeight: 700 }}>
              {user ? '我的账户' : mode === 'email' ? '积分账户验证' : locked ? '登录后使用' : mode === 'login' ? '登录' : mode === 'register' ? '注册' : mode === 'verify' ? '验证邮箱' : mode === 'reset' ? '重置密码' : '找回密码'}
            </div>
            <div style={{ fontSize: 10.5, color: 'var(--tx-3)', letterSpacing: '0.08em', marginTop: 4 }}>
              {user ? '墨荆 · 我的账户 · V1.0.20' : mode === 'email' ? '验证邮箱，直接进入 · 无需密码' : locked ? '墨荆 · 自有账户体系' : '密码登录 · 邮箱 + 邀请码 + 人机验证注册 · V1.0.20'}
            </div>
          </div>
          {!locked && (
            <button
              type="button"
              onClick={onClose}
              aria-label="关闭账户面板"
              style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', fontSize: 22, cursor: 'pointer', lineHeight: 1, padding: 4 }}
            >
              ×
            </button>
          )}
        </div>

        <div style={{ marginBottom: 12, fontSize: 11, color: 'var(--tx-3)', lineHeight: 1.7, wordBreak: 'break-all' }}>
          QQ群 <b style={{ color: 'var(--ac)' }}>{QQ_GROUP}</b> · 管理员 QQ <b style={{ color: 'var(--ac)' }}>{ADMIN_QQ}</b>
          <span style={{ color: 'var(--tx-3)' }}>　积分购买 / 到账问题可直接联系</span>
        </div>

        {!user && locked && (
          <div style={{ marginBottom: 16, padding: '16px 15px', borderRadius: 16, border: '1px solid var(--ac-bdr)', background: 'linear-gradient(135deg, var(--ac-bg), transparent)' }}>
            <div style={{ fontSize: 24, letterSpacing: '0.2em', color: 'var(--tx-1)', fontWeight: 800 }}>墨荆</div>
            <div style={{ fontSize: 12, color: 'var(--tx-2)', lineHeight: 1.7, marginTop: 7 }}>
              排盘、AI 解读、人生 K 线、知识库与音乐，登录后使用。
            </div>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 9 }}>
              {['密码登录', '注册即用', '本地排盘', '离线可用'].map((t) => (
                <span key={t} style={{ fontSize: 10, padding: '3px 8px', borderRadius: 999, border: '1px solid var(--border-soft)', color: 'var(--ac)', background: 'var(--bg-0)' }}>{t}</span>
              ))}
            </div>
            <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 8, lineHeight: 1.6 }}>
              登录一次后会记住账户；断网时已登录状态仍可使用，未登录不能进入。
            </div>
          </div>
        )}

        {user ? (
          <div>
            <div style={{ display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between', gap: 12, padding: '12px 13px', borderRadius: 12, background: 'var(--bg-0)', border: '1px solid var(--border-soft)' }}>
              <div style={{ minWidth: 0 }}>
                <div style={{ fontSize: 13.5, color: 'var(--tx-1)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{maskEmail(user.email)}</div>
                <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 4 }}>
                  {user.emailVerifiedAt ? `已验证邮箱${discountLabel ? ` · 积分 ${discountLabel}` : ''}` : `邮箱未验证${discountLabel ? ` · 验证后享积分 ${discountLabel}` : ''}`}
                </div>
              </div>
              <div style={{ textAlign: 'right', flex: 'none' }}>
                <div style={{ fontSize: 23, color: 'var(--ac)', fontWeight: 800, lineHeight: 1 }}>{formatPoints(summary?.balance ?? user.points)}</div>
                <div style={{ fontSize: 9.5, color: 'var(--tx-3)', marginTop: 3 }}>积分</div>
              </div>
            </div>

            <div className="v5-buy-card">
              <div className="v5-buy-card__copy">
                <b>积分中心</b>
                <span>离线浏览 · 联网支付 · 24 小时内到账</span>
              </div>
              <button
                type="button"
                className="v5-buy-card__go"
                onClick={() => { onClose(); router.push('/points'); }}
              >
                进入积分中心 →
              </button>
            </div>

            {user.emailVerifiedAt ? (
              <div style={{ marginTop: 10, padding: '10px 12px', borderRadius: 12, border: '1px solid rgba(52,211,153,0.35)', background: 'rgba(52,211,153,0.08)', fontSize: 11.5, color: 'var(--tx-2)', lineHeight: 1.6 }}>
                ✓ 邮箱已完成验证{discountLabel ? `，解读积分自动享 ${discountLabel}` : ''}。
              </div>
            ) : (
              <div style={{ marginTop: 10, padding: '12px 12px', borderRadius: 12, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)' }}>
                <div style={{ fontSize: 12.5, fontWeight: 700, color: 'var(--tx-1)' }}>邮箱验证码验证</div>
                <div style={{ fontSize: 11, color: 'var(--tx-2)', marginTop: 4, lineHeight: 1.6 }}>
                  点「发送验证码」将 6 位验证码发到你的账号邮箱（{maskEmail(user.email)}），输入后确认即可。{discountLabel ? `验证后积分 ${discountLabel}；` : ''}如有邀请关系，双方邀请奖励同时到账。
                </div>
                <div style={{ display: 'flex', gap: 8, marginTop: 9, flexWrap: 'wrap' }}>
                  <input
                    value={accountCode}
                    onChange={(e) => setAccountCode(e.target.value.replace(/[^0-9]/g, '').slice(0, 6))}
                    placeholder="输入 6 位邮箱验证码"
                    inputMode="numeric"
                    autoComplete="one-time-code"
                    style={{ ...inputStyle, flex: 1, minWidth: 140, letterSpacing: '0.14em' }}
                  />
                  <button
                    type="button"
                    onClick={() => void sendAccountCode()}
                    disabled={sendCodeBusy || codeCooldown > 0}
                    style={{ padding: '0 12px', height: 42, borderRadius: 12, border: '1px solid var(--ac-bdr)', background: 'var(--bg-0)', color: 'var(--ac)', cursor: codeCooldown > 0 ? 'default' : 'pointer', fontSize: 11.5, whiteSpace: 'nowrap', opacity: codeCooldown > 0 ? 0.6 : 1 }}
                  >
                    {sendCodeBusy ? '发送中…' : codeCooldown > 0 ? `${codeCooldown}s 后重发` : '发送验证码'}
                  </button>
                </div>
                <button
                  type="button"
                  onClick={() => void verifyAccountEmail()}
                  disabled={verifyBusy || accountCode.trim().length !== 6}
                  style={{ ...primaryBtn, marginTop: 8, width: '100%', height: 40, padding: '0 14px', fontSize: 12.5, opacity: verifyBusy || accountCode.trim().length !== 6 ? 0.5 : 1 }}
                >
                  {verifyBusy ? '验证中…' : '确认验证邮箱'}
                </button>
              </div>
            )}

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8, marginTop: 10 }}>
              <button type="button" onClick={doCheckIn} disabled={busy || !!summary?.todayCheckedIn} style={{ ...primaryBtn, opacity: busy || summary?.todayCheckedIn ? 0.45 : 1 }}>
                {summary?.todayCheckedIn ? '今日已签到' : checkinReward ? `每日签到 +${formatRule(checkinReward)}` : '每日签到'}
              </button>
              <button
                type="button"
                onClick={loadAccount}
                disabled={dataLoading}
                style={{ padding: '12px 14px', borderRadius: 13, border: '1px solid var(--border-medium)', background: 'transparent', color: 'var(--tx-2)', cursor: 'pointer', fontSize: 13 }}
              >
                {dataLoading ? '刷新中…' : '刷新积分'}
              </button>
            </div>

            {notice && <div style={{ marginTop: 10, fontSize: 12, color: 'var(--ac)', lineHeight: 1.6 }}>{notice}</div>}
            {loadError && <div style={{ marginTop: 10, fontSize: 12, color: '#f87171', lineHeight: 1.6 }}>{loadError}</div>}
            {error && <div style={{ marginTop: 10, fontSize: 12, color: '#f87171', lineHeight: 1.6 }}>{error}</div>}

            <div style={{ marginTop: 16, paddingTop: 14, borderTop: '1px solid var(--border-soft)' }}>
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10 }}>
                <span style={{ fontSize: 11.5, letterSpacing: '0.12em', color: 'var(--tx-3)' }}>我的邀请码</span>
                <span style={{ fontSize: 10, color: 'var(--tx-3)' }}>{invite ? `成功邀请 ${invite.usedCount ?? 0} 人` : dataLoading ? '正在加载' : '暂未加载'}</span>
              </div>
              <div style={{ display: 'flex', gap: 8, marginTop: 7 }}>
                <code style={{ flex: 1, padding: '10px 12px', borderRadius: 11, background: 'var(--bg-0)', border: '1px solid var(--border-soft)', color: invite?.code ? 'var(--ac)' : 'var(--tx-3)', fontSize: invite?.code ? 14 : 12, letterSpacing: invite?.code ? '0.12em' : 0 }}>
                  {invite?.code || (dataLoading ? '加载中…' : '加载失败')}
                </code>
                <button
                  type="button"
                  onClick={() => { if (invite?.code) void copyInvite(); else void loadAccount(); }}
                  disabled={dataLoading && !invite?.code}
                  style={{ padding: '0 14px', borderRadius: 11, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)', cursor: dataLoading && !invite?.code ? 'default' : 'pointer', fontSize: 12, opacity: dataLoading && !invite?.code ? 0.55 : 1 }}
                >
                  {invite?.code ? '复制' : '重试'}
                </button>
              </div>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 6, lineHeight: 1.55 }}>
                好友填你的邀请码注册并完成邮箱验证后，{inviteReward ? `双方各得 ${formatRule(inviteReward)} 积分` : '双方都能得到积分'}。
              </div>
            </div>

            <div style={{ marginTop: 16, paddingTop: 14, borderTop: '1px solid var(--border-soft)' }}>
              <div style={{ fontSize: 11.5, letterSpacing: '0.12em', color: 'var(--tx-3)', marginBottom: 7 }}>兑换码</div>
              <div style={{ display: 'flex', gap: 8 }}>
                <input
                  value={redeemInput}
                  onChange={(e) => setRedeemInput(e.target.value)}
                  placeholder="输入兑换码（支持中文）"
                  style={{ ...inputStyle, flex: 1, letterSpacing: '0.08em' }}
                />
                <button
                  type="button"
                  disabled={redeeming || !redeemInput.trim()}
                  onClick={async () => {
                    if (!user || redeeming) return;
                    setRedeeming(true); setError(''); setNotice('');
                    try {
                      const r = await redeemCode(redeemInput);
                      setNotice(`兑换成功，+${formatPoints(r.amount)} 积分，当前 ${formatPoints(r.balance)} 分。`);
                      setRedeemInput('');
                      onUserChange({ ...user, points: r.balance });
                      await loadAccount();
                    } catch (e) {
                      if (e instanceof AuthError && e.status === 409) setNotice('这个兑换码你已经用过了。');
                      else setError(errMessage(e));
                    } finally { setRedeeming(false); }
                  }}
                  style={{ padding: '0 16px', borderRadius: 12, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)', cursor: redeeming || !redeemInput.trim() ? 'not-allowed' : 'pointer', fontSize: 12, opacity: redeeming || !redeemInput.trim() ? 0.5 : 1 }}
                >
                  {redeeming ? '兑换中…' : '兑换'}
                </button>
              </div>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 5 }}>支持中文或英文兑换码，一码一次，兑换后直接到账。</div>
            </div>

            <div style={{ marginTop: 16, paddingTop: 14, borderTop: '1px solid var(--border-soft)' }}>
              <div style={{ fontSize: 11.5, letterSpacing: '0.12em', color: 'var(--tx-3)', marginBottom: 8 }}>最近积分流水</div>
              {tx.length === 0 ? (
                <div style={{ fontSize: 12, color: 'var(--tx-3)', padding: '8px 0' }}>还没有流水。签到或做一次 AI 解读后会显示在这里。</div>
              ) : (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 5 }}>
                  {tx.map((t) => (
                    <div key={t.id} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 0', borderBottom: '1px solid var(--border-soft)' }}>
                      <span style={{ fontSize: 12, color: 'var(--tx-2)', flex: 1 }}>{ledgerLabel(t)}</span>
                      <span style={{ fontSize: 10.5, color: 'var(--tx-3)' }}>{fmt(t.createdAt)}</span>
                      <span style={{ fontSize: 12.5, fontWeight: 700, color: t.amount >= 0 ? 'var(--ac)' : 'var(--tx-2)', minWidth: 40, textAlign: 'right' }}>
                        {t.amount >= 0 ? '+' : ''}{formatPoints(t.amount)}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </div>

            <div style={{ marginTop: 16, paddingTop: 14, borderTop: '1px solid var(--border-soft)' }}>
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10 }}>
                <div>
                  <div style={{ fontSize: 11.5, letterSpacing: '0.12em', color: 'var(--tx-3)' }}>本地解读记录</div>
                  <div style={{ fontSize: 10, color: 'var(--tx-3)', marginTop: 4 }}>
                    {years.length
                      ? `已存 ${downloads.length} 条解读记录`
                      : downloads.length
                        ? `已存 ${downloads.length} 条解读记录`
                        : '暂无本地记录'}
                  </div>
                </div>
                <button
                  type="button"
                  onClick={clearDownloads}
                  disabled={cacheBusy || (years.length === 0 && downloads.length === 0)}
                  style={{ padding: '6px 10px', borderRadius: 9, border: '1px solid var(--border-soft)', background: 'transparent', color: years.length || downloads.length ? '#c0564b' : 'var(--tx-3)', cursor: years.length || downloads.length ? 'pointer' : 'default', fontSize: 11, opacity: cacheBusy ? 0.6 : 1 }}
                >
                  清理缓存
                </button>
              </div>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.65, marginTop: 8 }}>
                数据参考在服务器按需返回，不占安装包；已查看的解读记录可留在本机，随时删除。
              </div>
              {years.length === 0 && downloads.length > 0 && (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 5, marginTop: 8 }}>
                  {downloads.slice(0, 6).map((d) => (
                    <div key={d.k} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 0', borderBottom: '1px solid var(--border-soft)' }}>
                      <span style={{ minWidth: 0, flex: 1 }}>
                        <span style={{ display: 'block', fontSize: 11.5, color: 'var(--tx-2)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{d.label}</span>
                        <span style={{ display: 'block', fontSize: 9.5, color: 'var(--tx-3)', marginTop: 2 }}>{v4CacheSize(d.bytes)} · {new Date(d.savedAt).toLocaleDateString('zh-CN')}</span>
                      </span>
                      <button type="button" onClick={() => { void deleteDownload(d.k); }} disabled={cacheBusy} aria-label={`删除 ${d.label}`} style={{ border: 'none', background: 'transparent', color: '#c0564b', fontSize: 11, cursor: 'pointer', padding: '4px 6px', whiteSpace: 'nowrap' }}>删除</button>
                    </div>
                  ))}
                </div>
              )}
              {years.length === 0 && downloads.length === 0 && (
                <div style={{ fontSize: 11, color: 'var(--tx-3)', lineHeight: 1.65, marginTop: 8 }}>
                  打开「数据参考」时从服务器取数；本地排盘、本地解读不需要服务器。
                </div>
              )}
              {years.length > 0 && (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 5, marginTop: 8, maxHeight: 196, overflowY: 'auto' }}>
                  {years.map((y) => (
                    <div key={y.year} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 9px', borderRadius: 9, background: 'var(--bg-0)' }}>
                      <span style={{ minWidth: 0, flex: 1 }}>
                        <span style={{ display: 'block', fontSize: 12, color: 'var(--tx-2)' }}>{y.year} 年</span>
                        <span style={{ display: 'block', fontSize: 9.5, color: 'var(--tx-3)', marginTop: 2 }}>{v4YearSize(y.bytes)} · {y.records.toLocaleString()} 条 · {new Date(y.createdAt).toLocaleDateString('zh-CN')}</span>
                      </span>
                      <button type="button" onClick={() => { void deleteYear(y.year); }} disabled={cacheBusy} aria-label={`删除 ${y.year} 年离线数据`} style={{ border: 'none', background: 'transparent', color: '#c0564b', fontSize: 11, cursor: 'pointer', padding: '4px 6px', whiteSpace: 'nowrap' }}>删除</button>
                    </div>
                  ))}
                </div>
              )}
              {years.length > 0 && downloads.length > 0 && (
                <div style={{ fontSize: 10, color: 'var(--tx-3)', marginTop: 6 }}>另存有 {downloads.length} 条解读记录，点「清理缓存」会一并删除。</div>
              )}
            </div>

            <div style={{ marginTop: 16, paddingTop: 14, borderTop: '1px solid var(--border-soft)' }}>
              <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', gap: 10 }}>
                <div style={{ fontSize: 11.5, letterSpacing: '0.12em', color: 'var(--tx-3)' }}>应用更新</div>
                <div style={{ fontSize: 10, color: 'var(--tx-3)' }}>
                  {currentVer ? `当前 v${currentVer}` : '当前版本自动检测'}{ver?.versionName ? `${currentVer ? ' · ' : ''}最新 v${ver.versionName}${currentVer === ver.versionName ? '（已是最新）' : ''}` : ''}
                </div>
              </div>
              <div style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.6, marginTop: 6 }}>
                安卓与 Windows 安装包都在这里；点击后跳转系统默认浏览器下载，不在应用内安装。
              </div>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 7, marginTop: 9 }}>
                {ver?.apkUrl && (
                  <button type="button" onClick={() => { if (!openInBrowser(ver.apkUrl!)) setUpdateHint('浏览器没有打开，请稍后再试。'); }} style={{ padding: '8px 12px', borderRadius: 9, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)', cursor: 'pointer', fontSize: 11.5 }}>
                    安卓 APK
                  </button>
                )}
                {ver?.winUrl && (
                  <button type="button" onClick={() => { if (!openInBrowser(ver.winUrl!)) setUpdateHint('浏览器没有打开，请稍后再试。'); }} style={{ padding: '8px 12px', borderRadius: 9, border: '1px solid var(--border-medium)', background: 'transparent', color: 'var(--tx-2)', cursor: 'pointer', fontSize: 11.5 }}>
                    Windows 版
                  </button>
                )}
              </div>
              {updateHint && <div style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.6, marginTop: 7 }}>{updateHint}</div>}
            </div>

            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: 18, gap: 10 }}>
              <span style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.6 }}>
                {costSummary}{summary?.emailVerified && discountLabel ? ` · 已验证邮箱 ${discountLabel}` : ''}
              </span>
              <button type="button" onClick={doLogout} disabled={busy} style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', cursor: 'pointer', fontSize: 12 }}>
                退出登录
              </button>
            </div>
          </div>
        ) : (
          <div>
            {(mode === 'email' || mode === 'login' || mode === 'register') && (
              <div style={{ display: 'flex', gap: 5, marginBottom: 14 }}>
                {([
                  ['login', '密码登录'],
                  ['register', '注册'],
                ] as const).map(([m, label]) => (
                  <button
                    key={m}
                    type="button"
                    onClick={() => {
                      setMode(m);
                      setError('');
                      setNotice('');
                    }}
                    style={{
                      flex: 1, padding: '8px 4px', borderRadius: 10, cursor: 'pointer',
                      border: `1px solid ${mode === m ? 'var(--ac-bdr)' : 'var(--border-soft)'}`,
                      background: mode === m ? 'var(--ac-bg)' : 'transparent',
                      color: mode === m ? 'var(--ac)' : 'var(--tx-3)',
                      fontSize: 11.5, fontWeight: mode === m ? 700 : 500,
                      whiteSpace: 'nowrap',
                    }}
                  >
                    {label}
                  </button>
                ))}
              </div>
            )}

            {(mode === 'verify' || mode === 'reset') && (
              <button
                type="button"
                onClick={() => { setMode('login'); setError(''); setNotice(''); }}
                style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', cursor: 'pointer', fontSize: 11.5, padding: 0, marginBottom: 12 }}
              >
                ← 返回积分账户
              </button>
            )}

            <div style={{ display: 'flex', flexDirection: 'column', gap: 11 }}>
              {mode === 'email' ? (
                <>
                  <div style={{ padding: '16px 15px', borderRadius: 18, border: '1px solid var(--ac-bdr)', background: 'linear-gradient(145deg, var(--ac-bg), rgba(255,255,255,0.018) 62%, transparent)' }}>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 7 }}>
                      <span style={{ fontSize: 9.5, letterSpacing: '0.1em', padding: '3px 8px', borderRadius: 999, color: 'var(--ac)', border: '1px solid var(--ac-bdr)', background: 'rgba(0,0,0,0.08)' }}>积分账户</span>
                      <span style={{ fontSize: 9.5, color: 'var(--tx-3)' }}>无需密码 · 验证即进入</span>
                    </div>
                    <div style={{ fontSize: 19, fontWeight: 800, color: 'var(--tx-1)', marginTop: 10, letterSpacing: '0.02em' }}>验证邮箱，直接进入</div>
                    <div style={{ fontSize: 11, color: 'var(--tx-2)', marginTop: 6, lineHeight: 1.7 }}>
                      填注册邮箱，收 6 位验证码。验证后查看积分、签到、邀请码和购买记录。
                    </div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 10 }}>
                      {['不用记密码', ...(discountLabel ? [`邮箱验证 ${discountLabel}`] : []), `QQ群 ${QQ_GROUP}`, `管理员 QQ ${ADMIN_QQ}`].map((t) => (
                        <span key={t} style={{ fontSize: 9.5, padding: '3px 8px', borderRadius: 999, border: '1px solid var(--border-soft)', color: 'var(--tx-2)', background: 'rgba(0,0,0,0.06)' }}>{t}</span>
                      ))}
                    </div>
                  </div>

                  <div>
                    <label style={labelStyle}>注册邮箱</label>
                    <input
                      type="email"
                      value={loginEmail}
                      onChange={(e) => { setLoginEmail(e.target.value); setLoginCodeSent(false); setLoginCode(''); }}
                      placeholder="QQ号@qq.com（推荐）"
                      autoComplete="email"
                      style={inputStyle}
                    />
                    <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 5, lineHeight: 1.55 }}>
                      验证码会发到这个邮箱；推荐 QQ 邮箱，没收到请检查垃圾邮件。
                    </div>
                  </div>

                  <button
                    type="button"
                    onClick={sendEmailLoginCode}
                    disabled={loginCodeBusy || loginCooldown > 0 || busy}
                    style={{
                      width: '100%', padding: '11px 14px', borderRadius: 12,
                      border: '1px solid var(--ac-bdr)', background: 'transparent',
                      color: 'var(--ac)', cursor: loginCodeBusy || loginCooldown > 0 || busy ? 'default' : 'pointer',
                      fontSize: 12.5, fontWeight: 700, opacity: loginCodeBusy || loginCooldown > 0 || busy ? 0.55 : 1,
                    }}
                  >
                    {loginCodeBusy ? '发送中…' : loginCooldown > 0 ? `${loginCooldown}s 后可重发` : loginCodeSent ? '重新发送验证码' : '发送邮箱验证码'}
                  </button>

                  {loginCodeSent && (
                    <div style={{ padding: '12px 13px', borderRadius: 14, border: '1px solid var(--border-soft)', background: 'var(--bg-0)' }}>
                      <label style={labelStyle}>6 位验证码</label>
                      <input
                        value={loginCode}
                        onChange={(e) => setLoginCode(e.target.value.replace(/[^0-9]/g, '').slice(0, 6))}
                        placeholder="输入邮件里的验证码"
                        inputMode="numeric"
                        maxLength={6}
                        autoComplete="one-time-code"
                        style={{ ...inputStyle, textAlign: 'center', fontSize: 20, letterSpacing: '0.35em', fontWeight: 700 }}
                      />
                    </div>
                  )}

                  {notice && <div style={{ fontSize: 12, color: 'var(--ac)', lineHeight: 1.6 }}>{notice}</div>}
                  {error && <div style={{ fontSize: 12, color: '#f87171', lineHeight: 1.6 }}>{error}</div>}

                  <button
                    type="button"
                    disabled={busy || !loginCodeSent || loginCode.length !== 6}
                    onClick={submitEmailLogin}
                    style={{ ...primaryBtn, opacity: busy || !loginCodeSent || loginCode.length !== 6 ? 0.5 : 1 }}
                  >
                    {busy ? '验证中…' : '验证并进入积分账户'}
                  </button>

                  <div style={{ height: 1, background: 'var(--border-soft)', margin: '2px 0' }} />

                  <div className="v5-buy-card">
                    <div className="v5-buy-card__copy">
                      <b>积分中心</b>
                      <span>离线可存购买意向 · 联网支付 · 未到账联系管理员</span>
                    </div>
                    <button
                      type="button"
                      className="v5-buy-card__go"
                      onClick={() => { onClose(); router.push('/points'); }}
                    >
                      进入积分中心 →
                    </button>
                  </div>
                </>
              ) : mode === 'verify' || mode === 'reset' ? (
                <>
                  <div style={{ padding: '13px 14px', borderRadius: 14, border: '1px solid var(--ac-bdr)', background: 'linear-gradient(135deg, var(--ac-bg), transparent)' }}>
                    <div style={{ fontSize: 11, color: 'var(--tx-3)', letterSpacing: '0.08em' }}>验证码已发送至</div>
                    <div style={{ fontSize: 14, color: 'var(--ac)', fontWeight: 700, marginTop: 4, wordBreak: 'break-all' }}>{pendingEmail}</div>
                    <div style={{ fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.65, marginTop: 6 }}>
                      请到邮箱查收 6 位验证码；推荐 QQ 邮箱（QQ号@qq.com）。若没看到，请检查垃圾邮件。
                    </div>
                  </div>

                  <div>
                    <label style={labelStyle}>6 位验证码</label>
                    <input
                      value={emailCode}
                      onChange={(e) => setEmailCode(e.target.value.replace(/[^0-9]/g, '').slice(0, 6))}
                      placeholder="输入邮件里的验证码"
                      inputMode="numeric"
                      maxLength={6}
                      autoComplete="one-time-code"
                      style={{ ...inputStyle, textAlign: 'center', fontSize: 20, letterSpacing: '0.35em', fontWeight: 700 }}
                    />
                  </div>

                  {mode === 'reset' && (
                    <>
                      <div>
                        <label style={labelStyle}>新密码</label>
                        <input
                          type="password"
                          value={newPassword}
                          onChange={(e) => setNewPassword(e.target.value)}
                          placeholder="至少 8 位"
                          autoComplete="new-password"
                          style={inputStyle}
                        />
                      </div>
                      <div>
                        <label style={labelStyle}>确认新密码</label>
                        <input
                          type="password"
                          value={newPassword2}
                          onChange={(e) => setNewPassword2(e.target.value)}
                          placeholder="再输入一次"
                          autoComplete="new-password"
                          style={inputStyle}
                        />
                      </div>
                    </>
                  )}

                  {notice && <div style={{ fontSize: 12, color: 'var(--ac)', lineHeight: 1.6 }}>{notice}</div>}
                  {error && <div style={{ fontSize: 12, color: '#f87171', lineHeight: 1.6 }}>{error}</div>}

                  <button type="button" disabled={busy} onClick={mode === 'verify' ? submitVerify : submitReset} style={primaryBtn}>
                    {busy ? '请稍候…' : mode === 'verify' ? '验证并登录' : '重置密码'}
                  </button>

                  {mode === 'verify' && (
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
                      <button
                        type="button"
                        disabled={busy}
                        onClick={async () => {
                          setBusy(true); setError(''); setNotice('');
                          try {
                            await resendConfirm(pendingEmail);
                            setNotice('验证码已重新发送，请查收。');
                          } catch (e) {
                            setError(errMessage(e));
                          } finally { setBusy(false); }
                        }}
                        style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', cursor: 'pointer', fontSize: 11.5, padding: 0 }}
                      >
                        没收到？重新发送验证码
                      </button>
                      <button
                        type="button"
                        onClick={() => { setMode('login'); setError(''); setNotice(''); }}
                        style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', cursor: 'pointer', fontSize: 11.5, padding: 0 }}
                      >
                        返回登录
                      </button>
                    </div>
                  )}
                </>
              ) : (
                <>
                  {mode === 'login' ? (
                    <div>
                      <label style={labelStyle}>用户名 / 邮箱</label>
                      <input
                        value={identifier}
                        onChange={(e) => setIdentifier(e.target.value)}
                        placeholder="请输入用户名"
                        autoComplete="username"
                        style={inputStyle}
                      />
                      <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 5, lineHeight: 1.55 }}>
                        默认用注册时填写的用户名登录；管理员也可直接用邮箱登录。
                      </div>
                    </div>
                  ) : (
                    <div>
                      <label style={labelStyle}>邮箱</label>
                      <input
                        type="email"
                        value={email}
                        onChange={(e) => setEmail(e.target.value)}
                        placeholder="QQ号@qq.com（推荐）"
                        autoComplete="email"
                        style={inputStyle}
                      />
                      <div style={{ marginTop: 6 }}>
                        <div style={{ display: 'flex', alignItems: 'center', flexWrap: 'wrap', gap: 6 }}>
                          <span style={{ fontSize: 10, color: 'var(--tx-3)' }}>推荐邮箱</span>
                          {['QQ 邮箱', '163 邮箱', 'Gmail', 'Outlook'].map((name) => (
                            <span
                              key={name}
                              style={{
                                fontSize: 10, padding: '2px 7px', borderRadius: 999,
                                border: '1px solid var(--border-soft)', background: 'var(--bg-0)',
                                color: 'var(--tx-2)', letterSpacing: '0.02em',
                              }}
                            >
                              {name}
                            </span>
                          ))}
                        </div>
                        <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 5, lineHeight: 1.55 }}>
                          QQ 邮箱最省事：直接填「QQ号@qq.com」；163、Gmail、Outlook 也可以。注册时不发送邮箱验证码，注册后可在「我的」里验证邮箱。
                        </div>
                      </div>
                    </div>
                  )}

                  {mode === 'register' && (
                    <div>
                      <label style={labelStyle}>用户名 <span style={{ color: '#f87171' }}>*</span></label>
                      <input
                        value={username}
                        onChange={(e) => setUsername(e.target.value)}
                        placeholder="2-24 位中文 / 字母 / 数字"
                        autoComplete="username"
                        style={inputStyle}
                      />
                      <div style={{ fontSize: 10, color: 'var(--tx-3)', marginTop: 4, lineHeight: 1.5 }}>
                        登录时使用；支持中文、字母、数字、下划线和短横线。
                      </div>
                    </div>
                  )}

                  {mode !== 'forgot' && (
                    <div>
                      <label style={labelStyle}>密码</label>
                      <input
                        type="password"
                        value={password}
                        onChange={(e) => setPassword(e.target.value)}
                        placeholder={mode === 'register' ? '至少 8 位' : '输入密码'}
                        autoComplete={mode === 'register' ? 'new-password' : 'current-password'}
                        style={inputStyle}
                      />
                    </div>
                  )}

                  {mode === 'register' && (
                    <>
                      <div>
                        <label style={labelStyle}>确认密码</label>
                        <input type="password" value={password2} onChange={(e) => setPassword2(e.target.value)} placeholder="再输入一次" autoComplete="new-password" style={inputStyle} />
                      </div>
                      <div>
                        <label style={labelStyle}>邀请码 <span style={{ color: '#f87171' }}>*</span></label>
                        <input value={inviteCode} onChange={(e) => setInviteCode(e.target.value.toUpperCase())} placeholder="填写好友或官方提供的邀请码" style={inputStyle} />
                        <div style={{ fontSize: 10, color: 'var(--tx-3)', marginTop: 4, lineHeight: 1.5 }}>
                          邀请码为必填项，没有邀请码无法完成注册。
                        </div>
                      </div>
                      <div>
                        <label style={labelStyle}>人机验证 <span style={{ color: '#f87171' }}>*</span></label>
                        <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                          <div style={{
                            minWidth: 108, height: 42, display: 'flex', alignItems: 'center', justifyContent: 'center',
                            borderRadius: 12, border: '1px dashed var(--ac-bdr)', background: 'var(--ac-bg)',
                            color: 'var(--ac)', fontSize: 15, fontWeight: 700, letterSpacing: '0.1em',
                            userSelect: 'none', padding: '0 8px', whiteSpace: 'nowrap',
                          }}>
                            {captchaBusy ? '出题中…' : (captcha?.question || '点右侧换一题')}
                          </div>
                          <input
                            value={captchaInput}
                            onChange={(e) => setCaptchaInput(e.target.value.replace(/[^0-9]/g, '').slice(0, 2))}
                            placeholder="结果"
                            inputMode="numeric"
                            style={{ ...inputStyle, flex: 1, textAlign: 'center', letterSpacing: '0.15em' }}
                          />
                          <button
                            type="button"
                            onClick={() => void refreshCaptcha()}
                            disabled={captchaBusy}
                            aria-label="换一道验证码"
                            style={{ padding: '0 12px', height: 42, borderRadius: 12, border: '1px solid var(--border-medium)', background: 'transparent', color: 'var(--tx-3)', cursor: 'pointer', fontSize: 11.5, whiteSpace: 'nowrap' }}
                          >
                            换一题
                          </button>
                        </div>
                        <div style={{ fontSize: 10, color: 'var(--tx-3)', marginTop: 4, lineHeight: 1.5 }}>
                          请填写算式结果，防止机器批量注册。{discountLabel ? `注册后可在「我的」验证邮箱享 ${discountLabel}。` : ''}
                        </div>
                      </div>
                    </>
                  )}

                  {notice && <div style={{ fontSize: 12, color: 'var(--ac)', lineHeight: 1.6 }}>{notice}</div>}
                  {error && <div style={{ fontSize: 12, color: '#f87171', lineHeight: 1.6 }}>{error}</div>}

                  <button
                    type="button"
                    disabled={busy}
                    onClick={mode === 'login' ? submitLogin : mode === 'register' ? submitRegister : submitForgot}
                    style={primaryBtn}
                  >
                    {busy ? '请稍候…' : mode === 'login' ? '登录' : mode === 'register' ? '注册并进入' : '发送验证码'}
                  </button>

                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                    <button
                      type="button"
                      onClick={() => { setNotice('请联系管理员 QQ 2629932694 重置密码。'); setError(''); }}
                      style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', cursor: 'pointer', fontSize: 11.5, padding: 0 }}
                    >
                      忘记密码？联系管理员
                    </button>
                    {mode === 'register' && (
                      <button
                        type="button"
                        onClick={() => { setMode('login'); setError(''); setNotice(''); }}
                        style={{ background: 'transparent', border: 'none', color: 'var(--tx-3)', cursor: 'pointer', fontSize: 11.5, padding: 0 }}
                      >
                        已有账号？去登录
                      </button>
                    )}
                  </div>
                </>
              )}
            </div>
          </div>
        )}
      </div>
    </>
  );
}
