/**
 * 服务端价格配置：每次调用都重新读取 data/app-remote-config.json。
 * - purchasePackages / modelGroupPackages：字段不存在时用内置默认值；字段存在但无效时抛错，停止售卖。
 * - pricing.pointRules：优先取实际扣费用的 rewards-settings.json，读不到时用配置里的值。
 * 只读，不写回任何配置文件。不要在客户端组件里引入。
 */
import fs from 'node:fs';
import path from 'node:path';
import { DEFAULT_MODEL_GROUP_PACKAGES, DEFAULT_PACKAGES } from './defaults';
import { LIMIT_ONCE_TEXT, POINT_RULE_KEYS, pointCost, ruleNumber, type PointRuleKey, type PointRules, type Pricing } from './shared';

export type PurchasePackage = {
  id: string;
  points: number;
  price: string;      // 实付（元，两位小数字符串）
  tag: string;
  title: string;
  desc: string;
  badge?: string;     // 仅限购套餐有：“每人限购 1 次”
  limitOnce?: boolean;
  shopCode?: string;
};

/** 模型群组内购套餐（一次性开通，自动发放到当前账号）。 */
export type ModelGroupPackage = {
  id: string;
  points: number;      // 纯权限商品，固定 0
  price: string;
  tag: string;
  title: string;
  desc: string;
  groups: string[];    // 对应 user.modelGroups 的群组 ID
  shopCode?: string;
};

export type Catalog = {
  packages: PurchasePackage[];
  modelPackages: ModelGroupPackage[];
  pricing: Pricing;
};

export class CatalogError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'CatalogError';
  }
}

type Obj = Record<string, unknown>;
type Entry<T> = { pkg: T; enabled: boolean };

const DEFAULT_RULES: Record<PointRuleKey, number> = {
  chart: 0,
  local: 0,
  quick: 10,
  full: 30,
  discount: 0.9,
  ziweiSurcharge: 1,
  hemingSurcharge: 1,
  checkin: 10,
  defaultPoints: 20,
  referralBonus: 10,
  musicSearchCost: 100,
};

const DEFAULT_SHOP_URL = 'https://shushu.cyou/download.html';
const DEFAULT_PURCHASE_NOTE = '请在墨荆软件内购买积分或开通更多解读模型。';

const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);
const has = (o: Obj, k: string) => Object.prototype.hasOwnProperty.call(o, k);

function fail(message: string): never {
  throw new CatalogError(message);
}

export function remoteConfigFile(): string {
  return path.join(process.cwd(), 'data', 'app-remote-config.json');
}

/** 读取原始配置。文件不存在返回 null；读不了或内容损坏时抛 CatalogError。 */
export function readRemoteConfig(): Obj | null {
  let text: string;
  try {
    text = fs.readFileSync(remoteConfigFile(), 'utf8');
  } catch (e) {
    if ((e as NodeJS.ErrnoException)?.code === 'ENOENT') return null;
    fail('app-remote-config.json 无法读取');
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch {
    fail('app-remote-config.json 不是合法的 JSON');
  }
  if (!isObj(parsed)) fail('app-remote-config.json 顶层必须是对象');
  return parsed;
}

// ── 套餐校验 ────────────────────────────────────────────────────────

const PROMO = /原价|划线|折扣|打折|特价|优惠|促销|划算|立减|立省|节省|省钱|单买合计|倒计时|限时|秒杀|[0-9一二三四五六七八九.]\s*折|半价|省\s*[¥￥]?\s*\d/;

function parseId(v: unknown, where: string): string {
  // 订单表 package_id 为 varchar(24)
  if (typeof v !== 'string' || !/^[A-Za-z0-9_-]{1,24}$/.test(v)) fail(`${where}.id 无效`);
  return v;
}

function parsePrice(v: unknown, where: string): string {
  const s = typeof v === 'number' && Number.isFinite(v) ? String(v) : v;
  // 订单表 money 为 numeric(10,2)
  if (typeof s !== 'string' || !/^(0|[1-9]\d{0,7})(\.\d{1,2})?$/.test(s)) fail(`${where}.price 无效`);
  const [yuan, fen = ''] = s.split('.');
  const cents = Number(yuan) * 100 + Number((fen + '00').slice(0, 2));
  if (!(cents > 0)) fail(`${where}.price 必须大于 0`);
  return `${Math.floor(cents / 100)}.${String(cents % 100).padStart(2, '0')}`;
}

function parseBool(o: Obj, k: string, def: boolean, where: string): boolean {
  if (!has(o, k)) return def;
  if (typeof o[k] !== 'boolean') fail(`${where}.${k} 必须是布尔值`);
  return o[k] as boolean;
}

function parseText(o: Obj, k: string, where: string): string {
  const v = o[k];
  if (v === undefined || v === null) return '';
  if (typeof v !== 'string') fail(`${where}.${k} 必须是字符串`);
  return v.trim();
}

/** 去掉文案里的原价、折扣、节省金额等宣传片段。 */
function stripPromo(text: string): string {
  if (!PROMO.test(text)) return text;
  const withoutParens = text.replace(/[（(][^（）()]*[）)]/g, (m) => (PROMO.test(m) ? '' : m));
  if (!PROMO.test(withoutParens)) return withoutParens.trim();
  return withoutParens
    .split(/[，,；;。·|]/)
    .map((s) => s.trim())
    .filter((s) => s && !PROMO.test(s))
    .join('，');
}

function parseCommon(o: Obj, where: string, fallbackTitle: string) {
  const price = parsePrice(o.price, where);
  const shopCode = parseText(o, 'shopCode', where);
  return {
    price,
    tag: stripPromo(parseText(o, 'tag', where)),
    title: stripPromo(parseText(o, 'title', where)) || fallbackTitle,
    desc: stripPromo(parseText(o, 'desc', where)),
    ...(shopCode ? { shopCode } : {}),
  };
}

function parseList<T extends { id: string }>(raw: unknown, field: string, parse: (o: Obj, id: string, where: string) => T): Entry<T>[] {
  if (!Array.isArray(raw)) fail(`${field} 必须是数组`);
  const seen = new Set<string>();
  return raw.map((item, i) => {
    const where = `${field}[${i}]`;
    if (!isObj(item)) fail(`${where} 必须是对象`);
    const id = parseId(item.id, where);
    if (seen.has(id)) fail(`${where}.id 重复：${id}`);
    seen.add(id);
    return { pkg: parse(item, id, where), enabled: parseBool(item, 'enabled', true, where) };
  });
}

function parsePackage(o: Obj, id: string, where: string): PurchasePackage {
  const points = o.points;
  if (typeof points !== 'number' || !Number.isInteger(points) || points <= 0 || points > 2147483647) {
    fail(`${where}.points 必须是正整数`);
  }
  const limitOnce = parseBool(o, 'limitOnce', false, where);
  return {
    id,
    points,
    ...parseCommon(o, where, `${points} 积分`),
    ...(limitOnce ? { limitOnce: true, badge: LIMIT_ONCE_TEXT } : {}),
  };
}

function parseGroups(v: unknown): string[] | null {
  if (!Array.isArray(v) || !v.length) return null;
  if (!v.every((g) => typeof g === 'string' && /^[A-Za-z0-9_.-]{1,64}$/.test(g))) return null;
  return Array.from(new Set(v as string[]));
}

function parseModelPackage(o: Obj, id: string, where: string): ModelGroupPackage {
  if (has(o, 'points') && o.points !== 0) fail(`${where}.points 必须是 0`);
  const groups = parseGroups(o.groups);
  if (!groups) fail(`${where}.groups 无效`);
  return { id, points: 0, ...parseCommon(o, where, '解读模型套餐'), groups };
}

function parseCatalog(config: Obj): { packages: Entry<PurchasePackage>[]; models: Entry<ModelGroupPackage>[] } {
  const packages = parseList(has(config, 'purchasePackages') ? config.purchasePackages : DEFAULT_PACKAGES, 'purchasePackages', parsePackage);
  const models = parseList(has(config, 'modelGroupPackages') ? config.modelGroupPackages : DEFAULT_MODEL_GROUP_PACKAGES, 'modelGroupPackages', parseModelPackage);

  // 两类套餐共用订单表，id 不能冲突；已下架的历史 id 也不能挪给另一类。
  const modelIds = new Set([...models.map((e) => e.pkg.id), ...DEFAULT_MODEL_GROUP_PACKAGES.map((p) => p.id)]);
  const pointIds = new Set([...packages.map((e) => e.pkg.id), ...DEFAULT_PACKAGES.map((p) => p.id)]);
  for (const { pkg } of packages) if (modelIds.has(pkg.id)) fail(`积分套餐 id 与模型套餐冲突：${pkg.id}`);
  for (const { pkg } of models) if (pointIds.has(pkg.id)) fail(`模型套餐 id 与积分套餐冲突：${pkg.id}`);
  return { packages, models };
}

// ── 积分规则 ────────────────────────────────────────────────────────

function readRewardsSettings(): Obj | null {
  const file = process.env.REWARDS_SETTINGS_FILE || '/opt/shushu-auth/rewards-settings.json';
  try {
    const parsed = JSON.parse(fs.readFileSync(file, 'utf8'));
    return isObj(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

/** 按积分服务相同的取值范围读取实际扣费配置。 */
function liveRule(key: PointRuleKey, value: unknown): number | null {
  if (typeof value !== 'number' && !(typeof value === 'string' && value.trim() !== '')) return null;
  const n = Number(value);
  if (!Number.isFinite(n)) return null;
  const [min, max] = key === 'discount' ? [0.1, 1]
    : key === 'ziweiSurcharge' || key === 'hemingSurcharge' ? [1, 3]
      : [0, 100000];
  return Math.min(max, Math.max(min, n));
}

function buildRules(configured: unknown): PointRules {
  const cfg = isObj(configured) ? configured : {};
  const live = readRewardsSettings();
  const base = { ...DEFAULT_RULES };
  for (const key of POINT_RULE_KEYS) {
    const fromLive = live && has(live, key) ? liveRule(key, live[key]) : null;
    const fromCfg = has(cfg, key) ? ruleNumber(key, cfg[key]) : null;
    base[key] = fromLive ?? fromCfg ?? DEFAULT_RULES[key];
  }
  return {
    ...base,
    verifiedQuick: pointCost(base.quick, 1, base.discount),
    verifiedFull: pointCost(base.full, 1, base.discount),
  };
}

function validShopUrl(v: unknown): string | null {
  if (typeof v !== 'string' || !/^https?:\/\//i.test(v)) return null;
  try {
    const u = new URL(v);
    return u.hostname && !u.username && !u.password ? v : null;
  } catch {
    return null;
  }
}

function buildPricing(config: Obj, strict: boolean): Pricing {
  let raw: Obj = {};
  if (has(config, 'pricing')) {
    if (isObj(config.pricing)) raw = config.pricing;
    else if (strict) fail('pricing 必须是对象');
  }
  let currency = 'CNY';
  if (has(raw, 'currency')) {
    if (typeof raw.currency === 'string' && /^[A-Z]{3}$/.test(raw.currency)) currency = raw.currency;
    else if (strict) fail('pricing.currency 无效');
  }
  let shopUrl = DEFAULT_SHOP_URL;
  if (has(raw, 'shopUrl')) {
    const url = validShopUrl(raw.shopUrl);
    if (url) shopUrl = url;
    else if (strict) fail('pricing.shopUrl 无效');
  }
  const version = typeof raw.version === 'number' && Number.isFinite(raw.version) ? raw.version : 1;
  // pricing 里以后新增的其他公开字段原样带上；pointRules 只输出白名单内的数值。
  const { purchaseNote: rawNote, ...extra } = raw;
  const purchaseNote = typeof rawNote === 'string' ? rawNote.trim() : has(raw, 'shopUrl') ? '' : DEFAULT_PURCHASE_NOTE;
  return { ...extra, version, currency, shopUrl, ...(purchaseNote ? { purchaseNote } : {}), pointRules: buildRules(raw.pointRules) };
}

// ── 对外接口 ────────────────────────────────────────────────────────

/** 当前在售的套餐（已去掉 enabled:false）。配置无效时抛 CatalogError。 */
export function loadCatalog(): Catalog {
  const config = readRemoteConfig() || {};
  const { packages, models } = parseCatalog(config);
  return {
    packages: packages.filter((e) => e.enabled).map((e) => e.pkg),
    modelPackages: models.filter((e) => e.enabled).map((e) => e.pkg),
    pricing: buildPricing(config, true),
  };
}

/** 展示用的价格说明，永不抛错。 */
export function loadPricing(): Pricing {
  let config: Obj = {};
  try { config = readRemoteConfig() || {}; } catch { /* 用默认值 */ }
  return buildPricing(config, false);
}

export function loadPointRules(): PointRules {
  return loadPricing().pointRules;
}

/** 给 /api/app/remote-config 用的三个字段。套餐配置无效时返回空数组。 */
export function publicPricingFields(config: Obj, broken = false) {
  let purchasePackages: PurchasePackage[] = [];
  let modelGroupPackages: ModelGroupPackage[] = [];
  if (!broken) {
    try {
      const { packages, models } = parseCatalog(config);
      buildPricing(config, true);
      purchasePackages = packages.filter((e) => e.enabled).map((e) => e.pkg);
      modelGroupPackages = models.filter((e) => e.enabled).map((e) => e.pkg);
    } catch (e) {
      console.error('[pricing]', e instanceof Error ? e.message : e);
    }
  }
  return { purchasePackages, modelGroupPackages, pricing: buildPricing(config, false) };
}

/** 下单用：只找当前在售的套餐。 */
export function findSellablePackage(id: string): PurchasePackage | undefined {
  return loadCatalog().packages.find((p) => p.id === id);
}

export function findSellableModelPackage(id: string): ModelGroupPackage | undefined {
  return loadCatalog().modelPackages.find((p) => p.id === id);
}

/**
 * 结算用：识别已下单的模型套餐。
 * 停用的、已从配置删除的已知套餐都能找到；配置损坏时也不会抛错。
 */
export function findModelPackageForSettlement(id: string): ModelGroupPackage | undefined {
  const known = DEFAULT_MODEL_GROUP_PACKAGES.find((p) => p.id === id);
  if (DEFAULT_PACKAGES.some((p) => p.id === id)) return undefined;
  try {
    const list = readRemoteConfig()?.modelGroupPackages;
    const item = Array.isArray(list) ? list.find((x) => isObj(x) && x.id === id) : undefined;
    if (isObj(item)) {
      const groups = parseGroups(item.groups);
      if (groups) {
        return {
          id,
          points: 0,
          price: String(item.price ?? known?.price ?? ''),
          tag: typeof item.tag === 'string' ? item.tag : '',
          title: typeof item.title === 'string' ? item.title : known?.title || '',
          desc: typeof item.desc === 'string' ? item.desc : '',
          groups,
        };
      }
    }
  } catch { /* 配置损坏时用内置记录 */ }
  return known;
}

export function catalogUnavailable(e: unknown): Response {
  console.error('[pricing] 套餐配置无效，已暂停售卖：', e instanceof Error ? e.message : e);
  return Response.json(
    { error: 'pricing_unavailable', message: '价格暂时无法读取，请稍后再试。' },
    { status: 503, headers: { 'Cache-Control': 'no-store' } },
  );
}
