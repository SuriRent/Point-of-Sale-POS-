import { Body, Controller, Post, Req, UseGuards } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsISO8601,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  ValidateNested,
} from 'class-validator';
import { Sale } from './entities';
import { AuthGuard } from './auth';

class SaleDto {
  @IsUUID() id: string;
  @IsNumber() total: number;
  @IsOptional() @IsString() currency?: string;
  @IsISO8601() soldAt: string;
  @IsOptional() payload: any;
}

class SyncDto {
  @IsString() deviceId: string;
  @IsArray() @ArrayMaxSize(500) @ValidateNested({ each: true }) @Type(() => SaleDto)
  sales: SaleDto[];
}

@Controller('sync')
@UseGuards(AuthGuard)
export class SyncController {
  constructor(@InjectRepository(Sale) private sales: Repository<Sale>) {}

  // Idempotent: reeds bestaande verkoop-ID's worden genegeerd.
  @Post('sales') async push(@Req() req: any, @Body() dto: SyncDto) {
    const rows = dto.sales.map((s) => ({
      id: s.id,
      tenantId: req.user.tenantId,
      deviceId: dto.deviceId,
      payload: s.payload ?? {},
      total: s.total,
      currency: s.currency ?? 'SRD',
      soldAt: new Date(s.soldAt),
    }));
    if (rows.length) {
      await this.sales
        .createQueryBuilder()
        .insert()
        .values(rows)
        .orIgnore()
        .execute();
    }
    return { accepted: rows.map((r) => r.id) };
  }
}
