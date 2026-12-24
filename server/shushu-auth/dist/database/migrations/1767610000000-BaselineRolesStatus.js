"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.BaselineRolesStatus1767610000000 = void 0;
class BaselineRolesStatus1767610000000 {
    constructor() {
        this.name = 'BaselineRolesStatus1767610000000';
    }
    async up(queryRunner) {
        await queryRunner.query(`INSERT INTO "role" ("id", "name") VALUES (1, 'admin'), (2, 'user') ON CONFLICT ("id") DO NOTHING`);
        await queryRunner.query(`INSERT INTO "status" ("id", "name") VALUES (1, 'active'), (2, 'inactive') ON CONFLICT ("id") DO NOTHING`);
    }
    async down(queryRunner) {
        await queryRunner.query(`DELETE FROM "role" WHERE "id" IN (1, 2)`);
        await queryRunner.query(`DELETE FROM "status" WHERE "id" IN (1, 2)`);
    }
}
exports.BaselineRolesStatus1767610000000 = BaselineRolesStatus1767610000000;
//# sourceMappingURL=1767610000000-BaselineRolesStatus.js.map