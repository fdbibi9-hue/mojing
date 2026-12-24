import { ConfigService } from '@nestjs/config';
import { DataSource } from 'typeorm';
import { AllConfigType } from '../config/config.type';
import { RewardsService } from './rewards.service';
export declare class ReferralService {
    private readonly dataSource;
    private readonly configService;
    private readonly rewardsService;
    private readonly logger;
    constructor(dataSource: DataSource, configService: ConfigService<AllConfigType>, rewardsService: RewardsService);
    rewardOnEmailConfirmed(userId: number): Promise<{
        rewarded: boolean;
        bonus?: number;
        inviterId?: number;
    }>;
    private lockUser;
}
