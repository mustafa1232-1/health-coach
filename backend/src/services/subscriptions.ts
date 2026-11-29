import { DiscountType, Prisma } from '@prisma/client';
import { DateTime } from 'luxon';
import { prisma } from '../db';
import { badRequest } from '../lib/errors';
import { notifyUser } from '../lib/notify';
import { now, tz } from '../lib/time';

export function computeFinalPrice(base: number, type: DiscountType, value: number) {
  let final = base;
  if (type === 'FIXED') final = base - value;
  if (type === 'PERCENT') final = base - (base * Math.min(Math.max(value, 0), 100)) / 100;
  return Math.max(0, Math.round(final));
}

export interface SubInput {
  months: number;
  basePrice: number;
  discountType?: DiscountType;
  discountValue?: number;
  startDate?: string; // YYYY-MM-DD, default today
  notes?: string | null;
  payment?: { amount?: number; method?: string; note?: string | null } | null; // null/undefined amount => finalPrice
  recordPayment?: boolean;
}

const fmt = (d: Date) => DateTime.fromJSDate(d).setZone(tz()).toISODate()!;

export async function currentSubscription(userId: string, tx: Prisma.TransactionClient = prisma) {
  return tx.subscription.findFirst({ where: { userId, status: { in: ['ACTIVE', 'FROZEN'] } }, orderBy: { endDate: 'desc' } });
}

/** Activate a pending user or renew an existing one. */
export async function addSubscription(userId: string, input: SubInput, mode: 'activate' | 'renew') {
  if (input.months < 1 || input.months > 36) throw badRequest('invalid_months');
  const discountType = input.discountType ?? 'NONE';
  const discountValue = discountType === 'NONE' ? 0 : input.discountValue ?? 0;
  const finalPrice = computeFinalPrice(input.basePrice, discountType, discountValue);

  const result = await prisma.$transaction(async (tx) => {
    const user = await tx.user.findUniqueOrThrow({ where: { id: userId } });
    if (user.role !== 'USER') throw badRequest('not_a_user');
    const current = await currentSubscription(userId, tx);
    let start = input.startDate ? DateTime.fromISO(input.startDate, { zone: tz() }).startOf('day') : now().startOf('day');
    // renewal stacks after the current period
    if (mode === 'renew' && current && current.status === 'ACTIVE') {
      const curEnd = DateTime.fromJSDate(current.endDate).setZone(tz());
      if (curEnd > start) start = curEnd;
    }
    if (current && current.status === 'FROZEN') throw badRequest('subscription_frozen');
    const end = start.plus({ months: input.months });
    if (current && mode === 'renew' && current.status === 'ACTIVE' && DateTime.fromJSDate(current.endDate) <= now()) {
      await tx.subscription.update({ where: { id: current.id }, data: { status: 'ENDED' } });
    }
    const sub = await tx.subscription.create({
      data: {
        userId,
        months: input.months,
        basePrice: input.basePrice,
        discountType,
        discountValue,
        finalPrice,
        startDate: start.toJSDate(),
        endDate: end.toJSDate(),
        isRenewal: mode === 'renew' || !!current || (await tx.subscription.count({ where: { userId } })) > 0,
        notes: input.notes ?? null,
      },
    });
    if (input.recordPayment !== false) {
      const amount = input.payment?.amount ?? finalPrice;
      if (amount > 0) {
        await tx.payment.create({
          data: { userId, subscriptionId: sub.id, amount, method: input.payment?.method ?? 'cash', note: input.payment?.note ?? null },
        });
      }
    }
    await tx.user.update({
      where: { id: userId },
      data: { status: 'ACTIVE', activatedAt: user.activatedAt ?? new Date() },
    });
    return sub;
  });

  if (mode === 'activate') {
    await notifyUser(userId, { type: 'activation', titleKey: 'activated_title', bodyKey: 'activated_body', vars: { months: input.months } });
  } else {
    await notifyUser(userId, { type: 'subscription', titleKey: 'renewed_title', bodyKey: 'renewed_body', vars: { date: fmt(result.endDate) } });
  }
  return result;
}

export async function freezeSubscription(userId: string) {
  const sub = await currentSubscription(userId);
  if (!sub || sub.status !== 'ACTIVE') throw badRequest('no_active_subscription');
  await prisma.$transaction([
    prisma.subscription.update({ where: { id: sub.id }, data: { status: 'FROZEN', frozenAt: new Date() } }),
    prisma.user.update({ where: { id: userId }, data: { status: 'FROZEN' } }),
  ]);
  await notifyUser(userId, { type: 'subscription', titleKey: 'frozen_title', bodyKey: 'frozen_body' });
}

export async function unfreezeSubscription(userId: string) {
  const sub = await currentSubscription(userId);
  if (!sub || sub.status !== 'FROZEN' || !sub.frozenAt) throw badRequest('not_frozen');
  const days = Math.max(0, Math.ceil((Date.now() - sub.frozenAt.getTime()) / 86_400_000));
  const newEnd = DateTime.fromJSDate(sub.endDate).plus({ days }).toJSDate();
  await prisma.$transaction([
    prisma.subscription.update({
      where: { id: sub.id },
      data: { status: 'ACTIVE', frozenAt: null, frozenDays: sub.frozenDays + days, endDate: newEnd },
    }),
    prisma.user.update({ where: { id: userId }, data: { status: 'ACTIVE' } }),
  ]);
  await notifyUser(userId, { type: 'subscription', titleKey: 'resumed_title', bodyKey: 'resumed_body', vars: { date: fmt(newEnd) } });
}

export async function stopSubscription(userId: string) {
  await prisma.$transaction([
    prisma.subscription.updateMany({ where: { userId, status: { in: ['ACTIVE', 'FROZEN'] } }, data: { status: 'CANCELLED', endDate: new Date() } }),
    prisma.user.update({ where: { id: userId }, data: { status: 'STOPPED' } }),
  ]);
}

/** Marks subscriptions past their end date as ended and users as expired. */
export async function expireSubscriptions() {
  const due = await prisma.subscription.findMany({ where: { status: 'ACTIVE', endDate: { lte: new Date() } } });
  for (const s of due) {
    const newer = await prisma.subscription.findFirst({ where: { userId: s.userId, status: 'ACTIVE', endDate: { gt: new Date() } } });
    await prisma.subscription.update({ where: { id: s.id }, data: { status: 'ENDED' } });
    if (!newer) {
      await prisma.user.update({ where: { id: s.userId }, data: { status: 'EXPIRED' } });
      await notifyUser(s.userId, { type: 'subscription', titleKey: 'expired_title', bodyKey: 'expired_body' });
    }
  }
  return due.length;
}

export function daysLeft(sub: { endDate: Date; status: string; frozenAt: Date | null } | null) {
  if (!sub) return null;
  const ref = sub.status === 'FROZEN' && sub.frozenAt ? sub.frozenAt : new Date();
  return Math.max(0, Math.ceil((sub.endDate.getTime() - ref.getTime()) / 86_400_000));
}
