import {
  Column,
  CreateDateColumn,
  Entity,
  Index,
  PrimaryGeneratedColumn,
  PrimaryColumn,
} from 'typeorm';

export type SubStatus = 'trial' | 'active' | 'past_due' | 'expired';

@Entity()
export class Plan {
  @PrimaryColumn() id: string; // basic | pro | enterprise
  @Column() name: string;
  @Column({ type: 'int' }) maxDevices: number;
  @Column({ type: 'numeric', default: 0 }) priceSrd: number;
}

@Entity()
export class Tenant {
  @PrimaryGeneratedColumn('uuid') id: string;
  @Column() name: string;
  @Column({ unique: true }) email: string;
  @Column() passwordHash: string;
  @Column({ default: false }) isAdmin: boolean;
  @CreateDateColumn() createdAt: Date;
}

@Entity()
export class Subscription {
  @PrimaryGeneratedColumn('uuid') id: string;
  @Index() @Column() tenantId: string;
  @Column() planId: string;
  @Column({ default: 'trial' }) status: SubStatus;
  @Column({ type: 'timestamptz' }) validUntil: Date;
  @Column({ type: 'int', default: 1 }) maxDevices: number;
}

@Entity()
export class Device {
  @PrimaryGeneratedColumn('uuid') id: string;
  @Index() @Column() tenantId: string;
  @Column() deviceId: string; // door de app gegenereerd
  @Column({ default: '' }) name: string;
  @Column({ default: false }) blocked: boolean;
  @Column({ type: 'timestamptz', nullable: true }) lastSeen: Date | null;
}

@Entity()
export class Sale {
  @PrimaryColumn('uuid') id: string; // door de POS gegenereerd -> idempotent
  @Index() @Column() tenantId: string;
  @Column() deviceId: string;
  @Column({ type: 'jsonb' }) payload: any;
  @Column({ type: 'numeric' }) total: number;
  @Column({ default: 'SRD' }) currency: string;
  @Column({ type: 'timestamptz' }) soldAt: Date;
  @CreateDateColumn() syncedAt: Date;
}
