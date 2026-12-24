/**
 * AI 解读「预计耗时」文案（纯函数，前后端共用）
 * 快速：带冗余区间，上界 ≤40 秒；完整：1分30秒–2分10秒（留约 10 秒缓冲）。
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

export function etaRangeText(mode: 'fast' | 'full', elapsedSeconds = 0): string {
  const elapsed = Math.max(0, elapsedSeconds);
  if (mode === 'fast') {
    if (elapsed >= 33) return '预计即将完成（5–10 秒内）';
    const low = Math.max(5, round5(Math.min(25, 30 - elapsed * 0.85)));
    const high = Math.max(low + 5, Math.min(40, round5(40 - elapsed)));
    return `预计约 ${low}–${high} 秒`;
  }
  if (elapsed >= 118) return '正在收尾（约 5–15 秒内）';
  const low = Math.max(15, round5(90 - elapsed));
  const high = Math.max(low + 20, round5(130 - elapsed));
  return `预计约 ${formatDurationCn(low)}–${formatDurationCn(high)}`;
}
