import { HydratedDocument } from 'mongoose';
import { EntityDocumentHelper } from '../../../../../utils/document-entity-helper';
export type FileSchemaDocument = HydratedDocument<FileSchemaClass>;
export declare class FileSchemaClass extends EntityDocumentHelper {
    path: string;
}
export declare const FileSchema: import("mongoose").Schema<FileSchemaClass, import("mongoose").Model<FileSchemaClass, any, any, any, any, any, FileSchemaClass>, {}, {}, {}, {}, import("mongoose").DefaultSchemaOptions, FileSchemaClass, import("mongoose").Document<unknown, {}, FileSchemaClass, {
    id: string;
}, import("mongoose").DefaultSchemaOptions> & Omit<FileSchemaClass & Required<{
    _id: string;
}> & {
    __v: number;
}, "id"> & {
    id: string;
}, {
    path?: import("mongoose").SchemaDefinitionProperty<string, FileSchemaClass, import("mongoose").Document<unknown, {}, FileSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<FileSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
    _id?: import("mongoose").SchemaDefinitionProperty<string, FileSchemaClass, import("mongoose").Document<unknown, {}, FileSchemaClass, {
        id: string;
    }, import("mongoose").DefaultSchemaOptions> & Omit<FileSchemaClass & Required<{
        _id: string;
    }> & {
        __v: number;
    }, "id"> & {
        id: string;
    }> | undefined;
}, FileSchemaClass>;
