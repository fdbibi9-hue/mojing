'use strict';

/**
 * 发卡订单权益：读取 acg 订单、自动/人工审核、发放积分与模型群组、没收权益审计。
 * 只由 ziwei-ops 内部调用；不暴露数据库口令到浏览器。
 *
 * 商品权益识别：
 *  - 积分：商品名中的「100积分 / 100分 / 100 point」；
 *  - 模型群组：商品 code 以 MODEL_ 开头时按 MODEL_CODE_GROUPS 映射，或商品名包含模型群组名。
 * 两类权益都按订单 contact（注册邮箱）自动发放到对应账号；同一订单重复调用幂等。
 */

const MODEL_GROUP_DEFS = [
  { id: 'chatgpt', name: 'ChatGPT' },
  { id: 'gemini', name: 'Gemini' },
  { id: 'claude', name: 'Claude' },
  { id: 'deepseek', name: 'DeepSeek' },
  { id: 'glm', name: 'GLM' },
  { id: 'qwen', name: '千问' },
  { id: 'hunyuan', name: '混元' },
  { id: 'kimi', name: 'Kimi' },
  { id: 'mimo', name: 'Mimo' },
  { id: 'minimax', name: 'MiniMax' },
  { id: 'stepfun', name: '阶跃星辰' },
  { id: 'other_cn', name: '其他模型' },
];
const MODEL_GROUP_IDS = MODEL_GROUP_DEFS.map((g) => g.id);
const MODEL_CODE_GROUPS = {
  MODEL_QWEN: ['qwen'],
  MODEL_HUNYUAN: ['hunyuan'],
  MODEL_KIMI: ['kimi'],
  MODEL_MIMO: ['mimo'],
  MODEL_MINIMAX: ['minimax'],
  MODEL_STEPFUN: ['stepfun'],
  MODEL_GLM: ['glm'],
  MODEL_CHATGPT: ['chatgpt'],
  MODEL_GEMINI: ['gemini'],
  MODEL_CLAUDE: ['claude'],
  MODEL_DEEPSEEK: ['deepseek'],
  MODEL_GLM_QWEN: ['glm', 'qwen'],
  MODEL_GEMINI_CHATGPT: ['gemini', 'chatgpt'],
  MODEL_CN_FOUR: ['qwen', 'kimi', 'minimax', 'glm'],
  MODEL_FAMILY_FIVE: ['chatgpt', 'gemini', 'claude', 'kimi', 'qwen'],
  MODEL_ALL_ACCESS: ['deepseek', 'glm', 'qwen', 'kimi', 'minimax', 'hunyuan', 'mimo', 'chatgpt', 'gemini', 'claude', 'stepfun'],
};

module.exports = function createFakaPoints({ run, proxyAdmin }) {
  const locks = new Set();
  let schemaReady = false;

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

  function mysqlConf() {
    const host = String(process.env.FAKA_DB_HOST || '').trim();
    const port = String(process.env.FAKA_DB_PORT || '3306').trim();
    const user = String(process.env.FAKA_DB_USER || '').trim();
    const password = String(process.env.FAKA_DB_PASSWORD || '');
    if (!host || !user || !password) throw new Error('发卡数据库配置不完整');
    return { host, port, user, password };
  }

  async function query(sql) {
    // 发卡库已迁到内网数据节点，通过主服务器 SSH 隧道访问；单次抖动做 3 次短退避重试。
    let lastError = null;
    for (let attempt = 0; attempt < 3; attempt += 1) {
      try {
        const c = mysqlConf();
        const r = await run('/usr/bin/mysql', [
          '-h', c.host, '-P', c.port, '-u', c.user, '--protocol=TCP',
          '--connect-timeout=5', '--batch', '--raw', '--default-character-set=utf8mb4', '-e', sql,
        ], { timeout: 9000, env: { ...process.env, MYSQL_PWD: c.password } });
        if (!r.err) return parseTsv(r.out);
        lastError = new Error((r.errOut || r.err.message || '发卡数据库读取失败').trim().slice(0, 500));
      } catch (e) {
        lastError = e;
      }
      if (attempt < 2) await new Promise((resolve) => setTimeout(resolve, 350 * (attempt + 1)));
    }
    throw lastError || new Error('发卡数据库读取失败');
  }

  function pointsFromName(name) {
    const m = String(name || '').match(/(\d+)\s*积分/);
    return m ? Number(m[1]) : 0;
  }

  function parseGroups(value) {
    if (Array.isArray(value)) return value.filter((g) => MODEL_GROUP_IDS.includes(g) && g !== 'other_cn');
    const out = [];
    for (const part of String(value || '').split(',')) {
      const g = part.trim();
      if (MODEL_GROUP_IDS.includes(g) && !out.includes(g) && g !== 'other_cn') out.push(g);
    }
    return out;
  }

  function groupsFromCommodity(name, code) {
    const c = String(code || '').trim().toUpperCase();
    if (MODEL_CODE_GROUPS[c]) return [...MODEL_CODE_GROUPS[c]];
    // 兼容手工建的 MODEL_ 商品：按 code 里的关键词识别
    if (c.startsWith('MODEL_')) {
      const hit = MODEL_GROUP_DEFS.filter((g) => g.id !== 'other_cn').map((g) => g.id).filter((id) => {
        if (id === 'chatgpt') return /(^|_)CHATGPT($|_)|(^|_)GPT($|_)/.test(c);
        return c.includes(id.toUpperCase());
      });
      if (hit.length) return hit;
    }
    // 兼容商品名直接写群组名（例如「DeepSeek + GLM 模型权限」）
    const text = String(name || '');
    if (!/(模型|群组|权限|解锁)/.test(text) && !c.startsWith('MODEL_')) return [];
    const lower = text.toLowerCase();
    const out = [];
    for (const g of MODEL_GROUP_DEFS) {
      if (g.id === 'other_cn') continue;
      if (g.id === 'chatgpt') { if (/(^|[^a-z])(chatgpt|gpt-?4|gpt-?5)([^a-z]|$)/.test(lower)) out.push('chatgpt'); }
      else if (g.id === 'glm' ? /(^|[^a-z])glm([^a-z]|$)/.test(lower) : lower.includes(g.id)) out.push(g.id);
    }
    return out;
  }

  function benefitsFromCommodity(name, code) {
    const points = pointsFromName(name);
    const groups = groupsFromCommodity(name, code);
    return { points: Number.isInteger(points) && points > 0 ? points : 0, groups };
  }

  function emailOk(email) {
    return typeof email === 'string' && email.length >= 5 && email.length <= 32
      && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
  }

  function fail(message, status) {
    const e = new Error(message);
    e.status = status || 400;
    return e;
  }

  async function ensureColumn(table, col, definition) {
    const rows = await query(`SHOW COLUMNS FROM ${table} LIKE ${sqlStr(col)}`);
    if (!rows.length) await query(`ALTER TABLE ${table} ADD COLUMN ${col} ${definition}`);
  }

  async function ensure() {
    if (schemaReady) return;
    await query(`
      CREATE TABLE IF NOT EXISTS acg_faka.faka_points_issue (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        trade_no CHAR(19) NOT NULL,
        email VARCHAR(255) NOT NULL,
        points INT UNSIGNED NOT NULL,
        amount DECIMAL(10,2) UNSIGNED NOT NULL,
        commodity_id INT UNSIGNED NOT NULL,
        user_id INT UNSIGNED NULL,
        balance_after INT NULL,
        status TINYINT UNSIGNED NOT NULL DEFAULT 0,
        error VARCHAR(255) NULL,
        approved_by VARCHAR(64) NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        UNIQUE KEY uk_trade_no (trade_no),
        KEY idx_status (status)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
    `);
    await ensureColumn('acg_faka.faka_points_issue', 'revoked_at', 'DATETIME NULL');
    await ensureColumn('acg_faka.faka_points_issue', 'revoked_by', 'VARCHAR(64) NULL');
    await ensureColumn('acg_faka.faka_points_issue', 'revoke_reason', 'VARCHAR(255) NULL');
    await query(`
      CREATE TABLE IF NOT EXISTS acg_faka.faka_points_deduction (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        trade_no CHAR(19) NOT NULL,
        email VARCHAR(255) NOT NULL,
        points INT UNSIGNED NOT NULL,
        reason VARCHAR(255) NOT NULL,
        actor VARCHAR(64) NULL,
        balance_after INT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_trade_no (trade_no)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
    `);
    await query(`
      CREATE TABLE IF NOT EXISTS acg_faka.faka_model_issue (
        id INT UNSIGNED NOT NULL AUTO_INCREMENT,
        trade_no CHAR(19) NOT NULL,
        email VARCHAR(255) NOT NULL,
        commodity_id INT UNSIGNED NOT NULL,
        commodity_name VARCHAR(255) NOT NULL DEFAULT '',
        groups_requested VARCHAR(255) NOT NULL DEFAULT '',
        groups_added VARCHAR(255) NOT NULL DEFAULT '',
        user_id INT UNSIGNED NULL,
        status TINYINT UNSIGNED NOT NULL DEFAULT 0,
        error VARCHAR(255) NULL,
        approved_by VARCHAR(64) NULL,
        revoked_at DATETIME NULL,
        revoked_by VARCHAR(64) NULL,
        revoke_reason VARCHAR(255) NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        UNIQUE KEY uk_trade_no (trade_no),
        KEY idx_status (status),
        KEY idx_user (user_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
    `);
    schemaReady = true;
  }

  async function userByEmail(email) {
    const ur = await proxyAdmin('/admin/users?limit=20&q=' + encodeURIComponent(email));
    if (ur.status !== 200) throw fail('读取用户失败：' + (ur.data && ur.data.message ? ur.data.message : ur.status), 502);
    const users = (ur.data && Array.isArray(ur.data.items)) ? ur.data.items : [];
    return users.find((u) => String(u.email || '').toLowerCase() === email.toLowerCase()) || null;
  }

  async function getUserGroups(userId) {
    const uid = Number(userId);
    if (!Number.isInteger(uid) || uid <= 0) throw new Error('用户 ID 不合法');
    const r = await run('psql', ['-h', process.env.AUTH_DB_HOST || '127.0.0.1', '-p', String(process.env.AUTH_DB_PORT || '15432'), '-U', process.env.AUTH_DB_USERNAME || 'shushu_auth', '-d', process.env.AUTH_DB_NAME || 'shushu_auth', '-v', 'ON_ERROR_STOP=1', '-tAc',
      `SELECT COALESCE(array_to_json("modelGroups"),'[]'::json) FROM public."user" WHERE id = ${uid} AND "deletedAt" IS NULL`], { timeout: 15000, env: { ...process.env, PGPASSWORD: process.env.AUTH_DB_PASSWORD || '' } });
    if (r.err) throw new Error('读取用户模型群组失败：' + String(r.errOut || r.err.message || '').slice(0, 160));
    const text = String(r.out || '').trim();
    if (!text) return [];
    try {
      const arr = JSON.parse(text);
      return Array.isArray(arr) ? arr.filter((g) => MODEL_GROUP_IDS.includes(g)) : [];
    } catch {
      return [];
    }
  }

  async function setUserGroups(userId, groups) {
    const uid = Number(userId);
    if (!Number.isInteger(uid) || uid <= 0) throw new Error('用户 ID 不合法');
    const uniq = [...new Set((groups || []).filter((g) => MODEL_GROUP_IDS.includes(g)))];
    const finalGroups = uniq.length ? uniq : ['deepseek'];
    const arrLit = 'ARRAY[' + finalGroups.map((g) => `'${g}'`).join(',') + ']::text[]';
    const r = await run('psql', ['-h', process.env.AUTH_DB_HOST || '127.0.0.1', '-p', String(process.env.AUTH_DB_PORT || '15432'), '-U', process.env.AUTH_DB_USERNAME || 'shushu_auth', '-d', process.env.AUTH_DB_NAME || 'shushu_auth', '-v', 'ON_ERROR_STOP=1', '-tAc',
      `UPDATE public."user" SET "modelGroups" = ${arrLit} WHERE id = ${uid} AND "deletedAt" IS NULL RETURNING id`], { timeout: 15000, env: { ...process.env, PGPASSWORD: process.env.AUTH_DB_PASSWORD || '' } });
    if (r.err) throw new Error('保存用户模型群组失败：' + String(r.errOut || r.err.message || '').slice(0, 160));
    if (!String(r.out || '').trim()) throw new Error('用户不存在或已删除');
    return finalGroups;
  }

  async function upsertModelIssue(row, status, fields) {
    const existing = await query(`SELECT id, status FROM acg_faka.faka_model_issue WHERE trade_no = ${sqlStr(row.trade_no)} LIMIT 1`);
    if (existing.length) {
      const sets = [
        `email=${sqlStr(row.email || '')}`,
        `groups_requested=${sqlStr((row.groups || []).join(','))}`,
        `status=${Number(status)}`,
        `error=${fields && fields.error != null ? sqlStr(String(fields.error).slice(0, 250)) : 'NULL'}`,
        `approved_by=${fields && fields.approvedBy ? sqlStr(fields.approvedBy) : 'approved_by'}`,
        `commodity_id=${Number(row.commodityId) || 0}`,
        `commodity_name=${sqlStr(String(row.commodityName || '').slice(0, 250))}`,
      ];
      if (fields && fields.userId != null) sets.push(`user_id=${Number(fields.userId)}`);
      if (fields && fields.groupsAdded != null) sets.push(`groups_added=${sqlStr((fields.groupsAdded || []).join(','))}`);
      await query(`UPDATE acg_faka.faka_model_issue SET ${sets.join(', ')} WHERE trade_no=${sqlStr(row.trade_no)}`);
    } else {
      await query(`
        INSERT INTO acg_faka.faka_model_issue
          (trade_no, email, commodity_id, commodity_name, groups_requested, groups_added, user_id, status, error, approved_by)
        VALUES (${sqlStr(row.trade_no)}, ${sqlStr(row.email || '')}, ${Number(row.commodityId) || 0},
          ${sqlStr(String(row.commodityName || '').slice(0, 250))}, ${sqlStr((row.groups || []).join(','))},
          ${sqlStr((fields && fields.groupsAdded || []).join(','))},
          ${fields && fields.userId != null ? Number(fields.userId) : 'NULL'},
          ${Number(status)}, ${fields && fields.error != null ? sqlStr(String(fields.error).slice(0, 250)) : 'NULL'},
          ${fields && fields.approvedBy ? sqlStr(fields.approvedBy) : 'NULL'})
      `);
    }
  }

  /** 全部支付记录：包含积分订单与模型群组订单，返回两类权益发放/没收状态。 */
  async function listPayments(opts) {
    await ensure();
    const options = opts || {};
    const limit = Math.min(500, Math.max(1, Number(options.limit) || 200));
    const q = String(options.q || '').trim().slice(0, 80);
    const status = String(options.status || 'all');
    let where = 'WHERE 1 = 1';
    if (q) {
      const like = sqlStr('%' + q + '%');
      where += ` AND (o.trade_no LIKE ${like} OR o.contact LIKE ${like})`;
    }
    if (status === 'paid') where += ' AND o.status = 1';
    else if (status === 'pending') where += ' AND o.status = 0';
    else if (status === 'unissued') where += ' AND o.status = 1 AND (i.id IS NULL OR i.status <> 1) AND (m.id IS NULL OR m.status <> 1)';

    const rows = await query(`
      SELECT o.trade_no, o.contact AS email, o.amount, o.commodity_id,
             c.name AS commodity_name, c.code AS commodity_code,
             o.pay_id, COALESCE(p.name, '') AS pay_name,
             o.create_time, o.pay_time, o.status AS order_status,
             COALESCE(o.gateway_amount, 0) AS gateway_amount,
             COALESCE(o.pay_cost, 0) AS pay_cost,
             COALESCE(i.status, -1) AS issue_status,
             COALESCE(i.points, 0) AS issued_points,
             i.user_id, i.balance_after, COALESCE(i.error, '') AS error,
             COALESCE(i.approved_by, '') AS approved_by,
             i.updated_at AS issued_at,
             i.revoked_at AS points_revoked_at,
             COALESCE(i.revoke_reason, '') AS points_revoke_reason,
             COALESCE(d.deducted, 0) AS deducted_points,
             COALESCE(m.status, -1) AS model_status,
             COALESCE(m.groups_requested, '') AS model_groups_requested,
             COALESCE(m.groups_added, '') AS model_groups_added,
             m.user_id AS model_user_id,
             COALESCE(m.error, '') AS model_error,
             COALESCE(m.approved_by, '') AS model_approved_by,
             m.updated_at AS model_issued_at,
             m.revoked_at AS model_revoked_at,
             COALESCE(m.revoke_reason, '') AS model_revoke_reason
      FROM acg_faka.acg_order o
      JOIN acg_faka.acg_commodity c ON c.id = o.commodity_id
      LEFT JOIN acg_faka.acg_pay p ON p.id = o.pay_id
      LEFT JOIN acg_faka.faka_points_issue i ON i.trade_no = o.trade_no
      LEFT JOIN acg_faka.faka_model_issue m ON m.trade_no = o.trade_no
      LEFT JOIN (
        SELECT trade_no, SUM(points) AS deducted
        FROM acg_faka.faka_points_deduction GROUP BY trade_no
      ) d ON d.trade_no = o.trade_no
      ${where}
      ORDER BY o.id DESC
      LIMIT ${limit}
    `);
    return rows.map((row) => {
      const points = pointsFromName(row.commodity_name);
      const modelGroups = groupsFromCommodity(row.commodity_name, row.commodity_code);
      const num = (v) => (v === 'NULL' || v === '' || v == null ? -1 : Number(v));
      return {
        tradeNo: row.trade_no,
        email: row.email,
        points,
        issuedPoints: Number(row.issued_points || 0),
        deductedPoints: Number(row.deducted_points || 0),
        modelGroups,
        modelGroupsRequested: parseGroups(row.model_groups_requested),
        modelGroupsAdded: parseGroups(row.model_groups_added),
        amount: Number(row.amount || 0),
        commodityId: Number(row.commodity_id || 0),
        commodityName: row.commodity_name,
        commodityCode: row.commodity_code || '',
        payId: row.pay_id && row.pay_id !== 'NULL' ? Number(row.pay_id) : null,
        payName: row.pay_name || '',
        createdAt: row.create_time,
        payTime: row.pay_time && row.pay_time !== 'NULL' ? row.pay_time : '',
        orderStatus: Number(row.order_status || 0),
        issueStatus: num(row.issue_status),
        pointsRevokedAt: row.points_revoked_at && row.points_revoked_at !== 'NULL' ? row.points_revoked_at : '',
        pointsRevokeReason: row.points_revoke_reason || '',
        userId: row.user_id && row.user_id !== 'NULL' ? Number(row.user_id) : null,
        balanceAfter: row.balance_after && row.balance_after !== 'NULL' ? Number(row.balance_after) : null,
        approvedBy: row.approved_by || '',
        issuedAt: row.issued_at && row.issued_at !== 'NULL' ? row.issued_at : '',
        error: row.error || '',
        modelIssueStatus: num(row.model_status),
        modelUserId: row.model_user_id && row.model_user_id !== 'NULL' ? Number(row.model_user_id) : null,
        modelError: row.model_error || '',
        modelApprovedBy: row.model_approved_by || '',
        modelIssuedAt: row.model_issued_at && row.model_issued_at !== 'NULL' ? row.model_issued_at : '',
        modelRevokedAt: row.model_revoked_at && row.model_revoked_at !== 'NULL' ? row.model_revoked_at : '',
        modelRevokeReason: row.model_revoke_reason || '',
      };
    });
  }

  /** 兼容旧接口：默认返回全部支付记录。 */
  async function list() {
    return listPayments({ limit: 200 });
  }

  /** 商品目录（含权益类型），用于运维面板「商品上架」。 */
  async function listCommodities() {
    await ensure();
    const rows = await query(`
      SELECT id, name, code, price, user_price, status, stock, delivery_auto, sort, coupon
      FROM acg_faka.acg_commodity ORDER BY sort ASC, id ASC
    `);
    return rows.map((row) => {
      const b = benefitsFromCommodity(row.name, row.code);
      return {
        id: Number(row.id || 0),
        name: row.name || '',
        code: row.code || '',
        price: Number(row.price || 0),
        userPrice: Number(row.user_price || 0),
        status: Number(row.status || 0),
        stock: Number(row.stock || 0),
        sort: Number(row.sort || 0),
        coupon: Number(row.coupon || 0),
        points: b.points,
        modelGroups: b.groups,
        benefitTypes: [b.points > 0 ? 'points' : '', b.groups.length ? 'models' : ''].filter(Boolean),
      };
    });
  }

  async function setCommodityStatus(id, status) {
    await ensure();
    const cid = Number(id);
    const st = Number(status);
    if (!Number.isInteger(cid) || cid <= 0) throw fail('商品 ID 不合法');
    if (st !== 0 && st !== 1) throw fail('状态只能是 0（下架）或 1（上架）');
    await query(`UPDATE acg_faka.acg_commodity SET status=${st} WHERE id=${cid}`);
    return { ok: true, id: cid, status: st };
  }

  /**
   * 支付成功自动到账：扫描已支付、有可识别权益、尚无发放记录的订单。
   * 积分与模型群组都可自动发放；串行处理，单笔失败写 issue 表后继续。
   */
  async function autoIssue(opts) {
    await ensure();
    const options = opts || {};
    const limit = Math.min(50, Math.max(1, Number(options.limit) || 20));
    const rows = await query(`
      SELECT o.trade_no, o.commodity_id, c.name AS commodity_name, c.code AS commodity_code,
             i.id AS points_issue_id, m.id AS model_issue_id
      FROM acg_faka.acg_order o
      JOIN acg_faka.acg_commodity c ON c.id = o.commodity_id
      LEFT JOIN acg_faka.faka_points_issue i ON i.trade_no = o.trade_no
      LEFT JOIN acg_faka.faka_model_issue m ON m.trade_no = o.trade_no
      WHERE o.status = 1
        AND o.contact LIKE '%@%'
      ORDER BY o.id ASC
      LIMIT 200
    `);
    const pending = rows.filter((row) => {
      const b = benefitsFromCommodity(row.commodity_name, row.commodity_code);
      const noPointsIssue = !row.points_issue_id || row.points_issue_id === 'NULL';
      const noModelIssue = !row.model_issue_id || row.model_issue_id === 'NULL';
      return (b.points > 0 && noPointsIssue) || (b.groups.length > 0 && noModelIssue);
    }).slice(0, limit);
    const result = { checked: pending.length, issued: 0, failed: 0, items: [] };
    for (const row of pending) {
      try {
        const r = await approve(row.trade_no, options.actor || 'auto');
        result.issued += 1;
        result.items.push({ tradeNo: row.trade_no, ok: true, points: r.points || 0, email: r.email, modelGroups: r.modelGroups || [] });
      } catch (e) {
        result.failed += 1;
        result.items.push({ tradeNo: row.trade_no, ok: false, error: String(e.message || e).slice(0, 180) });
      }
    }
    return result;
  }

  /** 金额核对有误时扣分：写审计表，并调用 auth 负数加分；不允许扣成负余额。 */
  async function deduct(tradeNo, points, reason, actor) {
    await ensure();
    tradeNo = String(tradeNo || '').trim();
    if (!/^[0-9]{16,19}$/.test(tradeNo)) throw fail('订单号格式不正确');
    const amount = Number(points);
    if (!Number.isInteger(amount) || amount < 1 || amount > 100000) throw fail('扣分数量需为 1–100000 的整数');
    const why = String(reason || '').trim().slice(0, 180);
    if (why.length < 2) throw fail('请填写扣分原因');
    if (locks.has(tradeNo)) throw fail('这笔订单正在处理，请勿重复操作', 409);
    locks.add(tradeNo);
    try {
      const rows = await query(`
        SELECT o.trade_no, o.contact AS email, o.amount, o.commodity_id,
               c.name AS commodity_name,
               i.id AS issue_id, i.status AS issue_status, i.points AS issued_points,
               i.user_id, i.balance_after, i.revoked_at
        FROM acg_faka.acg_order o
        JOIN acg_faka.acg_commodity c ON c.id = o.commodity_id
        LEFT JOIN acg_faka.faka_points_issue i ON i.trade_no = o.trade_no
        WHERE o.trade_no = ${sqlStr(tradeNo)}
        LIMIT 1
      `);
      if (!rows.length) throw fail('订单不存在', 404);
      const row = rows[0];
      if (String(row.issue_status) !== '1') throw fail('这笔订单尚未成功发放积分，不能扣分', 409);
      if (row.revoked_at && row.revoked_at !== 'NULL') throw fail('这笔订单的积分权益已经没收，不能重复扣分', 409);
      if (!row.user_id || row.user_id === 'NULL') throw fail('订单缺少用户信息，无法扣分', 409);
      const issued = Number(row.issued_points || 0);
      const ds = await query(`
        SELECT COALESCE(SUM(points), 0) AS deducted
        FROM acg_faka.faka_points_deduction
        WHERE trade_no = ${sqlStr(tradeNo)}
      `);
      const deducted = Number((ds[0] && ds[0].deducted) || 0);
      if (deducted + amount > issued) throw fail(`本单最多还能扣 ${Math.max(0, issued - deducted)} 积分`, 409);

      const email = String(row.email || '');
      const user = await userByEmail(email);
      if (!user) throw fail('这个邮箱还没有注册，无法扣分', 404);
      if (Number(user.points || 0) < amount) throw fail('用户当前积分不足，不能扣成负余额', 409);

      const pr = await proxyAdmin(`/admin/users/${user.id}/points`, 'POST', {
        amount: -amount,
        note: `支付单据 ${tradeNo} 金额核对扣分：${why}`,
      });
      if (pr.status !== 200) {
        const detail = pr.data && (pr.data.message || pr.data.error) ? (pr.data.message || pr.data.error) : pr.status;
        throw fail('扣分失败：' + detail, 502);
      }
      const balance = pr.data && pr.data.balance != null ? Number(pr.data.balance) : Number(user.points || 0) - amount;
      await query(`
        INSERT INTO acg_faka.faka_points_deduction
          (trade_no, email, points, reason, actor, balance_after)
        VALUES (${sqlStr(tradeNo)}, ${sqlStr(email)}, ${amount}, ${sqlStr(why)}, ${sqlStr(actor || 'ops')}, ${balance})
      `);
      return { ok: true, tradeNo, points: amount, balance, message: `已扣 ${amount} 积分` };
    } finally {
      locks.delete(tradeNo);
    }
  }

  async function approve(tradeNo, actor) {
    await ensure();
    tradeNo = String(tradeNo || '').trim();
    if (!/^[0-9]{16,19}$/.test(tradeNo)) throw fail('订单号格式不正确');
    if (locks.has(tradeNo)) throw fail('这笔订单正在处理，请勿重复点击', 409);
    locks.add(tradeNo);

    try {
      const rows = await query(`
        SELECT o.trade_no, o.contact AS email, o.amount, o.commodity_id,
               c.name AS commodity_name, c.code AS commodity_code, c.status AS commodity_status,
               o.status
        FROM acg_faka.acg_order o
        JOIN acg_faka.acg_commodity c ON c.id = o.commodity_id
        WHERE o.trade_no = ${sqlStr(tradeNo)}
        LIMIT 1
      `);
      if (!rows.length) throw fail('订单不存在', 404);
      const order = rows[0];
      if (Number(order.status) !== 0 && Number(order.status) !== 1) throw fail('这笔订单状态不支持审核', 409);
      // 已支付订单即使商品后来下架，也必须完成权益发放；待支付订单才拦下架商品。
      if (Number(order.commodity_status) !== 1 && Number(order.status) !== 1) throw fail('这个商品已下架，不能发放', 409);
      const email = String(order.email || '').trim();
      if (!emailOk(email)) throw fail('订单里的邮箱格式不正确，无法发放');
      const benefits = benefitsFromCommodity(order.commodity_name, order.commodity_code);
      if (!benefits.points && !benefits.groups.length) throw fail('无法从这个商品识别积分或模型群组权益');

      const existingPointsRows = await query(`SELECT id, status, revoked_at FROM acg_faka.faka_points_issue WHERE trade_no = ${sqlStr(tradeNo)} LIMIT 1`);
      const existingModelRows = await query(`SELECT id, status, revoked_at FROM acg_faka.faka_model_issue WHERE trade_no = ${sqlStr(tradeNo)} LIMIT 1`);
      const ep = existingPointsRows[0] || null;
      const em = existingModelRows[0] || null;
      const pointsAlready = !!ep && Number(ep.status) === 1;
      const pointsRevoked = !!ep && ep.revoked_at && ep.revoked_at !== 'NULL';
      const modelAlready = !!em && Number(em.status) === 1;
      const modelRevoked = !!em && (Number(em.status) === 3 || (em.revoked_at && em.revoked_at !== 'NULL'));
      const needPoints = benefits.points > 0 && !pointsAlready;
      const needModel = benefits.groups.length > 0 && !modelAlready;
      if (!needPoints && !needModel) {
        if (benefits.points && pointsAlready) throw fail('这笔订单已经发放过积分，不能重复发放', 409);
        throw fail('这笔订单已经发放过模型群组，不能重复发放', 409);
      }
      if (needPoints && pointsRevoked) throw fail('这笔订单的积分权益已经没收，不能重复发放', 409);
      if (needModel && modelRevoked) throw fail('这笔订单的模型群组权益已经没收，不能重复发放', 409);

      const user = await userByEmail(email);
      if (!user) {
        if (benefits.points) {
          if (ep) await query(`UPDATE acg_faka.faka_points_issue SET status=2, error='邮箱未注册' WHERE trade_no=${sqlStr(tradeNo)}`);
          else await query(`INSERT INTO acg_faka.faka_points_issue (trade_no,email,points,amount,commodity_id,status,error,approved_by) VALUES (${sqlStr(tradeNo)},${sqlStr(email)},${benefits.points},${Number(order.amount||0).toFixed(2)},${Number(order.commodity_id)||0},2,'邮箱未注册',${sqlStr(actor||'ops')})`);
        }
        if (benefits.groups.length) {
          await upsertModelIssue({ trade_no: tradeNo, email, groups: benefits.groups, commodityId: order.commodity_id, commodityName: order.commodity_name },
            2, { error: '邮箱未注册', approvedBy: actor || 'ops' });
        }
        throw fail('这个邮箱还没有注册，先让用户用该邮箱注册后再审核');
      }
      if (Number(user.status) !== 1) {
        if (benefits.points) {
          if (ep) await query(`UPDATE acg_faka.faka_points_issue SET status=2, error='账号不可用' WHERE trade_no=${sqlStr(tradeNo)}`);
          else await query(`INSERT INTO acg_faka.faka_points_issue (trade_no,email,points,amount,commodity_id,status,error,approved_by) VALUES (${sqlStr(tradeNo)},${sqlStr(email)},${benefits.points},${Number(order.amount||0).toFixed(2)},${Number(order.commodity_id)||0},2,'账号不可用',${sqlStr(actor||'ops')})`);
        }
        if (benefits.groups.length) {
          await upsertModelIssue({ trade_no: tradeNo, email, groups: benefits.groups, commodityId: order.commodity_id, commodityName: order.commodity_name },
            2, { error: '账号不可用', approvedBy: actor || 'ops' });
        }
        throw fail('这个邮箱对应的账号已被禁用，不能发放权益');
      }

      let pointsIssued = 0;
      let balance = null;
      let pointsError = '';
      let modelIssued = false;
      let groupsAdded = [];
      let modelGroupsAfter = [];
      let modelError = '';

      if (needPoints) {
        if (ep) {
          await query(`
            UPDATE acg_faka.faka_points_issue
            SET email=${sqlStr(email)}, points=${benefits.points}, amount=${Number(order.amount || 0).toFixed(2)},
                commodity_id=${Number(order.commodity_id) || 0}, status=0, error=NULL,
                approved_by=${sqlStr(actor || 'ops')}
            WHERE trade_no=${sqlStr(tradeNo)} AND status IN (0,2)
          `);
        } else {
          try {
            await query(`
              INSERT INTO acg_faka.faka_points_issue
                (trade_no, email, points, amount, commodity_id, status, approved_by)
              VALUES (${sqlStr(tradeNo)}, ${sqlStr(email)}, ${benefits.points}, ${Number(order.amount || 0).toFixed(2)}, ${Number(order.commodity_id) || 0}, 0, ${sqlStr(actor || 'ops')})
            `);
          } catch (e) {
            const msg = String(e.message || '');
            if (/Duplicate entry/i.test(msg)) throw fail('这笔订单已经审核过或正在处理，请刷新列表', 409);
            throw e;
          }
        }
        const pr = await proxyAdmin(`/admin/users/${user.id}/points`, 'POST', {
          amount: benefits.points,
          note: `发卡订单 ${tradeNo} 审核通过`,
        });
        if (pr.status !== 200) {
          const detail = pr.data && (pr.data.message || pr.data.error) ? (pr.data.message || pr.data.error) : pr.status;
          pointsError = '加分失败：' + detail;
          await query(`UPDATE acg_faka.faka_points_issue SET status=2, error=${sqlStr(pointsError)} WHERE trade_no=${sqlStr(tradeNo)}`);
        } else {
          pointsIssued = benefits.points;
          balance = Number((pr.data && pr.data.balance) || 0);
          await query(`
            UPDATE acg_faka.faka_points_issue
            SET status=1, user_id=${Number(user.id)}, balance_after=${balance}, error=NULL
            WHERE trade_no=${sqlStr(tradeNo)}
          `);
        }
      }

      if (needModel) {
        try {
          const before = await getUserGroups(user.id);
          const after = [...new Set([...before, ...benefits.groups])];
          groupsAdded = benefits.groups.filter((g) => !before.includes(g));
          await upsertModelIssue({ trade_no: tradeNo, email, groups: benefits.groups, commodityId: order.commodity_id, commodityName: order.commodity_name },
            0, { approvedBy: actor || 'ops', userId: user.id });
          modelGroupsAfter = await setUserGroups(user.id, after);
          await upsertModelIssue({ trade_no: tradeNo, email, groups: benefits.groups, commodityId: order.commodity_id, commodityName: order.commodity_name },
            1, { approvedBy: actor || 'ops', userId: user.id, groupsAdded });
          modelIssued = true;
        } catch (e) {
          modelError = '发放模型群组失败：' + String((e && e.message) || e).slice(0, 180);
          await upsertModelIssue({ trade_no: tradeNo, email, groups: benefits.groups, commodityId: order.commodity_id, commodityName: order.commodity_name },
            2, { error: modelError, approvedBy: actor || 'ops', userId: user.id }).catch(() => {});
        }
      }

      const anySuccess = pointsIssued > 0 || modelIssued;
      const errors = [pointsError, modelError].filter(Boolean);
      if (!anySuccess && errors.length) throw fail(errors.join('；'), 502);

      // 人工审核通过：补记发卡订单支付状态。ops 账号只对 acg_faka 有写权限，
      // 不再跨库改 mpay_v1（原逻辑会因权限不足在权益已发放后返回 500）。
      try {
        await query(`
          UPDATE acg_faka.acg_order
          SET status=1, pay_time=COALESCE(pay_time, NOW()), delivery_status=1
          WHERE trade_no=${sqlStr(tradeNo)} AND status IN (0,1)
        `);
      } catch (e) {
        errors.push('订单状态回写失败：' + String((e && e.message) || e).slice(0, 120));
      }

      return {
        ok: true,
        tradeNo,
        email,
        points: pointsIssued,
        userId: Number(user.id),
        balance,
        modelGroups: benefits.groups,
        groupsAdded,
        modelIssued,
        modelGroupsAfter,
        partial: errors.length > 0,
        warnings: errors,
        message: errors.length ? ('部分发放：' + errors.join('；')) : '已发放',
      };
    } finally {
      locks.delete(tradeNo);
    }
  }

  /** 人工没收权益：扣回已发积分（最多扣到余额为 0）并移除本单发放的模型群组。 */
  async function revoke(tradeNo, reason, actor) {
    await ensure();
    tradeNo = String(tradeNo || '').trim();
    if (!/^[0-9]{16,19}$/.test(tradeNo)) throw fail('订单号格式不正确');
    const why = String(reason || '').trim().slice(0, 180);
    if (why.length < 2) throw fail('请填写没收权益的原因');
    if (locks.has(tradeNo)) throw fail('这笔订单正在处理，请勿重复操作', 409);
    locks.add(tradeNo);
    try {
      const rows = await query(`
        SELECT o.trade_no, o.contact AS email, o.commodity_id, c.name AS commodity_name, c.code AS commodity_code,
               i.id AS issue_id, i.status AS issue_status, i.points AS issued_points,
               i.user_id AS points_user_id, i.balance_after, i.revoked_at AS points_revoked_at,
               m.id AS model_issue_id, m.status AS model_status, m.groups_requested, m.groups_added,
               m.user_id AS model_user_id, m.revoked_at AS model_revoked_at
        FROM acg_faka.acg_order o
        JOIN acg_faka.acg_commodity c ON c.id = o.commodity_id
        LEFT JOIN acg_faka.faka_points_issue i ON i.trade_no = o.trade_no
        LEFT JOIN acg_faka.faka_model_issue m ON m.trade_no = o.trade_no
        WHERE o.trade_no = ${sqlStr(tradeNo)}
        LIMIT 1
      `);
      if (!rows.length) throw fail('订单不存在', 404);
      const row = rows[0];
      const email = String(row.email || '').trim();
      const pointsActive = String(row.issue_status) === '1' && !(row.points_revoked_at && row.points_revoked_at !== 'NULL');
      const modelActive = String(row.model_status) === '1' && !(row.model_revoked_at && row.model_revoked_at !== 'NULL');
      if (!pointsActive && !modelActive) throw fail('这笔订单没有可没收的权益（未发放或已没收）', 409);

      const user = await userByEmail(email);
      if (!user) throw fail('订单邮箱找不到对应用户，无法没收权益', 404);

      let pointsRevoked = 0;
      let pointsShortfall = 0;
      let groupsRemoved = [];
      let modelGroupsAfter = [];

      if (pointsActive) {
        const issued = Number(row.issued_points || 0);
        const ds = await query(`SELECT COALESCE(SUM(points),0) AS deducted FROM acg_faka.faka_points_deduction WHERE trade_no=${sqlStr(tradeNo)}`);
        const deducted = Number((ds[0] && ds[0].deducted) || 0);
        const remaining = Math.max(0, issued - deducted);
        const currentBalance = Math.max(0, Number(user.points || 0));
        const canDeduct = Math.min(remaining, currentBalance);
        if (canDeduct > 0) {
          const pr = await proxyAdmin(`/admin/users/${user.id}/points`, 'POST', {
            amount: -canDeduct,
            note: `发卡订单 ${tradeNo} 没收权益：${why}`,
          });
          if (pr.status !== 200) {
            const detail = pr.data && (pr.data.message || pr.data.error) ? (pr.data.message || pr.data.error) : pr.status;
            throw fail('扣回积分失败：' + detail, 502);
          }
          const bal = pr.data && pr.data.balance != null ? Number(pr.data.balance) : currentBalance - canDeduct;
          await query(`
            INSERT INTO acg_faka.faka_points_deduction (trade_no,email,points,reason,actor,balance_after)
            VALUES (${sqlStr(tradeNo)}, ${sqlStr(email)}, ${canDeduct}, ${sqlStr('没收权益：' + why)}, ${sqlStr(actor || 'ops')}, ${bal})
          `);
          pointsRevoked = canDeduct;
        }
        pointsShortfall = remaining - pointsRevoked;
        await query(`
          UPDATE acg_faka.faka_points_issue
          SET revoked_at=NOW(), revoked_by=${sqlStr(actor || 'ops')}, revoke_reason=${sqlStr(why)}
          WHERE trade_no=${sqlStr(tradeNo)}
        `);
      }

      if (modelActive) {
        const before = await getUserGroups(user.id);
        const added = parseGroups(row.groups_added);
        // 其他仍有效的模型订单也请求了某群组时保留该群组
        const others = await query(`
          SELECT groups_requested FROM acg_faka.faka_model_issue
          WHERE user_id=${Number(user.id)} AND trade_no<>${sqlStr(tradeNo)} AND status=1
            AND revoked_at IS NULL
        `);
        const protectedGroups = new Set();
        for (const o of others) for (const g of parseGroups(o.groups_requested)) protectedGroups.add(g);
        const toRemove = added.filter((g) => !protectedGroups.has(g));
        const afterRaw = before.filter((g) => !toRemove.includes(g));
        modelGroupsAfter = await setUserGroups(user.id, afterRaw);
        groupsRemoved = toRemove.filter((g) => !modelGroupsAfter.includes(g));
        await query(`
          UPDATE acg_faka.faka_model_issue
          SET status=3, revoked_at=NOW(), revoked_by=${sqlStr(actor || 'ops')}, revoke_reason=${sqlStr(why)}
          WHERE trade_no=${sqlStr(tradeNo)}
        `);
      }

      return {
        ok: true,
        tradeNo,
        email,
        pointsRevoked,
        pointsShortfall,
        groupsRemoved,
        modelGroupsAfter,
        message: `已没收权益${pointsRevoked ? '：扣回 ' + pointsRevoked + ' 积分' : ''}${groupsRemoved.length ? '：移除模型群组 ' + groupsRemoved.join('、') : ''}${pointsShortfall ? '（用户余额不足，尚有 ' + pointsShortfall + ' 积分未扣回）' : ''}`,
      };
    } finally {
      locks.delete(tradeNo);
    }
  }

  async function reject(tradeNo, reason, actor) {
    await ensure();
    tradeNo = String(tradeNo || '').trim();
    if (!/^[0-9]{16,19}$/.test(tradeNo)) throw fail('订单号格式不正确');
    const why = String(reason || '人工拒绝').trim().slice(0, 180) || '人工拒绝';
    const rows = await query(`
      SELECT o.trade_no, o.contact AS email, o.commodity_id, o.amount,
             c.name AS commodity_name, c.code AS commodity_code,
             i.id AS points_issue_id, i.status AS points_issue_status, i.revoked_at AS points_revoked_at,
             m.id AS model_issue_id, m.status AS model_issue_status, m.revoked_at AS model_revoked_at
      FROM acg_faka.acg_order o
      JOIN acg_faka.acg_commodity c ON c.id = o.commodity_id
      LEFT JOIN acg_faka.faka_points_issue i ON i.trade_no = o.trade_no
      LEFT JOIN acg_faka.faka_model_issue m ON m.trade_no = o.trade_no
      WHERE o.trade_no = ${sqlStr(tradeNo)} LIMIT 1
    `);
    if (!rows.length) throw fail('订单不存在', 404);
    const row = rows[0];
    const benefits = benefitsFromCommodity(row.commodity_name, row.commodity_code);
    const pointsDone = String(row.points_issue_status) === '1' && !(row.points_revoked_at && row.points_revoked_at !== 'NULL');
    const modelDone = String(row.model_issue_status) === '1' && !(row.model_revoked_at && row.model_revoked_at !== 'NULL');
    if ((!benefits.points || pointsDone) && (!benefits.groups.length || modelDone)) throw fail('这笔订单的权益已经发放或没收，不能拒绝', 409);
    const error = `人工拒绝：${why}`;
    if (benefits.points && !pointsDone) {
      if (row.points_issue_id && row.points_issue_id !== 'NULL') {
        await query(`
          UPDATE acg_faka.faka_points_issue
          SET status=2, error=${sqlStr(error)}, approved_by=${sqlStr(actor || 'ops')}
          WHERE trade_no=${sqlStr(tradeNo)} AND status IN (0,2)
        `);
      } else {
        await query(`
          INSERT INTO acg_faka.faka_points_issue
            (trade_no, email, points, amount, commodity_id, status, error, approved_by)
          SELECT trade_no, contact, ${benefits.points}, amount, commodity_id, 2, ${sqlStr(error)}, ${sqlStr(actor || 'ops')}
          FROM acg_faka.acg_order WHERE trade_no=${sqlStr(tradeNo)} LIMIT 1
        `);
      }
    }
    if (benefits.groups.length && !modelDone) {
      await upsertModelIssue({
        trade_no: tradeNo, email: row.email || '', groups: benefits.groups,
        commodityId: row.commodity_id, commodityName: row.commodity_name,
      }, 2, { error, approvedBy: actor || 'ops' });
    }
    return { ok: true, tradeNo, email: row.email || '', message: error };
  }

  return { ensure, list, listPayments, listCommodities, setCommodityStatus, autoIssue, approve, reject, deduct, revoke };
};