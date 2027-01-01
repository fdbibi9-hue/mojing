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
var __param = (this && this.__param) || function (paramIndex, decorator) {
    return function (target, key) { decorator(target, key, paramIndex); }
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.RewardsService = void 0;
const common_1 = require("@nestjs/common");
const config_1 = require("@nestjs/config");
const typeorm_1 = require("@nestjs/typeorm");
const typeorm_2 = require("typeorm");
const user_entity_1 = require("../users/infrastructure/persistence/relational/entities/user.entity");
const point_transaction_entity_1 = require("./entities/point-transaction.entity");
const rewards_settings_1 = require("./rewards-settings");
const membership_util_1 = require("./membership.util");
let RewardsService = class RewardsService {
    constructor(dataSource, configService, pointTransactions) {
        this.dataSource = dataSource;
        this.configService = configService;
        this.pointTransactions = pointTransactions;
    }
    settings() {
        return rewards_settings_1.read();
    }
    pricing() {
        const s = this.settings();
        return { chart: s.chart, local: s.local, quick: s.quick, full: s.full };
    }
    costFor(mode, system = 'standard', verified = false) {
        const s = this.settings();
        const base = Number(s[mode] ?? 0);
        if (!base) return 0;
        const surcharge = system === 'ziwei' ? s.ziweiSurcharge : system === 'heming' ? s.hemingSurcharge : 1;
        const discount = verified ? s.discount : 1;
        return Math.round(base * surcharge * discount * 100) / 100;
    }
    async summary(userId) {
        const user = await this.findUser(userId);
        const today = this.today();
        const todayCheckedIn = await this.pointTransactions.exists({
            where: {
                userId,
                type: point_transaction_entity_1.PointTransactionType.CheckIn,
                reference: today,
            },
        });
        const base = this.pricing();
        const s = this.settings();
        const mul = (n) => Math.round(Number(n) * 100) / 100;
        const membership = await membership_util_1.getMembershipState(this.dataSource, userId, today);
        return {
            balance: Number(user.points),
            todayCheckedIn,
            pricing: base,
            basePricing: base,
            ziweiPricing: { chart: mul(base.chart * s.ziweiSurcharge), local: mul(base.local * s.ziweiSurcharge), quick: mul(base.quick * s.ziweiSurcharge), full: mul(base.full * s.ziweiSurcharge) },
            hemingPricing: { chart: mul(base.chart * s.hemingSurcharge), local: mul(base.local * s.hemingSurcharge), quick: mul(base.quick * s.hemingSurcharge), full: mul(base.full * s.hemingSurcharge) },
            discountRate: s.discount,
            ziweiSurcharge: s.ziweiSurcharge,
            hemingSurcharge: s.hemingSurcharge,
            emailVerified: !!user.emailVerifiedAt,
            checkinPoints: Number(s.checkin) + Number(membership.checkinBonus || 0),
            checkinBasePoints: s.checkin,
            membershipBonus: membership.checkinBonus,
            membershipLevel: membership.level,
            membershipName: membership.levelName,
            membershipExpiresAt: membership.expiresAt,
            membershipSelectedGroups: membership.selectedGroups,
            dailyFreeLimit: membership.freeLimit,
            dailyFreeUsed: membership.freeUsed,
            dailyFreeRemaining: membership.freeRemaining,
            membership,
            referralBonus: s.referralBonus,
            musicSearchCost: s.musicSearchCost,
        };
    }
    async ledger(userId, limit = 30) {
        const take = Math.max(1, Math.min(100, limit));
        return this.pointTransactions.find({
            where: { userId },
            order: { createdAt: 'DESC', id: 'DESC' },
            take,
        });
    }
    async checkIn(userId) {
        const baseCheckinPoints = Number(this.settings().checkin);
        const today = this.today();
        return this.dataSource.transaction(async (manager) => {
            const user = await this.lockUser(manager, userId);
            const membership = await membership_util_1.getMembershipState(manager, userId, today);
            const checkinPoints = baseCheckinPoints + Number(membership.checkinBonus || 0);
            const existing = await manager.getRepository(point_transaction_entity_1.PointTransactionEntity).findOne({
                where: {
                    userId,
                    type: point_transaction_entity_1.PointTransactionType.CheckIn,
                    reference: today,
                },
            });
            if (existing) {
                throw new common_1.HttpException({
                    statusCode: common_1.HttpStatus.CONFLICT,
                    error: 'Already checked in today',
                    errors: { checkin: 'alreadyCheckedIn' },
                }, common_1.HttpStatus.CONFLICT);
            }
            const result = await this.applyChange(manager, user, checkinPoints, {
                type: point_transaction_entity_1.PointTransactionType.CheckIn,
                reference: today,
                metadata: { date: today, base: baseCheckinPoints, membershipBonus: membership.checkinBonus, membershipLevel: membership.level },
            });
            return { ...result, date: today, checkinPoints, baseCheckinPoints, membershipBonus: membership.checkinBonus, membershipLevel: membership.level };
        });
    }
    async consume(userId, mode, requestId, system = 'standard') {
        const baseCost = this.costFor(mode);
        if (baseCost === 0) {
            const user = await this.findUser(userId);
            return {
                mode,
                cost: 0,
                amount: 0,
                balance: user.points,
                transactionId: 0,
            };
        }
        const type = mode === 'full'
            ? point_transaction_entity_1.PointTransactionType.AiInterpretFull
            : point_transaction_entity_1.PointTransactionType.AiInterpretQuick;
        const reference = requestId?.trim() || null;
        const today = this.today();
        return this.dataSource.transaction(async (manager) => {
            const user = await this.lockUser(manager, userId);
            const cost = this.costFor(mode, system, !!user.emailVerifiedAt);
            if (reference) {
                const existing = await manager.getRepository(point_transaction_entity_1.PointTransactionEntity).findOne({
                    where: { userId, type, reference },
                });
                if (existing) {
                    return {
                        mode,
                        cost,
                        amount: existing.amount,
                        balance: existing.balanceAfter,
                        transactionId: existing.id,
                        alreadyProcessed: true,
                    };
                }
            }
            if (mode === "quick" || mode === "full") {
                const membership = await membership_util_1.getMembershipState(manager, userId, today);
                if (membership.active) {
                    const quotaKey = reference || ("auto-" + Date.now() + "-" + Math.random().toString(36).slice(2, 8));
                    const free = await membership_util_1.consumeFreeQuota(manager, userId, today, quotaKey, membership);
                    if (free.consumed) {
                        return {
                            mode,
                            cost: 0,
                            amount: 0,
                            balance: Number(user.points),
                            transactionId: 0,
                            alreadyProcessed: !!free.duplicate,
                            freeQuota: true,
                            membershipFree: true,
                            membershipLevel: membership.level,
                            dailyFreeLimit: free.limit,
                            dailyFreeUsed: free.used,
                            dailyFreeRemaining: Math.max(0, free.limit - free.used),
                        };
                    }
                }
            }
            if (Number(user.points) < cost) {
                throw new common_1.HttpException({
                    statusCode: common_1.HttpStatus.PAYMENT_REQUIRED,
                    error: 'Insufficient points',
                    errors: {
                        points: 'insufficientPoints',
                        required: cost,
                        balance: Number(user.points),
                    },
                }, common_1.HttpStatus.PAYMENT_REQUIRED);
            }
            const result = await this.applyChange(manager, user, -cost, {
                type,
                reference,
                metadata: {
                    mode,
                    system,
                    requestId: reference,
                    cost,
                },
            });
            return { ...result, mode, cost };
        });
    }
    async consumeMusicSearch(userId, keyword, requestId) {
        const s = this.settings();
        const cost = Number(s.musicSearchCost ?? 300);
        const today = this.today();
        const idempotencyKey = (requestId || '').trim().slice(0, 64);
        const suffix = idempotencyKey || `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
        const reference = `music-search:${suffix}`.slice(0, 96);
        return this.dataSource.transaction(async (manager) => {
            const user = await this.lockUser(manager, userId);
            const repo = manager.getRepository(point_transaction_entity_1.PointTransactionEntity);
            if (idempotencyKey) {
                const existing = await repo.findOne({
                    where: {
                        userId,
                        type: point_transaction_entity_1.PointTransactionType.MusicSearch,
                        reference,
                    },
                });
                if (existing) {
                    return {
                        amount: existing.amount,
                        balance: existing.balanceAfter,
                        transactionId: existing.id,
                        alreadyProcessed: true,
                        cost,
                    };
                }
            }
            if (Number(user.points) < cost) {
                throw new common_1.HttpException({
                    statusCode: common_1.HttpStatus.PAYMENT_REQUIRED,
                    error: 'Insufficient points',
                    message: `积分不足，搜索音乐需消耗 ${cost} 积分`,
                    errors: {
                        points: 'insufficientPoints',
                        required: cost,
                        balance: Number(user.points),
                    },
                }, common_1.HttpStatus.PAYMENT_REQUIRED);
            }
            const result = await this.applyChange(manager, user, -cost, {
                type: point_transaction_entity_1.PointTransactionType.MusicSearch,
                reference,
                metadata: {
                    reason: '音乐搜索',
                    keyword: (keyword || '').trim().slice(0, 120) || null,
                    date: today,
                    cost,
                    requestId: idempotencyKey || null,
                },
            });
            return { ...result, cost };
        });
    }
    async refundMusicSearch(userId, requestId, reason) {
        const idempotencyKey = (requestId || '').trim().slice(0, 64);
        if (!idempotencyKey) return { refunded: false };
        const chargeRef = `music-search:${idempotencyKey}`.slice(0, 96);
        const refundRef = `refund:music-search:${idempotencyKey}`.slice(0, 96);
        return this.dataSource.transaction(async (manager) => {
            const user = await this.lockUser(manager, userId);
            const repo = manager.getRepository(point_transaction_entity_1.PointTransactionEntity);
            const orig = await repo.findOne({
                where: {
                    userId,
                    type: point_transaction_entity_1.PointTransactionType.MusicSearch,
                    reference: chargeRef,
                },
            });
            if (!orig) return { refunded: false, balance: Number(user.points) };
            const existingRefund = await repo.findOne({
                where: {
                    userId,
                    type: point_transaction_entity_1.PointTransactionType.MusicSearchRefund,
                    reference: refundRef,
                },
            });
            if (existingRefund) {
                return { refunded: true, alreadyProcessed: true, balance: existingRefund.balanceAfter };
            }
            let refundAmount = Math.abs(Number(orig.amount || 0));
            const conversions = await manager.query('SELECT id, reference FROM point_transaction WHERE "userId" = $1 AND id > $2 AND reference IN ($3, $4) ORDER BY id', [userId, orig.id, 't59v2-rescale-1to1', 't61-rescale-1to100']);
            for (const conversion of conversions) {
                refundAmount = conversion.reference === 't61-rescale-1to100'
                    ? Math.round(refundAmount * 100 * 100) / 100
                    : Math.ceil(refundAmount * 0.3 * 100 - 0.0000001) / 100;
            }
            if (refundAmount <= 0) return { refunded: false, balance: Number(user.points) };
            const result = await this.applyChange(manager, user, refundAmount, {
                type: point_transaction_entity_1.PointTransactionType.MusicSearchRefund,
                reference: refundRef,
                metadata: {
                    reason: (reason || '音乐搜索上游异常退还').slice(0, 120),
                    originalTransactionId: orig.id,
                    requestId: idempotencyKey,
                },
            });
            return { ...result, refunded: true };
        });
    }
    async applyChange(manager, user, amount, options) {
        const nextBalance = Number(user.points) + Number(amount);
        if (nextBalance < 0) {
            throw new common_1.HttpException({
                statusCode: common_1.HttpStatus.PAYMENT_REQUIRED,
                error: 'Insufficient points',
                errors: { points: 'insufficientPoints' },
            }, common_1.HttpStatus.PAYMENT_REQUIRED);
        }
        user.points = nextBalance;
        await manager.getRepository(user_entity_1.UserEntity).save(user);
        const transaction = await manager.getRepository(point_transaction_entity_1.PointTransactionEntity).save({
            userId: user.id,
            amount,
            type: options.type,
            reference: options.reference,
            balanceAfter: nextBalance,
            metadata: options.metadata ?? null,
        });
        return {
            amount,
            balance: nextBalance,
            transactionId: transaction.id,
        };
    }
    async lockUser(manager, userId) {
        const user = await manager
            .getRepository(user_entity_1.UserEntity)
            .createQueryBuilder('user')
            .setLock('pessimistic_write')
            .where('user.id = :userId', { userId })
            .getOne();
        if (!user) {
            throw new common_1.NotFoundException({ errors: { user: 'userNotFound' } });
        }
        return user;
    }
    async findUser(userId) {
        const user = await this.dataSource.getRepository(user_entity_1.UserEntity).findOne({
            where: { id: userId },
        });
        if (!user) {
            throw new common_1.NotFoundException({ errors: { user: 'userNotFound' } });
        }
        return user;
    }
    today() {
        const timeZone = this.configService.getOrThrow('rewards.timeZone', {
            infer: true,
        });
        const parts = new Intl.DateTimeFormat('en-CA', {
            timeZone,
            year: 'numeric',
            month: '2-digit',
            day: '2-digit',
        }).formatToParts(new Date());
        const value = (type) => parts.find((part) => part.type === type)?.value ?? '';
        return `${value('year')}-${value('month')}-${value('day')}`;
    }
};
exports.RewardsService = RewardsService;
exports.RewardsService = RewardsService = __decorate([
    (0, common_1.Injectable)(),
    __param(2, (0, typeorm_1.InjectRepository)(point_transaction_entity_1.PointTransactionEntity)),
    __metadata("design:paramtypes", [typeorm_2.DataSource,
        config_1.ConfigService,
        typeorm_2.Repository])
], RewardsService);
//# sourceMappingURL=rewards.service.js.map