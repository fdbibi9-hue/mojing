"use strict";
var __decorate = (this && this.__decorate) || function (decorators, target, key, desc) {
    var c = arguments.length, r = c < 3 ? target : desc === null ? desc = Object.getOwnPropertyDescriptor(target, key) : desc, d;
    if (typeof Reflect === "object" && typeof Reflect.decorate === "function") r = Reflect.decorate(decorators, target, key, desc);
    else for (var i = decorators.length - 1; i >= 0; i--) if (d = decorators[i]) r = (c < 3 ? d(r) : c > 3 ? d(target, key, r) : d(target, key)) || r;
    return c > 3 && r && Object.defineProperty(target, key, r), r;
};
var __metadata = (this && this.__metadata) || function (k, v) {
    if (typeof Reflect === "object" && typeof Reflect.metadata === "function") return Reflect.metadata(k, v);
};
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
var AuthService_1;
Object.defineProperty(exports, "__esModule", { value: true });
exports.AuthService = void 0;
const common_1 = require("@nestjs/common");
const ms_1 = __importDefault(require("ms"));
const crypto_1 = __importDefault(require("crypto"));
const random_string_generator_util_1 = require("@nestjs/common/utils/random-string-generator.util");
const jwt_1 = require("@nestjs/jwt");
const bcryptjs_1 = __importDefault(require("bcryptjs"));
const auth_providers_enum_1 = require("./auth-providers.enum");
const config_1 = require("@nestjs/config");
const users_service_1 = require("../users/users.service");
const mail_service_1 = require("../mail/mail.service");
const roles_enum_1 = require("../roles/roles.enum");
const session_service_1 = require("../session/session.service");
const statuses_enum_1 = require("../statuses/statuses.enum");
const invite_code_service_1 = require("../rewards/invite-code.service");
const referral_service_1 = require("../rewards/referral.service");
const rewards_service_1 = require("../rewards/rewards.service");
const captcha_util_1 = require("./captcha.util");
let AuthService = AuthService_1 = class AuthService {
    constructor(jwtService, usersService, sessionService, mailService, configService, inviteCodeService, referralService, rewardsService) {
        this.jwtService = jwtService;
        this.usersService = usersService;
        this.sessionService = sessionService;
        this.mailService = mailService;
        this.configService = configService;
        this.inviteCodeService = inviteCodeService;
        this.referralService = referralService;
        this.rewardsService = rewardsService;
        this.logger = new common_1.Logger(AuthService_1.name);
        this._registerCodes = new Map();
        this._captchaUsed = new Map();
        this._captchaIpLimiter = new captcha_util_1.RateLimiter(60 * 1000, 30);
        this._registerIpLimiter = new captcha_util_1.RateLimiter(10 * 60 * 1000, 15);
        this._mailIpLimiter = new captcha_util_1.RateLimiter(60 * 1000, 6);
    }
    async validateLogin(loginDto) {
        const raw = String(loginDto.username || loginDto.email || '').trim();
        const identifier = raw.normalize('NFKC').toLowerCase();
        const user = identifier.includes('@')
            ? await this.usersService.findByEmail(identifier)
            : await this.usersService.findByUsername(identifier);
        if (!user) {
            throw this.invalidLoginException({
                email: 'notFound',
            });
        }
        if (user.provider !== auth_providers_enum_1.AuthProvidersEnum.email) {
            throw this.invalidLoginException({
                email: `needLoginViaProvider:${user.provider}`,
            });
        }
        if (!user.password) {
            throw this.invalidLoginException({
                password: 'incorrectPassword',
            });
        }
        const isValidPassword = await bcryptjs_1.default.compare(loginDto.password, user.password);
        if (!isValidPassword) {
            throw this.invalidLoginException({
                password: 'incorrectPassword',
            });
        }
        if (user.bannedAt) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'accountBanned', reason: user.banReason || '' },
            });
        }
        if (user.reviewStatus === 'rejected') {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'reviewRejected' },
            });
        }
        if (user.reviewStatus === 'pending' &&
            (!user.status || user.status.id?.toString() !== statuses_enum_1.StatusEnum.active.toString())) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'pendingReview' },
            });
        }
        if (!user.status ||
            user.status.id?.toString() !== statuses_enum_1.StatusEnum.active.toString()) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    email: 'emailNotConfirmed',
                },
            });
        }
        const hash = crypto_1.default
            .createHash('sha256')
            .update((0, random_string_generator_util_1.randomStringGenerator)())
            .digest('hex');
        const session = await this.sessionService.create({
            user,
            hash,
        });
        const { token, refreshToken, tokenExpires } = await this.getTokensData({
            id: user.id,
            role: user.role,
            sessionId: session.id,
            hash,
        });
        return {
            refreshToken,
            token,
            tokenExpires,
            user,
        };
    }
    async validateSocialLogin(authProvider, socialData) {
        let user = null;
        const socialEmail = socialData.email?.toLowerCase();
        let userByEmail = null;
        if (socialEmail && !socialData.emailVerified) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    email: 'emailNotVerified',
                },
            });
        }
        if (socialEmail) {
            userByEmail = await this.usersService.findByEmail(socialEmail);
        }
        if (socialData.id) {
            user = await this.usersService.findBySocialIdAndProvider({
                socialId: socialData.id,
                provider: authProvider,
            });
        }
        if (user) {
            if (socialEmail && !userByEmail) {
                user.email = socialEmail;
            }
            await this.usersService.update(user.id, user);
        }
        else if (userByEmail) {
            user = userByEmail;
            if (user.status?.id?.toString() === statuses_enum_1.StatusEnum.inactive.toString()) {
                user.provider = authProvider;
                user.socialId = socialData.id;
                await this.usersService.update(user.id, user);
            }
        }
        else if (socialData.id) {
            const role = {
                id: roles_enum_1.RoleEnum.user,
            };
            const status = {
                id: statuses_enum_1.StatusEnum.active,
            };
            user = await this.usersService.create({
                email: socialEmail ?? null,
                firstName: socialData.firstName ?? null,
                lastName: socialData.lastName ?? null,
                socialId: socialData.id,
                provider: authProvider,
                role,
                status,
            });
            user = await this.usersService.findById(user.id);
        }
        if (!user) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    user: 'userNotFound',
                },
            });
        }
        const hash = crypto_1.default
            .createHash('sha256')
            .update((0, random_string_generator_util_1.randomStringGenerator)())
            .digest('hex');
        const session = await this.sessionService.create({
            user,
            hash,
        });
        const { token: jwtToken, refreshToken, tokenExpires, } = await this.getTokensData({
            id: user.id,
            role: user.role,
            sessionId: session.id,
            hash,
        });
        return {
            refreshToken,
            token: jwtToken,
            tokenExpires,
            user,
        };
    }
    getCaptchaSecret() {
        return String(process.env.AUTH_CAPTCHA_SECRET ||
            process.env.AUTH_EMAIL_CODE_SECRET ||
            this.configService.get('auth.confirmEmailSecret', { infer: true }) ||
            'shushu-register-captcha');
    }
    getRegisterCaptcha(request) {
        const ip = (0, captcha_util_1.clientIpFromReq)(request);
        const rl = this._captchaIpLimiter.hit(ip);
        if (!rl.allowed) {
            throw new common_1.HttpException({
                status: common_1.HttpStatus.TOO_MANY_REQUESTS,
                errors: { captcha: 'captchaRateLimited' },
            }, common_1.HttpStatus.TOO_MANY_REQUESTS);
        }
        return (0, captcha_util_1.createCaptcha)(this.getCaptchaSecret());
    }
    verifyCaptchaOnce(token, answer) {
        const now = Date.now();
        for (const [qid, exp] of this._captchaUsed) {
            if (exp <= now) this._captchaUsed.delete(qid);
        }
        const result = (0, captcha_util_1.verifyCaptcha)(token, answer, this.getCaptchaSecret());
        if (!result.ok) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { captchaToken: result.code },
            });
        }
        if (this._captchaUsed.has(result.qid)) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { captchaToken: 'captchaInvalid' },
            });
        }
        // 记录 qid 到题目自然过期后再保留 5 分钟，防止时间窗内重放
        this._captchaUsed.set(result.qid, now + 10 * 60 * 1000);
        return true;
    }
    async resolveRegisterUsername(rawUsername, email) {
        const explicit = String(rawUsername || '').trim();
        if (explicit) {
            const existing = await this.usersService.findByUsername(explicit);
            if (existing) {
                throw new common_1.UnprocessableEntityException({
                    status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                    errors: { username: 'usernameAlreadyExists' },
                });
            }
            return explicit;
        }
        const local = String(email || '').split('@')[0] || '';
        let base = local.replace(/[^A-Za-z0-9_\u4e00-\u9fa5-]/g, '').slice(0, 20);
        if (base.length < 2) base = 'mj' + base;
        for (let i = 0; i < 10; i += 1) {
            const suffix = i === 0 ? '' : String(crypto_1.default.randomInt(1000, 10000));
            const candidate = (base.slice(0, 24 - suffix.length) + suffix).slice(0, 24);
            const existing = await this.usersService.findByUsername(candidate);
            if (!existing) return candidate;
        }
        return 'u' + crypto_1.default.randomBytes(5).toString('hex');
    }
    extractBearerToken(request) {
        if (!request || !request.headers) return '';
        const auth = request.headers['authorization'];
        if (typeof auth === 'string' && /^Bearer\s+/i.test(auth)) {
            return auth.replace(/^Bearer\s+/i, '').trim();
        }
        const xt = request.headers['x-auth-token'];
        return typeof xt === 'string' ? xt.trim() : '';
    }
    async assertOwnEmailIfLoggedIn(request, email) {
        const token = this.extractBearerToken(request);
        if (!token) return;
        let payload = null;
        try {
            payload = await this.jwtService.verifyAsync(token, {
                secret: this.configService.getOrThrow('auth.secret', { infer: true }),
                algorithms: ['HS256'],
            });
        }
        catch {
            // token 过期或非法时不阻断原有公开核销流程（仍需 6 位验证码且最多 5 次尝试）
            return;
        }
        if (!payload || !payload.id) return;
        const owner = await this.usersService.findById(payload.id).catch(() => null);
        if (owner && owner.email && owner.email.toLowerCase() !== String(email || '').trim().toLowerCase()) {
            throw new common_1.ForbiddenException({
                status: common_1.HttpStatus.FORBIDDEN,
                errors: { email: 'emailMismatch' },
            });
        }
    }
    async register(dto, request) {
        const ip = (0, captcha_util_1.clientIpFromReq)(request);
        const rl = this._registerIpLimiter.hit(ip);
        if (!rl.allowed) {
            throw new common_1.HttpException({
                status: common_1.HttpStatus.TOO_MANY_REQUESTS,
                errors: { register: 'registerRateLimited' },
            }, common_1.HttpStatus.TOO_MANY_REQUESTS);
        }
        const invite = await this.inviteCodeService.validate(dto.inviteCode);
        // 新流程：凭服务端人机验证（captchaToken + captchaAnswer）免邮箱验证码注册，不发邮件；
        // 旧版客户端（未传 captchaToken 而传了 code）：兼容原有邮箱验证码校验，保证已装机客户端平滑过渡。
        const hasCaptcha = Boolean(dto.captchaToken || dto.captchaAnswer);
        let emailCodeVerified = false;
        if (hasCaptcha) {
            this.verifyCaptchaOnce(dto.captchaToken, dto.captchaAnswer);
        }
        else if (dto.code) {
            await this.verifyRegisterCode(dto.email, dto.code);
            emailCodeVerified = true;
        }
        else {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { captchaToken: 'captchaRequired' },
            });
        }
        const normalizedEmail = String(dto.email || '').trim().toLowerCase();
        const username = await this.resolveRegisterUsername(dto.username, normalizedEmail);
        let rewardSettings = null;
        try {
            rewardSettings = await this.rewardsService.settings();
        }
        catch (error) {
            this.logger.error(`Reward settings load failed: ${error instanceof Error ? error.message : String(error)}`);
        }
        const defaultPoints = Number(rewardSettings?.defaultPoints ?? this.configService.getOrThrow('rewards.defaultPoints', { infer: true }) ?? 10);
        const user = await this.usersService.create({
            email: normalizedEmail,
            username,
            password: dto.password,
            firstName: dto.firstName ?? null,
            lastName: dto.lastName ?? null,
            role: {
                id: roles_enum_1.RoleEnum.user,
            },
            status: {
                id: statuses_enum_1.StatusEnum.active,
            },
            points: Math.round((defaultPoints + Number.EPSILON) * 100) / 100,
            referredByUserId: invite.ownerUserId,
            referredByInviteCodeId: invite.id,
        });
        await this.inviteCodeService.createForUser(Number(user.id));
        await this.usersService.update(user.id, { reviewStatus: 'approved' });
        // 邀请奖励防刷：只有已在注册环节验证过邮箱（旧兼容流程）才立即结算；
        // 免邮箱码注册的新用户，等其在「我的」完成邮箱验证（confirmEmailCode）时再结算双方奖励。
        if (emailCodeVerified) {
            try {
                await this.referralService.rewardOnEmailConfirmed(Number(user.id));
            }
            catch (error) {
                this.logger.error(`Referral settlement failed for user ${user.id}`, error instanceof Error ? error.stack : String(error));
            }
        }
        const fullUser = (await this.usersService.findById(user.id)) || user;
        const hash = crypto_1.default
            .createHash('sha256')
            .update((0, random_string_generator_util_1.randomStringGenerator)())
            .digest('hex');
        const session = await this.sessionService.create({
            user: fullUser,
            hash,
        });
        const { token, refreshToken, tokenExpires } = await this.getTokensData({
            id: fullUser.id,
            role: fullUser.role,
            sessionId: session.id,
            hash,
        });
        return {
            message: 'registered',
            refreshToken,
            token,
            tokenExpires,
            user: fullUser,
        };
    }

    async resendConfirmationEmail(email, request) {
        const ip = (0, captcha_util_1.clientIpFromReq)(request);
        const rl = this._mailIpLimiter.hit(ip);
        if (!rl.allowed) {
            throw new common_1.HttpException({
                status: common_1.HttpStatus.TOO_MANY_REQUESTS,
                errors: { email: 'codeRateLimited' },
            }, common_1.HttpStatus.TOO_MANY_REQUESTS);
        }
        await this.assertOwnEmailIfLoggedIn(request, email);
        const user = await this.usersService.findByEmail(String(email || '').trim().toLowerCase());
        if (!user) {
            return { message: 'verification_code_sent_if_needed' };
        }
        if (user.emailVerifiedAt) {
            return { message: 'already_verified', email: user.email };
        }
        const isInactive =
            user.status?.id?.toString() === statuses_enum_1.StatusEnum.inactive.toString();
        const purpose = isInactive ? 'register' : 'verify';
        if (user.emailCodeSentAt) {
            const last = new Date(user.emailCodeSentAt).getTime();
            if (Number.isFinite(last) && Date.now() - last < 60 * 1000) {
                throw new common_1.HttpException({
                    status: common_1.HttpStatus.TOO_MANY_REQUESTS,
                    errors: { email: 'codeRateLimited' },
                }, common_1.HttpStatus.TOO_MANY_REQUESTS);
            }
        }
        const code = await this.sendConfirmationEmail(user, purpose);
        return {
            message: 'verification_code_sent',
            email: user.email,
            expiresMinutes: Math.max(5, Math.min(30, Number(process.env.AUTH_EMAIL_CODE_TTL_MINUTES || 15))),
            devCode: process.env.AUTH_EXPOSE_EMAIL_CODE === 'true' ? (code || null) : undefined,
        };
    }

    async sendRegisterCode(email) {
        const normalized = String(email || '').trim().toLowerCase();
        if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(normalized)) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'email' },
            });
        }
        const exists = await this.usersService.findByEmail(normalized);
        if (exists) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'emailAlreadyExists' },
            });
        }
        const prev = this._registerCodes.get(normalized);
        if (prev && Date.now() - prev.sentAt < 60 * 1000) {
            throw new common_1.HttpException({
                status: common_1.HttpStatus.TOO_MANY_REQUESTS,
                errors: { email: 'codeRateLimited' },
            }, common_1.HttpStatus.TOO_MANY_REQUESTS);
        }
        // 顺手清理过期项，避免 Map 无限增长
        for (const [k, v] of this._registerCodes) {
            if (Date.now() - v.sentAt > 60 * 60 * 1000) this._registerCodes.delete(k);
        }
        const code = String(crypto_1.default.randomInt(100000, 1000000));
        const expiresMinutes = Math.max(5, Math.min(30, Number(process.env.AUTH_EMAIL_CODE_TTL_MINUTES || 15)));
        this._registerCodes.set(normalized, {
            hash: this.hashEmailCode('register', code),
            expires: Date.now() + expiresMinutes * 60 * 1000,
            attempts: 0,
            sentAt: Date.now(),
        });
        this._lastDevCode = code;
        Promise.resolve(this.mailService.userSignUpCode({
            to: normalized,
            data: { code, expiresMinutes },
        })).catch((error) => {
            console.error('[auth] register code email failed:', error?.message || error);
        });
        return {
            message: 'verification_code_sent',
            email: normalized,
            expiresMinutes,
            devCode: process.env.AUTH_EXPOSE_EMAIL_CODE === 'true' ? code : undefined,
        };
    }
    async verifyRegisterCode(email, code) {
        const normalized = String(email || '').trim().toLowerCase();
        const entry = this._registerCodes.get(normalized);
        if (!entry || !code) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { code: 'invalidEmailCode' },
            });
        }
        if (Date.now() > entry.expires) {
            this._registerCodes.delete(normalized);
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { code: 'emailCodeExpired' },
            });
        }
        if (entry.attempts >= 5) {
            throw new common_1.HttpException({
                status: common_1.HttpStatus.TOO_MANY_REQUESTS,
                errors: { code: 'emailCodeTooManyAttempts' },
            }, common_1.HttpStatus.TOO_MANY_REQUESTS);
        }
        const actual = this.hashEmailCode('register', code);
        const a = Buffer.from(actual);
        const b = Buffer.from(entry.hash);
        const ok = a.length === b.length && crypto_1.default.timingSafeEqual(a, b);
        if (!ok) {
            entry.attempts += 1;
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { code: 'invalidEmailCode' },
            });
        }
        this._registerCodes.delete(normalized);
        return true;
    }
    async sendLoginCode(email) {
        const normalized = String(email || '').trim().toLowerCase();
        if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(normalized)) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'email' },
            });
        }
        const user = await this.usersService.findByEmail(normalized);
        // 不暴露邮箱是否注册：未注册也返回同一句提示。
        if (!user || user.bannedAt || user.reviewStatus === 'rejected') {
            return { message: 'verification_code_sent_if_needed' };
        }
        if (user.emailCodeSentAt) {
            const last = new Date(user.emailCodeSentAt).getTime();
            if (Number.isFinite(last) && Date.now() - last < 60 * 1000) {
                throw new common_1.HttpException({
                    status: common_1.HttpStatus.TOO_MANY_REQUESTS,
                    errors: { email: 'codeRateLimited' },
                }, common_1.HttpStatus.TOO_MANY_REQUESTS);
            }
        }
        const code = await this.sendConfirmationEmail(user, 'login');
        return {
            message: 'verification_code_sent',
            email: user.email,
            expiresMinutes: Math.max(5, Math.min(30, Number(process.env.AUTH_EMAIL_CODE_TTL_MINUTES || 15))),
            devCode: process.env.AUTH_EXPOSE_EMAIL_CODE === 'true' ? (code || null) : undefined,
        };
    }

    async loginWithEmailCode(email, code) {
        const normalized = String(email || '').trim().toLowerCase();
        const user = await this.usersService.findByEmail(normalized);
        if (!user) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { code: 'invalidEmailCode' },
            });
        }
        if (user.bannedAt) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'accountBanned', reason: user.banReason || '' },
            });
        }
        if (user.reviewStatus === 'rejected') {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'reviewRejected' },
            });
        }
        await this.verifyEmailCode(user, 'login', code);
        const verifiedAt = user.emailVerifiedAt || new Date();
        await this.usersService.update(user.id, {
            emailVerifiedAt: verifiedAt,
            emailCodeHash: null,
            emailCodeExpires: null,
            emailCodeAttempts: 0,
            emailCodePurpose: null,
            emailCodeSentAt: null,
        });
        user.emailVerifiedAt = verifiedAt;
        if (!user.status ||
            user.status.id?.toString() !== statuses_enum_1.StatusEnum.active.toString()) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { email: 'emailNotConfirmed' },
            });
        }
        const hash = crypto_1.default
            .createHash('sha256')
            .update((0, random_string_generator_util_1.randomStringGenerator)())
            .digest('hex');
        const session = await this.sessionService.create({ user, hash });
        const { token, refreshToken, tokenExpires } = await this.getTokensData({
            id: user.id,
            role: user.role,
            sessionId: session.id,
            hash,
        });
        return { refreshToken, token, tokenExpires, user };
    }

    async confirmEmail(hash) {
        let userId;
        try {
            const jwtData = await this.jwtService.verifyAsync(hash, {
                secret: this.configService.getOrThrow('auth.confirmEmailSecret', {
                    infer: true,
                }),
                algorithms: ['HS256'],
            });
            userId = jwtData.confirmEmailUserId;
        }
        catch {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    hash: `invalidHash`,
                },
            });
        }
        const user = await this.usersService.findById(userId);
        if (!user ||
            user?.status?.id?.toString() !== statuses_enum_1.StatusEnum.inactive.toString()) {
            throw new common_1.NotFoundException({
                status: common_1.HttpStatus.NOT_FOUND,
                error: `notFound`,
            });
        }
        user.emailVerifiedAt = new Date();
        user.reviewStatus = 'pending';
        user.emailCodeHash = null;
        user.emailCodeExpires = null;
        user.emailCodeAttempts = 0;
        user.emailCodePurpose = null;
        user.emailCodeSentAt = null;
        await this.usersService.update(user.id, user);
        try {
            await this.referralService.rewardOnEmailConfirmed(Number(user.id));
        }
        catch (error) {
            this.logger.error(`Referral settlement failed for user ${user.id}`, error instanceof Error ? error.stack : String(error));
        }
    }
    async confirmEmailCode(email, code, request) {
        await this.assertOwnEmailIfLoggedIn(request, email);
        const user = await this.usersService.findByEmail(String(email || '').trim().toLowerCase());
        if (!user) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { code: 'invalidEmailCode' },
            });
        }
        if (user.emailVerifiedAt) {
            return { message: 'already_verified', email: user.email, username: user.username || null };
        }
        const isActive =
            user.status?.id?.toString() === statuses_enum_1.StatusEnum.active.toString();
        await this.verifyEmailCode(user, isActive ? 'verify' : 'register', code);
        user.emailVerifiedAt = new Date();
        if (!isActive) {
            user.reviewStatus = 'pending';
        }
        user.emailCodeHash = null;
        user.emailCodeExpires = null;
        user.emailCodeAttempts = 0;
        user.emailCodePurpose = null;
        user.emailCodeSentAt = null;
        await this.usersService.update(user.id, user);
        // 邮箱归属已证实：结算邀请奖励（内部按 referralRewardedAt 幂等 + 行锁，重复调用不会重复发放）
        try {
            await this.referralService.rewardOnEmailConfirmed(Number(user.id));
        }
        catch (error) {
            this.logger.error(`Referral settlement failed for user ${user.id}`, error instanceof Error ? error.stack : String(error));
        }
        return {
            message: isActive ? 'email_verified' : 'email_verified_pending_review',
            email: user.email,
            username: user.username || null,
            emailVerifiedAt: user.emailVerifiedAt,
        };
    }

    async sendConfirmationEmail(user, purpose = 'register') {
        const code = String(crypto_1.default.randomInt(100000, 1000000));
        const expiresMinutes = Math.max(5, Math.min(30, Number(process.env.AUTH_EMAIL_CODE_TTL_MINUTES || 15)));
        const hash = this.hashEmailCode(purpose, code);
        await this.usersService.update(user.id, {
            emailCodeHash: hash,
            emailCodeExpires: new Date(Date.now() + expiresMinutes * 60 * 1000),
            emailCodeAttempts: 0,
            emailCodePurpose: purpose,
            emailCodeSentAt: new Date(),
        });
        this._lastDevCode = code;
        // 邮件投递不阻塞接口：外部 SMTP 超时会让用户等很久；验证码已落库，先返回。
        Promise.resolve(this.mailService.userSignUpCode({
            to: user.email ?? '',
            data: {
                code,
                expiresMinutes,
            },
        })).catch((error) => {
            console.error('[auth] verification email failed:', error?.message || error);
        });
        return code;
    }
    async confirmNewEmail(hash) {
        let userId;
        let newEmail;
        try {
            const jwtData = await this.jwtService.verifyAsync(hash, {
                secret: this.configService.getOrThrow('auth.confirmEmailSecret', {
                    infer: true,
                }),
                algorithms: ['HS256'],
            });
            userId = jwtData.confirmEmailUserId;
            newEmail = jwtData.newEmail;
        }
        catch {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    hash: `invalidHash`,
                },
            });
        }
        const user = await this.usersService.findById(userId);
        if (!user) {
            throw new common_1.NotFoundException({
                status: common_1.HttpStatus.NOT_FOUND,
                error: `notFound`,
            });
        }
        user.email = newEmail;
        user.status = {
            id: statuses_enum_1.StatusEnum.active,
        };
        await this.usersService.update(user.id, user);
    }
    async forgotPassword(email) {
        const user = await this.usersService.findByEmail(String(email || '').trim().toLowerCase());
        if (!user) {
            const uniformErrors = this.configService.getOrThrow('auth.uniformErrors', { infer: true });
            if (uniformErrors) {
                return;
            }
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    email: 'emailNotExists',
                },
            });
        }
        if (user.emailCodeSentAt) {
            const last = new Date(user.emailCodeSentAt).getTime();
            if (Number.isFinite(last) && Date.now() - last < 60 * 1000) {
                return;
            }
        }
        const code = String(crypto_1.default.randomInt(100000, 1000000));
        const expiresMinutes = Math.max(5, Math.min(30, Number(process.env.AUTH_EMAIL_CODE_TTL_MINUTES || 15)));
        const hash = this.hashEmailCode('reset', code);
        await this.usersService.update(user.id, {
            emailCodeHash: hash,
            emailCodeExpires: new Date(Date.now() + expiresMinutes * 60 * 1000),
            emailCodeAttempts: 0,
            emailCodePurpose: 'reset',
            emailCodeSentAt: new Date(),
        });
        this._lastDevCode = code;
        await this.mailService.forgotPasswordCode({
            to: user.email,
            data: {
                code,
                expiresMinutes,
            },
        });
    }
    async resetPassword(hash, password) {
        let userId;
        try {
            const jwtData = this.jwtService.decode(hash);
            userId = jwtData?.forgotUserId;
        }
        catch {
            userId = undefined;
        }
        let user = null;
        if (userId !== undefined && userId !== null) {
            try {
                user = await this.usersService.findById(userId);
            }
            catch {
                user = null;
            }
        }
        if (!user) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    hash: `invalidHash`,
                },
            });
        }
        try {
            await this.jwtService.verifyAsync(hash, {
                secret: this.getForgotSecret(user),
                algorithms: ['HS256'],
            });
        }
        catch {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    hash: `invalidHash`,
                },
            });
        }
        user.password = password;
        user.emailCodeHash = null;
        user.emailCodeExpires = null;
        user.emailCodeAttempts = 0;
        user.emailCodePurpose = null;
        user.emailCodeSentAt = null;
        await this.sessionService.deleteByUserId({
            userId: user.id,
        });
        await this.usersService.update(user.id, user);
    }
    async resetPasswordCode(email, code, password) {
        const user = await this.usersService.findByEmail(String(email || '').trim().toLowerCase());
        await this.verifyEmailCode(user, 'reset', code);
        user.password = password;
        user.emailCodeHash = null;
        user.emailCodeExpires = null;
        user.emailCodeAttempts = 0;
        user.emailCodePurpose = null;
        user.emailCodeSentAt = null;
        await this.sessionService.deleteByUserId({
            userId: user.id,
        });
        await this.usersService.update(user.id, user);
        return { message: 'password_reset' };
    }
    async me(userJwtPayload) {
        return this.usersService.findById(userJwtPayload.id);
    }
    async update(userJwtPayload, userDto) {
        const currentUser = await this.usersService.findById(userJwtPayload.id);
        if (!currentUser) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: {
                    user: 'userNotFound',
                },
            });
        }
        if (userDto.password) {
            if (!userDto.oldPassword) {
                throw new common_1.UnprocessableEntityException({
                    status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                    errors: {
                        oldPassword: 'missingOldPassword',
                    },
                });
            }
            if (!currentUser.password) {
                throw new common_1.UnprocessableEntityException({
                    status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                    errors: {
                        oldPassword: 'incorrectOldPassword',
                    },
                });
            }
            const isValidOldPassword = await bcryptjs_1.default.compare(userDto.oldPassword, currentUser.password);
            if (!isValidOldPassword) {
                throw new common_1.UnprocessableEntityException({
                    status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                    errors: {
                        oldPassword: 'incorrectOldPassword',
                    },
                });
            }
            else {
                await this.sessionService.deleteByUserIdWithExclude({
                    userId: currentUser.id,
                    excludeSessionId: userJwtPayload.sessionId,
                });
            }
        }
        if (userDto.email && userDto.email !== currentUser.email) {
            const userByEmail = await this.usersService.findByEmail(userDto.email);
            if (userByEmail && userByEmail.id !== currentUser.id) {
                throw new common_1.UnprocessableEntityException({
                    status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                    errors: {
                        email: 'emailExists',
                    },
                });
            }
            const hash = await this.jwtService.signAsync({
                confirmEmailUserId: currentUser.id,
                newEmail: userDto.email,
            }, {
                secret: this.configService.getOrThrow('auth.confirmEmailSecret', {
                    infer: true,
                }),
                expiresIn: this.configService.getOrThrow('auth.confirmEmailExpires', {
                    infer: true,
                }),
            });
            await this.mailService.confirmNewEmail({
                to: userDto.email,
                data: {
                    hash,
                },
            });
        }
        delete userDto.email;
        delete userDto.oldPassword;
        await this.usersService.update(userJwtPayload.id, userDto);
        return this.usersService.findById(userJwtPayload.id);
    }
    async refreshToken(data) {
        // 刷新时不再轮换 refresh token。多个并发请求同时 401 时，旧实现会让
        // 第一个请求改掉 session.hash，其余请求拿着同一个 refresh token 全部失败，
        // 客户端随后误清会话，表现为签到/邀请码一直加载中。
        const session = await this.sessionService.updateByHash({ id: data.sessionId, hash: data.hash }, { hash: data.hash });
        if (!session) {
            throw new common_1.UnauthorizedException();
        }
        const user = await this.usersService.findById(session.user.id);
        if (!user?.role) {
            throw new common_1.UnauthorizedException();
        }
        const { token, refreshToken, tokenExpires } = await this.getTokensData({
            id: session.user.id,
            role: {
                id: user.role.id,
            },
            sessionId: session.id,
            hash: data.hash,
        });
        return {
            token,
            refreshToken,
            tokenExpires,
        };
    }
    async softDelete(userJwtPayload) {
        await this.usersService.remove(userJwtPayload.id);
    }
    async logout(data) {
        return this.sessionService.deleteById(data.sessionId);
    }
    hashEmailCode(purpose, code) {
        const secret = String(process.env.AUTH_EMAIL_CODE_SECRET ||
            this.configService.get('auth.confirmEmailSecret', { infer: true }) || 'shushu-email-code');
        return crypto_1.default.createHmac('sha256', secret)
            .update(`${purpose}:${String(code).trim()}`)
            .digest('hex');
    }
    async verifyEmailCode(user, purpose, code) {
        if (!user || !user.emailCodeHash || user.emailCodePurpose !== purpose) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { code: 'invalidEmailCode' },
            });
        }
        if (!user.emailCodeExpires || new Date(user.emailCodeExpires).getTime() <= Date.now()) {
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { code: 'emailCodeExpired' },
            });
        }
        const attempts = Number(user.emailCodeAttempts || 0);
        if (attempts >= 5) {
            throw new common_1.HttpException({
                status: common_1.HttpStatus.TOO_MANY_REQUESTS,
                errors: { code: 'emailCodeTooManyAttempts' },
            }, common_1.HttpStatus.TOO_MANY_REQUESTS);
        }
        const actual = this.hashEmailCode(purpose, code);
        const a = Buffer.from(actual);
        const b = Buffer.from(String(user.emailCodeHash));
        const ok = a.length === b.length && crypto_1.default.timingSafeEqual(a, b);
        if (!ok) {
            await this.usersService.update(user.id, { emailCodeAttempts: attempts + 1 });
            throw new common_1.UnprocessableEntityException({
                status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
                errors: { code: 'invalidEmailCode' },
            });
        }
        return true;
    }
    invalidLoginException(errors) {
        const uniformErrors = this.configService.getOrThrow('auth.uniformErrors', {
            infer: true,
        });
        return new common_1.UnprocessableEntityException({
            status: common_1.HttpStatus.UNPROCESSABLE_ENTITY,
            errors: uniformErrors
                ? {
                    email: 'incorrectEmailOrPassword',
                    password: 'incorrectEmailOrPassword',
                }
                : errors,
        });
    }
    getForgotSecret(user) {
        const forgotSecret = this.configService.getOrThrow('auth.forgotSecret', {
            infer: true,
        });
        return `${forgotSecret}${user.password ?? ''}`;
    }
    async getTokensData(data) {
        const tokenExpiresIn = this.configService.getOrThrow('auth.expires', {
            infer: true,
        });
        const tokenExpires = Date.now() + (0, ms_1.default)(tokenExpiresIn);
        const [token, refreshToken] = await Promise.all([
            await this.jwtService.signAsync({
                id: data.id,
                role: data.role,
                sessionId: data.sessionId,
            }, {
                secret: this.configService.getOrThrow('auth.secret', { infer: true }),
                expiresIn: tokenExpiresIn,
            }),
            await this.jwtService.signAsync({
                sessionId: data.sessionId,
                hash: data.hash,
            }, {
                secret: this.configService.getOrThrow('auth.refreshSecret', {
                    infer: true,
                }),
                expiresIn: this.configService.getOrThrow('auth.refreshExpires', {
                    infer: true,
                }),
            }),
        ]);
        return {
            token,
            refreshToken,
            tokenExpires,
        };
    }
};
exports.AuthService = AuthService;
exports.AuthService = AuthService = AuthService_1 = __decorate([
    (0, common_1.Injectable)(),
    __metadata("design:paramtypes", [jwt_1.JwtService,
        users_service_1.UsersService,
        session_service_1.SessionService,
        mail_service_1.MailService,
        config_1.ConfigService,
        invite_code_service_1.InviteCodeService,
        referral_service_1.ReferralService,
        rewards_service_1.RewardsService])
], AuthService);
//# sourceMappingURL=auth.service.js.map