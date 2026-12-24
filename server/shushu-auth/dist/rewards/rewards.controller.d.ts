import type { JwtPayloadType } from '../auth/strategies/types/jwt-payload.type';
import type { RequestWithUser } from '../utils/types/request-with-user.type';
import { AiInterpretDto } from './dto/ai-interpret.dto';
import { MusicDownloadDto } from './dto/music-download.dto';
import { RedeemCodeDto } from './dto/redeem-code.dto';
import { RedemptionService } from './redemption.service';
import { InviteCodeService } from './invite-code.service';
import { RewardsService } from './rewards.service';
export declare class RewardsController {
    private readonly rewardsService;
    private readonly inviteCodeService;
    private readonly redemptionService;
    constructor(rewardsService: RewardsService, inviteCodeService: InviteCodeService, redemptionService: RedemptionService);
    summary(request: RequestWithUser<JwtPayloadType>): Promise<{
        balance: number;
        todayCheckedIn: boolean;
        pricing: import("./rewards.types").InterpretPricing;
        checkinPoints: number;
        referralBonus: number;
        musicDownloadCost: number;
        musicDownloadDailyLimit: number;
        musicDownloadsToday: number;
    }>;
    checkIn(request: RequestWithUser<JwtPayloadType>): Promise<import("./rewards.service").PointChangeResult & {
        date: string;
        checkinPoints: number;
    }>;
    ledger(request: RequestWithUser<JwtPayloadType>, limit?: string): Promise<import("./entities/point-transaction.entity").PointTransactionEntity[]>;
    aiInterpret(request: RequestWithUser<JwtPayloadType>, dto: AiInterpretDto): Promise<{
        authorized: boolean;
        amount: number;
        balance: number;
        transactionId: number;
        alreadyProcessed?: boolean;
        mode: import("./rewards.types").InterpretMode;
        cost: number;
    }>;
    musicDownload(request: RequestWithUser<JwtPayloadType>, dto: MusicDownloadDto): Promise<{
        authorized: boolean;
        amount: number;
        balance: number;
        transactionId: number;
        alreadyProcessed?: boolean;
        cost: number;
        songId: number;
        remainingToday: number;
    }>;
    redeem(request: RequestWithUser<JwtPayloadType>, dto: RedeemCodeDto): Promise<{
        amount: number;
        balance: number;
        transactionId: number;
        code: string;
        points: number;
    }>;
    myReferral(request: RequestWithUser<JwtPayloadType>): Promise<{
        code: string;
        usedCount: number;
        active: boolean;
        bonus: number;
    }>;
}
export declare class ReferralPublicController {
    private readonly inviteCodeService;
    constructor(inviteCodeService: InviteCodeService);
    validate(code: string): Promise<{
        valid: boolean;
        code: string;
    }>;
}
