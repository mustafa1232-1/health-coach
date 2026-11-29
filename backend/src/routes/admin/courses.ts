import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../../db';
import { ah, badRequest, notFound } from '../../lib/errors';
import { hhmm, ymd, days, optStr } from '../../lib/validate';
import { notifyUser } from '../../lib/notify';
import { courseInclude, createCourse, updateCourse, presentCourse, courseToInput, CourseInput } from '../../services/courses';

const r = Router();

const courseSchema = z.object({
  title: z.string().trim().min(1).max(200),
  description: optStr,
  startDate: ymd.nullish(),
  endDate: ymd.nullish(),
  isActive: z.boolean().optional(),
  dailyCalorieTarget: z.number().int().min(0).max(10000).nullish(),
  waterTargetMl: z.number().int().min(0).max(10000).nullish(),
  proteinTargetG: z.number().int().min(0).max(1000).nullish(),
  meals: z
    .array(
      z.object({
        name: z.string().trim().min(1).max(100),
        time: hhmm,
        reminderMinutesBefore: z.number().int().min(0).max(600).optional(),
        daysOfWeek: days.optional(),
        notes: optStr,
        options: z
          .array(
            z.object({
              label: z.string().max(100).nullish(),
              isPrimary: z.boolean().optional(),
              items: z.array(z.object({ foodId: z.string(), quantity: z.number().positive().max(10000), note: optStr })),
            }),
          )
          .min(1),
      }),
    )
    .default([]),
  exercises: z
    .array(
      z.object({
        exerciseId: z.string(),
        time: hhmm.nullish(),
        reminderMinutesBefore: z.number().int().min(0).max(600).optional(),
        daysOfWeek: days.optional(),
        sets: z.number().int().min(0).max(100).nullish(),
        reps: z.number().int().min(0).max(1000).nullish(),
        durationSec: z.number().int().min(0).max(86400).nullish(),
        restSec: z.number().int().min(0).max(3600).nullish(),
        notes: optStr,
      }),
    )
    .default([]),
  sleep: z.object({ bedTime: hhmm, wakeTime: hhmm, reminderMinutesBefore: z.number().int().min(0).max(600).optional(), notes: optStr }).nullish(),
});

r.get(
  '/',
  ah(async (req, res) => {
    const template = req.query.template === 'true';
    const userId = typeof req.query.userId === 'string' ? req.query.userId : undefined;
    const items = await prisma.course.findMany({
      where: { isTemplate: template, ...(userId ? { userId } : {}) },
      include: { user: { select: { id: true, name: true, phone: true } }, _count: { select: { meals: true, exercises: true } }, sleep: true },
      orderBy: { updatedAt: 'desc' },
      take: 200,
    });
    res.json({ items });
  }),
);

r.get(
  '/:id',
  ah(async (req, res) => {
    const c = await prisma.course.findUnique({ where: { id: req.params.id }, include: courseInclude });
    if (!c) throw notFound();
    const user = c.userId ? await prisma.user.findUnique({ where: { id: c.userId }, select: { id: true, name: true, phone: true } }) : null;
    res.json({ ...presentCourse(c), user });
  }),
);

r.post(
  '/',
  ah(async (req, res) => {
    const b = courseSchema.extend({ userId: z.string().nullish(), isTemplate: z.boolean().default(false), notify: z.boolean().default(true) }).parse(req.body);
    if (!b.isTemplate && !b.userId) throw badRequest('user_required');
    if (b.userId) {
      const u = await prisma.user.findUnique({ where: { id: b.userId } });
      if (!u || u.role !== 'USER') throw badRequest('user_not_found');
    }
    const c = await createCourse(b as CourseInput, { userId: b.isTemplate ? null : b.userId, isTemplate: b.isTemplate });
    if (c.userId && b.notify) await notifyUser(c.userId, { type: 'course', titleKey: 'course_title', bodyKey: 'course_body', vars: { title: c.title }, data: { courseId: c.id } });
    res.status(201).json(presentCourse(c));
  }),
);

r.put(
  '/:id',
  ah(async (req, res) => {
    const b = courseSchema.parse(req.body);
    const c = await updateCourse(req.params.id, b as CourseInput);
    res.json(presentCourse(c));
  }),
);

r.patch(
  '/:id',
  ah(async (req, res) => {
    const b = z.object({ isActive: z.boolean().optional(), title: z.string().min(1).max(200).optional() }).parse(req.body);
    const c = await prisma.course.findUniqueOrThrow({ where: { id: req.params.id } });
    if (b.isActive && c.userId) await prisma.course.updateMany({ where: { userId: c.userId, isActive: true, isTemplate: false }, data: { isActive: false } });
    res.json(await prisma.course.update({ where: { id: c.id }, data: b }));
  }),
);

r.delete(
  '/:id',
  ah(async (req, res) => {
    await prisma.course.delete({ where: { id: req.params.id } });
    res.json({ ok: true });
  }),
);

/** Copy a course/template to a user, or save a user's course as a template. */
r.post(
  '/:id/clone',
  ah(async (req, res) => {
    const b = z.object({ userId: z.string().nullish(), asTemplate: z.boolean().default(false), title: z.string().max(200).optional(), startDate: ymd.nullish(), endDate: ymd.nullish(), notify: z.boolean().default(true) }).parse(req.body);
    const src = await prisma.course.findUnique({ where: { id: req.params.id }, include: courseInclude });
    if (!src) throw notFound();
    if (!b.asTemplate && !b.userId) throw badRequest('user_required');
    const input = { ...courseToInput(src), title: b.title ?? src.title, startDate: b.startDate ?? null, endDate: b.endDate ?? null };
    const c = await createCourse(input, { userId: b.asTemplate ? null : b.userId, isTemplate: b.asTemplate });
    if (c.userId && b.notify) await notifyUser(c.userId, { type: 'course', titleKey: 'course_title', bodyKey: 'course_body', vars: { title: c.title }, data: { courseId: c.id } });
    res.status(201).json(presentCourse(c));
  }),
);

export default r;
