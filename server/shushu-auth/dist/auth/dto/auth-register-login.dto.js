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
Object.defineProperty(exports, "__esModule", { value: true });
exports.AuthRegisterLoginDto = void 0;
const swagger_1 = require("@nestjs/swagger");
const class_validator_1 = require("class-validator");
const class_transformer_1 = require("class-transformer");
const lower_case_transformer_1 = require("../../utils/transformers/lower-case.transformer");
const emptyToUndefined = ({ value }) => (value === '' || value === null ? undefined : value);
class AuthRegisterLoginDto {
}
exports.AuthRegisterLoginDto = AuthRegisterLoginDto;
__decorate([
    (0, swagger_1.ApiProperty)({ example: 'test1@example.com', type: String }),
    (0, class_transformer_1.Transform)(lower_case_transformer_1.lowerCaseTransformer),
    (0, class_validator_1.IsEmail)(),
    __metadata("design:type", String)
], AuthRegisterLoginDto.prototype, "email", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ example: 'StrongPass123', minLength: 8, maxLength: 72 }),
    (0, class_validator_1.MinLength)(8),
    (0, class_validator_1.MaxLength)(72),
    __metadata("design:type", String)
], AuthRegisterLoginDto.prototype, "password", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        description: '注册邀请码；由老用户分享，或使用 BOOTSTRAP_INVITE_CODE',
        example: 'SHU7K2M9Q',
    }),
    (0, class_transformer_1.Transform)(({ value }) => typeof value === 'string' ? value.trim().toUpperCase() : value),
    (0, class_validator_1.IsNotEmpty)(),
    (0, class_validator_1.Matches)(/^[A-Z0-9-]{4,32}$/, { message: 'inviteCode format is invalid' }),
    __metadata("design:type", String)
], AuthRegisterLoginDto.prototype, "inviteCode", void 0);
__decorate([
    (0, swagger_1.ApiPropertyOptional)({ example: '123456', description: '旧客户端兼容：邮箱验证码（6 位数字）。新客户端不传此字段，改传 captchaToken + captchaAnswer' }),
    (0, class_transformer_1.Transform)(emptyToUndefined),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsString)(),
    (0, class_validator_1.Matches)(/^\d{6}$/, { message: 'emailCode format is invalid' }),
    __metadata("design:type", String)
], AuthRegisterLoginDto.prototype, "code", void 0);
__decorate([
    (0, swagger_1.ApiPropertyOptional)({ description: '服务端人机验证挑战 token（GET /auth/captcha 获取），传了即走免邮箱验证码注册' }),
    (0, class_transformer_1.Transform)(emptyToUndefined),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsString)(),
    (0, class_validator_1.Length)(20, 1024),
    __metadata("design:type", String)
], AuthRegisterLoginDto.prototype, "captchaToken", void 0);
__decorate([
    (0, swagger_1.ApiPropertyOptional)({ description: '人机验证算术题答案', example: '12' }),
    (0, class_transformer_1.Transform)(emptyToUndefined),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsString)(),
    (0, class_validator_1.Length)(1, 16),
    __metadata("design:type", String)
], AuthRegisterLoginDto.prototype, "captchaAnswer", void 0);
__decorate([
    (0, swagger_1.ApiPropertyOptional)({ example: 'zhbr' }),
    (0, class_transformer_1.Transform)(({ value }) => (typeof value === 'string' ? (value.trim() || undefined) : value)),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsString)(),
    (0, class_validator_1.Length)(2, 24),
    __metadata("design:type", String)
], AuthRegisterLoginDto.prototype, "username", void 0);
__decorate([
    (0, swagger_1.ApiPropertyOptional)({ example: 'John' }),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Object)
], AuthRegisterLoginDto.prototype, "firstName", void 0);
__decorate([
    (0, swagger_1.ApiPropertyOptional)({ example: 'Doe' }),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Object)
], AuthRegisterLoginDto.prototype, "lastName", void 0);
//# sourceMappingURL=auth-register-login.dto.js.map
