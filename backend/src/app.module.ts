import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { JwtModule } from '@nestjs/jwt';
import { Device, Plan, Sale, Subscription, Tenant } from './entities';
import { AuthController, AuthGuard, AuthService } from './auth';
import { AdminController } from './admin';
import { LicenseController, LicenseService } from './license';
import { SyncController } from './sync';

@Module({
  imports: [
    TypeOrmModule.forRoot({
      type: 'postgres',
      url: process.env.DATABASE_URL,
      entities: [Plan, Tenant, Subscription, Device, Sale],
      synchronize: true, // MVP; schakel over op migraties voor productie
    }),
    TypeOrmModule.forFeature([Plan, Tenant, Subscription, Device, Sale]),
    JwtModule.register({
      global: true,
      secret: process.env.JWT_SECRET || 'dev-secret-change-me',
      signOptions: { expiresIn: '12h' },
    }),
  ],
  controllers: [AuthController, AdminController, LicenseController, SyncController],
  providers: [AuthService, AuthGuard, LicenseService],
})
export class AppModule {}
