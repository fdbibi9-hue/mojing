'use strict';

/**
 * 发卡优惠券：直接读写信箱库 acg_coupon。
 * 只由 ziwei-ops 内部调用；数据库口令不出服务器、不进浏览器。
 * 字段口径与 acg-faka 的 Admin\Api\Coupon 保持一致：
 *   mode=0 金额抵扣；mode=1 百分比抵扣（money=0.3 表示抵扣 30%，即 7 折）
 *   status=0 可用；status=1 已用完；status=2 已锁定
 */
const crypto = require('crypto');

module.exports = function createFakaCoupons({ run }) {
  const MAX_BATCH = 100;

  function sqlStr(value) {
    return `'${String(value == null ? '' : value).replace(/\\/g, '\\\\').replace(/'/g, "''")}'`;
  }

  function parseTsv(out) {
    const lines = String(out || '').replace(/\r/g, '').split('\n').filter((line) => line.length > 0);
    if (!lines.length) return [];
    const head = lines[0].split('\t');
    return lines.slice(1).map((line) => {
      const cols = line.split('\t');
      const row = {};
      head.forEach((key, i) => { row[key] = cols[i] === undefined ? '' : cols[i]; });
      return row;
    });
  }

  async function query(sql) {
    const host = String(process.env.FAKA_DB_HOST || '').trim();
    const port = String(process.env.FAKA_DB_PORT || '3306').trim();
    const user = String(process.env.FAKA_DB_USER || '').trim();
    const password = String(process.env.FAKA_DB_PASSWORD || '');
    if (!host || !user || !password) throw fail('发卡数据库配置不完整', 500);
    const r = await run('/usr/bin/mysql', [
      '-h', host, '-P', port, '-u', user, '--protocol=TCP',
      '--connect-timeout=5', '--batch', '--raw', '--default-character-set=utf8mb4', '-e', sql,
    ], { timeout: 30000, env: { ...process.env, MYSQL_PWD: password } });
    if (r.err) {
      throw fail((r.errOut || r.err.message || '发卡数据库操作失败').trim().slice(0, 500), 500);
    }
    return parseTsv(r.out);
  }

  function fail(message, status) {
    const e = new Error(message);
    e.status = status || 400;
    return e;
  }

  function integer(value, name, min, max) {
    const n = Number(value);
    if (!Number.isInteger(n) || n < min || n > max) {
      throw fail(`${name}必须是 ${min} 到 ${max} 之间的整数`);
    }
    return n;
  }

  function idsOf(value) {
    const raw = Array.isArray(value) ? value : String(value == null ? '' : value).split(',');
    const ids = [];
    for (const item of raw) {
      const n = Number(item);
      if (!Number.isInteger(n) || n <= 0) throw fail('优惠券 ID 不正确');
      if (!ids.includes(n)) ids.push(n);
    }
    if (!ids.length) throw fail('请至少选择一张优惠券');
    if (ids.length > MAX_BATCH) throw fail(`单次最多操作 ${MAX_BATCH} 张优惠券`);
    return ids;
  }

  function normalizeMoneyMode(mode) {
    const n = Number(mode);
    if (n !== 0 && n !== 1) throw fail('抵扣模式不正确');
    return n;
  }

  function normalizeExpire(value) {
    const text = String(value == null ? '' : value).trim();
    if (!text) return null;
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text);
    if (!m) throw fail('过期时间格式应为 YYYY-MM-DD');
    const dt = new Date(`${text}T23:59:59+08:00`);
    if (Number.isNaN(dt.getTime())) throw fail('过期时间不正确');
    if (dt.getTime() <= Date.now()) throw fail('过期时间必须晚于当前时间');
    return `${text} 23:59:59`;
  }

  function normalizePrefix(value) {
    const prefix = String(value == null ? '' : value).trim().toUpperCase();
    if (prefix && !/^[A-Z0-9_-]{1,16}$/.test(prefix)) {
      throw fail('券码前缀仅支持 1 到 16 位字母、数字、下划线或短横线');
    }
    return prefix;
  }

  function noteOf(value) {
    const note = String(value == null ? '' : value).trim();
    if (Array.from(note).length > 32) throw fail('备注最多 32 个字符');
    return note;
  }

  function normalizeScope(input) {
    let commodityId = Number(input.commodityId || 0) || 0;
    let categoryId = Number(input.categoryId || 0) || 0;
    const scope = String(input.scope || '').trim();
    if (scope === 'all') {
      commodityId = 0;
      categoryId = 0;
    } else if (scope.startsWith('com:')) {
      commodityId = Number(scope.slice(4)) || 0;
      categoryId = 0;
    } else if (scope.startsWith('cat:')) {
      categoryId = Number(scope.slice(4)) || 0;
      commodityId = 0;
    }
    if (commodityId < 0 || categoryId < 0) throw fail('适用范围不正确');
    if (commodityId > 0 && categoryId > 0) throw fail('商品和商品分类只能选择一个抵扣范围');
    return { commodityId, categoryId };
  }

  const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  function randomPart(length) {
    let out = '';
    for (let i = 0; i < length; i += 1) out += CODE_ALPHABET[crypto.randomInt(0, CODE_ALPHABET.length)];
    return out;
  }

  function makeCodes(prefix, count) {
    const seen = new Set();
    const codes = [];
    while (codes.length < count) {
      const code = `${prefix}${randomPart(16)}`;
      if (!seen.has(code)) { seen.add(code); codes.push(code); }
    }
    return codes;
  }

  async function list(input = {}) {
    const q = String(input.q == null ? '' : input.q).trim().slice(0, 64);
    const stat = input.status === '' || input.status == null ? null : Number(input.status);
    const limit = integer(input.limit || 50, '每页数量', 1, 200);
    const where = [];
    if (q) {
      where.push(`(c.code LIKE ${sqlStr(`%${q}%`)} OR c.note LIKE ${sqlStr(`%${q}%`)})`);
    }
    if (stat === 0 || stat === 1 || stat === 2) where.push(`c.status = ${stat}`);
    const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';

    const [rows, statRows, commodities, categories] = await Promise.all([
      query(`
        SELECT c.id, c.code, c.mode, c.money, c.commodity_id, c.category_id, c.status,
               c.life, c.use_life, c.note, c.expire_time, c.create_time, c.service_time, c.trade_no,
               COALESCE(com.name, '') AS commodity_name, COALESCE(cat.name, '') AS category_name
        FROM acg_faka.acg_coupon c
        LEFT JOIN acg_faka.acg_commodity com ON com.id = c.commodity_id
        LEFT JOIN acg_faka.acg_category cat ON cat.id = c.category_id
        ${whereSql}
        ORDER BY c.id DESC
        LIMIT ${limit}
      `),
      query(`
        SELECT COUNT(*) AS total,
               COALESCE(SUM(c.status = 0), 0) AS available,
               COALESCE(SUM(c.status = 1), 0) AS used,
               COALESCE(SUM(c.status = 2), 0) AS locked,
               COALESCE(SUM(c.status = 0 AND c.life > 0 AND (c.expire_time IS NULL OR c.expire_time > NOW())), 0) AS usable,
               COALESCE(SUM(c.status = 0 AND c.expire_time IS NOT NULL AND c.expire_time <= NOW()), 0) AS expired
        FROM acg_faka.acg_coupon c
      `),
      query(`SELECT id, name, price, coupon, status FROM acg_faka.acg_commodity WHERE owner = 0 ORDER BY id`),
      query(`SELECT id, name FROM acg_faka.acg_category WHERE owner = 0 ORDER BY id`),
    ]);
    const s = statRows[0] || {};
    return {
      items: rows.map((r) => {
        const mode = Number(r.mode || 0);
        const money = Number(r.money || 0);
        const status = Number(r.status || 0);
        return {
          id: Number(r.id),
          code: r.code,
          mode,
          money,
          discountLabel: mode === 1 ? `${Math.round((1 - money) * 1000) / 100} 折` : `¥${money.toFixed(2)}`,
          commodityId: Number(r.commodity_id || 0),
          categoryId: Number(r.category_id || 0),
          commodityName: r.commodity_name || '',
          categoryName: r.category_name || '',
          status,
          life: Number(r.life || 0),
          useLife: Number(r.use_life || 0),
          note: r.note || '',
          expireTime: r.expire_time && r.expire_time !== 'NULL' ? r.expire_time : '',
          createTime: r.create_time || '',
          serviceTime: r.service_time && r.service_time !== 'NULL' ? r.service_time : '',
          tradeNo: r.trade_no && r.trade_no !== 'NULL' ? r.trade_no : '',
        };
      }),
      stats: {
        total: Number(s.total || 0),
        available: Number(s.available || 0),
        used: Number(s.used || 0),
        locked: Number(s.locked || 0),
        usable: Number(s.usable || 0),
        expired: Number(s.expired || 0),
      },
      commodities: commodities.map((r) => ({
        id: Number(r.id), name: r.name, price: Number(r.price || 0),
        coupon: Number(r.coupon || 0), status: Number(r.status || 0),
      })),
      categories: categories.map((r) => ({ id: Number(r.id), name: r.name })),
    };
  }

  async function create(input = {}, actor = 'ops') {
    const mode = normalizeMoneyMode(input.mode);
    const money = Number(input.money);
    if (!Number.isFinite(money) || money <= 0) throw fail('请输入有效的优惠券面值');
    if (mode === 1 && money > 1) throw fail('百分比抵扣必须大于 0 且小于或等于 1');
    if (mode === 0 && money > 99999999.99) throw fail('金额抵扣超出允许范围');

    const num = integer(input.num || 1, '生成数量', 1, 100);
    const life = integer(input.life || 1, '每张可用次数', 1, 1000000);
    const expireTime = normalizeExpire(input.expireTime);
    const prefix = normalizePrefix(input.prefix || 'ZW');
    const note = noteOf(input.note);
    const { commodityId, categoryId } = normalizeScope(input);

    if (commodityId > 0) {
      const found = await query(`SELECT id FROM acg_faka.acg_commodity WHERE id = ${commodityId} AND owner = 0 LIMIT 1`);
      if (!found.length) throw fail('所选商品不存在');
    }
    if (categoryId > 0) {
      const found = await query(`SELECT id FROM acg_faka.acg_category WHERE id = ${categoryId} AND owner = 0 LIMIT 1`);
      if (!found.length) throw fail('所选商品分类不存在');
    }

    const codes = makeCodes(prefix, num);
    const values = codes.map((code) => `(
      ${sqlStr(code)}, ${commodityId}, 0, NOW(), ${expireTime ? sqlStr(expireTime) : 'NULL'},
      ${money.toFixed(2)}, 0, ${sqlStr(note)}, ${mode}, ${categoryId}, ${life}, 0
    )`).join(',');
    await query(`
      INSERT INTO acg_faka.acg_coupon
        (code, commodity_id, owner, create_time, expire_time, money, status, note, mode, category_id, life, use_life)
      VALUES ${values}
    `);
    return {
      success: num,
      codes,
      mode,
      money,
      life,
      expireTime: expireTime || '',
      prefix,
      actor,
    };
  }

  async function setStatus(input = {}, status) {
    const ids = idsOf(input.ids);
    const idSql = ids.join(',');
    const before = await query(`SELECT COUNT(*) AS n FROM acg_faka.acg_coupon WHERE id IN (${idSql}) AND status = ${status === 2 ? 0 : 2}`);
    const n = Number((before[0] || {}).n || 0);
    if (!n) {
      const exists = await query(`SELECT COUNT(*) AS n FROM acg_faka.acg_coupon WHERE id IN (${idSql})`);
      if (!Number((exists[0] || {}).n || 0)) throw fail('优惠券不存在', 404);
      return { count: 0, requested: ids.length };
    }
    await query(`UPDATE acg_faka.acg_coupon SET status = ${status} WHERE id IN (${idSql}) AND status = ${status === 2 ? 0 : 2}`);
    return { count: n, requested: ids.length };
  }

  async function lock(input) { return setStatus(input, 2); }
  async function unlock(input) { return setStatus(input, 0); }

  async function remove(input = {}) {
    const ids = idsOf(input.ids);
    const idSql = ids.join(',');
    const rows = await query(`
      SELECT id, code, status, COALESCE(trade_no, '') AS trade_no
      FROM acg_faka.acg_coupon WHERE id IN (${idSql})
    `);
    if (rows.length !== ids.length) throw fail('部分优惠券不存在，请刷新后重试', 409);
    const used = rows.filter((r) => Number(r.status) === 1).length;
    const withTrade = rows.filter((r) => String(r.trade_no || '').trim() !== '').length;
    const refs = await query(`SELECT COUNT(*) AS n FROM acg_faka.acg_order WHERE coupon_id IN (${idSql})`);
    const orderRefs = Number((refs[0] || {}).n || 0);
    if (used || withTrade || orderRefs) {
      throw fail(`所选优惠券中包含 ${used} 张已使用、${withTrade} 张带最后订单号、${orderRefs} 笔订单引用；为保护历史记录已阻止删除`, 409);
    }
    await query(`
      DELETE FROM acg_faka.acg_coupon
      WHERE id IN (${idSql}) AND status <> 1
        AND (trade_no IS NULL OR trade_no = '')
        AND id NOT IN (SELECT coupon_id FROM acg_faka.acg_order WHERE coupon_id IS NOT NULL)
    `);
    const left = await query(`SELECT COUNT(*) AS n FROM acg_faka.acg_coupon WHERE id IN (${idSql})`);
    const deleted = ids.length - Number((left[0] || {}).n || 0);
    return { count: deleted, requested: ids.length };
  }

  async function setCommodityCoupon(input = {}) {
    const id = integer(input.commodityId, '商品 ID', 1, 2147483647);
    const enabled = input.enabled ? 1 : 0;
    const exists = await query(`SELECT id FROM acg_faka.acg_commodity WHERE id = ${id} AND owner = 0 LIMIT 1`);
    if (!exists.length) throw fail('商品不存在', 404);
    await query(`UPDATE acg_faka.acg_commodity SET coupon = ${enabled} WHERE id = ${id} AND owner = 0`);
    return { commodityId: id, enabled: !!enabled };
  }

  return { list, create, lock, unlock, remove, setCommodityCoupon };
};
