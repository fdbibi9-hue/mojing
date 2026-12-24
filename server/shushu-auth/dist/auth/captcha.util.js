"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.RateLimiter = void 0;
exports.clientIpFromReq = clientIpFromReq;
exports.createCaptcha = createCaptcha;
exports.verifyCaptcha = verifyCaptcha;
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
const crypto_1 = __importDefault(require("crypto"));

const CAPTCHA_TTL_MS = 5 * 60 * 1000;

function b64urlEncode(buf) {
    return Buffer.from(buf).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}
function b64urlDecode(str) {
    const s = String(str).replace(/-/g, '+').replace(/_/g, '/');
    const pad = s.length % 4 === 0 ? '' : '='.repeat(4 - (s.length % 4));
    return Buffer.from(s + pad, 'base64');
}
function hmac(secret, text) {
    return crypto_1.default.createHmac('sha256', String(secret)).update(text).digest('hex');
}
function answerHash(secret, qid, answer) {
    const normalized = String(answer == null ? '' : answer).trim();
    return hmac(secret, `captcha-ans:${qid}:${normalized}`);
}

function createCaptcha(secret) {
    // 加减法随机，减法保证被减数 >= 减数（结果为非负整数 0~38）
    let a = crypto_1.default.randomInt(2, 20);
    let b = crypto_1.default.randomInt(2, 20);
    let op = '+';
    let ans = a + b;
    if (crypto_1.default.randomInt(0, 2) === 1) {
        if (a < b) {
            const t = a; a = b; b = t;
        }
        op = '-';
        ans = a - b;
    }
    const qid = b64urlEncode(crypto_1.default.randomBytes(12));
    const exp = Date.now() + CAPTCHA_TTL_MS;
    const payload = {
        qid,
        exp,
        h: answerHash(secret, qid, ans),
    };
    const payloadB64 = b64urlEncode(JSON.stringify(payload));
    const sig = b64urlEncode(crypto_1.default.createHmac('sha256', String(secret)).update(payloadB64).digest());
    return {
        token: `${payloadB64}.${sig}`,
        question: `${a} ${op} ${b} = ?`,
        expiresIn: Math.floor(CAPTCHA_TTL_MS / 1000),
    };
}

/**
 * 纯函数校验：签名 + 有效期 + 答案哈希。一次性防重放由调用方（AuthService）按返回的 qid 记录。
 * 返回 { ok: true, qid } 或 { ok: false, code: 'captchaRequired'|'captchaExpired'|'captchaInvalid' }
 */
function verifyCaptcha(token, answer, secret) {
    if (!token || typeof token !== 'string' || answer === undefined || answer === null || String(answer).trim() === '') {
        return { ok: false, code: 'captchaRequired' };
    }
    const parts = token.split('.');
    if (parts.length !== 2 || !parts[0] || !parts[1]) {
        return { ok: false, code: 'captchaInvalid' };
    }
    const [payloadB64, sig] = parts;
    const expectedSig = b64urlEncode(crypto_1.default.createHmac('sha256', String(secret)).update(payloadB64).digest());
    const a = Buffer.from(sig);
    const b = Buffer.from(expectedSig);
    if (a.length !== b.length || !crypto_1.default.timingSafeEqual(a, b)) {
        return { ok: false, code: 'captchaInvalid' };
    }
    let payload;
    try {
        payload = JSON.parse(b64urlDecode(payloadB64).toString('utf8'));
    }
    catch {
        return { ok: false, code: 'captchaInvalid' };
    }
    if (!payload || typeof payload.qid !== 'string' || typeof payload.h !== 'string' || typeof payload.exp !== 'number') {
        return { ok: false, code: 'captchaInvalid' };
    }
    if (Date.now() > payload.exp) {
        return { ok: false, code: 'captchaExpired' };
    }
    const actualH = answerHash(secret, payload.qid, answer);
    const ha = Buffer.from(actualH);
    const hb = Buffer.from(payload.h);
    if (ha.length !== hb.length || !crypto_1.default.timingSafeEqual(ha, hb)) {
        return { ok: false, code: 'captchaInvalid' };
    }
    return { ok: true, qid: payload.qid };
}

function clientIpFromReq(req) {
    if (!req) return 'unknown';
    const headers = req.headers || {};
    const xff = headers['x-forwarded-for'];
    if (xff) {
        const first = String(Array.isArray(xff) ? xff[0] : xff).split(',')[0].trim();
        if (/^[0-9a-fA-F:.]{3,45}$/.test(first)) return first;
    }
    const xri = headers['x-real-ip'];
    if (xri) {
        const ip = String(Array.isArray(xri) ? xri[0] : xri).trim();
        if (/^[0-9a-fA-F:.]{3,45}$/.test(ip)) return ip;
    }
    const fallback = req.ip || (req.socket && req.socket.remoteAddress) || (req.connection && req.connection.remoteAddress) || 'unknown';
    return String(fallback).replace(/^::ffff:/, '') || 'unknown';
}

class RateLimiter {
    constructor(windowMs, maxHits) {
        this.windowMs = windowMs;
        this.maxHits = maxHits;
        this.buckets = new Map();
        this.lastSweep = Date.now();
    }
    sweep(now) {
        if (now - this.lastSweep < this.windowMs && this.buckets.size < 5000) return;
        this.lastSweep = now;
        for (const [k, v] of this.buckets) {
            if (!v || v.resetAt <= now) this.buckets.delete(k);
        }
    }
    hit(key) {
        const now = Date.now();
        this.sweep(now);
        const k = String(key || 'unknown');
        let b = this.buckets.get(k);
        if (!b || b.resetAt <= now) {
            b = { count: 0, resetAt: now + this.windowMs };
            this.buckets.set(k, b);
        }
        b.count += 1;
        if (b.count > this.maxHits) {
            return { allowed: false, retryAfterSec: Math.max(1, Math.ceil((b.resetAt - now) / 1000)) };
        }
        return { allowed: true, retryAfterSec: 0 };
    }
}
exports.RateLimiter = RateLimiter;
