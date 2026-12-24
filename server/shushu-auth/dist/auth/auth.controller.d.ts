import { AuthService } from './auth.service';
import { AuthEmailLoginDto } from './dto/auth-email-login.dto';
import { AuthForgotPasswordDto } from './dto/auth-forgot-password.dto';
import { AuthConfirmEmailDto } from './dto/auth-confirm-email.dto';
import { AuthResendConfirmEmailDto } from './dto/auth-resend-confirm-email.dto';
import { AuthResetPasswordDto } from './dto/auth-reset-password.dto';
import { AuthUpdateDto } from './dto/auth-update.dto';
import { AuthRegisterLoginDto } from './dto/auth-register-login.dto';
import { LoginResponseDto } from './dto/login-response.dto';
import { NullableType } from '../utils/types/nullable.type';
import { User } from '../users/domain/user';
import { RefreshResponseDto } from './dto/refresh-response.dto';
import type { RequestWithUser } from '../utils/types/request-with-user.type';
import type { JwtPayloadType } from './strategies/types/jwt-payload.type';
import type { JwtRefreshPayloadType } from './strategies/types/jwt-refresh-payload.type';
export declare class AuthController {
    private readonly service;
    constructor(service: AuthService);
    login(loginDto: AuthEmailLoginDto): Promise<LoginResponseDto>;
    register(createUserDto: AuthRegisterLoginDto): Promise<{
        message: string;
        email: string;
    }>;
    resendConfirmationEmail(dto: AuthResendConfirmEmailDto): Promise<{
        message: string;
    }>;
    confirmEmail(confirmEmailDto: AuthConfirmEmailDto): Promise<void>;
    confirmNewEmail(confirmEmailDto: AuthConfirmEmailDto): Promise<void>;
    forgotPassword(forgotPasswordDto: AuthForgotPasswordDto): Promise<void>;
    resetPassword(resetPasswordDto: AuthResetPasswordDto): Promise<void>;
    me(request: RequestWithUser<JwtPayloadType>): Promise<NullableType<User>>;
    refresh(request: RequestWithUser<JwtRefreshPayloadType>): Promise<RefreshResponseDto>;
    logout(request: RequestWithUser<JwtPayloadType>): Promise<void>;
    update(request: RequestWithUser<JwtPayloadType>, userDto: AuthUpdateDto): Promise<NullableType<User>>;
    delete(request: RequestWithUser<JwtPayloadType>): Promise<void>;
}
