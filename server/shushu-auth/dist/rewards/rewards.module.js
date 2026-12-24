"use strict";
var __decorate = (this && this.__decorate) || function (decorators, target, key, desc) {
    var c = arguments.length, r = c < 3 ? target : desc === null ? desc = Object.getOwnPropertyDescriptor(target, key) : desc, d;
    if (typeof Reflect === "object" && typeof Reflect.decorate === "function") r = Reflect.decorate(decorators, target, key, desc);
    else for (var i = decorators.length - 1; i >= 0; i--) if (d = decorators[i]) r = (c < 3 ? d(r) : c > 3 ? d(target, key, r) : d(target, key)) || r;
    return c > 3 && r && Object.defineProperty(target, key, r), r;
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.RewardsModule = void 0;
const common_1 = require("@nestjs/common");
const typeorm_1 = require("@nestjs/typeorm");
const user_entity_1 = require("../users/infrastructure/persistence/relational/entities/user.entity");
const invite_code_entity_1 = require("./entities/invite-code.entity");
const point_transaction_entity_1 = require("./entities/point-transaction.entity");
const redemption_code_entity_1 = require("./entities/redemption-code.entity");
const invite_code_service_1 = require("./invite-code.service");
const referral_service_1 = require("./referral.service");
const rewards_controller_1 = require("./rewards.controller");
const rewards_service_1 = require("./rewards.service");
const redemption_service_1 = require("./redemption.service");
const admin_controller_1 = require("./admin.controller");
const admin_seed_service_1 = require("./admin-seed.service");
const users_module_1 = require("../users/users.module");
let RewardsModule = class RewardsModule {
};
exports.RewardsModule = RewardsModule;
exports.RewardsModule = RewardsModule = __decorate([
    (0, common_1.Module)({
        imports: [
            users_module_1.UsersModule,
            typeorm_1.TypeOrmModule.forFeature([
                user_entity_1.UserEntity,
                invite_code_entity_1.InviteCodeEntity,
                point_transaction_entity_1.PointTransactionEntity,
                redemption_code_entity_1.RedemptionCodeEntity,
            ]),
        ],
        controllers: [rewards_controller_1.RewardsController, rewards_controller_1.ReferralPublicController, admin_controller_1.AdminController],
        providers: [
            rewards_service_1.RewardsService,
            invite_code_service_1.InviteCodeService,
            referral_service_1.ReferralService,
            redemption_service_1.RedemptionService,
            admin_seed_service_1.AdminSeedService,
        ],
        exports: [rewards_service_1.RewardsService, invite_code_service_1.InviteCodeService, referral_service_1.ReferralService, redemption_service_1.RedemptionService],
    })
], RewardsModule);
//# sourceMappingURL=rewards.module.js.map