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
const common_1 = require("@nestjs/common");
const class_validator_1 = require("class-validator");
const validate_config_1 = __importDefault(require("../../utils/validate-config"));
const PLACEHOLDER_SECRETS = {
    AUTH_JWT_SECRET: 'secret',
    AUTH_REFRESH_SECRET: 'secret_for_refresh',
    AUTH_FORGOT_SECRET: 'secret_for_forgot',
    AUTH_CONFIRM_EMAIL_SECRET: 'secret_for_confirm_email',
};
function checkPlaceholderSecrets() {
    const placeholders = Object.entries(PLACEHOLDER_SECRETS)
        .filter(([envVar, placeholder]) => process.env[envVar] === placeholder)
        .map(([envVar]) => envVar);
    if (placeholders.length === 0) {
        return;
    }
    const message = `${placeholders.join(', ')} still use the placeholder values from env-example. Generate strong secrets before deploying (see "Configure Auth" in docs/auth.md).`;
    if (process.env.NODE_ENV === 'production') {
        throw new Error(message);
    }
    new common_1.Logger('AuthConfig').warn(message);
}
class EnvironmentVariablesValidator {
}
__decorate([
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_JWT_SECRET", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_JWT_TOKEN_EXPIRES_IN", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_REFRESH_SECRET", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_REFRESH_TOKEN_EXPIRES_IN", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_FORGOT_SECRET", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_FORGOT_TOKEN_EXPIRES_IN", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_CONFIRM_EMAIL_SECRET", void 0);
__decorate([
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_CONFIRM_EMAIL_TOKEN_EXPIRES_IN", void 0);
__decorate([
    (0, class_validator_1.IsBooleanString)(),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", String)
], EnvironmentVariablesValidator.prototype, "AUTH_UNIFORM_ERRORS", void 0);
exports.default = (0, config_1.registerAs)('auth', () => {
    (0, validate_config_1.default)(process.env, EnvironmentVariablesValidator);
    checkPlaceholderSecrets();
    return {
        secret: process.env.AUTH_JWT_SECRET,
        expires: process.env.AUTH_JWT_TOKEN_EXPIRES_IN,
        refreshSecret: process.env.AUTH_REFRESH_SECRET,
        refreshExpires: process.env.AUTH_REFRESH_TOKEN_EXPIRES_IN,
        forgotSecret: process.env.AUTH_FORGOT_SECRET,
        forgotExpires: process.env.AUTH_FORGOT_TOKEN_EXPIRES_IN,
        confirmEmailSecret: process.env.AUTH_CONFIRM_EMAIL_SECRET,
        confirmEmailExpires: process.env
            .AUTH_CONFIRM_EMAIL_TOKEN_EXPIRES_IN,
        uniformErrors: process.env.AUTH_UNIFORM_ERRORS === 'true',
    };
});
//# sourceMappingURL=auth.config.js.map