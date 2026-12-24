'use client';

/** 应用内资源热更新：启动后自动检查；状态机与手动入口在 lib/client/hot-update。 */
import { useEffect } from 'react';
import { initHotUpdate } from '@/lib/client/hot-update';

export default function WebHotUpdate() {
  useEffect(() => { initHotUpdate(); }, []);
  return null;
}
