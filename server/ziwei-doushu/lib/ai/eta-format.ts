/**
 * AI 解读「预计耗时」文案（纯函数，前后端共用）
 * 快速：不少于 1000 字（预计约 45–100 秒）；完整：不少于 5000 字（预计约 3分30秒–5分30秒）；追问：约 20–45 秒。
 */
export function formatDurationCn(seconds: number): string {
  const s = Math.max(0, Math.round(seconds));
  if (s < 60) return `${s} 秒`;
  const m = Math.floor(s / 60);
  const r = s % 60;
  return r === 0 ? `${m} 分钟` : `${m}分${r}秒`;
}

function round5(n: number): number {
  return Math.round(n / 5) * 5;
}

export function etaRangeText(mode: 'fast' | 'full' | 'followup', elapsedSeconds = 0): string {
  const elapsed = Math.max(0, elapsedSeconds);
  if (mode === 'followup') {
    if (elapsed >= 55) return '正在生成详细回答，请稍候';
    const low = Math.max(5, round5(22 - elapsed * 0.4));
    const high = Math.max(low + 5, round5(45 - elapsed));
    return `预计约 ${low}–${high} 秒`;
  }
  if (mode === 'fast') {
    if (elapsed >= 85) return '正在续写扩充篇幅（确保不少于 1000 字）';
    const low = Math.max(15, round5(45 - elapsed * 0.5));
    const high = Math.max(low + 10, round5(95 - elapsed));
    return `预计约 ${low}–${high} 秒`;
  }
  if (elapsed >= 300) return '长篇续写收尾中（确保不少于 5000 字）';
  const low = Math.max(30, round5(210 - elapsed * 0.65));
  const high = Math.max(low + 30, round5(320 - elapsed));
  return `预计约 ${formatDurationCn(low)}–${formatDurationCn(high)}`;
}
