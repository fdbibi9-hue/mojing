'use client';

/** 顶栏账户入口：未登录显示「登录」，已登录显示积分。 */
import { useAuth } from './AuthProvider';
import { formatPoints } from '@/lib/client/auth';

export default function AccountButton({ compact = false }: { compact?: boolean }) {
  const { user, openPanel } = useAuth();
  return (
    <button
      type="button"
      onClick={openPanel}
      title={user ? '账户与积分' : '积分 / 邮箱验证'}
      aria-label={user ? '账户与积分' : '积分或邮箱验证'}
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: 5,
        padding: compact ? '5px 8px' : '6px 10px',
        borderRadius: 999,
        border: '1px solid var(--border-soft)',
        background: user ? 'var(--ac-bg)' : 'var(--bg-1)',
        color: user ? 'var(--ac)' : 'var(--tx-2)',
        cursor: 'pointer',
        fontSize: compact ? 10.5 : 11.5,
        fontWeight: 600,
        letterSpacing: '0.04em',
        whiteSpace: 'nowrap',
        flexShrink: 0,
      }}
    >
      <span aria-hidden style={{ fontSize: 11 }}>◈</span>
      {user ? `${formatPoints(user.points)} 分` : '积分'}
    </button>
  );
}
