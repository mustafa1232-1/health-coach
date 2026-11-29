import { Router } from 'express';
import { z } from 'zod';
import { Prisma, UserStatus } from '@prisma/client';
import { prisma } from '../../db';
import { ah, badRequest, notFound } from '../../lib/errors';
import { publicUser } from '../../lib/auth';
import { fileUrl, deleteFile } from '../../lib/storage';
import { optStr, ymd, page } from '../../lib/validate';
import { todayStr, parseDate } from '../../lib/time';
import { notifyUser } from '../../lib/notify';
import { isOnline } from '../../realtime';
import { addSubscription, currentSubscription, daysLeft, freezeSubscription, stopSubscription, unfreezeSubscription } from '../../services/subscriptions';
import { userAdherence, lastNDays } from '../../services/adherence';
import { buildDay, progressSeries } from '../../services/day';
import { bmi, ageFrom, suggestCalories } from '../../services/nutrition';
import { buildWeeklyReport } from '../../services/reports';

const r = Router();

async function getUser(id: string) {
  const u = await prisma.user.findUnique({ where: { id } });
  if (!u || u.role !== 'USER') throw notFound('user_not_found');
  return u;
}

/** quick search for dropdowns: by name or phone */
r.get(
  '/search',
  ah(async (req, res) => {
    const q = String(req.query.q ?? '').trim();
    const status = typeof req.query.status === 'string' ? (req.query.status as UserStatus) : undefined;
    const users = await prisma.user.findMany({
      where: {
        role: 'USER',
        ...(status ? { status } : {}),
        ...(q ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { phone: { contains: q.replace(/\s/g, '') } }] } : {}),
      },
      select: { id: true, name: true, phone: true, status: true, avatarUrl: true },
      orderBy: { name: 'asc' },
      take: 30,
    });
    res.json({ items: users.map((u) => ({ ...u, avatarUrl: fileUrl(u.avatarUrl) })) });
  }),
);

r.get(
  '/',
  ah(async (req, res) => {
    const { skip, take, page: p, pageSize } = page(req.query);
    const q = String(req.query.q ?? '').trim();
    const status = typeof req.query.status === 'string' && req.query.status ? (req.query.status as UserStatus) : undefined;
    const where: Prisma.UserWhereInput = {
      role: 'USER',
      ...(status ? { status } : {}),
      ...(q ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { phone: { contains: q } }] } : {}),
    };
    const sort = String(req.query.sort ?? 'recent');
    const orderBy: Prisma.UserOrderByWithRelationInput =
      sort === 'name' ? { name: 'asc' } : sort === 'active' ? { lastActiveAt: { sort: 'desc', nulls: 'last' } } : { createdAt: 'desc' };
    const [total, users] = await Promise.all([prisma.user.count({ where }), prisma.user.findMany({ where, orderBy, skip, take })]);
    const subs = await prisma.subscription.findMany({ where: { userId: { in: users.map((u) => u.id) } }, orderBy: { endDate: 'desc' } });
    const { from, to } = lastNDays(7);
    const items = await Promise.all(
      users.map(async (u) => {
        const sub = subs.find((s) => s.userId === u.id && ['ACTIVE', 'FROZEN'].includes(s.status)) ?? subs.find((s) => s.userId === u.id) ?? null;
        const adh = u.status === 'ACTIVE' ? await userAdherence(u.id, from, to) : null;
        return {
          ...publicUser(u),
          avatarUrl: fileUrl(u.avatarUrl),
          online: isOnline(u.id),
          subscription: sub ? { id: sub.id, status: sub.status, endDate: sub.endDate, months: sub.months, daysLeft: daysLeft(sub) } : null,
          adherence7: adh?.score ?? null,
        };
      }),
    );
    res.json({ items, total, page: p, pageSize });
  }),
);

r.get(
  '/:id',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const [sub, subs, payments, notes, labPending, unreadMsgs, latestWeight, activeCourse] = await Promise.all([
      currentSubscription(u.id),
      prisma.subscription.findMany({ where: { userId: u.id }, orderBy: { startDate: 'desc' } }),
      prisma.payment.findMany({ where: { userId: u.id }, orderBy: { paidAt: 'desc' } }),
      prisma.coachNote.findMany({ where: { userId: u.id }, orderBy: [{ pinned: 'desc' }, { createdAt: 'desc' }] }),
      prisma.labTest.count({ where: { userId: u.id, status: { in: ['REQUESTED', 'UPLOADED'] } } }),
      prisma.message.count({ where: { userId: u.id, senderId: u.id, readAt: null } }),
      prisma.bodyMeasurement.findFirst({ where: { userId: u.id, weightKg: { not: null } }, orderBy: [{ date: 'desc' }, { createdAt: 'desc' }] }),
      prisma.course.findFirst({ where: { userId: u.id, isActive: true, isTemplate: false }, select: { id: true, title: true, startDate: true, endDate: true } }),
    ]);
    const { from, to } = lastNDays(7);
    const w30 = lastNDays(30);
    const [adh7, adh30] = await Promise.all([userAdherence(u.id, from, to), userAdherence(u.id, w30.from, w30.to)]);
    const weight = latestWeight?.weightKg ?? u.initialWeightKg;
    const age = ageFrom(u.birthDate);
    res.json({
      user: { ...publicUser(u), avatarUrl: fileUrl(u.avatarUrl), online: isOnline(u.id) },
      subscription: sub ? { ...sub, daysLeft: daysLeft(sub) } : null,
      subscriptions: subs,
      payments,
      totalPaid: payments.reduce((a, p) => a + p.amount, 0),
      notes,
      activeCourse,
      counts: { labPending, unreadMessages: unreadMsgs },
      stats: {
        currentWeightKg: weight,
        weightChange: weight && u.initialWeightKg ? Math.round((weight - u.initialWeightKg) * 10) / 10 : null,
        bmi: bmi(weight, u.heightCm),
        age,
        calories: suggestCalories({ gender: u.gender, weightKg: weight, heightCm: u.heightCm, age, activityLevel: u.activityLevel, goal: u.goal }),
      },
      adherence7: { ...adh7, days: adh7.days },
      adherence30: { ...adh30, days: undefined },
    });
  }),
);

const profileSchema = z.object({
  name: z.string().trim().min(2).max(100).optional(),
  phone: z.string().regex(/^07\d{9}$/).optional(),
  address: optStr,
  gender: z.enum(['MALE', 'FEMALE']).nullish(),
  birthDate: ymd.nullish(),
  heightCm: z.number().min(50).max(260).nullish(),
  initialWeightKg: z.number().min(20).max(400).nullish(),
  targetWeightKg: z.number().min(20).max(400).nullish(),
  goal: z.string().max(50).nullish(),
  activityLevel: z.string().max(50).nullish(),
  healthConditions: optStr,
  allergies: optStr,
  medications: optStr,
  injuries: optStr,
  notes: optStr,
});

r.patch(
  '/:id',
  ah(async (req, res) => {
    await getUser(req.params.id);
    const { birthDate, ...b } = profileSchema.parse(req.body);
    const u = await prisma.user.update({
      where: { id: req.params.id },
      data: { ...b, ...(birthDate !== undefined ? { birthDate: birthDate ? new Date(`${birthDate}T00:00:00Z`) : null } : {}) },
    });
    res.json({ user: publicUser(u) });
  }),
);

r.delete(
  '/:id',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const [photos, msgs, labFiles] = await Promise.all([
      prisma.progressPhoto.findMany({ where: { userId: u.id } }),
      prisma.message.findMany({ where: { userId: u.id, fileKey: { not: null } } }),
      prisma.labTestFile.findMany({ where: { labTest: { userId: u.id } } }),
    ]);
    await prisma.user.delete({ where: { id: u.id } });
    [...photos.map((p) => p.fileKey), ...msgs.map((m) => m.fileKey), ...labFiles.map((f) => f.fileKey), u.avatarUrl].forEach(deleteFile);
    res.json({ ok: true });
  }),
);

// ---------- subscription lifecycle ----------

const subSchema = z.object({
  months: z.number().int().min(1).max(36),
  basePrice: z.number().int().min(0),
  discountType: z.enum(['NONE', 'FIXED', 'PERCENT']).default('NONE'),
  discountValue: z.number().min(0).default(0),
  startDate: ymd.optional(),
  notes: optStr,
  recordPayment: z.boolean().default(true),
  payment: z.object({ amount: z.number().int().min(0).optional(), method: z.string().max(30).optional(), note: optStr }).nullish(),
});

r.post(
  '/:id/activate',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    if (!['PENDING', 'REJECTED', 'EXPIRED', 'STOPPED'].includes(u.status)) throw badRequest('already_active');
    const b = subSchema.parse(req.body);
    if (b.discountType === 'PERCENT' && b.discountValue > 100) throw badRequest('invalid_discount');
    res.json(await addSubscription(u.id, b, 'activate'));
  }),
);

r.post(
  '/:id/renew',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const b = subSchema.parse(req.body);
    res.json(await addSubscription(u.id, b, u.status === 'ACTIVE' ? 'renew' : 'activate'));
  }),
);

r.post('/:id/reject', ah(async (req, res) => {
  const u = await getUser(req.params.id);
  if (u.status !== 'PENDING') throw badRequest('not_pending');
  await prisma.user.update({ where: { id: u.id }, data: { status: 'REJECTED' } });
  await notifyUser(u.id, { type: 'subscription', titleKey: 'rejected_title', bodyKey: 'rejected_body' });
  res.json({ ok: true });
}));
r.post('/:id/freeze', ah(async (req, res) => {
  await freezeSubscription((await getUser(req.params.id)).id);
  res.json({ ok: true });
}));
r.post('/:id/unfreeze', ah(async (req, res) => {
  await unfreezeSubscription((await getUser(req.params.id)).id);
  res.json({ ok: true });
}));
r.post('/:id/stop', ah(async (req, res) => {
  await stopSubscription((await getUser(req.params.id)).id);
  res.json({ ok: true });
}));

// ---------- coaching views ----------

r.get(
  '/:id/adherence',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const def = lastNDays(14);
    const from = typeof req.query.from === 'string' ? req.query.from : def.from;
    const to = typeof req.query.to === 'string' ? req.query.to : def.to;
    res.json(await userAdherence(u.id, from, to));
  }),
);

r.get(
  '/:id/day',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const date = typeof req.query.date === 'string' ? req.query.date : todayStr();
    res.json(await buildDay(u.id, date));
  }),
);

r.get(
  '/:id/progress',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const days = Math.min(365, Math.max(7, Number(req.query.days ?? 90) || 90));
    const { from, to } = lastNDays(days);
    res.json(await progressSeries(u.id, from, to));
  }),
);

r.get(
  '/:id/meal-logs',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const def = lastNDays(7);
    const from = typeof req.query.from === 'string' ? req.query.from : def.from;
    const to = typeof req.query.to === 'string' ? req.query.to : def.to;
    const items = await prisma.mealLog.findMany({ where: { userId: u.id, date: { gte: from, lte: to } }, include: { items: true, courseMeal: { select: { name: true, time: true } } }, orderBy: [{ date: 'desc' }, { loggedAt: 'desc' }] });
    res.json({ items });
  }),
);

r.get(
  '/:id/report',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const to = typeof req.query.to === 'string' ? req.query.to : todayStr();
    const from = typeof req.query.from === 'string' ? req.query.from : parseDate(to).minus({ days: 6 }).toISODate()!;
    res.json(await buildWeeklyReport(u.id, from, to));
  }),
);

r.post(
  '/:id/remind',
  ah(async (req, res) => {
    const u = await getUser(req.params.id);
    const b = z.object({ title: z.string().max(100).optional(), message: z.string().min(1).max(1000) }).parse(req.body);
    await notifyUser(u.id, { type: 'coach', title: b.title ?? undefined, titleKey: 'coach_reminder_title', body: b.message });
    res.json({ ok: true });
  }),
);

// ---------- coach notes ----------

r.post('/:id/notes', ah(async (req, res) => {
  const u = await getUser(req.params.id);
  const b = z.object({ text: z.string().min(1).max(5000), pinned: z.boolean().default(false) }).parse(req.body);
  res.status(201).json(await prisma.coachNote.create({ data: { userId: u.id, ...b } }));
}));
r.patch('/:id/notes/:noteId', ah(async (req, res) => {
  const b = z.object({ text: z.string().min(1).max(5000).optional(), pinned: z.boolean().optional() }).parse(req.body);
  const n = await prisma.coachNote.updateMany({ where: { id: req.params.noteId, userId: req.params.id }, data: b });
  if (!n.count) throw notFound();
  res.json({ ok: true });
}));
r.delete('/:id/notes/:noteId', ah(async (req, res) => {
  await prisma.coachNote.deleteMany({ where: { id: req.params.noteId, userId: req.params.id } });
  res.json({ ok: true });
}));

export default r;
