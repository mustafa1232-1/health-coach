import { Router } from 'express';
import { z } from 'zod';
import { Prisma } from '@prisma/client';
import { prisma } from '../../db';
import { ah, badRequest } from '../../lib/errors';
import { fileUrl } from '../../lib/storage';
import { optStr, ymd, page } from '../../lib/validate';
import { notifyUser, notifyUsers } from '../../lib/notify';
import { parseDate, now } from '../../lib/time';
import { dashboard, invalidateDashboard } from '../../services/analytics';
import { computeFinalPrice } from '../../services/subscriptions';

const r = Router();

// ---------- dashboard ----------
r.get('/dashboard', ah(async (req, res) => res.json(await dashboard(req.query.refresh === 'true'))));

// ---------- lab tests ----------
const presentLab = <T extends { files: { fileKey: string }[] }>(t: T) => ({ ...t, files: t.files.map((f) => ({ ...f, url: fileUrl(f.fileKey) })) });

r.get(
  '/lab-tests',
  ah(async (req, res) => {
    const where: Prisma.LabTestWhereInput = {
      ...(typeof req.query.userId === 'string' ? { userId: req.query.userId } : {}),
      ...(typeof req.query.status === 'string' && req.query.status ? { status: req.query.status as 'REQUESTED' } : {}),
    };
    const items = await prisma.labTest.findMany({ where, include: { files: true, user: { select: { id: true, name: true, phone: true } } }, orderBy: [{ uploadedAt: { sort: 'desc', nulls: 'last' } }, { requestedAt: 'desc' }], take: 300 });
    res.json({ items: items.map(presentLab) });
  }),
);

r.post(
  '/lab-tests',
  ah(async (req, res) => {
    const b = z.object({ userId: z.string(), dueDate: ymd.nullish(), tests: z.array(z.object({ name: z.string().trim().min(1).max(200), notes: optStr })).min(1) }).parse(req.body);
    const u = await prisma.user.findUnique({ where: { id: b.userId } });
    if (!u || u.role !== 'USER') throw badRequest('user_not_found');
    const created = await prisma.$transaction(
      b.tests.map((t) => prisma.labTest.create({ data: { userId: u.id, name: t.name, notes: t.notes ?? null, dueDate: b.dueDate ? new Date(`${b.dueDate}T00:00:00Z`) : null }, include: { files: true } })),
    );
    await notifyUser(u.id, { type: 'lab', titleKey: 'lab_title', bodyKey: 'lab_body', vars: { name: b.tests.map((t) => t.name).join('، ') } });
    res.status(201).json({ items: created.map(presentLab) });
  }),
);

r.patch(
  '/lab-tests/:id',
  ah(async (req, res) => {
    const b = z.object({ status: z.enum(['REQUESTED', 'UPLOADED', 'REVIEWED']).optional(), adminComment: optStr, name: z.string().min(1).max(200).optional(), notes: optStr }).parse(req.body);
    const t = await prisma.labTest.update({
      where: { id: req.params.id },
      data: { ...b, ...(b.status === 'REVIEWED' ? { reviewedAt: new Date() } : {}) },
      include: { files: true },
    });
    if (b.status === 'REVIEWED') {
      await notifyUser(t.userId, { type: 'lab', titleKey: 'lab_reviewed_title', bodyKey: 'lab_reviewed_body', vars: { name: t.name, comment: t.adminComment ?? '✓' } });
    }
    res.json(presentLab(t));
  }),
);

r.delete('/lab-tests/:id', ah(async (req, res) => {
  await prisma.labTest.delete({ where: { id: req.params.id } });
  res.json({ ok: true });
}));

// ---------- broadcasts ----------
r.get('/broadcasts', ah(async (_req, res) => res.json({ items: await prisma.broadcast.findMany({ orderBy: { createdAt: 'desc' }, take: 100 }) })));

r.post(
  '/broadcasts',
  ah(async (req, res) => {
    const b = z
      .object({
        title: z.string().trim().min(1).max(150),
        body: z.string().trim().min(1).max(2000),
        audience: z.enum(['all', 'active', 'expiring', 'inactive', 'pending', 'expired', 'custom']),
        userIds: z.array(z.string()).default([]),
      })
      .parse(req.body);
    let ids: string[] = [];
    const n = now();
    if (b.audience === 'custom') ids = b.userIds;
    else if (b.audience === 'all') ids = (await prisma.user.findMany({ where: { role: 'USER' }, select: { id: true } })).map((u) => u.id);
    else if (b.audience === 'active') ids = (await prisma.user.findMany({ where: { role: 'USER', status: 'ACTIVE' }, select: { id: true } })).map((u) => u.id);
    else if (b.audience === 'pending') ids = (await prisma.user.findMany({ where: { role: 'USER', status: 'PENDING' }, select: { id: true } })).map((u) => u.id);
    else if (b.audience === 'expired') ids = (await prisma.user.findMany({ where: { role: 'USER', status: { in: ['EXPIRED', 'STOPPED'] } }, select: { id: true } })).map((u) => u.id);
    else if (b.audience === 'expiring')
      ids = (await prisma.subscription.findMany({ where: { status: 'ACTIVE', endDate: { lte: n.plus({ days: 7 }).toJSDate() } }, select: { userId: true } })).map((s) => s.userId);
    else if (b.audience === 'inactive') {
      const since = n.minus({ days: 3 }).toJSDate();
      ids = (
        await prisma.user.findMany({
          where: { role: 'USER', status: 'ACTIVE', mealLogs: { none: { loggedAt: { gte: since } } }, exerciseLogs: { none: { loggedAt: { gte: since } } } },
          select: { id: true },
        })
      ).map((u) => u.id);
    }
    ids = [...new Set(ids)];
    const sent = await notifyUsers(ids, { type: 'broadcast', title: b.title, body: b.body });
    const rec = await prisma.broadcast.create({ data: { title: b.title, body: b.body, audience: b.audience, userIds: b.audience === 'custom' ? ids : [], sentCount: sent } });
    res.status(201).json(rec);
  }),
);

// ---------- payments ----------
r.get(
  '/payments',
  ah(async (req, res) => {
    const { skip, take } = page(req.query);
    const from = typeof req.query.from === 'string' ? parseDate(req.query.from).startOf('day').toJSDate() : undefined;
    const to = typeof req.query.to === 'string' ? parseDate(req.query.to).endOf('day').toJSDate() : undefined;
    const where: Prisma.PaymentWhereInput = {
      ...(from || to ? { paidAt: { ...(from ? { gte: from } : {}), ...(to ? { lte: to } : {}) } } : {}),
      ...(typeof req.query.userId === 'string' ? { userId: req.query.userId } : {}),
    };
    const [items, agg, byMethod] = await Promise.all([
      prisma.payment.findMany({ where, include: { user: { select: { id: true, name: true, phone: true } }, subscription: { select: { months: true, discountType: true, discountValue: true, basePrice: true } } }, orderBy: { paidAt: 'desc' }, skip, take }),
      prisma.payment.aggregate({ where, _sum: { amount: true }, _count: { _all: true } }),
      prisma.payment.groupBy({ by: ['method'], where, _sum: { amount: true } }),
    ]);
    res.json({ items, total: agg._sum.amount ?? 0, count: agg._count._all, byMethod: byMethod.map((m) => ({ method: m.method, amount: m._sum.amount ?? 0 })) });
  }),
);

r.post(
  '/payments',
  ah(async (req, res) => {
    const b = z.object({ userId: z.string(), amount: z.number().int().positive(), method: z.string().max(30).default('cash'), note: optStr, paidAt: ymd.optional(), subscriptionId: z.string().nullish() }).parse(req.body);
    const p = await prisma.payment.create({ data: { ...b, paidAt: b.paidAt ? parseDate(b.paidAt).toJSDate() : new Date() } });
    invalidateDashboard();
    res.status(201).json(p);
  }),
);

r.delete('/payments/:id', ah(async (req, res) => {
  await prisma.payment.delete({ where: { id: req.params.id } });
  invalidateDashboard();
  res.json({ ok: true });
}));

// ---------- price plans ----------
r.get('/price-plans', ah(async (_req, res) => res.json({ items: await prisma.pricePlan.findMany({ orderBy: { months: 'asc' } }) })));
r.put(
  '/price-plans',
  ah(async (req, res) => {
    const b = z.array(z.object({ months: z.number().int().min(1).max(36), price: z.number().int().min(0), isActive: z.boolean().default(true) })).parse(req.body);
    await prisma.$transaction([prisma.pricePlan.deleteMany({}), prisma.pricePlan.createMany({ data: b })]);
    res.json({ items: await prisma.pricePlan.findMany({ orderBy: { months: 'asc' } }) });
  }),
);
r.post('/price-preview', ah(async (req, res) => {
  const b = z.object({ basePrice: z.number().min(0), discountType: z.enum(['NONE', 'FIXED', 'PERCENT']), discountValue: z.number().min(0).default(0) }).parse(req.body);
  res.json({ finalPrice: computeFinalPrice(b.basePrice, b.discountType, b.discountValue) });
}));

// ---------- weekly reports ----------
r.get(
  '/weekly-reports',
  ah(async (req, res) => {
    const weekStart = typeof req.query.weekStart === 'string' ? req.query.weekStart : undefined;
    const latest = weekStart ?? (await prisma.weeklyReport.findFirst({ orderBy: { weekStart: 'desc' }, select: { weekStart: true } }))?.weekStart;
    const items = latest ? await prisma.weeklyReport.findMany({ where: { weekStart: latest }, include: { user: { select: { id: true, name: true, phone: true } } } }) : [];
    const weeks = await prisma.weeklyReport.findMany({ distinct: ['weekStart'], select: { weekStart: true, weekEnd: true }, orderBy: { weekStart: 'desc' }, take: 26 });
    res.json({ weekStart: latest ?? null, weeks, items });
  }),
);

// ---------- settings ----------
r.get('/settings', ah(async (_req, res) => {
  const s = await prisma.setting.findMany();
  res.json(Object.fromEntries(s.map((x) => [x.key, x.value])));
}));
r.put('/settings', ah(async (req, res) => {
  const b = z.record(z.string().max(50), z.any()).parse(req.body);
  await prisma.$transaction(Object.entries(b).map(([key, value]) => prisma.setting.upsert({ where: { key }, create: { key, value }, update: { value } })));
  res.json({ ok: true });
}));

export default r;
