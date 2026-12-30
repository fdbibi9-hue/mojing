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
exports.ReferralPublicController = exports.RewardsController = void 0;
const common_1 = require("@nestjs/common");
const passport_1 = require("@nestjs/passport");
const swagger_1 = require("@nestjs/swagger");
const ai_interpret_dto_1 = require("./dto/ai-interpret.dto");
const music_search_dto_1 = require("./dto/music-search.dto");
const redeem_code_dto_1 = require("./dto/redeem-code.dto");
const redemption_service_1 = require("./redemption.service");
const invite_code_service_1 = require("./invite-code.service");
const rewards_service_1 = require("./rewards.service");
let RewardsController = class RewardsController {
    constructor(rewardsService, inviteCodeService, redemptionService) {
        this.rewardsService = rewardsService;
        this.inviteCodeService = inviteCodeService;
        this.redemptionService = redemptionService;
    }
    summary(request) {
        return this.rewardsService.summary(Number(request.user.id));
    }
    checkIn(request) {
        return this.rewardsService.checkIn(Number(request.user.id));
    }
    ledger(request, limit) {
        return this.rewardsService.ledger(Number(request.user.id), limit ? Number(limit) : 30);
    }
    async aiInterpret(request, dto) {
        const result = await this.rewardsService.consume(Number(request.user.id), dto.mode, dto.requestId, dto.system || 'standard');
        return { ...result, authorized: true };
    }
    async musicSearch(request, dto) {
        const result = await this.rewardsService.consumeMusicSearch(Number(request.user.id), dto?.keyword, dto?.requestId);
        return { ...result, authorized: true };
    }
    async musicSearchRefund(request, dto) {
        return this.rewardsService.refundMusicSearch(Number(request.user.id), dto?.requestId, dto?.reason);
    }
    redeem(request, dto) {
        return this.redemptionService.redeem(Number(request.user.id), dto.code);
    }
    async myReferral(request) {
        const invite = await this.inviteCodeService.findMine(Number(request.user.id));
        const summary = await this.rewardsService.summary(Number(request.user.id));
        return {
            code: invite.code,
            usedCount: invite.usedCount,
            active: invite.active,
            bonus: summary.referralBonus,
        };
    }
};
exports.RewardsController = RewardsController;
__decorate([
    (0, common_1.Get)(),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    (0, swagger_1.ApiOkResponse)({ description: '积分余额、今日签到状态与解读价目' }),
    __param(0, (0, common_1.Request)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object]),
    __metadata("design:returntype", void 0)
], RewardsController.prototype, "summary", null);
__decorate([
    (0, common_1.Post)('check-in'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    (0, swagger_1.ApiOkResponse)({ description: '签到成功，默认加 30 分；每日只能一次' }),
    __param(0, (0, common_1.Request)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object]),
    __metadata("design:returntype", void 0)
], RewardsController.prototype, "checkIn", null);
__decorate([
    (0, common_1.Get)('ledger'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    (0, swagger_1.ApiQuery)({ name: 'limit', required: false, example: 30 }),
    __param(0, (0, common_1.Request)()),
    __param(1, (0, common_1.Query)('limit')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object, String]),
    __metadata("design:returntype", void 0)
], RewardsController.prototype, "ledger", null);
__decorate([
    (0, common_1.Post)('ai-interpret'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    (0, swagger_1.ApiOkResponse)({
        description: 'AI 解读配额校验与扣分。local 不扣分，quick 扣 5 分，full 扣 10 分；成功后返回 authorized=true。',
    }),
    __param(0, (0, common_1.Request)()),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object, ai_interpret_dto_1.AiInterpretDto]),
    __metadata("design:returntype", Promise)
], RewardsController.prototype, "aiInterpret", null);
__decorate([
    (0, common_1.Post)('music-search'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Request)()),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object, music_search_dto_1.MusicSearchDto]),
    __metadata("design:returntype", Promise)
], RewardsController.prototype, "musicSearch", null);
__decorate([
    (0, common_1.Post)('music-search-refund'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Request)()),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object, music_search_dto_1.MusicSearchDto]),
    __metadata("design:returntype", Promise)
], RewardsController.prototype, "musicSearchRefund", null);
__decorate([
    (0, common_1.Post)('redeem'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    (0, swagger_1.ApiOkResponse)({ description: '使用运营后台生成的积分兑换码' }),
    __param(0, (0, common_1.Request)()),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object, redeem_code_dto_1.RedeemCodeDto]),
    __metadata("design:returntype", void 0)
], RewardsController.prototype, "redeem", null);
__decorate([
    (0, common_1.Get)('referral'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    (0, swagger_1.ApiOkResponse)({ description: '我的邀请码与已成功邀请人数' }),
    __param(0, (0, common_1.Request)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object]),
    __metadata("design:returntype", Promise)
], RewardsController.prototype, "myReferral", null);
exports.RewardsController = RewardsController = __decorate([
    (0, swagger_1.ApiTags)('Rewards'),
    (0, swagger_1.ApiBearerAuth)(),
    (0, common_1.UseGuards)((0, passport_1.AuthGuard)('jwt')),
    (0, common_1.Controller)({
        path: 'rewards',
        version: '1',
    }),
    __metadata("design:paramtypes", [rewards_service_1.RewardsService,
        invite_code_service_1.InviteCodeService,
        redemption_service_1.RedemptionService])
], RewardsController);
let ReferralPublicController = class ReferralPublicController {
    constructor(inviteCodeService) {
        this.inviteCodeService = inviteCodeService;
    }
    async validate(code) {
        const invite = await this.inviteCodeService.validate(code || '');
        return { valid: true, code: invite.code };
    }
};
exports.ReferralPublicController = ReferralPublicController;
__decorate([
    (0, common_1.Get)('validate'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    (0, swagger_1.ApiQuery)({ name: 'code', required: true, example: 'SHUSHU2026' }),
    (0, swagger_1.ApiOkResponse)({ description: '注册前校验邀请码是否可用' }),
    __param(0, (0, common_1.Query)('code')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", Promise)
], ReferralPublicController.prototype, "validate", null);
exports.ReferralPublicController = ReferralPublicController = __decorate([
    (0, swagger_1.ApiTags)('Referral'),
    (0, common_1.Controller)({
        path: 'referrals',
        version: '1',
    }),
    __metadata("design:paramtypes", [invite_code_service_1.InviteCodeService])
], ReferralPublicController);
//# sourceMappingURL=rewards.controller.js.map