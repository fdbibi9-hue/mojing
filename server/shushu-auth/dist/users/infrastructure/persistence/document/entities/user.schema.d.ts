import { HydratedDocument } from 'mongoose';
import { FileSchemaClass } from '../../../../../files/infrastructure/persistence/document/entities/file.schema';
import { EntityDocumentHelper } from '../../../../../utils/document-entity-helper';
import { StatusSchema } from '../../../../../statuses/infrastructure/persistence/document/entities/status.schema';
import { RoleSchema } from '../../../../../roles/infrastructure/persistence/document/entities/role.schema';
export type UserSchemaDocument = HydratedDocument<UserSchemaClass>;
export declare class UserSchemaClass extends EntityDocumentHelper {
    email: string | null;
    password?: string;
    provider: string;
    socialId?: string | null;
    firstName: string | null;
    lastName: string | null;
    photo?: FileSchemaClass | null;
    role?: RoleSchema | null;
    status?: StatusSchema;
    createdAt: Date;
    updatedAt: Date;
    deletedAt: Date;
}
export declare const UserSchema: import("mongoose").Schema<UserSchemaClass, import("mongoose").Model<UserSchemaClass, any, any, any, any, any, UserSchemaClass>, {}, {}, {}, {}, import("mongoose").DefaultSchemaOptions, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
    id: string;
}, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
    _id: string;
}> & {
    __v: number;
}, "id"> & {
    id: string;
}, {
    email?: import("mongoose").SchemaDefinitionProperty<string | null, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    password?: import("mongoose").SchemaDefinitionProperty<string | undefined, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    provider?: import("mongoose").SchemaDefinitionProperty<string, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    socialId?: import("mongoose").SchemaDefinitionProperty<string | null | undefined, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    firstName?: import("mongoose").SchemaDefinitionProperty<string | null, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    lastName?: import("mongoose").SchemaDefinitionProperty<string | null, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    photo?: import("mongoose").SchemaDefinitionProperty<FileSchemaClass | null | undefined, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    role?: import("mongoose").SchemaDefinitionProperty<RoleSchema | null | undefined, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    status?: import("mongoose").SchemaDefinitionProperty<StatusSchema | undefined, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    createdAt?: import("mongoose").SchemaDefinitionProperty<Date, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    updatedAt?: import("mongoose").SchemaDefinitionProperty<Date, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    deletedAt?: import("mongoose").SchemaDefinitionProperty<Date, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    _id?: import("mongoose").SchemaDefinitionProperty<string, UserSchemaClass, import("mongoose").Document<unknown, {}, UserSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<UserSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
}, UserSchemaClass>;
