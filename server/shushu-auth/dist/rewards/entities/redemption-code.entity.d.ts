import { EntityRelationalHelper } from '../../utils/relational-entity-helper';
import { UserEntity } from '../../users/infrastructure/persistence/relational/entities/user.entity';
export declare class RedemptionCodeEntity extends EntityRelationalHelper {
    id: number;
    code: string;
    points: number;
    active: boolean;
    usedCount: number;
    maxUses: number | null;
    expiresAt: Date | null;
    note: string | null;
    createdByUserId: number | null;
    createdBy?: UserEntity | null;
    createdAt: Date;
    updatedAt: Date;
}
