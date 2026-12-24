"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.SessionMapper = void 0;
const user_1 = require("../../../../../users/domain/user");
const session_1 = require("../../../../domain/session");
const session_schema_1 = require("../entities/session.schema");
class SessionMapper {
    static toDomain(raw) {
        const domainEntity = new session_1.Session();
        domainEntity.id = raw._id.toString();
        if (raw.user) {
            const user = new user_1.User();
            user.id = raw.user.toString();
            domainEntity.user = user;
        }
        domainEntity.hash = raw.hash;
        domainEntity.createdAt = raw.createdAt;
        domainEntity.updatedAt = raw.updatedAt;
        domainEntity.deletedAt = raw.deletedAt;
        return domainEntity;
    }
    static toPersistence(domainEntity) {
        const sessionEntity = new session_schema_1.SessionSchemaClass();
        if (domainEntity.id && typeof domainEntity.id === 'string') {
            sessionEntity._id = domainEntity.id;
        }
        sessionEntity.user = domainEntity.user.id.toString();
        sessionEntity.hash = domainEntity.hash;
        sessionEntity.createdAt = domainEntity.createdAt;
        sessionEntity.updatedAt = domainEntity.updatedAt;
        sessionEntity.deletedAt = domainEntity.deletedAt;
        return sessionEntity;
    }
}
exports.SessionMapper = SessionMapper;
//# sourceMappingURL=session.mapper.js.map