'use client';

/**
 * 全站账户状态：缓存用户 + access/refresh token，登录/退出后通知界面。
 * 认证服务走同源 /api/auth，不接任何第三方账号体系。
 *
 * 离线策略：登录过一次后本地有 token + 用户缓存，断网仍可进入；
 * 只有没有本地会话、或服务端明确返回 401/403 时才退回登录门禁。
 */
import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import { usePathname } from 'next/navigation';
import AuthPanel from './AuthPanel';
import PointsToast from './PointsToast';
import {
  AuthError,
  getAccessToken,
  getCachedUser,
  getRefreshToken,
  me,
  clearSession,
  type AuthUser,
} from '@/lib/client/auth';
import { flushPendingCharges, refreshRewardsCache } from '@/lib/client/points';

type AuthContextValue = {
  user: AuthUser | null;
  ready: boolean;
  openPanel: () => void;
  closePanel: () => void;
  setUser: (u: AuthUser | null) => void;
  refreshUser: () => Promise<void>;
  signOutLocal: () => void;
};

const AuthContext = createContext<AuthContextValue | null>(null);

export function useAuth(): AuthContextValue {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth must be used inside AuthProvider');
  return ctx;
}

export default function AuthProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<AuthUser | null>(null);
  const [ready, setReady] = useState(false);
  const [open, setOpen] = useState(false);
  const pathname = usePathname();
  const authPage = !!pathname && pathname.startsWith('/auth/');

  const refreshUser = useCallback(async () => {
    if (!getAccessToken() && !getRefreshToken()) {
      setUser(null);
      return;
    }
    const cached = getCachedUser();
    // 离线时不能请求 /auth/me，但本地登录会话仍然有效。
    if (typeof navigator !== 'undefined' && navigator.onLine === false) {
      setUser(cached);
      return;
    }
    try {
      const u = await me();
      setUser(u);
    } catch (e) {
      // 只有服务端明确拒绝才清会话；网络不可达时保留离线登录。
      if (e instanceof AuthError && (e.status === 401 || e.status === 403)) {
        clearSession();
        setUser(null);
      } else {
        setUser(cached);
      }
    }
  }, []);

  useEffect(() => {
    const cached = getCachedUser();
    if (cached) setUser(cached);
    if (!getAccessToken() && !getRefreshToken()) {
      setReady(true);
      return;
    }
    if (typeof navigator !== 'undefined' && navigator.onLine === false) {
      setReady(true);
      return;
    }
    let alive = true;
    refreshUser().finally(() => {
      if (alive) setReady(true);
    });
    return () => {
      alive = false;
    };
  }, [refreshUser]);

  // 积分扣费后由 points.ts 广播，顶栏 / 面板立即更新，不用整页刷新。
  useEffect(() => {
    const onPoints = (event: Event) => {
      const next = (event as CustomEvent<{ user?: AuthUser }>).detail?.user;
      if (next) setUser(next);
    };
    window.addEventListener('zw:points-updated', onPoints as EventListener);
    return () => window.removeEventListener('zw:points-updated', onPoints as EventListener);
  }, []);

  // 启动 / 恢复联网时：先补扣离线队列，再刷新定价缓存。
  useEffect(() => {
    if (!getAccessToken() && !getRefreshToken()) return;
    let alive = true;
    const sync = () => {
      if (!alive) return;
      void flushPendingCharges()
        .then(() => {
          if (!alive) return;
          return refreshRewardsCache().catch(() => undefined);
        })
        .catch(() => undefined);
    };
    sync();
    window.addEventListener('online', sync);
    return () => {
      alive = false;
      window.removeEventListener('online', sync);
    };
  }, []);

  const openPanel = useCallback(() => setOpen(true), []);
  const closePanel = useCallback(() => setOpen(false), []);
  const signOutLocal = useCallback(() => {
    clearSession();
    setUser(null);
  }, []);

  const value = useMemo<AuthContextValue>(
    () => ({ user, ready, openPanel, closePanel, setUser, refreshUser, signOutLocal }),
    [user, ready, openPanel, closePanel, refreshUser, signOutLocal],
  );

  return (
    <AuthContext.Provider value={value}>
      {children}
      {!authPage && (
        <AuthPanel
          open={open}
          onClose={closePanel}
          user={user}
          onUserChange={setUser}
        />
      )}
      <PointsToast />
    </AuthContext.Provider>
  );
}
