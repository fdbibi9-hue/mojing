import { ConfigService } from '@nestjs/config';
import { DataSource, EntityManager, Repository } from 'typeorm';
import { UserEntity } from '../users/infrastructure/persistence/relational/entities/user.entity';
import { PointTransactionEntity, PointTransactionType } from './entities/point-transaction.entity';
import { AllConfigType } from '../config/config.type';
import { InterpretMode, InterpretPricing } from './rewards.types';
export type PointChangeResult = {
    amount: number;
    balance: number;
    transactionId: number;
    alreadyProcessed?: boolean;
};
export declare class RewardsService {
    private readonly dataSource;
    private readonly configService;
    private readonly pointTransactions;
    constructor(dataSource: DataSource, configService: ConfigService<AllConfigType>, pointTransactions: Repository<PointTransactionEntity>);
    pricing(): InterpretPricing;
    costFor(mode: InterpretMode): number;
    summary(userId: number): Promise<{
        balance: number;
        todayCheckedIn: boolean;
        pricing: InterpretPricing;
        checkinPoints: number;
        referralBonus: number;
        musicDownloadCost: number;
        musicDownloadDailyLimit: number;
        musicDownloadsToday: number;
    }>;
    ledger(userId: number, limit?: number): Promise<PointTransactionEntity[]>;
    checkIn(userId: number): Promise<PointChangeResult & {
        date: string;
        checkinPoints: number;
    }>;
    consume(userId: number, mode: InterpretMode, requestId?: string): Promise<PointChangeResult & {
        mode: InterpretMode;
        cost: number;
    }>;
    consumeMusicDownload(userId: number, songId: number, songName?: string, artist?: string, requestId?: string): Promise<PointChangeResult & {
        cost: number;
        songId: number;
        remainingToday: number;
    }>;
    applyChange(manager: EntityManager, user: UserEntity, amount: number, options: {
        type: PointTransactionType | string;
        reference: string | null;
        metadata?: Record<string, unknown> | null;
    }): Promise<PointChangeResult>;
    lockUser(manager: EntityManager, userId: number): Promise<UserEntity>;
    findUser(userId: number): Promise<UserEntity>;
    today(): string;
}
