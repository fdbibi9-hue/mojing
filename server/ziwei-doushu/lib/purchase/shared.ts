/**
 * 价格相关的公共类型与纯函数。服务端和浏览器都会用到，这里不能引入任何服务端模块。
 */

export const POINT_RULE_KEYS = [
  'chart',
  'local',
  'quick',
  'full',
  'discount',
  'ziweiSurcharge',
  'hemingSurcharge',
  'checkin',
  'defaultPoints',
  'referralBonus',
  'musicSearchCost',
] as const;

export type PointRuleKey = (typeof POINT_RULE_KEYS)[number];

export type PointRules = Record<PointRuleKey, number> & {
  verifiedQuick: number;
  verifiedFull: number;
};

export type Pricing = {
  version: number;
  currency: string;
  shopUrl: string;
  /** 可选的购买说明，由服务器配置下发。 */
  purchaseNote?: string;
  pointRules: PointRules;
};

export const LIMIT_ONCE_TEXT = '每人限购 1 次';

/** 与积分服务 costFor 相同的算法。 */
export function pointCost(base: number, surcharge = 1, discount = 1): number {
  if (!base) return 0;
  return Math.round(base * surcharge * discount * 100) / 100;
}

/** 只接受有限的非负数字（或数字字符串）。 */
export function ruleNumber(key: string, value: unknown): number | null {
  let n: number;
  if (typeof value === 'number') n = value;
  else if (typeof value === 'string' && /^\d+(\.\d+)?$/.test(value.trim())) n = Number(value.trim());
  else return null;
  if (!Number.isFinite(n) || n < 0) return null;
  if (key === 'discount' && (n <= 0 || n > 1)) return null;
  if ((key === 'ziweiSurcharge' || key === 'hemingSurcharge') && n <= 0) return null;
  return n;
}

export function formatRule(n: number): string {
  return String(Math.round(n * 100) / 100);
}

/** 0.9 → “9 折”；没有折扣时返回空串。 */
export function discountText(rate: number | null | undefined): string {
  const n = Number(rate);
  if (!Number.isFinite(n) || n <= 0 || n >= 1) return '';
  return `${formatRule(n * 10)} 折`;
}

export function costText(n: number): string {
  return n > 0 ? `${formatRule(n)} 积分` : '免费';
}

/** 例如“排盘、本地解读免费，快速解读 10 积分，完整解读 30 积分”。 */
export function describeCosts(costs: { chart: number; local: number; quick: number; full: number }): string {
  const items: [string, number][] = [
    ['排盘', costs.chart],
    ['本地解读', costs.local],
    ['快速解读', costs.quick],
    ['完整解读', costs.full],
  ];
  const free = items.filter(([, c]) => !(c > 0)).map(([name]) => name);
  const paid = items.filter(([, c]) => c > 0).map(([name, c]) => `${name} ${formatRule(c)} 积分`);
  return [...(free.length ? [`${free.join('、')}免费`] : []), ...paid].join('，');
}
