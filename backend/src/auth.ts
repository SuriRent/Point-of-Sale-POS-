import {
  Body,
  CanActivate,
  Controller,
  ExecutionContext,
  Injectable,
  OnModuleInit,
  Post,
  UnauthorizedException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { JwtService } from '@nestjs/jwt';
import { Repository } from 'typeorm';
import * as bcrypt from 'bcryptjs';
import { IsBoolean, IsEmail, IsOptional, IsString } from 'class-validator';
import { Plan, Tenant } from './entities';

export class LoginDto {
  @IsEmail() email: string;
  @IsString() password: string;
  @IsOptional() @IsBoolean() device?: boolean;
}

@Injectable()
export class AuthService implements OnModuleInit {
  constructor(
    @InjectRepository(Tenant) private tenants: Repository<Tenant>,
    @InjectRepository(Plan) private plans: Repository<Plan>,
    private jwt: JwtService,
  ) {}

  async onModuleInit() {
    const defaults = [
      { id: 'basic', name: 'Basic', maxDevices: 1, priceSrd: 250 },
      { id: 'pro', name: 'Pro', maxDevices: 3, priceSrd: 600 },
      { id: 'enterprise', name: 'Enterprise', maxDevices: 20, priceSrd: 1500 },
    ];
    for (const p of defaults) {
      if (!(await this.plans.findOneBy({ id: p.id }))) await this.plans.save(p);
    }
    const email = process.env.ADMIN_EMAIL;
    const password = process.env.ADMIN_PASSWORD;
    if (email && password && !(await this.tenants.findOneBy({ email }))) {
      await this.tenants.save({
        name: 'Platform admin',
        email,
        passwordHash: await bcrypt.hash(password, 10),
        isAdmin: true,
      });
    }
  }

  async login(dto: LoginDto) {
    const t = await this.tenants.findOneBy({ email: dto.email.toLowerCase() });
    if (!t || !(await bcrypt.compare(dto.password, t.passwordHash))) {
      throw new UnauthorizedException('Ongeldige inloggegevens');
    }
    const accessToken = await this.jwt.signAsync(
      { sub: t.id, isAdmin: t.isAdmin },
      { expiresIn: dto.device && !t.isAdmin ? '30d' : '12h' },
    );
    return { accessToken, tenant: { id: t.id, name: t.name, isAdmin: t.isAdmin } };
  }
}

@Controller('auth')
export class AuthController {
  constructor(private auth: AuthService) {}
  @Post('login') login(@Body() dto: LoginDto) {
    return this.auth.login(dto);
  }
}

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private jwt: JwtService) {}
  async canActivate(ctx: ExecutionContext) {
    const req = ctx.switchToHttp().getRequest();
    const h: string = req.headers.authorization || '';
    if (!h.startsWith('Bearer ')) throw new UnauthorizedException();
    try {
      const p = await this.jwt.verifyAsync(h.slice(7));
      req.user = { tenantId: p.sub, isAdmin: !!p.isAdmin };
      return true;
    } catch {
      throw new UnauthorizedException();
    }
  }
}

@Injectable()
export class AdminGuard extends AuthGuard {
  async canActivate(ctx: ExecutionContext) {
    await super.canActivate(ctx);
    if (!ctx.switchToHttp().getRequest().user.isAdmin) {
      throw new UnauthorizedException();
    }
    return true;
  }
}
