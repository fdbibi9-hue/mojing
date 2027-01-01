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
exports.RedemptionService = void 0;
const common_1 = require("@nestjs/common");
const typeorm_1 = require("@nestjs/typeorm");
const typeorm_2 = require("typeorm");
const node_crypto_1 = require("node:crypto");
const bcryptjs_1 = require("bcryptjs");
const redemption_code_entity_1 = require("./entities/redemption-code.entity");
const point_transaction_entity_1 = require("./entities/point-transaction.entity");
const user_entity_1 = require("../users/infrastructure/persistence/relational/entities/user.entity");
const membership_util_1 = require("./membership.util");
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
function normalizeCode(raw) {
    return String(raw || '').trim().normalize('NFKC').toUpperCase();
}
function makeCode() {
    const bytes = (0, node_crypto_1.randomBytes)(8);
    let out = '';
    for (let i = 0; i < 8; i += 1) {
        out += CODE_ALPHABET[bytes[i] % CODE_ALPHABET.length];
    }
    return `SHU-${out.slice(0, 4)}-${out.slice(4)}`;
}
let RedemptionService = class RedemptionService {
    constructor(dataSource, codesRepository, transactionsRepository, usersRepository) {
        this.dataSource = dataSource;
        this.codesRepository = codesRepository;
        this.transactionsRepository = transactionsRepository;
        this.usersRepository = usersRepository;
    }
    async redeem(userId, rawCode) {
        const code = normalizeCode(rawCode);
        const found = await this.codesRepository.findOne({ where: { code } });
        if (!found || !found.active) {
            throw new common_1.UnprocessableEntityException({
                errors: { code: 'invalidRedemptionCode' },
            });
        }
        if (found.expiresAt && found.expiresAt.getTime() <= Date.now()) {
            throw new common_1.UnprocessableEntityException({
                errors: { code: 'redemptionCodeExpired' },
            });
        }
        return this.dataSource.transaction(async (manager) => {
            const codeRepo = manager.getRepository(redemption_code_entity_1.RedemptionCodeEntity);
            const locked = await codeRepo
                .createQueryBuilder('c')
                .setLock('pessimistic_write')
                .where('c.id = :id', { id: found.id })
                .getOne();
            if (!locked || !locked.active) {
                throw new common_1.UnprocessableEntityException({
                    errors: { code: 'invalidRedemptionCode' },
                });
            }
            if (locked.expiresAt && locked.expiresAt.getTime() <= Date.now()) {
                throw new common_1.UnprocessableEntityException({
                    errors: { code: 'redemptionCodeExpired' },
                });
            }
            const reference = `redemption:${locked.id}`;
            const already = await manager.getRepository(point_transaction_entity_1.PointTransactionEntity).findOne({
                where: {
                    userId,
                    type: point_transaction_entity_1.PointTransactionType.Redemption,
                    reference,
                },
            });
            if (already) {
                throw new common_1.ConflictException({
                    statusCode: 409,
                    errors: { code: 'redemptionCodeAlreadyUsed' },
                });
            }
            if (locked.maxUses != null && locked.usedCount >= locked.maxUses) {
                throw new common_1.UnprocessableEntityException({
                    errors: { code: 'redemptionCodeExhausted' },
                });
            }
            const user = await manager
                .getRepository(user_entity_1.UserEntity)
                .createQueryBuilder('u')
                .setLock('pessimistic_write')
                .where('u.id = :id', { id: userId })
                .getOne();
            if (!user)
                throw new common_1.NotFoundException('用户不存在');
            const vipDays = Math.max(0, Math.min(3650, Number(locked.vipDays) || 0));
            const vipLevel = Number(locked.vipLevel) === 2 ? 2 : 1;
            const balance = Number(user.points || 0) + Number(locked.points);
            user.points = balance;
            await manager.getRepository(user_entity_1.UserEntity).save(user);
            let membership = null;
            if (vipDays > 0) {
                membership = await membership_util_1.extendMembership(manager, userId, vipLevel, vipDays);
            }
            const tx = await manager.getRepository(point_transaction_entity_1.PointTransactionEntity).save({
                userId,
                amount: locked.points,
                type: point_transaction_entity_1.PointTransactionType.Redemption,
                reference,
                balanceAfter: balance,
                metadata: { code: locked.code, redemptionCodeId: locked.id, vipDays, vipLevel, membership },
            });
            locked.usedCount += 1;
            await codeRepo.save(locked);
            return {
                amount: locked.points,
                balance,
                transactionId: tx.id,
                code: locked.code,
                points: locked.points,
                vipDays,
                vipLevel: vipDays > 0 ? vipLevel : 0,
                membership,
            };
        });
    }
    async createCodes(adminUserId, dto) {
        const requestedCount = Math.max(1, Math.min(200, Number(dto.count) || 1));
        const customCode = dto.code ? normalizeCode(dto.code) : '';
        if (customCode && requestedCount !== 1)
            throw new common_1.BadRequestException('自定义兑换码一次只能生成 1 个');
        const count = customCode ? 1 : requestedCount;
        const points = Math.max(1, Math.min(100000, Number(dto.points) || 1));
        const maxUses = dto.maxUses == null ? 1 : Math.max(1, Number(dto.maxUses) || 1);
        const expiresAt = dto.expiresAt ? new Date(dto.expiresAt) : null;
        const note = dto.note ? String(dto.note).slice(0, 200) : null;
        const vipDays = Math.max(0, Math.min(3650, Number(dto.vipDays) || 0));
        const vipLevel = Number(dto.vipLevel) === 2 ? 2 : 1;
        const rows = [];
        for (let i = 0; i < count; i += 1) {
            let saved = null;
            for (let attempt = 0; attempt < 6 && !saved; attempt += 1) {
                const code = customCode || makeCode();
                try {
                    saved = await this.codesRepository.save(this.codesRepository.create({
                        code,
                        points,
                        active: true,
                        usedCount: 0,
                        maxUses,
                        expiresAt,
                        note,
                        vipDays,
                        vipLevel,
                        createdByUserId: adminUserId,
                    }));
                }
                catch {
                }
            }
            if (!saved)
                throw new common_1.ConflictException('兑换码生成冲突，请重试');
            rows.push(saved);
        }
        return rows.map((r) => this.toDto(r));
    }
    async listCodes(limit = 50, offset = 0, active) {
        const qb = this.codesRepository
            .createQueryBuilder('c')
            .orderBy('c.createdAt', 'DESC')
            .take(Math.max(1, Math.min(200, limit)))
            .skip(Math.max(0, offset));
        if (active != null)
            qb.andWhere('c.active = :active', { active });
        const [rows, total] = await qb.getManyAndCount();
        return { items: rows.map((r) => this.toDto(r)), total, limit, offset };
    }
    async setActive(id, active) {
        const row = await this.codesRepository.findOne({ where: { id } });
        if (!row)
            throw new common_1.NotFoundException('兑换码不存在');
        row.active = !!active;
        return this.toDto(await this.codesRepository.save(row));
    }
    async deleteCode(id) {
        const row = await this.codesRepository.findOne({ where: { id } });
        if (!row)
            throw new common_1.NotFoundException('兑换码不存在');
        if (Number(row.usedCount) > 0)
            throw new common_1.BadRequestException('已核销的兑换码不能删除，只能停用');
        await this.codesRepository.remove(row);
        return { id, deleted: true, message: '兑换码已删除' };
    }
    async listUsers(limit = 50, offset = 0, q = '') {
        const take = Math.max(1, Math.min(200, limit));
        const skip = Math.max(0, offset);
        const qb = this.usersRepository
            .createQueryBuilder('u')
            .leftJoinAndSelect('u.role', 'role')
            .leftJoinAndSelect('u.status', 'status')
            .orderBy('u.id', 'DESC')
            .take(take)
            .skip(skip);
        if (q.trim()) {
            qb.andWhere('(u.email ILIKE :q OR u.username ILIKE :q OR u.firstName ILIKE :q OR u.lastName ILIKE :q)', {
                q: `%${q.trim()}%`,
            });
        }
        const [rows, total] = await qb.getManyAndCount();
        const membershipMap = await this.membershipMapFor(rows.map((u) => Number(u.id)));
        return {
            items: rows.map((u) => ({
                id: u.id,
                email: u.email,
                username: u.username || null,
                reviewStatus: u.reviewStatus || 'approved',
                emailVerifiedAt: u.emailVerifiedAt || null,
                bannedAt: u.bannedAt || null,
                banReason: u.banReason || null,
                firstName: u.firstName || null,
                lastName: u.lastName || null,
                points: u.points,
                role: u.role?.id ?? null,
                status: u.status?.id ?? null,
                membership: membershipMap.get(Number(u.id)) || null,
                createdAt: u.createdAt,
                updatedAt: u.updatedAt,
            })),
            total,
            limit: take,
            offset: skip,
        };
    }
    async adjustPoints(userId, amount, note) {
        return this.dataSource.transaction(async (manager) => {
            const user = await manager
                .getRepository(user_entity_1.UserEntity)
                .createQueryBuilder('u')
                .setLock('pessimistic_write')
                .where('u.id = :id', { id: userId })
                .getOne();
            if (!user)
                throw new common_1.NotFoundException('用户不存在');
            const before = Number(user.points || 0);
            const balance = Math.max(0, before + Number(amount || 0));
            const delta = balance - before;
            user.points = balance;
            await manager.getRepository(user_entity_1.UserEntity).save(user);
            const tx = await manager.getRepository(point_transaction_entity_1.PointTransactionEntity).save({
                userId,
                amount: delta,
                type: point_transaction_entity_1.PointTransactionType.AdminAdjustment,
                reference: `admin:${Date.now()}:${Math.random().toString(36).slice(2, 8)}`,
                balanceAfter: balance,
                metadata: { note: note || null, requested: amount },
            });
            return { amount, balance, transactionId: tx.id };
        });
    }
    async getUser(userId) {
        const u = await this.usersRepository.findOne({
            where: { id: Number(userId) },
            relations: ['role', 'status'],
        });
        if (!u)
            throw new common_1.NotFoundException('用户不存在');
        const tx = await this.transactionsRepository.find({
            where: { userId: Number(userId) },
            order: { id: 'DESC' },
            take: 20,
        });
        return {
            id: u.id,
            email: u.email,
            username: u.username || null,
            reviewStatus: u.reviewStatus || 'approved',
            emailVerifiedAt: u.emailVerifiedAt || null,
            bannedAt: u.bannedAt || null,
            banReason: u.banReason || null,
            firstName: u.firstName || null,
            lastName: u.lastName || null,
            points: u.points,
            role: u.role?.id ?? null,
            status: u.status?.id ?? null,
            membership: await this.membershipFor(Number(u.id)),
            createdAt: u.createdAt,
            updatedAt: u.updatedAt,
            transactions: tx.map((t) => ({ id: t.id, amount: t.amount, type: t.type, balanceAfter: t.balanceAfter, createdAt: t.createdAt, reference: t.reference })),
        };
    }
    async membershipFor(userId) {
        const map = await this.membershipMapFor([Number(userId)]);
        return map.get(Number(userId)) || null;
    }
    async membershipMapFor(ids) {
        const out = new Map();
        const clean = (ids || []).map(Number).filter((x) => Number.isInteger(x) && x > 0);
        if (!clean.length) return out;
        const rows = await this.dataSource.query(
            "SELECT id, \"membershipLevel\", \"membershipExpiresAt\", \"membershipSelectedGroups\" FROM public.\"user\" WHERE id = ANY($1::int[])",
            [clean],
        );
        for (const r of rows) {
            const rawLevel = Number(r.membershipLevel) || 0;
            const expiresAt = r.membershipExpiresAt ? new Date(r.membershipExpiresAt) : null;
            const level = membership_util_1.effectiveLevel(rawLevel, expiresAt);
            out.set(Number(r.id), {
                rawLevel,
                level,
                active: level > 0,
                name: level > 0 ? (membership_util_1.LEVEL_NAMES[level] || "会员") : "免费用户",
                expiresAt: expiresAt ? expiresAt.toISOString() : null,
                selectedGroups: Array.isArray(r.membershipSelectedGroups) ? r.membershipSelectedGroups.map(String) : [],
            });
        }
        return out;
    }
    async setUserMembership(userId, body) {
        const level = Number(body && body.level);
        if (![0, 1, 2].includes(level)) throw new common_1.BadRequestException("会员等级只能是 0（免费）、1（一级）或 2（二级）");
        const days = body && body.days != null ? Math.max(0, Math.min(3650, Number(body.days) || 0)) : 0;
        const expiresInput = body && body.expiresAt ? new Date(body.expiresAt) : null;
        await this.dataSource.transaction(async (manager) => {
            const rows = await manager.query("SELECT \"membershipLevel\", \"membershipExpiresAt\" FROM public.\"user\" WHERE id = $1 FOR UPDATE", [Number(userId)]);
            if (!rows[0]) throw new common_1.NotFoundException("用户不存在");
            let nextExp = null;
            if (level > 0) {
                if (expiresInput && Number.isFinite(expiresInput.getTime())) nextExp = expiresInput;
                else if (days > 0) {
                    const eff = membership_util_1.effectiveLevel(rows[0].membershipLevel, rows[0].membershipExpiresAt);
                    const curExp = rows[0].membershipExpiresAt ? new Date(rows[0].membershipExpiresAt) : null;
                    const base = eff > 0 && curExp && curExp.getTime() > Date.now() ? curExp.getTime() : Date.now();
                    nextExp = new Date(base + days * 86400000);
                } else nextExp = new Date(Date.now() + 30 * 86400000);
            }
            await manager.query(
                "UPDATE public.\"user\" SET \"membershipLevel\" = $1, \"membershipExpiresAt\" = $2, \"updatedAt\" = now() WHERE id = $3",
                [level, nextExp ? nextExp.toISOString() : null, Number(userId)],
            );
        });
        return this.getUser(Number(userId));
    }
    async setUserStatus(userId, statusId) {
        const status = Number(statusId);
        if (![1, 2].includes(status))
            throw new common_1.BadRequestException('状态只能是 1（启用）或 2（禁用）');
        const u = await this.usersRepository.findOne({ where: { id: Number(userId) }, relations: ['role', 'status'] });
        if (!u)
            throw new common_1.NotFoundException('用户不存在');
        if (Number(u.role?.id) === 1)
            throw new common_1.BadRequestException('不能禁用管理员账号');
        u.status = { id: status };
        await this.usersRepository.save(u);
        return { id: u.id, status, message: status === 1 ? '已启用' : '已禁用' };
    }
    async deleteUser(userId) {
        const u = await this.usersRepository.findOne({ where: { id: Number(userId) }, relations: ['role'] });
        if (!u)
            throw new common_1.NotFoundException('用户不存在');
        if (Number(u.role?.id) === 1)
            throw new common_1.BadRequestException('不能删除管理员账号');
        await this.dataSource.query('DELETE FROM "session" WHERE "userId" = $1', [Number(userId)]);
        u.email = null;
        u.username = null;
        u.password = null;
        await this.usersRepository.save(u);
        await this.usersRepository.softDelete(Number(userId));
        return { id: Number(userId), message: '用户已删除' };
    }
    async resetUserPassword(userId, password) {
        const raw = String(password || '');
        if (raw.length < 8 || raw.length > 72)
            throw new common_1.BadRequestException('密码长度需为 8-72 位');
        const u = await this.usersRepository.findOne({ where: { id: Number(userId) }, relations: ['role'] });
        if (!u)
            throw new common_1.NotFoundException('用户不存在');
        u.password = await (bcryptjs_1.default ? bcryptjs_1.default.hash(raw, 10) : bcryptjs_1.hash(raw, 10));
        await this.usersRepository.save(u);
        await this.dataSource.query('DELETE FROM "session" WHERE "userId" = $1', [Number(userId)]);
        return { id: u.id, message: '密码已重置，旧登录已失效' };
    }
    async verifyUserEmail(userId) {
        const user = await this.usersRepository.findOne({ where: { id: userId } });
        if (!user)
            throw new common_1.NotFoundException("用户不存在");
        if (!user.emailVerifiedAt) {
            user.emailVerifiedAt = new Date();
            await this.usersRepository.save(user);
        }
        return { id: user.id, email: user.email, emailVerifiedAt: user.emailVerifiedAt };
    }
    async approveUser(userId, adminUserId) {
        const u = await this.usersRepository.findOne({ where: { id: Number(userId) }, relations: ['role', 'status'] });
        if (!u)
            throw new common_1.NotFoundException('用户不存在');
        u.reviewStatus = 'approved';
        u.reviewedAt = new Date();
        u.reviewedBy = Number(adminUserId) || null;
        u.bannedAt = null;
        u.banReason = null;
        u.status = { id: 1 };
        await this.usersRepository.save(u);
        return { id: u.id, status: 1, reviewStatus: 'approved', message: '审核通过，账号已激活' };
    }
    async rejectUser(userId, adminUserId) {
        const u = await this.usersRepository.findOne({ where: { id: Number(userId) }, relations: ['role', 'status'] });
        if (!u)
            throw new common_1.NotFoundException('用户不存在');
        if (Number(u.role?.id) === 1)
            throw new common_1.BadRequestException('不能拒绝管理员账号');
        u.reviewStatus = 'rejected';
        u.reviewedAt = new Date();
        u.reviewedBy = Number(adminUserId) || null;
        u.status = { id: 2 };
        await this.usersRepository.save(u);
        return { id: u.id, status: 2, reviewStatus: 'rejected', message: '已拒绝该用户' };
    }
    async banUser(userId, reason) {
        const u = await this.usersRepository.findOne({ where: { id: Number(userId) }, relations: ['role', 'status'] });
        if (!u)
            throw new common_1.NotFoundException('用户不存在');
        if (Number(u.role?.id) === 1)
            throw new common_1.BadRequestException('不能拉黑管理员账号');
        u.bannedAt = new Date();
        u.banReason = reason ? String(reason).slice(0, 200) : '管理员拉黑';
        u.status = { id: 2 };
        await this.usersRepository.save(u);
        await this.dataSource.query('DELETE FROM "session" WHERE "userId" = $1', [Number(userId)]);
        return { id: u.id, bannedAt: u.bannedAt, banReason: u.banReason, message: '已拉黑，用户已强制下线' };
    }
    async unbanUser(userId) {
        const u = await this.usersRepository.findOne({ where: { id: Number(userId) }, relations: ['role', 'status'] });
        if (!u)
            throw new common_1.NotFoundException('用户不存在');
        u.bannedAt = null;
        u.banReason = null;
        if ((u.reviewStatus || 'approved') === 'approved')
            u.status = { id: 1 };
        await this.usersRepository.save(u);
        return { id: u.id, status: u.status?.id ?? 2, message: '已解除拉黑' };
    }
    async stats() {
        const totalUsers = await this.usersRepository.count();
        const activeUsers = await this.usersRepository.count({
            where: { status: { id: 1 } },
        });
        const totalPointsRow = await this.usersRepository
            .createQueryBuilder('u')
            .select('COALESCE(SUM(u.points), 0)', 'sum')
            .getRawOne();
        const disabledUsers = await this.usersRepository.count({
            where: { status: { id: 2 } },
        });
        const pendingUsers = await this.usersRepository.count({
            where: { reviewStatus: 'pending' },
        });
        const bannedUsers = await this.usersRepository
            .createQueryBuilder('u')
            .where('u.bannedAt IS NOT NULL')
            .getCount();
        const totalCodes = await this.codesRepository.count();
        const usedCodes = await this.codesRepository
            .createQueryBuilder('c')
            .select('COALESCE(SUM(c.usedCount), 0)', 'sum')
            .getRawOne();
        const todayCheckins = await this.transactionsRepository
            .createQueryBuilder('t')
            .where('t.type = :type', { type: point_transaction_entity_1.PointTransactionType.CheckIn })
            .andWhere("t.createdAt >= date_trunc('day', now() AT TIME ZONE 'Asia/Shanghai')")
            .getCount();
        return {
            totalUsers,
            activeUsers,
            disabledUsers,
            pendingUsers,
            bannedUsers,
            totalPoints: Number(totalPointsRow?.sum || 0),
            totalCodes,
            usedCodes: Number(usedCodes?.sum || 0),
            todayCheckins,
        };
    }
    toDto(r) {
        return {
            id: r.id,
            code: r.code,
            points: r.points,
            active: r.active,
            usedCount: r.usedCount,
            maxUses: r.maxUses,
            expiresAt: r.expiresAt,
            note: r.note,
            vipDays: Number(r.vipDays) || 0,
            vipLevel: Number(r.vipLevel) === 2 ? 2 : 1,
            createdAt: r.createdAt,
        };
    }
};
exports.RedemptionService = RedemptionService;
exports.RedemptionService = RedemptionService = __decorate([
    (0, common_1.Injectable)(),
    __param(1, (0, typeorm_1.InjectRepository)(redemption_code_entity_1.RedemptionCodeEntity)),
    __param(2, (0, typeorm_1.InjectRepository)(point_transaction_entity_1.PointTransactionEntity)),
    __param(3, (0, typeorm_1.InjectRepository)(user_entity_1.UserEntity)),
    __metadata("design:paramtypes", [typeorm_2.DataSource,
        typeorm_2.Repository,
        typeorm_2.Repository,
        typeorm_2.Repository])
], RedemptionService);
//# sourceMappingURL=redemption.service.js.map