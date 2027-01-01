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
exports.RedemptionCodeEntity = void 0;
const typeorm_1 = require("typeorm");
const relational_entity_helper_1 = require("../../utils/relational-entity-helper");
const user_entity_1 = require("../../users/infrastructure/persistence/relational/entities/user.entity");
let RedemptionCodeEntity = class RedemptionCodeEntity extends relational_entity_helper_1.EntityRelationalHelper {
};
exports.RedemptionCodeEntity = RedemptionCodeEntity;
__decorate([
    (0, typeorm_1.PrimaryGeneratedColumn)(),
    __metadata("design:type", Number)
], RedemptionCodeEntity.prototype, "id", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: String, length: 40 }),
    __metadata("design:type", String)
], RedemptionCodeEntity.prototype, "code", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int' }),
    __metadata("design:type", Number)
], RedemptionCodeEntity.prototype, "points", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'boolean', default: true }),
    __metadata("design:type", Boolean)
], RedemptionCodeEntity.prototype, "active", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int', default: 0 }),
    __metadata("design:type", Number)
], RedemptionCodeEntity.prototype, "usedCount", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int', nullable: true }),
    __metadata("design:type", Object)
], RedemptionCodeEntity.prototype, "maxUses", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'timestamptz', nullable: true }),
    __metadata("design:type", Object)
], RedemptionCodeEntity.prototype, "expiresAt", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: String, length: 200, nullable: true }),
    __metadata("design:type", Object)
], RedemptionCodeEntity.prototype, "note", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: "int", default: 0 }),
    __metadata("design:type", Number)
], RedemptionCodeEntity.prototype, "vipDays", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: "smallint", default: 1 }),
    __metadata("design:type", Number)
], RedemptionCodeEntity.prototype, "vipLevel", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int', nullable: true }),
    __metadata("design:type", Object)
], RedemptionCodeEntity.prototype, "createdByUserId", void 0);
__decorate([
    (0, typeorm_1.ManyToOne)(() => user_entity_1.UserEntity, { nullable: true, onDelete: 'SET NULL' }),
    (0, typeorm_1.JoinColumn)({ name: 'createdByUserId' }),
    __metadata("design:type", Object)
], RedemptionCodeEntity.prototype, "createdBy", void 0);
__decorate([
    (0, typeorm_1.CreateDateColumn)(),
    __metadata("design:type", Date)
], RedemptionCodeEntity.prototype, "createdAt", void 0);
__decorate([
    (0, typeorm_1.UpdateDateColumn)(),
    __metadata("design:type", Date)
], RedemptionCodeEntity.prototype, "updatedAt", void 0);
exports.RedemptionCodeEntity = RedemptionCodeEntity = __decorate([
    (0, typeorm_1.Entity)({ name: 'redemption_code' }),
    (0, typeorm_1.Index)('UQ_redemption_code_code', ['code'], { unique: true }),
    (0, typeorm_1.Index)('IDX_redemption_code_created', ['createdAt'])
], RedemptionCodeEntity);
//# sourceMappingURL=redemption-code.entity.js.map