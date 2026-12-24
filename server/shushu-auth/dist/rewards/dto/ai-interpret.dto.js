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
exports.AiInterpretDto = void 0;
const swagger_1 = require("@nestjs/swagger");
const class_validator_1 = require("class-validator");
class AiInterpretDto {
}
__decorate([
    (0, swagger_1.ApiPropertyOptional)({
        enum: ['standard', 'ziwei', 'heming'],
        description: '计价体系：标准 / 紫微 / 合盘',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsIn)(['standard', 'ziwei', 'heming']),
    __metadata("design:type", String)
], AiInterpretDto.prototype, "system", void 0);
exports.AiInterpretDto = AiInterpretDto;
__decorate([
    (0, swagger_1.ApiProperty)({
        enum: ['chart', 'local', 'quick', 'full'],
        example: 'quick',
        description: 'local 免费；quick 扣 5 分；full 扣 10 分',
    }),
    (0, class_validator_1.IsIn)(['chart', 'local', 'quick', 'full']),
    __metadata("design:type", String)
], AiInterpretDto.prototype, "mode", void 0);
__decorate([
    (0, swagger_1.ApiPropertyOptional)({
        description: '客户端生成的幂等请求 ID，重试不会重复扣分',
        maxLength: 64,
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsString)(),
    (0, class_validator_1.MaxLength)(64),
    __metadata("design:type", String)
], AiInterpretDto.prototype, "requestId", void 0);
//# sourceMappingURL=ai-interpret.dto.js.map