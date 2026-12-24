import { DataSource, Repository } from 'typeorm';
import { RedemptionCodeEntity } from './entities/redemption-code.entity';
import { PointTransactionEntity } from './entities/point-transaction.entity';
import { UserEntity } from '../users/infrastructure/persistence/relational/entities/user.entity';
import { CreateRedemptionCodesDto } from './dto/create-redemption-code.dto';
export declare class RedemptionService {
    private readonly dataSource;
    private readonly codesRepository;
    private readonly transactionsRepository;
    private readonly usersRepository;
    constructor(dataSource: DataSource, codesRepository: Repository<RedemptionCodeEntity>, transactionsRepository: Repository<PointTransactionEntity>, usersRepository: Repository<UserEntity>);
    redeem(userId: number, rawCode: string): Promise<{
        amount: number;
        balance: number;
        transactionId: number;
        code: string;
        points: number;
    }>;
    createCodes(adminUserId: number, dto: CreateRedemptionCodesDto): Promise<{
        id: number;
        code: string;
        points: number;
        active: boolean;
        usedCount: number;
        maxUses: number | null;
        expiresAt: Date | null;
        note: string | null;
        createdAt: Date;
    }[]>;
    listCodes(limit?: number, offset?: number, active?: boolean): Promise<{
        items: {
            id: number;
            code: string;
            points: number;
            active: boolean;
            usedCount: number;
            maxUses: number | null;
            expiresAt: Date | null;
            note: string | null;
            createdAt: Date;
        }[];
        total: number;
        limit: number;
        offset: number;
    }>;
    setActive(id: number, active: boolean): Promise<{
        id: number;
        code: string;
        points: number;
        active: boolean;
        usedCount: number;
        maxUses: number | null;
        expiresAt: Date | null;
        note: string | null;
        createdAt: Date;
    }>;
    listUsers(limit?: number, offset?: number, q?: string): Promise<{
        items: {
            id: number;
            email: string | null;
            firstName: string | null;
            lastName: string | null;
            points: number;
            role: number | null;
            status: number | null;
            createdAt: Date;
            updatedAt: Date;
        }[];
        total: number;
        limit: number;
        offset: number;
    }>;
    adjustPoints(userId: number, amount: number, note?: string): Promise<{
        amount: number;
        balance: number;
        transactionId: number;
    }>;
    stats(): Promise<{
        totalUsers: number;
        activeUsers: number;
        totalPoints: number;
        totalCodes: number;
        usedCodes: number;
        todayCheckins: number;
    }>;
    private toDto;
}
