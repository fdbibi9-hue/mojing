'use client';
import ShushuWorkbench from './ShushuWorkbench';

/** 二级术数单页：复用二级术数总控，只隐藏方法选择卡，表单与主盘完全一致。 */
export default function ShushuSingle({ methodId }: { methodId: string }) {
  return <ShushuWorkbench initialMethod={methodId} single />;
}
