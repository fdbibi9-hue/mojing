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
exports.PointTransactionEntity = exports.PointTransactionType = void 0;
const typeorm_1 = require("typeorm");
const relational_entity_helper_1 = require("../../utils/relational-entity-helper");
const user_entity_1 = require("../../users/infrastructure/persistence/relational/entities/user.entity");
var PointTransactionType;
(function (PointTransactionType) {
    PointTransactionType["CheckIn"] = "checkin";
    PointTransactionType["ReferralBonus"] = "referral_bonus";
    PointTransactionType["AiInterpretQuick"] = "ai_quick";
    PointTransactionType["AiInterpretFull"] = "ai_full";
    PointTransactionType["Redemption"] = "redeem";
    PointTransactionType["AdminAdjustment"] = "admin_adjustment";
    PointTransactionType["MusicDownload"] = "music_download";
    PointTransactionType["MusicSearch"] = "music_search";
    PointTransactionType["MusicSearchRefund"] = "music_search_refund";
})(PointTransactionType || (exports.PointTransactionType = PointTransactionType = {}));
let PointTransactionEntity = class PointTransactionEntity extends relational_entity_helper_1.EntityRelationalHelper {
};
exports.PointTransactionEntity = PointTransactionEntity;
__decorate([
    (0, typeorm_1.PrimaryGeneratedColumn)(),
    __metadata("design:type", Number)
], PointTransactionEntity.prototype, "id", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int' }),
    __metadata("design:type", Number)
], PointTransactionEntity.prototype, "userId", void 0);
__decorate([
    (0, typeorm_1.ManyToOne)(() => user_entity_1.UserEntity, {
        onDelete: 'CASCADE',
    }),
    (0, typeorm_1.JoinColumn)({ name: 'userId' }),
    __metadata("design:type", user_entity_1.UserEntity)
], PointTransactionEntity.prototype, "user", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int' }),
    __metadata("design:type", Number)
], PointTransactionEntity.prototype, "amount", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: String, length: 32 }),
    __metadata("design:type", String)
], PointTransactionEntity.prototype, "type", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: String, length: 96, nullable: true }),
    __metadata("design:type", Object)
], PointTransactionEntity.prototype, "reference", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'int' }),
    __metadata("design:type", Number)
], PointTransactionEntity.prototype, "balanceAfter", void 0);
__decorate([
    (0, typeorm_1.Column)({ type: 'jsonb', nullable: true }),
    __metadata("design:type", Object)
], PointTransactionEntity.prototype, "metadata", void 0);
__decorate([
    (0, typeorm_1.CreateDateColumn)(),
    __metadata("design:type", Date)
], PointTransactionEntity.prototype, "createdAt", void 0);
exports.PointTransactionEntity = PointTransactionEntity = __decorate([
    (0, typeorm_1.Entity)({ name: 'point_transaction' }),
    (0, typeorm_1.Index)('UQ_point_transaction_user_type_reference', ['userId', 'type', 'reference'], {
        unique: true,
    }),
    (0, typeorm_1.Index)('IDX_point_transaction_user_created', ['userId', 'createdAt'])
], PointTransactionEntity);
//# sourceMappingURL=point-transaction.entity.js.map