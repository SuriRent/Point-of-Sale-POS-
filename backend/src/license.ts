import {
  Body,
  Controller,
  ForbiddenException,
  Get,
  Injectable,
  HttpException,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { JwtService } from '@nestjs/jwt';
import { Repository } from 'typeorm';
import { generateKeyPairSync } from 'crypto';
import { IsOptional, IsString } from 'class-validator';
import { Device, Subscription } from './entities';
import { AuthGuard } from './auth';

class ActivateDto {
  @IsString() deviceId: string;
  @IsOptional() @IsString() name?: string;
}

const TOKEN_DAYS = 7; // hoe lang de POS offline mag werken tussen syncs
const GRACE_DAYS = 3; // extra respijt na einde abonnement

@Injectable()
export class LicenseService {
  private privateKey: string;
  publicKey: string;

  constructor(
    @InjectRepository(Subscription) private subs: Repository<Subscription>,
    @InjectRepository(Device) private devices: Repository<Device>,
    private jwt: JwtService,
  ) {
    const priv = process.env.LICENSE_PRIVATE_KEY?.replace(/\\n/g, '\n');
    const pub = process.env.LICENSE_PUBLIC_KEY?.replace(/\\n/g, '\n');
    if (priv && pub) {
      this.privateKey = priv;
      this.publicKey = pub;
    } else {
      console.warn('LICENSE_*_KEY niet gezet: tijdelijke sleutels (alleen dev)');
      const k = generateKeyPairSync('rsa', {
        modulusLength: 2048,
        publicKeyEncoding: { type: 'spki', format: 'pem' },
        privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
      });
      this.privateKey = k.privateKey;
      this.publicKey = k.publicKey;
    }
  }

  async activate(tenantId: string, dto: ActivateDto) {
    const sub = await this.subs.findOneBy({ tenantId });
    if (!sub) throw new HttpException('Geen abonnement', 402);
    const graceEnd = sub.validUntil.getTime() + GRACE_DAYS * 86400000;
    if (sub.status === 'expired' || Date.now() > graceEnd) {
      throw new HttpException('Abonnement verlopen', 402);
    }

    let device = await this.devices.findOneBy({ tenantId, deviceId: dto.deviceId });
    if (device?.blocked) throw new ForbiddenException('Apparaat geblokkeerd');
    if (!device) {
      const count = await this.devices.countBy({ tenantId });
      if (count >= sub.maxDevices) {
        throw new ForbiddenException('Maximum aantal apparaten bereikt');
      }
      device = this.devices.create({ tenantId, deviceId: dto.deviceId });
    }
    device.name = dto.name ?? device.name;
    device.lastSeen = new Date();
    await this.devices.save(device);

    const exp = Math.floor(
      Math.min(Date.now() + TOKEN_DAYS * 86400000, graceEnd) / 1000,
    );
    const token = await this.jwt.signAsync(
      {
        tid: tenantId,
        did: dto.deviceId,
        plan: sub.planId,
        status: sub.status,
        validUntil: sub.validUntil.toISOString(),
        exp,
      },
      { algorithm: 'RS256', privateKey: this.privateKey, expiresIn: undefined },
    );
    return { token, expiresAt: new Date(exp * 1000).toISOString() };
  }
}

@Controller('license')
export class LicenseController {
  constructor(private svc: LicenseService) {}

  @Get('public-key') publicKey() {
    return { publicKey: this.svc.publicKey };
  }

  @UseGuards(AuthGuard)
  @Post('activate') activate(@Req() req: any, @Body() dto: ActivateDto) {
    return this.svc.activate(req.user.tenantId, dto);
  }
}
