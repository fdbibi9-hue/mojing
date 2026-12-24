'use client';

import { useEffect, useState } from 'react';
import Link from 'next/link';
import { resetPassword, AuthError } from '@/lib/client/auth';

export default function ResetPasswordPage() {
  const [hash, setHash] = useState('');
  const [password, setPassword] = useState('');
  const [password2, setPassword2] = useState('');
  const [state, setState] = useState<'idle' | 'busy' | 'ok' | 'fail'>('idle');
  const [msg, setMsg] = useState('');

  useEffect(() => {
    const h = new URLSearchParams(window.location.search).get('hash') || '';
    setHash(h);
    if (!h) {
      setState('fail');
      setMsg('链接缺少重置参数，请重新打开邮件里的完整链接。');
    }
  }, []);

  const submit = async () => {
    if (!hash) return;
    setMsg('');
    if (password.length < 8) { setState('fail'); setMsg('密码至少 8 位。'); return; }
    if (password !== password2) { setState('fail'); setMsg('两次输入的密码不一致。'); return; }
    setState('busy');
    try {
      await resetPassword(hash, password);
      setState('ok');
      setMsg('密码已重置。回 App 用新密码登录吧。');
    } catch (e) {
      setState('fail');
      setMsg(e instanceof AuthError && e.status === 404 ? '重置链接已失效，请重新发送邮件。' : (e instanceof Error ? e.message : '重置失败，请稍后再试。'));
    }
  };

  const input: React.CSSProperties = {
    width: '100%', padding: '11px 13px', borderRadius: 12,
    border: '1px solid var(--border-medium)', background: 'var(--bg-0)',
    color: 'var(--tx-1)', fontSize: 14, outline: 'none', marginTop: 6,
  };

  return (
    <main style={{ minHeight: '100vh', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 24 }}>
      <div className="ds-card" style={{ width: 'min(440px, 100%)', padding: '30px 26px', borderRadius: 22 }}>
        <h1 style={{ fontSize: 18, letterSpacing: '0.12em', marginBottom: 8, textAlign: 'center' }}>重置密码</h1>
        <p style={{ fontSize: 12, color: 'var(--tx-3)', textAlign: 'center', marginBottom: 18 }}>设置新密码后，旧会话会全部退出。</p>

        {state === 'ok' ? (
          <>
            <p style={{ fontSize: 13, lineHeight: 1.8, color: 'var(--ac)' }}>{msg}</p>
            <Link href="/" style={{ display: 'inline-block', marginTop: 16, color: 'var(--ac)', fontSize: 13 }}>返回墨荆</Link>
          </>
        ) : (
          <>
            <label style={{ fontSize: 11.5, color: 'var(--tx-3)', letterSpacing: '0.1em' }}>新密码</label>
            <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} placeholder="至少 8 位" style={input} />
            <label style={{ fontSize: 11.5, color: 'var(--tx-3)', letterSpacing: '0.1em', display: 'block', marginTop: 12 }}>确认新密码</label>
            <input type="password" value={password2} onChange={(e) => setPassword2(e.target.value)} placeholder="再输入一次" style={input} />
            {msg && <p style={{ fontSize: 12, color: state === 'fail' ? '#f87171' : 'var(--ac)', marginTop: 10, lineHeight: 1.6 }}>{msg}</p>}
            <button
              type="button"
              onClick={submit}
              disabled={state === 'busy' || !hash}
              style={{
                width: '100%', marginTop: 18, padding: '12px 14px', borderRadius: 13, border: 'none',
                cursor: state === 'busy' ? 'wait' : 'pointer',
                background: 'linear-gradient(135deg, rgba(180,130,40,0.95), rgba(240,200,80,0.95))',
                color: '#201400', fontSize: 14, fontWeight: 700, opacity: state === 'busy' || !hash ? 0.6 : 1,
              }}
            >
              {state === 'busy' ? '提交中…' : '设置新密码'}
            </button>
          </>
        )}
      </div>
    </main>
  );
}
