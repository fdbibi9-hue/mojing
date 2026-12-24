'use client';

/**
 * 登录门禁：未登录时只显示账户入口，不挂载主应用内容。
 * 已登录一次后本地保存会话，断网时仍可进入；未登录则离线也不可用。
 */
import type { AuthUser } from '@/lib/client/auth';
import AuthPanel from './AuthPanel';

type Props = {
  ready: boolean;
  user: AuthUser | null;
  onUserChange: (u: AuthUser | null) => void;
};

export default function AuthGate({ ready, user, onUserChange }: Props) {

  if (!ready) {
    return (
      <div
        style={{
          position: 'fixed', inset: 0, zIndex: 1090,
          display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center',
          gap: 14, background: 'radial-gradient(ellipse at 50% 30%, #18234a 0%, #070a16 62%, #04060d 100%)',
          color: 'var(--tx-2)',
        }}
      >
        <div style={{ width: 30, height: 30, borderRadius: '50%', border: '2px solid rgba(212,168,67,.25)', borderTopColor: 'var(--ac)', animation: 'spin 0.9s linear infinite' }} />
        <div style={{ fontSize: 12, letterSpacing: '.16em', color: 'var(--tx-3)' }}>正在确认登录状态…</div>
      </div>
    );
  }

  if (user) return null;

  return (
    <>
      <div
        aria-hidden="true"
        style={{
          position: 'fixed', inset: 0, zIndex: 1089,
          background:
            'radial-gradient(ellipse at 20% 20%, rgba(212,168,67,.12), transparent 45%), radial-gradient(ellipse at 80% 80%, rgba(90,120,220,.16), transparent 50%), #070a16',
        }}
      />
      <AuthPanel open locked user={null} onClose={() => {}} onUserChange={onUserChange} />
    </>
  );
}
