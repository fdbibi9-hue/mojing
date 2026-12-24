'use client';

import { useEffect, useState } from 'react';
import Link from 'next/link';
import { confirmEmail, AuthError } from '@/lib/client/auth';

export default function ConfirmEmailPage() {
  const [state, setState] = useState<'checking' | 'ok' | 'fail'>('checking');
  const [msg, setMsg] = useState('正在验证邮箱…');

  useEffect(() => {
    const hash = new URLSearchParams(window.location.search).get('hash') || '';
    if (!hash) {
      setState('fail');
      setMsg('链接缺少验证参数。请重新打开邮件里的完整链接。');
      return;
    }
    let alive = true;
    confirmEmail(hash)
      .then(() => {
        if (!alive) return;
        setState('ok');
        setMsg('邮箱验证成功。现在可以回 App 登录了。');
      })
      .catch((e) => {
        if (!alive) return;
        setState('fail');
        setMsg(e instanceof AuthError && e.status === 404 ? '这个验证链接已失效，请重新发送验证邮件。' : (e instanceof Error ? e.message : '验证失败，请稍后再试。'));
      });
    return () => { alive = false; };
  }, []);

  return (
    <main style={{ minHeight: '100vh', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 24 }}>
      <div className="ds-card" style={{ width: 'min(440px, 100%)', padding: '30px 26px', textAlign: 'center', borderRadius: 22 }}>
        <div style={{ fontSize: 30, marginBottom: 10 }}>{state === 'ok' ? '✓' : state === 'fail' ? '×' : '…'}</div>
        <h1 style={{ fontSize: 18, letterSpacing: '0.12em', marginBottom: 10 }}>邮箱验证</h1>
        <p style={{ fontSize: 13, lineHeight: 1.8, color: 'var(--tx-2)' }}>{msg}</p>
        <Link href="/" style={{ display: 'inline-block', marginTop: 20, color: 'var(--ac)', fontSize: 13 }}>返回墨荆</Link>
      </div>
    </main>
  );
}
