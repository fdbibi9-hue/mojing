'use client';
import { useEffect, useRef } from 'react';
import { pushBackHandler } from '@/lib/client/back-stack';

/** 打开中的抽屉 / 弹窗注册安卓返回键：先关闭自己，再让页面处理返回。 */
export function useBackClose(open: boolean, onClose: () => void): void {
  const closeRef = useRef(onClose);
  closeRef.current = onClose;

  useEffect(() => {
    if (!open) return;
    return pushBackHandler(() => closeRef.current());
  }, [open]);
}
