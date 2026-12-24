import type { JwtPayloadType } from '../auth/strategies/types/jwt-payload.type';
import type { RequestWithUser } from '../utils/types/request-with-user.type';
import { AdjustPointsDto } from './dto/adjust-points.dto';
import { CreateRedemptionCodesDto } from './dto/create-redemption-code.dto';
import { RedemptionService } from './redemption.service';
export declare class AdminController {
    private readonly redemptionService;
    constructor(redemptionService: RedemptionService);
    stats(): Promise<{
        totalUsers: number;
        activeUsers: number;
        totalPoints: number;
        totalCodes: number;
        usedCodes: number;
        todayCheckins: number;
    }>;
    users(limit?: string, offset?: string, q?: string): Promise<{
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
    adjustPoints(id: string, dto: AdjustPointsDto): Promise<{
        amount: number;
        balance: number;
        transactionId: number;
    }>;
    codes(limit?: string, offset?: string, active?: string): Promise<{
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
    createCodes(request: RequestWithUser<JwtPayloadType>, dto: CreateRedemptionCodesDto): Promise<{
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
    setCodeActive(id: string, body: {
        active?: boolean;
    }): Promise<{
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
}
