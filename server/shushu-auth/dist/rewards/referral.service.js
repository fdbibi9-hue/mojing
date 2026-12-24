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
var ReferralService_1;
Object.defineProperty(exports, "__esModule", { value: true });
exports.ReferralService = void 0;
const common_1 = require("@nestjs/common");
const config_1 = require("@nestjs/config");
const typeorm_1 = require("typeorm");
const user_entity_1 = require("../users/infrastructure/persistence/relational/entities/user.entity");
const invite_code_entity_1 = require("./entities/invite-code.entity");
const point_transaction_entity_1 = require("./entities/point-transaction.entity");
const rewards_service_1 = require("./rewards.service");
let ReferralService = ReferralService_1 = class ReferralService {
    constructor(dataSource, configService, rewardsService) {
        this.dataSource = dataSource;
        this.configService = configService;
        this.rewardsService = rewardsService;
        this.logger = new common_1.Logger(ReferralService_1.name);
    }
    async rewardOnEmailConfirmed(userId) {
        return this.dataSource.transaction(async (manager) => {
            const invitee = await this.lockUser(manager, userId);
            if (!invitee ||
                !invitee.referredByUserId ||
                invitee.referralRewardedAt) {
                return { rewarded: false };
            }
            const inviter = await this.lockUser(manager, invitee.referredByUserId);
            if (!inviter) {
                this.logger.warn(`Referral skipped: inviter ${invitee.referredByUserId} no longer exists`);
                return { rewarded: false };
            }
            const bonus = this.configService.getOrThrow('rewards.referralBonus', {
                infer: true,
            });
            await this.rewardsService.applyChange(manager, inviter, bonus, {
                type: point_transaction_entity_1.PointTransactionType.ReferralBonus,
                reference: `referral:inviter:${invitee.id}`,
                metadata: { role: 'inviter', inviteeId: invitee.id },
            });
            await this.rewardsService.applyChange(manager, invitee, bonus, {
                type: point_transaction_entity_1.PointTransactionType.ReferralBonus,
                reference: `referral:invitee:${invitee.id}`,
                metadata: { role: 'invitee', inviterId: inviter.id },
            });
            invitee.referralRewardedAt = new Date();
            await manager.getRepository(user_entity_1.UserEntity).save(invitee);
            if (invitee.referredByInviteCodeId) {
                await manager
                    .getRepository(invite_code_entity_1.InviteCodeEntity)
                    .increment({ id: invitee.referredByInviteCodeId }, 'usedCount', 1);
            }
            return { rewarded: true, bonus, inviterId: inviter.id };
        });
    }
    async lockUser(manager, userId) {
        return manager
            .getRepository(user_entity_1.UserEntity)
            .createQueryBuilder('user')
            .setLock('pessimistic_write')
            .where('user.id = :userId', { userId })
            .getOne();
    }
};
exports.ReferralService = ReferralService;
exports.ReferralService = ReferralService = ReferralService_1 = __decorate([
    (0, common_1.Injectable)(),
    __metadata("design:paramtypes", [typeorm_1.DataSource,
        config_1.ConfigService,
        rewards_service_1.RewardsService])
], ReferralService);
//# sourceMappingURL=referral.service.js.map