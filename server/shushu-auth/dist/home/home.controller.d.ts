import { HomeService } from './home.service';
export declare class HomeController {
    private readonly service;
    constructor(service: HomeService);
    appInfo(): {
        name: string | undefined;
    };
}
