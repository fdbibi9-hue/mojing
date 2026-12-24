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
exports.MailerService = void 0;
const common_1 = require("@nestjs/common");
const promises_1 = __importDefault(require("node:fs/promises"));
const node_path_1 = __importDefault(require("node:path"));
const config_1 = require("@nestjs/config");
const nodemailer_1 = __importDefault(require("nodemailer"));
const handlebars_1 = __importDefault(require("handlebars"));
let MailerService = class MailerService {
    constructor(configService) {
        this.configService = configService;
        const transport = configService.get('mail.transport', { infer: true });
        const mailUser = configService.get('mail.user', { infer: true });
        const mailPassword = configService.get('mail.password', { infer: true });
        this.transporter =
            transport === 'file'
                ? null
                : nodemailer_1.default.createTransport({
                    host: configService.get('mail.host', { infer: true }),
                    port: configService.get('mail.port', { infer: true }),
                    ignoreTLS: configService.get('mail.ignoreTLS', { infer: true }),
                    secure: configService.get('mail.secure', { infer: true }),
                    requireTLS: configService.get('mail.requireTLS', { infer: true }),
                    auth: mailUser
                        ? { user: mailUser, pass: mailPassword }
                        : undefined,
                });
    }
    async sendMail({ templatePath, context, ...mailOptions }) {
        let html;
        if (templatePath) {
            const template = await promises_1.default.readFile(templatePath, 'utf-8');
            html = handlebars_1.default.compile(template, {
                strict: true,
            })(context);
        }
        const from = mailOptions.from
            ? mailOptions.from
            : `"${this.configService.get('mail.defaultName', {
                infer: true,
            })}" <${this.configService.get('mail.defaultEmail', {
                infer: true,
            })}>`;
        if (!this.transporter) {
            const outboxDir = this.configService.getOrThrow('mail.outboxDir', {
                infer: true,
            });
            await promises_1.default.mkdir(outboxDir, { recursive: true });
            const file = node_path_1.default.join(outboxDir, `${Date.now()}-${Math.random().toString(36).slice(2, 8)}.json`);
            await promises_1.default.writeFile(file, JSON.stringify({
                from,
                to: mailOptions.to,
                subject: mailOptions.subject,
                text: mailOptions.text,
                html: mailOptions.html ? mailOptions.html : html,
                createdAt: new Date().toISOString(),
            }, null, 2), 'utf-8');
            return;
        }
        await this.transporter.sendMail({
            ...mailOptions,
            from,
            html: mailOptions.html ? mailOptions.html : html,
        });
    }
};
exports.MailerService = MailerService;
exports.MailerService = MailerService = __decorate([
    (0, common_1.Injectable)(),
    __metadata("design:paramtypes", [config_1.ConfigService])
], MailerService);
//# sourceMappingURL=mailer.service.js.map