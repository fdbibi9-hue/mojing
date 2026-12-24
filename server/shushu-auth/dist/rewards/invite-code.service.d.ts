import { OnModuleInit } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Repository } from 'typeorm';
import { AllConfigType } from '../config/config.type';
import { InviteCodeEntity } from './entities/invite-code.entity';
export declare class InviteCodeService implements OnModuleInit {
    private readonly configService;
    private readonly inviteCodes;
    private readonly logger;
    constructor(configService: ConfigService<AllConfigType>, inviteCodes: Repository<InviteCodeEntity>);
    onModuleInit(): Promise<void>;
    normalize(code: string): string;
    validate(code: string): Promise<InviteCodeEntity>;
    findMine(userId: number): Promise<InviteCodeEntity>;
    createForUser(userId: number): Promise<InviteCodeEntity>;
    incrementUse(codeId: number): Promise<void>;
    private randomCode;
}
