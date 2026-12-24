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
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
var InviteCodeService_1;
Object.defineProperty(exports, "__esModule", { value: true });
exports.InviteCodeService = void 0;
const common_1 = require("@nestjs/common");
const config_1 = require("@nestjs/config");
const typeorm_1 = require("@nestjs/typeorm");
const node_crypto_1 = __importDefault(require("node:crypto"));
const typeorm_2 = require("typeorm");
const invite_code_entity_1 = require("./entities/invite-code.entity");
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
let InviteCodeService = InviteCodeService_1 = class InviteCodeService {
    constructor(configService, inviteCodes) {
        this.configService = configService;
        this.inviteCodes = inviteCodes;
        this.logger = new common_1.Logger(InviteCodeService_1.name);
    }
    async onModuleInit() {
        const bootstrapCode = this.configService
            .get('rewards.bootstrapInviteCode', { infer: true })
            ?.trim()
            .toUpperCase();
        if (!bootstrapCode)
            return;
        const existing = await this.inviteCodes.findOne({
            where: { code: bootstrapCode },
        });
        if (existing) {
            if (!existing.active) {
                this.logger.warn(`BOOTSTRAP_INVITE_CODE ${bootstrapCode} exists but is disabled`);
            }
            return;
        }
        await this.inviteCodes.save(this.inviteCodes.create({
            code: bootstrapCode,
            ownerUserId: null,
            active: true,
            usedCount: 0,
            maxUses: null,
        }));
        this.logger.log('Bootstrap invite code is ready');
    }
    normalize(code) {
        return code.trim().toUpperCase();
    }
    async validate(code) {
        const normalized = this.normalize(code);
        const invite = await this.inviteCodes.findOne({
            where: { code: normalized },
        });
        if (!invite ||
            !invite.active ||
            (invite.maxUses !== null && invite.usedCount >= invite.maxUses)) {
            throw new common_1.UnprocessableEntityException({
                errors: { inviteCode: 'invalidInviteCode' },
            });
        }
        return invite;
    }
    async findMine(userId) {
        const existing = await this.inviteCodes.findOne({
            where: { ownerUserId: userId },
            order: { id: 'ASC' },
        });
        if (existing)
            return existing;
        return this.createForUser(userId);
    }
    async createForUser(userId) {
        for (let attempt = 0; attempt < 8; attempt += 1) {
            const code = this.randomCode();
            const exists = await this.inviteCodes.exists({ where: { code } });
            if (exists)
                continue;
            return this.inviteCodes.save(this.inviteCodes.create({
                code,
                ownerUserId: userId,
                active: true,
                usedCount: 0,
                maxUses: null,
            }));
        }
        throw new Error('Unable to allocate a unique invite code');
    }
    async incrementUse(codeId) {
        await this.inviteCodes.increment({ id: codeId }, 'usedCount', 1);
    }
    randomCode() {
        const bytes = node_crypto_1.default.randomBytes(7);
        let suffix = '';
        for (let i = 0; i < 7; i += 1) {
            suffix += CODE_ALPHABET[bytes[i] % CODE_ALPHABET.length];
        }
        return `SHU${suffix}`;
    }
};
exports.InviteCodeService = InviteCodeService;
exports.InviteCodeService = InviteCodeService = InviteCodeService_1 = __decorate([
    (0, common_1.Injectable)(),
    __param(1, (0, typeorm_1.InjectRepository)(invite_code_entity_1.InviteCodeEntity)),
    __metadata("design:paramtypes", [config_1.ConfigService,
        typeorm_2.Repository])
], InviteCodeService);
//# sourceMappingURL=invite-code.service.js.map