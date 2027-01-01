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
exports.AdminController = void 0;
const common_1 = require("@nestjs/common");
const passport_1 = require("@nestjs/passport");
const swagger_1 = require("@nestjs/swagger");
const roles_decorator_1 = require("../roles/roles.decorator");
const roles_enum_1 = require("../roles/roles.enum");
const roles_guard_1 = require("../roles/roles.guard");
const adjust_points_dto_1 = require("./dto/adjust-points.dto");
const create_redemption_code_dto_1 = require("./dto/create-redemption-code.dto");
const redemption_service_1 = require("./redemption.service");
const rewards_settings_1 = require("./rewards-settings");
let AdminController = class AdminController {
    constructor(redemptionService) {
        this.redemptionService = redemptionService;
    }
    stats() {
        return this.redemptionService.stats();
    }
    users(limit, offset, q) {
        return this.redemptionService.listUsers(limit ? Number(limit) : 50, offset ? Number(offset) : 0, q || '');
    }
    adjustPoints(id, dto) {
        return this.redemptionService.adjustPoints(Number(id), dto.amount, dto.note);
    }
    userDetail(id) {
        return this.redemptionService.getUser(Number(id));
    }
    setUserStatus(id, body) {
        return this.redemptionService.setUserStatus(Number(id), body?.status);
    }
    deleteUser(id) {
        return this.redemptionService.deleteUser(Number(id));
    }
    resetUserPassword(id, body) {
        return this.redemptionService.resetUserPassword(Number(id), body?.password);
    }
    verifyUserEmail(id) {
        return this.redemptionService.verifyUserEmail(Number(id));
    }
    approveUser(id, request) {
        return this.redemptionService.approveUser(Number(id), request.user?.id);
    }
    rejectUser(id, request) {
        return this.redemptionService.rejectUser(Number(id), request.user?.id);
    }
    banUser(id, body) {
        return this.redemptionService.banUser(Number(id), body?.reason);
    }
    unbanUser(id) {
        return this.redemptionService.unbanUser(Number(id));
    }
    setUserMembership(id, body) {
        return this.redemptionService.setUserMembership(Number(id), body || {});
    }
    codes(limit, offset, active) {
        const activeFilter = active === 'true' ? true : active === 'false' ? false : undefined;
        return this.redemptionService.listCodes(limit ? Number(limit) : 50, offset ? Number(offset) : 0, activeFilter);
    }
    createCodes(request, dto) {
        return this.redemptionService.createCodes(Number(request.user.id), dto);
    }
    setCodeActive(id, body) {
        return this.redemptionService.setActive(Number(id), body?.active !== false);
    }
    deleteCode(id) {
        return this.redemptionService.deleteCode(Number(id));
    }
    getRewardSettings() {
        return rewards_settings_1.read();
    }
    updateRewardSettings(body) {
        return rewards_settings_1.write(body || {});
    }
};
exports.AdminController = AdminController;
__decorate([
    (0, common_1.Get)('stats'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", []),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "stats", null);
__decorate([
    (0, common_1.Get)('users'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Query)('limit')),
    __param(1, (0, common_1.Query)('offset')),
    __param(2, (0, common_1.Query)('q')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, String, String]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "users", null);
__decorate([
    (0, common_1.Post)('users/:id/points'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, adjust_points_dto_1.AdjustPointsDto]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "adjustPoints", null);
__decorate([
    (0, common_1.Get)('users/:id'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "userDetail", null);
__decorate([
    (0, common_1.Patch)('users/:id/status'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, Object]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "setUserStatus", null);
__decorate([
    (0, common_1.Delete)('users/:id'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "deleteUser", null);
__decorate([
    (0, common_1.Post)('users/:id/password'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, Object]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "resetUserPassword", null);
__decorate([
    (0, common_1.Post)('users/:id/verify-email'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "verifyUserEmail", null);
__decorate([
    (0, common_1.Post)('users/:id/approve'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __param(1, (0, common_1.Request)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, Object]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "approveUser", null);
__decorate([
    (0, common_1.Post)('users/:id/reject'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __param(1, (0, common_1.Request)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, Object]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "rejectUser", null);
__decorate([
    (0, common_1.Post)('users/:id/ban'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, Object]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "banUser", null);
__decorate([
    (0, common_1.Post)('users/:id/unban'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "unbanUser", null);
__decorate([
    (0, common_1.Post)("users/:id/membership"),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)("id")),
    __param(1, (0, common_1.Body)()),
    __metadata("design:paramtypes", [String, Object]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "setUserMembership", null);
__decorate([
    (0, common_1.Get)('redemption-codes'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Query)('limit')),
    __param(1, (0, common_1.Query)('offset')),
    __param(2, (0, common_1.Query)('active')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, String, String]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "codes", null);
__decorate([
    (0, common_1.Post)('redemption-codes'),
    (0, common_1.HttpCode)(common_1.HttpStatus.CREATED),
    __param(0, (0, common_1.Request)()),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object, create_redemption_code_dto_1.CreateRedemptionCodesDto]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "createCodes", null);
__decorate([
    (0, common_1.Patch)('redemption-codes/:id'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __param(1, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String, Object]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "setCodeActive", null);
__decorate([
    (0, common_1.Delete)('redemption-codes/:id'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Param)('id')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "deleteCode", null);

__decorate([
    (0, common_1.Get)('settings/rewards'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", []),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "getRewardSettings", null);
__decorate([
    (0, common_1.Patch)('settings/rewards'),
    (0, common_1.HttpCode)(common_1.HttpStatus.OK),
    __param(0, (0, common_1.Body)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object]),
    __metadata("design:returntype", void 0)
], AdminController.prototype, "updateRewardSettings", null);

exports.AdminController = AdminController = __decorate([
    (0, swagger_1.ApiBearerAuth)(),
    (0, roles_decorator_1.Roles)(roles_enum_1.RoleEnum.admin),
    (0, common_1.UseGuards)((0, passport_1.AuthGuard)('jwt'), roles_guard_1.RolesGuard),
    (0, swagger_1.ApiTags)('Admin'),
    (0, common_1.Controller)({
        path: 'admin',
        version: '1',
    }),
    __metadata("design:paramtypes", [redemption_service_1.RedemptionService])
], AdminController);
//# sourceMappingURL=admin.controller.js.map