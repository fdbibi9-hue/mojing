import { EntityRelationalHelper } from '../../utils/relational-entity-helper';
import { UserEntity } from '../../users/infrastructure/persistence/relational/entities/user.entity';
export declare enum PointTransactionType {
    CheckIn = "checkin",
    ReferralBonus = "referral_bonus",
    AiInterpretQuick = "ai_quick",
    AiInterpretFull = "ai_full",
    Redemption = "redeem",
    AdminAdjustment = "admin_adjustment",
    MusicDownload = "music_download"
}
export declare class PointTransactionEntity extends EntityRelationalHelper {
    id: number;
    userId: number;
    user?: UserEntity;
    amount: number;
    type: string;
    reference: string | null;
    balanceAfter: number;
    metadata: Record<string, unknown> | null;
    createdAt: Date;
}
