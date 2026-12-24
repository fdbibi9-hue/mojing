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
Object.defineProperty(exports, "__esModule", { value: true });
const config_1 = require("@nestjs/config");
const class_validator_1 = require("class-validator");
const validate_config_1 = __importDefault(require("../../utils/validate-config"));
class EnvironmentVariablesValidator {
}
__decorate([
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(0),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Number)
], EnvironmentVariablesValidator.prototype, "DEFAULT_POINTS", void 0);
__decorate([
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(0),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Number)
], EnvironmentVariablesValidator.prototype, "CHECKIN_POINTS", void 0);
__decorate([
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(0),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Number)
], EnvironmentVariablesValidator.prototype, "REFERRAL_BONUS", void 0);
__decorate([
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(0),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Number)
], EnvironmentVariablesValidator.prototype, "QUICK_INTERPRET_COST", void 0);
__decorate([
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(0),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Number)
], EnvironmentVariablesValidator.prototype, "FULL_INTERPRET_COST", void 0);
__decorate([
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(0),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Number)
], EnvironmentVariablesValidator.prototype, "MUSIC_DOWNLOAD_COST", void 0);
__decorate([
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(1),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Number)
], EnvironmentVariablesValidator.prototype, "MUSIC_DOWNLOAD_DAILY_LIMIT", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "BOOTSTRAP_INVITE_CODE", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "REWARDS_TIMEZONE", void 0);
exports.default = (0, config_1.registerAs)('rewards', () => {
    (0, validate_config_1.default)(process.env, EnvironmentVariablesValidator);
    return {
        defaultPoints: process.env.DEFAULT_POINTS
            ? parseInt(process.env.DEFAULT_POINTS, 10)
            : 10,
        checkinPoints: process.env.CHECKIN_POINTS
            ? parseInt(process.env.CHECKIN_POINTS, 10)
            : 30,
        referralBonus: process.env.REFERRAL_BONUS
            ? parseInt(process.env.REFERRAL_BONUS, 10)
            : 100,
        quickInterpretCost: process.env.QUICK_INTERPRET_COST
            ? parseInt(process.env.QUICK_INTERPRET_COST, 10)
            : 5,
        fullInterpretCost: process.env.FULL_INTERPRET_COST
            ? parseInt(process.env.FULL_INTERPRET_COST, 10)
            : 10,
        musicDownloadCost: process.env.MUSIC_DOWNLOAD_COST
            ? parseInt(process.env.MUSIC_DOWNLOAD_COST, 10)
            : 100,
        musicDownloadDailyLimit: process.env.MUSIC_DOWNLOAD_DAILY_LIMIT
            ? parseInt(process.env.MUSIC_DOWNLOAD_DAILY_LIMIT, 10)
            : 1,
        bootstrapInviteCode: process.env.BOOTSTRAP_INVITE_CODE?.trim(),
        timeZone: process.env.REWARDS_TIMEZONE || 'Asia/Shanghai',
    };
});
//# sourceMappingURL=rewards.config.js.map