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
var AdminSeedService_1;
Object.defineProperty(exports, "__esModule", { value: true });
exports.AdminSeedService = void 0;
const common_1 = require("@nestjs/common");
const config_1 = require("@nestjs/config");
const users_service_1 = require("../users/users.service");
const roles_enum_1 = require("../roles/roles.enum");
const statuses_enum_1 = require("../statuses/statuses.enum");
let AdminSeedService = AdminSeedService_1 = class AdminSeedService {
    constructor(usersService, configService) {
        this.usersService = usersService;
        this.configService = configService;
        this.logger = new common_1.Logger(AdminSeedService_1.name);
    }
    async onApplicationBootstrap() {
        const email = (process.env.ADMIN_EMAIL || '').trim().toLowerCase();
        const password = process.env.ADMIN_PASSWORD || '';
        if (!email || !password)
            return;
        try {
            const existing = await this.usersService.findByEmail(email);
            if (!existing) {
                await this.usersService.create({
                    email,
                    password,
                    firstName: (process.env.ADMIN_NAME || '运营管理员').slice(0, 50),
                    role: { id: roles_enum_1.RoleEnum.admin },
                    status: { id: statuses_enum_1.StatusEnum.active },
                    points: 0,
                });
                this.logger.log(`运营管理员已创建：${email}`);
                return;
            }
            if (existing.role?.id !== roles_enum_1.RoleEnum.admin) {
                await this.usersService.update(existing.id, {
                    role: { id: roles_enum_1.RoleEnum.admin },
                    status: { id: statuses_enum_1.StatusEnum.active },
                });
                this.logger.log(`运营管理员权限已修正：${email}`);
            }
        }
        catch (error) {
            this.logger.error(`运营管理员初始化失败：${error instanceof Error ? error.message : String(error)}`);
        }
    }
};
exports.AdminSeedService = AdminSeedService;
exports.AdminSeedService = AdminSeedService = AdminSeedService_1 = __decorate([
    (0, common_1.Injectable)(),
    __metadata("design:paramtypes", [users_service_1.UsersService,
        config_1.ConfigService])
], AdminSeedService);
//# sourceMappingURL=admin-seed.service.js.map