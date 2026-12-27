import {
  Body,
  Controller,
  Get,
  Injectable,
  Param,
  Patch,
  Post,
  UseGuards,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import * as bcrypt from 'bcryptjs';
import { IsEmail, IsIn, IsISO8601, IsOptional, IsString, MinLength } from 'class-validator';
import { Plan, Subscription, Tenant } from './entities';
import { AdminGuard } from './auth';

class CreateTenantDto {
  @IsString() name: string;
  @IsEmail() email: string;
  @MinLength(8) password: string;
  @IsOptional() @IsString() planId?: string;
  @IsOptional() trialDays?: number;
}

class UpdateSubDto {
  @IsOptional() @IsString() planId?: string;
  @IsOptional() @IsIn(['trial', 'active', 'past_due', 'expired']) status?: any;
  @IsOptional() @IsISO8601() validUntil?: string;
}

@Controller('admin')
@UseGuards(AdminGuard)
export class AdminController {
  constructor(
    @InjectRepository(Tenant) private tenants: Repository<Tenant>,
    @InjectRepository(Subscription) private subs: Repository<Subscription>,
    @InjectRepository(Plan) private plans: Repository<Plan>,
  ) {}

  @Get('plans') listPlans() {
    return this.plans.find();
  }

  @Get('tenants') async list() {
    const tenants = await this.tenants.find({ where: { isAdmin: false } });
    const subs = await this.subs.find();
    return tenants.map((t) => ({
      id: t.id,
      name: t.name,
      email: t.email,
      createdAt: t.createdAt,
      subscription: subs.find((s) => s.tenantId === t.id) ?? null,
    }));
  }

  @Post('tenants') async create(@Body() dto: CreateTenantDto) {
    const plan = await this.plans.findOneByOrFail({ id: dto.planId ?? 'basic' });
    const t = await this.tenants.save({
      name: dto.name,
      email: dto.email.toLowerCase(),
      passwordHash: await bcrypt.hash(dto.password, 10),
    });
    const validUntil = new Date(Date.now() + (dto.trialDays ?? 14) * 86400000);
    const sub = await this.subs.save({
      tenantId: t.id,
      planId: plan.id,
      status: 'trial',
      validUntil,
      maxDevices: plan.maxDevices,
    });
    return { id: t.id, subscription: sub };
  }

  @Patch('tenants/:id/subscription') async update(
    @Param('id') id: string,
    @Body() dto: UpdateSubDto,
  ) {
    const sub = await this.subs.findOneByOrFail({ tenantId: id });
    if (dto.planId) {
      const plan = await this.plans.findOneByOrFail({ id: dto.planId });
      sub.planId = plan.id;
      sub.maxDevices = plan.maxDevices;
    }
    if (dto.status) sub.status = dto.status;
    if (dto.validUntil) sub.validUntil = new Date(dto.validUntil);
    return this.subs.save(sub);
  }
}
