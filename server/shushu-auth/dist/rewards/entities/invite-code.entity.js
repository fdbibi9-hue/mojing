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
exports.InviteCodeEntity = void 0;
const typeorm_1 = require("typeorm");
const relational_entity_helper_1 = require("../../utils/relational-entity-helper");
const user_entity_1 = require("../../users/infrastructure/persistence/relational/entities/user.entity");
let InviteCodeEntity = class InviteCodeEntity extends relational_entity_helper_1.EntityRelationalHelper {
};
exports.InviteCodeEntity = InviteCodeEntity;
__decorate([
    (0, typeorm_1.PrimaryGeneratedColumn)(),
    __metadata("design:type", Number)
], InviteCodeEntity.prototype, "id", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: String, length: 32, unique: true }),
    __metadata("design:type", String)
], InviteCodeEntity.prototype, "code", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int', nullable: true }),
    __metadata("design:type", Object)
], InviteCodeEntity.prototype, "ownerUserId", void 0);
__decorate([
    (0, typeorm_1.ManyToOne)(() => user_entity_1.UserEntity, {
        nullable: true,
        onDelete: 'SET NULL',
    }),
    (0, typeorm_1.JoinColumn)({ name: 'ownerUserId' }),
    __metadata("design:type", Object)
], InviteCodeEntity.prototype, "owner", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'boolean', default: true }),
    __metadata("design:type", Boolean)
], InviteCodeEntity.prototype, "active", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int', default: 0 }),
    __metadata("design:type", Number)
], InviteCodeEntity.prototype, "usedCount", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int', nullable: true }),
    __metadata("design:type", Object)
], InviteCodeEntity.prototype, "maxUses", void 0);
__decorate([
    (0, typeorm_1.CreateDateColumn)(),
    __metadata("design:type", Date)
], InviteCodeEntity.prototype, "createdAt", void 0);
__decorate([
    (0, typeorm_1.UpdateDateColumn)(),
    __metadata("design:type", Date)
], InviteCodeEntity.prototype, "updatedAt", void 0);
exports.InviteCodeEntity = InviteCodeEntity = __decorate([
    (0, typeorm_1.Entity)({ name: 'invite_code' })
], InviteCodeEntity);
//# sourceMappingURL=invite-code.entity.js.map