import { DateTime } from 'luxon';
import { prisma } from '../db';
import { now, tz } from '../lib/time';
import { fileUrl } from '../lib/storage';
import { userAdherence, lastNDays } from './adherence';
import { daysLeft } from './subscriptions';

let cache: { at: number; data: unknown } | null = null;

const pctChange = (a: number, b: number) => (b ? Math.round(((a - b) / b) * 1000) / 10 : null);

export async function dashboard(force = false) {
  if (!force && cache && Date.now() - cache.at < 60_000) return cache.data;
  const n = now();
  const monthStart = n.startOf('month').toJSDate();
  const lastMonthStart = n.minus({ months: 1 }).startOf('month').toJSDate();
  const lastMonthSameDay = n.minus({ months: 1 }).toJSDate();
  const yearStart = n.startOf('year').toJSDate();
  const todayStart = n.startOf('day').toJSDate();
  const in7 = n.plus({ days: 7 }).toJSDate();
  const in30 = n.plus({ days: 30 }).toJSDate();
  const twelveMonthsAgo = n.minus({ months: 11 }).startOf('month').toJSDate();

  const [statusCounts, payments12, signups12, subsAll, activeUsers, pendingUsers, labsWaiting, unreadMsgs, mealsToday, workoutsToday] = await Promise.all([
    prisma.user.groupBy({ by: ['status'], where: { role: 'USER' }, _count: { _all: true } }),
    prisma.payment.findMany({ where: { paidAt: { gte: twelveMonthsAgo } }, select: { amount: true, paidAt: true, userId: true } }),
    prisma.user.findMany({ where: { role: 'USER', createdAt: { gte: twelveMonthsAgo } }, select: { createdAt: true } }),
    prisma.subscription.findMany({ select: { id: true, userId: true, months: true, basePrice: true, finalPrice: true, startDate: true, endDate: true, status: true, frozenAt: true, discountType: true, isRenewal: true, createdAt: true } }),
    prisma.user.findMany({ where: { role: 'USER', status: 'ACTIVE' }, select: { id: true, name: true, phone: true, avatarUrl: true, lastActiveAt: true, initialWeightKg: true, targetWeightKg: true } }),
    prisma.user.findMany({ where: { role: 'USER', status: 'PENDING' }, orderBy: { createdAt: 'desc' }, take: 20, select: { id: true, name: true, phone: true, createdAt: true, goal: true } }),
    prisma.labTest.count({ where: { status: 'UPLOADED' } }),
    prisma.message.count({ where: { readAt: null, sender: { role: 'USER' } } }),
    prisma.mealLog.count({ where: { loggedAt: { gte: todayStart } } }),
    prisma.exerciseLog.count({ where: { loggedAt: { gte: todayStart }, completed: true } }),
  ]);

  const count = (s: string) => statusCounts.find((x) => x.status === s)?._count._all ?? 0;

  // ---------- revenue ----------
  const allTimeRevenue = (await prisma.payment.aggregate({ _sum: { amount: true } }))._sum.amount ?? 0;
  const sumWhere = (from: Date, to?: Date) => payments12.filter((p) => p.paidAt >= from && (!to || p.paidAt < to)).reduce((a, p) => a + p.amount, 0);
  const revenueThisMonth = sumWhere(monthStart);
  const revenueLastMonth = sumWhere(lastMonthStart, monthStart);
  const revenueLastMonthToDate = sumWhere(lastMonthStart, lastMonthSameDay);
  const revenueToday = sumWhere(todayStart);
  const revenueYtd = (await prisma.payment.aggregate({ where: { paidAt: { gte: yearStart } }, _sum: { amount: true } }))._sum.amount ?? 0;

  const months: string[] = [];
  for (let i = 11; i >= 0; i--) months.push(n.minus({ months: i }).toFormat('yyyy-MM'));
  const ym = (d: Date) => DateTime.fromJSDate(d).setZone(tz()).toFormat('yyyy-MM');
  const revenueByMonth = months.map((m) => ({ month: m, revenue: payments12.filter((p) => ym(p.paidAt) === m).reduce((a, p) => a + p.amount, 0) }));
  const signupsByMonth = months.map((m) => ({ month: m, count: signups12.filter((u) => ym(u.createdAt) === m).length }));
  const newSubsByMonth = months.map((m) => ({
    month: m,
    new: subsAll.filter((s) => ym(s.createdAt) === m && !s.isRenewal).length,
    renewals: subsAll.filter((s) => ym(s.createdAt) === m && s.isRenewal).length,
  }));

  // ---------- subscription health ----------
  const activeSubs = subsAll.filter((s) => s.status === 'ACTIVE');
  const expiringSoon = activeSubs.filter((s) => s.endDate <= in7 && s.endDate > new Date());
  const expiringUsers = await prisma.user.findMany({ where: { id: { in: expiringSoon.map((s) => s.userId) } }, select: { id: true, name: true, phone: true } });

  // renewal rate: subscriptions that ended in the last 90 days, renewed within 14 days of the end
  const since90 = n.minus({ days: 90 }).toJSDate();
  const ended = subsAll.filter((s) => s.endDate >= since90 && s.endDate <= new Date() && s.status !== 'FROZEN');
  const renewed = ended.filter((s) => subsAll.some((o) => o.userId === s.userId && o.id !== s.id && o.startDate >= DateTime.fromJSDate(s.endDate).minus({ days: 1 }).toJSDate() && o.createdAt <= DateTime.fromJSDate(s.endDate).plus({ days: 14 }).toJSDate()));
  const renewalRate = ended.length ? Math.round((renewed.length / ended.length) * 100) : null;

  // churn in the last 30 days
  const churned30 = await prisma.user.count({ where: { role: 'USER', status: { in: ['EXPIRED', 'STOPPED'] }, updatedAt: { gte: n.minus({ days: 30 }).toJSDate() } } });
  const churnRate = count('ACTIVE') + churned30 ? Math.round((churned30 / (count('ACTIVE') + churned30)) * 100) : null;

  // forecast: expected revenue from renewals in the next 30 days
  const endingIn30 = activeSubs.filter((s) => s.endDate <= in30);
  const potentialRenewal = endingIn30.reduce((a, s) => a + s.finalPrice, 0);
  const forecastRenewalRevenue = Math.round(potentialRenewal * ((renewalRate ?? 60) / 100));

  const payingUsers = new Set((await prisma.payment.findMany({ select: { userId: true }, distinct: ['userId'] })).map((p) => p.userId)).size;
  const ltv = payingUsers ? Math.round(allTimeRevenue / payingUsers) : 0;
  const arpu = count('ACTIVE') ? Math.round(activeSubs.reduce((a, s) => a + s.finalPrice / s.months, 0) / Math.max(1, activeSubs.length)) : 0;
  const mrr = Math.round(activeSubs.reduce((a, s) => a + s.finalPrice / s.months, 0));
  const planMix = Object.entries(subsAll.reduce<Record<number, number>>((a, s) => ({ ...a, [s.months]: (a[s.months] ?? 0) + 1 }), {}))
    .map(([months, c]) => ({ months: Number(months), count: c }))
    .sort((a, b) => a.months - b.months);
  const subsThisMonth = subsAll.filter((s) => s.createdAt >= monthStart);
  const discountsThisMonth = subsThisMonth.reduce((a, s) => a + (s.basePrice - s.finalPrice), 0);
  const avgSubMonths = subsAll.length ? Math.round((subsAll.reduce((a, s) => a + s.months, 0) / subsAll.length) * 10) / 10 : null;

  // ---------- coaching ----------
  const { from, to } = lastNDays(7);
  const adherence = await Promise.all(activeUsers.map(async (u) => ({ u, a: await userAdherence(u.id, from, to) })));
  const lastLogs = await prisma.mealLog.groupBy({ by: ['userId'], where: { userId: { in: activeUsers.map((u) => u.id) } }, _max: { loggedAt: true } });
  const lastEx = await prisma.exerciseLog.groupBy({ by: ['userId'], where: { userId: { in: activeUsers.map((u) => u.id) } }, _max: { loggedAt: true } });
  const weights = await prisma.bodyMeasurement.findMany({ where: { userId: { in: activeUsers.map((u) => u.id) }, weightKg: { not: null } }, orderBy: [{ date: 'desc' }, { createdAt: 'desc' }], distinct: ['userId'] });

  const rows = adherence.map(({ u, a }) => {
    const last = [lastLogs.find((l) => l.userId === u.id)?._max.loggedAt, lastEx.find((l) => l.userId === u.id)?._max.loggedAt].filter(Boolean).sort((x, y) => y!.getTime() - x!.getTime())[0] ?? null;
    const inactiveDays = last ? Math.floor((Date.now() - last.getTime()) / 86_400_000) : null;
    const sub = activeSubs.find((s) => s.userId === u.id) ?? null;
    const dl = daysLeft(sub);
    const w = weights.find((x) => x.userId === u.id)?.weightKg ?? null;
    const weightChange = w != null && u.initialWeightKg ? Math.round((w - u.initialWeightKg) * 10) / 10 : null;
    let goalProgress: number | null = null;
    if (w != null && u.initialWeightKg && u.targetWeightKg && u.initialWeightKg !== u.targetWeightKg) {
      goalProgress = Math.max(0, Math.min(100, Math.round(((u.initialWeightKg - w) / (u.initialWeightKg - u.targetWeightKg)) * 100)));
    }
    const risk = Math.min(100, Math.round((100 - (a.score ?? 50)) * 0.5 + Math.min(30, (inactiveDays ?? 7) * 5) + (dl !== null && dl <= 7 ? 20 : 0)));
    return {
      user: { id: u.id, name: u.name, phone: u.phone, avatarUrl: fileUrl(u.avatarUrl) },
      adherence: a.score,
      streak: a.streak,
      inactiveDays,
      daysLeft: dl,
      weightChange,
      goalProgress,
      churnRisk: risk,
    };
  });
  const scored = rows.filter((r) => r.adherence !== null);
  const avgAdherence = scored.length ? Math.round(scored.reduce((a, r) => a + (r.adherence ?? 0), 0) / scored.length) : null;
  const totalWeightLost = Math.round(rows.reduce((a, r) => a + (r.weightChange && r.weightChange < 0 ? -r.weightChange : 0), 0) * 10) / 10;
  const usersNoCourse = await prisma.user.count({ where: { role: 'USER', status: 'ACTIVE', courses: { none: { isActive: true, isTemplate: false } } } });

  const data = {
    generatedAt: new Date().toISOString(),
    users: {
      pending: count('PENDING'),
      active: count('ACTIVE'),
      frozen: count('FROZEN'),
      expired: count('EXPIRED'),
      stopped: count('STOPPED'),
      rejected: count('REJECTED'),
      total: statusCounts.reduce((a, s) => a + s._count._all, 0),
      newThisMonth: signups12.filter((u) => u.createdAt >= monthStart).length,
      withoutCourse: usersNoCourse,
    },
    pendingRequests: pendingUsers,
    expiringSoon: expiringSoon
      .map((s) => ({ subscriptionId: s.id, endDate: s.endDate, daysLeft: daysLeft(s), price: s.finalPrice, user: expiringUsers.find((u) => u.id === s.userId) }))
      .sort((a, b) => a.endDate.getTime() - b.endDate.getTime()),
    revenue: {
      currency: process.env.CURRENCY ?? 'IQD',
      today: revenueToday,
      thisMonth: revenueThisMonth,
      lastMonth: revenueLastMonth,
      monthOverMonthPct: pctChange(revenueThisMonth, revenueLastMonthToDate),
      ytd: revenueYtd,
      allTime: allTimeRevenue,
      mrr,
      arpu,
      ltv,
      discountsThisMonth,
      forecastRenewalRevenue30d: forecastRenewalRevenue,
      potentialRenewalRevenue30d: potentialRenewal,
      byMonth: revenueByMonth,
    },
    growth: { signupsByMonth, newSubsByMonth, renewalRate, churnRate30d: churnRate, churned30d: churned30, planMix, avgSubscriptionMonths: avgSubMonths },
    coaching: {
      avgAdherence7d: avgAdherence,
      totalWeightLostKg: totalWeightLost,
      mealsLoggedToday: mealsToday,
      workoutsDoneToday: workoutsToday,
      labsWaitingReview: labsWaiting,
      unreadMessages: unreadMsgs,
      topCommitted: [...scored].sort((a, b) => (b.adherence ?? 0) - (a.adherence ?? 0)).slice(0, 5),
      leastCommitted: [...scored].sort((a, b) => (a.adherence ?? 0) - (b.adherence ?? 0)).slice(0, 5),
      inactive: rows.filter((r) => r.inactiveDays === null || r.inactiveDays >= 3).sort((a, b) => (b.inactiveDays ?? 999) - (a.inactiveDays ?? 999)).slice(0, 10),
      churnRisk: [...rows].sort((a, b) => b.churnRisk - a.churnRisk).filter((r) => r.churnRisk >= 50).slice(0, 10),
      bestResults: rows.filter((r) => r.weightChange !== null).sort((a, b) => (b.goalProgress ?? 0) - (a.goalProgress ?? 0)).slice(0, 5),
      leaderboard: [...scored].sort((a, b) => (b.adherence ?? 0) - (a.adherence ?? 0) || b.streak - a.streak),
    },
  };
  cache = { at: Date.now(), data };
  return data;
}

export const invalidateDashboard = () => {
  cache = null;
};

