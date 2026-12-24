import { EntityRelationalHelper } from '../../utils/relational-entity-helper';
import { UserEntity } from '../../users/infrastructure/persistence/relational/entities/user.entity';
export declare class InviteCodeEntity extends EntityRelationalHelper {
    id: number;
    code: string;
    ownerUserId: number | null;
    owner?: UserEntity | null;
    active: boolean;
    usedCount: number;
    maxUses: number | null;
    createdAt: Date;
    updatedAt: Date;
}
