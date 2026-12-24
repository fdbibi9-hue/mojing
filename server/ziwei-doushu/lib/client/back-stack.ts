/**
 * 安卓返回键栈：网页里的抽屉 / 弹窗打开时，系统返回键先关最上层，
 * 而不是直接退出 WebView 壳应用。
 */
type BackHandler = () => void;
const stack: BackHandler[] = [];
let installed = false;

function install(): void {
  if (typeof window === 'undefined' || installed) return;
  installed = true;
  (window as unknown as { __ZW_HANDLE_BACK__?: () => boolean }).__ZW_HANDLE_BACK__ = () => {
    const handler = stack[stack.length - 1];
    if (!handler) return false;
    try { handler(); } catch { /* 关闭失败也不退出应用 */ }
    return true;
  };
}

export function pushBackHandler(handler: BackHandler): () => void {
  install();
  stack.push(handler);
  return () => {
    const i = stack.lastIndexOf(handler);
    if (i >= 0) stack.splice(i, 1);
  };
}
