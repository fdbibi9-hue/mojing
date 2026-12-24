"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.AuthRewards1767580000000 = void 0;
class AuthRewards1767580000000 {
    constructor() {
        this.name = 'AuthRewards1767580000000';
    }
    async up(queryRunner) {
        await queryRunner.query(`ALTER TABLE "user" ADD "points" integer NOT NULL DEFAULT '10'`);
        await queryRunner.query(`ALTER TABLE "user" ADD "referredByUserId" integer`);
        await queryRunner.query(`ALTER TABLE "user" ADD "referredByInviteCodeId" integer`);
        await queryRunner.query(`ALTER TABLE "user" ADD "referralRewardedAt" TIMESTAMP WITH TIME ZONE`);
        await queryRunner.query(`CREATE TABLE "invite_code" (
        "id" SERIAL NOT NULL,
        "code" character varying(32) NOT NULL,
        "ownerUserId" integer,
        "active" boolean NOT NULL DEFAULT true,
        "usedCount" integer NOT NULL DEFAULT '0',
        "maxUses" integer,
        "createdAt" TIMESTAMP NOT NULL DEFAULT now(),
        "updatedAt" TIMESTAMP NOT NULL DEFAULT now(),
        CONSTRAINT "UQ_invite_code_code" UNIQUE ("code"),
        CONSTRAINT "PK_invite_code" PRIMARY KEY ("id")
      )`);
        await queryRunner.query(`CREATE INDEX "IDX_invite_code_owner" ON "invite_code" ("ownerUserId")`);
        await queryRunner.query(`CREATE TABLE "point_transaction" (
        "id" SERIAL NOT NULL,
        "userId" integer NOT NULL,
        "amount" integer NOT NULL,
        "type" character varying(32) NOT NULL,
        "reference" character varying(96),
        "balanceAfter" integer NOT NULL,
        "metadata" jsonb,
        "createdAt" TIMESTAMP NOT NULL DEFAULT now(),
        CONSTRAINT "PK_point_transaction" PRIMARY KEY ("id")
      )`);
        await queryRunner.query(`CREATE UNIQUE INDEX "UQ_point_transaction_user_type_reference" ON "point_transaction" ("userId", "type", "reference")`);
        await queryRunner.query(`CREATE INDEX "IDX_point_transaction_user_created" ON "point_transaction" ("userId", "createdAt")`);
        await queryRunner.query(`ALTER TABLE "invite_code" ADD CONSTRAINT "FK_invite_code_owner" FOREIGN KEY ("ownerUserId") REFERENCES "user"("id") ON DELETE SET NULL ON UPDATE NO ACTION`);
        await queryRunner.query(`ALTER TABLE "user" ADD CONSTRAINT "FK_user_referred_by" FOREIGN KEY ("referredByUserId") REFERENCES "user"("id") ON DELETE SET NULL ON UPDATE NO ACTION`);
        await queryRunner.query(`ALTER TABLE "user" ADD CONSTRAINT "FK_user_referred_invite" FOREIGN KEY ("referredByInviteCodeId") REFERENCES "invite_code"("id") ON DELETE SET NULL ON UPDATE NO ACTION`);
        await queryRunner.query(`ALTER TABLE "point_transaction" ADD CONSTRAINT "FK_point_transaction_user" FOREIGN KEY ("userId") REFERENCES "user"("id") ON DELETE CASCADE ON UPDATE NO ACTION`);
    }
    async down(queryRunner) {
        await queryRunner.query(`ALTER TABLE "point_transaction" DROP CONSTRAINT "FK_point_transaction_user"`);
        await queryRunner.query(`ALTER TABLE "user" DROP CONSTRAINT "FK_user_referred_invite"`);
        await queryRunner.query(`ALTER TABLE "user" DROP CONSTRAINT "FK_user_referred_by"`);
        await queryRunner.query(`ALTER TABLE "invite_code" DROP CONSTRAINT "FK_invite_code_owner"`);
        await queryRunner.query(`DROP INDEX "public"."IDX_point_transaction_user_created"`);
        await queryRunner.query(`DROP INDEX "public"."UQ_point_transaction_user_type_reference"`);
        await queryRunner.query(`DROP TABLE "point_transaction"`);
        await queryRunner.query(`DROP INDEX "public"."IDX_invite_code_owner"`);
        await queryRunner.query(`DROP TABLE "invite_code"`);
        await queryRunner.query(`ALTER TABLE "user" DROP COLUMN "referralRewardedAt"`);
        await queryRunner.query(`ALTER TABLE "user" DROP COLUMN "referredByInviteCodeId"`);
        await queryRunner.query(`ALTER TABLE "user" DROP COLUMN "referredByUserId"`);
        await queryRunner.query(`ALTER TABLE "user" DROP COLUMN "points"`);
    }
}
exports.AuthRewards1767580000000 = AuthRewards1767580000000;
//# sourceMappingURL=1767580000000-AuthRewards.js.map