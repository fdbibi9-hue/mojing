import mongoose, { HydratedDocument } from 'mongoose';
import { EntityDocumentHelper } from '../../../../../utils/document-entity-helper';
export type SessionSchemaDocument = HydratedDocument<SessionSchemaClass>;
export declare class SessionSchemaClass extends EntityDocumentHelper {
    user: string;
    hash: string;
    createdAt: Date;
    updatedAt: Date;
    deletedAt: Date;
}
export declare const SessionSchema: mongoose.Schema<SessionSchemaClass, mongoose.Model<SessionSchemaClass, any, any, any, any, any, SessionSchemaClass>, {}, {}, {}, {}, mongoose.DefaultSchemaOptions, SessionSchemaClass, mongoose.Document<unknown, {}, SessionSchemaClass, {
    id: string;
}, mongoose.DefaultSchemaOptions> & Omit<SessionSchemaClass & Required<{
    _id: string;
}> & {
    __v: number;
}, "id"> & {
    id: string;
}, {
    user?: mongoose.SchemaDefinitionProperty<string, SessionSchemaClass, mongoose.Document<unknown, {}, SessionSchemaClass, {
        id: string;
    }, mongoose.DefaultSchemaOptions> & Omit<SessionSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    hash?: mongoose.SchemaDefinitionProperty<string, SessionSchemaClass, mongoose.Document<unknown, {}, SessionSchemaClass, {
        id: string;
    }, mongoose.DefaultSchemaOptions> & Omit<SessionSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    createdAt?: mongoose.SchemaDefinitionProperty<Date, SessionSchemaClass, mongoose.Document<unknown, {}, SessionSchemaClass, {
        id: string;
    }, mongoose.DefaultSchemaOptions> & Omit<SessionSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    updatedAt?: mongoose.SchemaDefinitionProperty<Date, SessionSchemaClass, mongoose.Document<unknown, {}, SessionSchemaClass, {
        id: string;
    }, mongoose.DefaultSchemaOptions> & Omit<SessionSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    deletedAt?: mongoose.SchemaDefinitionProperty<Date, SessionSchemaClass, mongoose.Document<unknown, {}, SessionSchemaClass, {
        id: string;
    }, mongoose.DefaultSchemaOptions> & Omit<SessionSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    _id?: mongoose.SchemaDefinitionProperty<string, SessionSchemaClass, mongoose.Document<unknown, {}, SessionSchemaClass, {
        id: string;
    }, mongoose.DefaultSchemaOptions> & Omit<SessionSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
}, SessionSchemaClass>;
