"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.RedemptionCodes1767600000000 = void 0;
class RedemptionCodes1767600000000 {
    constructor() {
        this.name = 'RedemptionCodes1767600000000';
    }
    async up(queryRunner) {
        await queryRunner.query(`CREATE TABLE "redemption_code" (
        "id" SERIAL NOT NULL,
        "code" character varying(40) NOT NULL,
        "points" integer NOT NULL,
        "active" boolean NOT NULL DEFAULT true,
        "usedCount" integer NOT NULL DEFAULT '0',
        "maxUses" integer,
        "expiresAt" TIMESTAMP WITH TIME ZONE,
        "note" character varying(200),
        "createdByUserId" integer,
        "createdAt" TIMESTAMP NOT NULL DEFAULT now(),
        "updatedAt" TIMESTAMP NOT NULL DEFAULT now(),
        CONSTRAINT "UQ_redemption_code_code" UNIQUE ("code"),
        CONSTRAINT "PK_redemption_code" PRIMARY KEY ("id")
      )`);
        await queryRunner.query(`CREATE INDEX "IDX_redemption_code_created" ON "redemption_code" ("createdAt")`);
        await queryRunner.query(`ALTER TABLE "redemption_code" ADD CONSTRAINT "FK_redemption_code_created_by" FOREIGN KEY ("createdByUserId") REFERENCES "user"("id") ON DELETE SET NULL ON UPDATE NO ACTION`);
    }
    async down(queryRunner) {
        await queryRunner.query(`ALTER TABLE "redemption_code" DROP CONSTRAINT "FK_redemption_code_created_by"`);
        await queryRunner.query(`DROP INDEX "public"."IDX_redemption_code_created"`);
        await queryRunner.query(`DROP TABLE "redemption_code"`);
    }
}
exports.RedemptionCodes1767600000000 = RedemptionCodes1767600000000;
//# sourceMappingURL=1767600000000-RedemptionCodes.js.map