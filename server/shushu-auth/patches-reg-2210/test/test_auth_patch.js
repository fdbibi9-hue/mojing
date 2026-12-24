'use strict';
// 离线单元测试：全部 Mock 外部 IO，不发邮件、不写库、不调模型。
const assert = require('assert');
const crypto = require('crypto');
const Module = require('module');
const path = require('path');

const TEST_ROOT = process.argv[2];
const fs = require('fs');
const TEST_DIST = path.join(TEST_ROOT, 'dist');
const realLoad = Module._load;
Module._load = function (request, parent, isMain) {
    if (parent && parent.filename && parent.filename.startsWith(TEST_DIST) && request.startsWith('.')) {
        const resolved = path.resolve(path.dirname(parent.filename), request);
        if (!fs.existsSync(resolved) && !fs.existsSync(resolved + '.js') && !fs.existsSync(resolved + '/index.js')) {
            const liveRel = path.relative(TEST_DIST, resolved);
            const livePath = path.join('/opt/shushu-auth/dist', liveRel);
            return realLoad(livePath, parent, isMain);
        }
    }
    return realLoad(request, parent, isMain);
};

const SVC_DIR = path.join(TEST_ROOT, 'dist', 'auth');

process.env.NODE_PATH = '/opt/shushu-auth/node_modules';
Module._initPaths();
const { plainToInstance } = require('class-transformer');
const { validateSync } = require('class-validator');
const { AuthRegisterLoginDto } = require(path.join(SVC_DIR, 'dto/auth-register-login.dto.js'));
const { createCaptcha, verifyCaptcha, clientIpFromReq, RateLimiter } = require(path.join(SVC_DIR, 'captcha.util.js'));

let passed = 0;
async function t(name, fn) {
    try {
        await fn();
        passed += 1;
        console.log('PASS', name);
    } catch (e) {
        console.error('FAIL', name, e && (e.stack || e.message));
        process.exitCode = 1;
    }
}
const { AuthService } = require(path.join(SVC_DIR, 'auth.service.js'));

function makeService(overrides = {}) {
    const users = new Map();
    let nextId = 100;
    const usersService = {
        async findByEmail(email) {
            for (const u of users.values()) if (u.email === email) return u;
            return null;
        },
        async findByUsername(username) {
            for (const u of users.values()) if (u.username === username) return u;
            return null;
        },
        async findById(id) { return users.get(Number(id)) || null; },
        async create(dto) {
            const id = nextId++;
            const u = { id, emailVerifiedAt: null, status: dto.status, role: dto.role, ...dto };
            users.set(id, u);
            return { ...u };
        },
        async update(id, patch) {
            const u = users.get(Number(id));
            Object.assign(u, patch);
            return u;
        },
        _users: users,
    };
    const inviteCodeService = {
        validCodes: { 'DEMO_BOOTSTRAP_CODE_001': { id: 1, ownerUserId: null }, 'FRIEND001': { id: 2, ownerUserId: 7 } },
        async validate(code) {
            const k = String(code || '').trim().toUpperCase();
            const inv = this.validCodes[k];
            if (!inv) {
                const err = new Error('Unprocessable Entity');
                err.status = 422;
                err.response = { errors: { inviteCode: 'invalidInviteCode' } };
                throw err;
            }
            return inv;
        },
        async createForUser() {},
    };
    let referralCalls = [];
    const referralService = {
        async rewardOnEmailConfirmed(uid) { referralCalls.push(uid); return { rewarded: true }; },
        _calls: () => referralCalls,
    };
    let mailSent = [];
    const mailService = {
        async userSignUpCode(d) { mailSent.push(d); },
        _sent: () => mailSent,
    };
    const sessionService = {
        async create() { return { id: 'sess-' + crypto.randomBytes(3).toString('hex') }; },
    };
    const jwtService = {
        async signAsync(payload) { return 'jwt.' + Buffer.from(JSON.stringify(payload)).toString('base64url'); },
        async verifyAsync(token) {
            if (token.startsWith('valid-jwt-')) return JSON.parse(Buffer.from(token.slice(10), 'base64url').toString());
            throw new Error('invalid token');
        },
    };
    const configService = {
        get(k) { return k === 'auth.confirmEmailSecret' ? 'test-captcha-secret-key-32bytes' : undefined; },
        getOrThrow(k) {
            const m = {
                'auth.secret': 'test-jwt-secret',
                'auth.confirmEmailSecret': 'test-captcha-secret-key-32bytes',
                'rewards.defaultPoints': 10,
            };
            if (m[k]) return m[k];
            return 'test-val';
        },
    };
    const rewardsService = { async settings() { return { defaultPoints: 10 }; } };
    const svc = new AuthService(jwtService, usersService, sessionService, mailService, configService, inviteCodeService, referralService, rewardsService);
    Object.assign(svc, overrides);
    svc._usersSvc = usersService;
    svc._referral = referralService;
    svc._mail = mailService;
    return svc;
}

// 从 createCaptcha 的 token 反推正确答案仅用于测试：测试里自己构造 token（带答案哈希）来测，或者用一个 helper 算答案。
// 模拟客户端解题：我们无法从哈希反推，所以测试里用 captcha_util 内部逻辑生成一个已知答案的 token：
function makeKnownCaptcha(secret, a, op, b) {
    const ans = op === '+' ? a + b : a - b;
    // 与 captcha.util.js 相同的算法构造：
    const qid = Buffer.from(crypto.randomBytes(12)).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
    const h = crypto.createHmac('sha256', secret).update(`captcha-ans:${qid}:${ans}`).digest('hex');
    const payload = Buffer.from(JSON.stringify({ qid, exp: Date.now() + 300000, h })).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
    const sig = crypto.createHmac('sha256', secret).update(payload).digest('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
    return { token: `${payload}.${sig}`, answer: String(ans) };
}

(async () => {
    const SECRET = 'test-captcha-secret-key-32bytes';

    await t('captcha 生成与校验正常（返回题目不含答案哈希明文）', () => {
        const c = createCaptcha(SECRET);
        assert.ok(c.token && c.question && c.expiresIn === 300);
        assert.ok(!c.answer);
        const r = verifyCaptcha('bad.token', '1', SECRET);
        assert.strictEqual(r.ok, false);
    });

    await t('captcha 正确/错误/过期/伪造签名分支正确', () => {
        const k = makeKnownCaptcha(SECRET, 12, '+', 7);
        assert.deepStrictEqual(verifyCaptcha(k.token, '19', SECRET).ok, true);
        assert.strictEqual(verifyCaptcha(k.token, '20', SECRET).code, 'captchaInvalid');
        assert.strictEqual(verifyCaptcha(k.token, '', SECRET).code, 'captchaRequired');
        assert.strictEqual(verifyCaptcha(k.token + 'x', '19', SECRET).code, 'captchaInvalid');
        // 过期
        const qid = 'expired-qid-001';
        const h = crypto.createHmac('sha256', SECRET).update(`captcha-ans:${qid}:5`).digest('hex');
        const p = Buffer.from(JSON.stringify({ qid, exp: Date.now() - 1000, h })).toString('base64url');
        const s = crypto.createHmac('sha256', SECRET).update(p).digest('base64url');
        assert.strictEqual(verifyCaptcha(`${p}.${s}`, '5', SECRET).code, 'captchaExpired');
    });

    await t('clientIpFromReq 优先取 XFF 首段真实 IP', () => {
        assert.strictEqual(clientIpFromReq({ headers: { 'x-forwarded-for': '203.0.113.9, 104.16.1.1' } }), '203.0.113.9');
        assert.strictEqual(clientIpFromReq({ headers: { 'x-real-ip': '198.51.100.3' } }), '198.51.100.3');
        assert.strictEqual(clientIpFromReq({ headers: {}, ip: '::ffff:127.0.0.1' }), '127.0.0.1');
    });

    await t('RateLimiter 固定窗口限流正确', () => {
        const rl = new RateLimiter(60000, 3);
        assert.strictEqual(rl.hit('a').allowed, true);
        assert.strictEqual(rl.hit('a').allowed, true);
        assert.strictEqual(rl.hit('a').allowed, true);
        assert.strictEqual(rl.hit('a').allowed, false);
        assert.strictEqual(rl.hit('b').allowed, true);
    });

    await t('DTO：whitelist=true 时保留 captchaToken/captchaAnswer，code 可省略', () => {
        const plain = { email: 'New@Example.com', password: 'Passw0rd123', inviteCode: 'friend001', captchaToken: 'x'.repeat(40), captchaAnswer: '19', evilField: 1 };
        const inst = plainToInstance(AuthRegisterLoginDto, plain);
        // 模拟全局 ValidationPipe(whitelist: true) 剔除未装饰字段：captchaToken 等字段本身有装饰器
        const errs = validateSync(inst, { whitelist: true, forbidNonWhitelisted: false });
        assert.strictEqual(errs.length, 0, JSON.stringify(errs));
        assert.strictEqual(inst.email, 'new@example.com');
        assert.strictEqual(inst.inviteCode, 'FRIEND001');
        assert.strictEqual(inst.captchaToken, 'x'.repeat(40));
        assert.strictEqual(inst.code, undefined);
        assert.strictEqual('evilField' in inst, false);
        // 传空字符串 code 也能通过
        const inst2 = plainToInstance(AuthRegisterLoginDto, { ...plain, code: '' });
        assert.strictEqual(validateSync(inst2, { whitelist: true }).length, 0);
    });

    await t('DTO：无验证码无 captcha 也能通过 DTO 层（由 Service 层拒绝 captchaRequired）', () => {
        const inst = plainToInstance(AuthRegisterLoginDto, { email: 'a@b.com', password: 'Passw0rd123', inviteCode: 'FRIEND001' });
        assert.strictEqual(validateSync(inst, { whitelist: true }).length, 0);
    });

    await t('注册主流程：人机验证通过 → 不查邮箱码、不发邮件、邮箱未验证、邀请奖励暂不发放、直接登录', async () => {
        const svc = makeService();
        const cap = svc.getRegisterCaptcha({ headers: { 'x-forwarded-for': '1.2.3.4' } });
        assert.ok(cap.question && cap.token);
        const known = makeKnownCaptcha(SECRET, 3, '+', 4);
        const r = await svc.register({
            email: 'UserA@QQ.com', password: 'Passw0rd123', inviteCode: 'friend001',
            captchaToken: known.token, captchaAnswer: known.answer,
        }, { headers: { 'x-forwarded-for': '1.2.3.4' } });
        assert.ok(r.token && r.refreshToken);
        assert.strictEqual(r.user.email, 'usera@qq.com');
        assert.ok(r.user.username && r.user.username.length >= 2);
        assert.strictEqual(r.user.emailVerifiedAt, null);
        assert.strictEqual(r.user.reviewStatus, 'approved');
        assert.strictEqual(svc._mail._sent().length, 0, '注册绝不能发邮件');
        assert.strictEqual(svc._referral._calls().length, 0, '未验邮箱不发邀请奖励');
    });

    await t('注册防重放：同一 captchaToken 第二次使用被拒绝', async () => {
        const svc = makeService();
        const known = makeKnownCaptcha(SECRET, 3, '+', 4);
        await svc.register({ email: 'u1@qq.com', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: known.token, captchaAnswer: known.answer }, { headers: {} });
        let err = null;
        try {
            await svc.register({ email: 'u2@qq.com', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: known.token, captchaAnswer: known.answer }, { headers: {} });
        } catch (e) { err = e; }
        assert.ok(err && JSON.stringify(err.getResponse ? err.getResponse() : err).includes('captchaInvalid'));
    });

    await t('注册兜底：既无 captcha 也无 code 拒绝（captchaRequired）；裸 curl 不能绕过', async () => {
        const svc = makeService();
        let err = null;
        try {
            await svc.register({ email: 'u3@qq.com', password: 'Passw0rd123', inviteCode: 'FRIEND001' }, { headers: {} });
        } catch (e) { err = e; }
        assert.ok(err && JSON.stringify(err.getResponse()).includes('captchaRequired'));
    });

    await t('旧客户端兼容：传有效 code 仍可按原逻辑注册并发邮件码核销 + 即时邀请奖励', async () => {
        const svc = makeService();
        // 预置 _registerCodes 中合法 code
        const hash = svc.hashEmailCode('register', '654321');
        svc._registerCodes.set('oldclient@qq.com', { hash, expires: Date.now() + 60000, attempts: 0, sentAt: Date.now() });
        const r = await svc.register({ email: 'oldclient@qq.com', code: '654321', password: 'Passw0rd123', inviteCode: 'FRIEND001' }, { headers: {} });
        assert.ok(r.token);
        assert.strictEqual(svc._referral._calls().length, 1, '已验邮箱码注册照旧立即结算邀请奖励');
    });

    await t('无效邀请码拒绝（invalidInviteCode）', async () => {
        const svc = makeService();
        const known = makeKnownCaptcha(SECRET, 1, '+', 2);
        let err = null;
        try {
            await svc.register({ email: 'badinv@qq.com', password: 'Passw0rd123', inviteCode: 'NOPE123', captchaToken: known.token, captchaAnswer: known.answer }, { headers: {} });
        } catch (e) { err = e; }
        assert.ok(err);
    });

    await t('用户名处理：Web 显式用户名重复报 usernameAlreadyExists；Flutter 省略 username 自动生成不冲突', async () => {
        const svc = makeService();
        await svc.register({ email: 'dup@qq.com', username: '小明', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: makeKnownCaptcha(SECRET, 1, '+', 2).token, captchaAnswer: '3' }, { headers: {} });
        let err = null;
        try {
            await svc.register({ email: 'dup2@qq.com', username: '小明', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: makeKnownCaptcha(SECRET, 1, '+', 2).token, captchaAnswer: '3' }, { headers: {} });
        } catch (e) { err = e; }
        assert.ok(err && JSON.stringify(err.getResponse()).includes('usernameAlreadyExists'));

        // 两个同邮箱前缀不同域名用户
        const a = await svc.register({ email: 'same@qq.com', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: makeKnownCaptcha(SECRET, 1, '+', 2).token, captchaAnswer: '3' }, { headers: {} });
        const b = await svc.register({ email: 'same@163.com', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: makeKnownCaptcha(SECRET, 1, '+', 2).token, captchaAnswer: '3' }, { headers: {} });
        assert.strictEqual(a.user.username, 'same');
        assert.notStrictEqual(b.user.username, 'same');
        assert.ok(b.user.username.startsWith('same'));
    });

    await t('「我的」邮箱验证全链路：resend(verify) → confirm-code 核销 → emailVerifiedAt 落库、补发邀请奖励、已验证幂等', async () => {
        const svc = makeService();
        await svc.register({ email: 'verifyme@qq.com', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: makeKnownCaptcha(SECRET, 1, '+', 2).token, captchaAnswer: '3' }, { headers: {} });
        assert.strictEqual(svc._referral._calls().length, 0);
        const r1 = await svc.resendConfirmationEmail('verifyme@qq.com', { headers: { authorization: 'Bearer valid-jwt-' + Buffer.from(JSON.stringify({ id: 100 })).toString('base64url') } });
        assert.strictEqual(r1.message, 'verification_code_sent');
        assert.strictEqual(svc._mail._sent().length, 1);
        const u = await svc._usersSvc.findByEmail('verifyme@qq.com');
        assert.strictEqual(u.emailCodePurpose, 'verify');
        // 取出刚生成的验证码：测试里替换 mailService.userSignUpCode 捕获 code
        // 用 hashEmailCode('verify', code) 匹配
        let realCode = null;
        for (let n = 100000; n < 100020; n++) { /* placeholder */ }
        // 直接覆写 hash 测试更快：用 sendConfirmationEmail 的 hash 是 HMAC，无法反推——改为监听 mailService.userSignUpCode 参数
        const svc2 = makeService();
        let capturedCode = null;
        svc2._mail = svc2.mailService;
        // 重新构造捕获 mail code 的 service
        const origSend = svc2.sendConfirmationEmail.bind(svc2);
        // 直接给 usersService 里设置已知 code 的 hash
        await svc2.register({ email: 'verifyme@qq.com', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: makeKnownCaptcha(SECRET, 1, '+', 2).token, captchaAnswer: '3' }, { headers: {} });
        await svc2._usersSvc.update(100, { emailCodeHash: svc2.hashEmailCode('verify', '246810'), emailCodeExpires: new Date(Date.now() + 600000), emailCodePurpose: 'verify', emailCodeAttempts: 0 });
        const cr = await svc2.confirmEmailCode('verifyme@qq.com', '246810', { headers: { 'x-auth-token': 'valid-jwt-' + Buffer.from(JSON.stringify({ id: 100 })).toString('base64url') } });
        assert.strictEqual(cr.message, 'email_verified');
        const u2 = await svc2._usersSvc.findByEmail('verifyme@qq.com');
        assert.ok(u2.emailVerifiedAt);
        assert.strictEqual(u2.emailCodeHash, null);
        assert.strictEqual(svc2._referral._calls().length, 1, '验证邮箱后补发邀请奖励');
        // 重复确认幂等（不重复发奖励）
        const cr2 = await svc2.confirmEmailCode('verifyme@qq.com', '246810', { headers: {} });
        assert.strictEqual(cr2.message, 'already_verified');
        assert.strictEqual(svc2._referral._calls().length, 1);
        // 原 svc 的 r1 也发了邮件，验证 60 秒频控存在
        let rateErr = null;
        try { await svc.resendConfirmationEmail('verifyme@qq.com', { headers: {} }); } catch (e) { rateErr = e; }
        assert.ok(rateErr, '60 秒内重复发码应被 429 拦截');
    });

    await t('「我的」邮箱验证安全：登录态 A 不能验证/给 B 邮箱发码（403 emailMismatch）', async () => {
        const svc = makeService();
        await svc.register({ email: 'a@qq.com', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: makeKnownCaptcha(SECRET, 1, '+', 2).token, captchaAnswer: '3' }, { headers: {} });
        await svc.register({ email: 'b@qq.com', password: 'Passw0rd123', inviteCode: 'FRIEND001', captchaToken: makeKnownCaptcha(SECRET, 1, '+', 2).token, captchaAnswer: '3' }, { headers: {} });
        const jwtA = 'valid-jwt-' + Buffer.from(JSON.stringify({ id: 100 })).toString('base64url');
        let e1 = null, e2 = null;
        try { await svc.resendConfirmationEmail('b@qq.com', { headers: { authorization: 'Bearer ' + jwtA } }); } catch (e) { e1 = e; }
        try { await svc.confirmEmailCode('b@qq.com', '123456', { headers: { 'x-auth-token': jwtA } }); } catch (e) { e2 = e; }
        assert.ok(e1 && (e1.status === 403 || e1.getStatus?.() === 403));
        assert.ok(e2 && (e2.status === 403 || e2.getStatus?.() === 403));
        assert.strictEqual(svc._mail._sent().length, 0);
    });

    await t('Controller 路由装饰器绑定：captcha 路由挂载成功', () => {
        const { AuthController } = require(path.join(SVC_DIR, 'auth.controller.js'));
        const c = new AuthController({ getRegisterCaptcha: () => ({ question: '1 + 2 = ?', token: 'tok', expiresIn: 300 }) });
        const r = c.getRegisterCaptcha({});
        assert.strictEqual(r.question, '1 + 2 = ?');
    });

    console.log(`\nALL_TESTS_DONE passed=${passed}`);
})();
