/**
 * 「智能」选项解析
 * 当某个选择器的值为 'smart' 时，客户端随机落到一个具体门派，并回传所选名称用于展示。
 * 解析后的具体值随请求一起发出，保证「排盘用的参数」与「AI 解读用的参数」完全一致。
 */

export type Choice = { value: string; label: string };
export type SmartPick = { key: string; label: string };

export function resolveChoice(
  key: string,
  current: string,
  pool: Choice[],
): { value: string; pick: SmartPick | null } {
  if (current !== 'smart' || pool.length === 0) return { value: current, pick: null };
  const c = pool[Math.floor(Math.random() * pool.length)];
  return { value: c.value, pick: { key, label: c.label } };
}
