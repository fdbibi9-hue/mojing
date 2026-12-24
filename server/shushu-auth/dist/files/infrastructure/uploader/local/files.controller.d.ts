import { FilesLocalService } from './files.service';
import { FileResponseDto } from './dto/file-response.dto';
import type { Response as ExpressResponse } from 'express';
export declare class FilesLocalController {
    private readonly filesService;
    constructor(filesService: FilesLocalService);
    uploadFile(file: Express.Multer.File): Promise<FileResponseDto>;
    download(path: string, response: ExpressResponse): void;
}
