import { Router } from 'express';
import { z } from 'zod';
import bcrypt from 'bcryptjs';
import { prisma } from '../db';
import { ah, badRequest, forbidden, notFound } from '../lib/errors';
import { authenticate, publicUser, requireActive } from '../lib/auth';
import { optStr, hhmm, ymd } from '../lib/validate';
import { todayStr, isOnTime, hm } from '../lib/time';
import { config } from '../config';
import { upload, fileTypeFromMime, fileUrl, deleteFile } from '../lib/storage';
import { currentSubscription, daysLeft } from '../services/subscriptions';
import { buildDay, progressSeries } from '../services/day';
import { getActiveCourse, presentCourse } from '../services/courses';
import { userAdherence, lastNDays } from '../services/adherence';
import { macrosFor, bmi, ageFrom, suggestCalories } from '../services/nutrition';
import { notifyAdmins } from '../lib/notify';
import { emitToAdmins } from '../realtime';

const r = Router();
r.use(authenticate);

// ---------- profile ----------

r.get(
  '/',
  ah(async (req, res) => {
    const u = req.user!;
    const sub = u.role === 'USER' ? await currentSubscription(u.id) : null;
    const lastSub = sub ?? (u.role === 'USER' ? await prisma.subscription.findFirst({ where: { userId: u.id }, orderBy: { endDate: 'desc' } }) : null);
    const latest = await prisma.bodyMeasurement.findFirst({ where: { userId: u.id, weightKg: { not: null } }, orderBy: [{ date: 'desc' }, { createdAt: 'desc' }] });
    const weight = latest?.weightKg ?? u.initialWeightKg;
    const age = ageFrom(u.birthDate);
    res.json({
      user: { ...publicUser(u), avatarUrl: fileUrl(u.avatarUrl) },
      subscription: lastSub ? { ...lastSub, daysLeft: daysLeft(lastSub) } : null,
      stats: { currentWeightKg: weight, bmi: bmi(weight, u.heightCm), age, calories: suggestCalories({ gender: u.gender, weightKg: weight, heightCm: u.heightCm, age, activityLevel: u.activityLevel, goal: u.goal }) },
    });
  }),
);

const profileSchema = z.object({
  name: z.string().trim().min(2).max(100).optional(),
  address: optStr,
  gender: z.enum(['MALE', 'FEMALE']).nullish(),
  birthDate: ymd.nullish(),
  heightCm: z.number().min(50).max(260).nullish(),
  targetWeightKg: z.number().min(20).max(400).nullish(),
  goal: z.string().max(50).nullish(),
  activityLevel: z.string().max(50).nullish(),
  healthConditions: optStr,
  allergies: optStr,
  medications: optStr,
  injuries: optStr,
  notes: optStr,
  locale: z.enum(['ar', 'en']).optional(),
  password: z.string().min(6).max(100).optional(), // admins only
});

r.patch(
  '/',
  ah(async (req, res) => {
    const b = profileSchema.parse(req.body);
    const { password, birthDate, ...rest } = b;
    if (password && req.user!.role !== 'ADMIN') throw forbidden();
    const user = await prisma.user.update({
      where: { id: req.user!.id },
      data: {
        ...rest,
        ...(birthDate !== undefined ? { birthDate: birthDate ? new Date(`${birthDate}T00:00:00Z`) : null } : {}),
        ...(password ? { passwordHash: await bcrypt.hash(password, 10) } : {}),
      },
    });
    res.json({ user: publicUser(user) });
  }),
);

r.post(
  '/avatar',
  upload.single('file'),
  ah(async (req, res) => {
    if (!req.file) throw badRequest('file_required');
    deleteFile(req.user!.avatarUrl);
    const user = await prisma.user.update({ where: { id: req.user!.id }, data: { avatarUrl: req.file.filename } });
    res.json({ avatarUrl: fileUrl(user.avatarUrl) });
  }),
);

r.post(
  '/devices',
  ah(async (req, res) => {
    const b = z.object({ token: z.string().min(10), platform: z.string().max(20).optional() }).parse(req.body);
    await prisma.device.upsert({
      where: { fcmToken: b.token },
      create: { fcmToken: b.token, platform: b.platform, userId: req.user!.id },
      update: { userId: req.user!.id, platform: b.platform },
    });
    res.json({ ok: true });
  }),
);

r.delete(
  '/devices/:token',
  ah(async (req, res) => {
    await prisma.device.deleteMany({ where: { fcmToken: req.params.token, userId: req.user!.id } });
    res.json({ ok: true });
  }),
);

// ---------- notifications (available to everyone, including pending users) ----------

r.get(
  '/notifications',
  ah(async (req, res) => {
    const items = await prisma.notification.findMany({ where: { userId: req.user!.id }, orderBy: { createdAt: 'desc' }, take: 100 });
    const unread = await prisma.notification.count({ where: { userId: req.user!.id, readAt: null } });
    res.json({ items, unread });
  }),
);

r.post(
  '/notifications/read-all',
  ah(async (req, res) => {
    await prisma.notification.updateMany({ where: { userId: req.user!.id, readAt: null }, data: { readAt: new Date() } });
    res.json({ ok: true });
  }),
);

r.post(
  '/notifications/:id/read',
  ah(async (req, res) => {
    await prisma.notification.updateMany({ where: { id: req.params.id, userId: req.user!.id }, data: { readAt: new Date() } });
    res.json({ ok: true });
  }),
);

// ---------- program features (active users only) ----------
r.use(requireActive);

const dateQ = (q: unknown) => (typeof q === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(q) ? q : todayStr());

r.get(
  '/today',
  ah(async (req, res) => {
    res.json(await buildDay(req.user!.id, dateQ(req.query.date)));
  }),
);

r.get(
  '/course',
  ah(async (req, res) => {
    const c = await getActiveCourse(req.user!.id);
    res.json({ course: c ? presentCourse(c) : null });
  }),
);

r.get(
  '/foods',
  ah(async (req, res) => {
    const q = String(req.query.q ?? '').trim();
    const foods = await prisma.foodItem.findMany({
      where: { isActive: true, ...(q ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { nameEn: { contains: q, mode: 'insensitive' } }] } : {}) },
      orderBy: { name: 'asc' },
      take: 50,
    });
    res.json({ items: foods.map((f) => ({ ...f, imageUrl: fileUrl(f.imageUrl) })) });
  }),
);

// meals
const mealLogSchema = z.object({
  courseMealId: z.string().nullish(),
  optionId: z.string().nullish(),
  date: ymd.optional(),
  skipped: z.boolean().optional(),
  note: optStr,
  items: z
    .array(
      z.union([
        z.object({ foodId: z.string(), quantity: z.number().positive().max(10000) }),
        z.object({ name: z.string().min(1).max(200), quantity: z.number().positive(), unit: z.string().max(20), calories: z.number().min(0).max(20000), protein: z.number().min(0).optional(), carbs: z.number().min(0).optional(), fat: z.number().min(0).optional() }),
      ]),
    )
    .default([]),
});

r.post(
  '/meal-logs',
  ah(async (req, res) => {
    const b = mealLogSchema.parse(req.body);
    const userId = req.user!.id;
    const date = b.date ?? todayStr();
    if (date > todayStr()) throw badRequest('future_date');
    let status: 'ON_TIME' | 'LATE' | 'SKIPPED' = 'ON_TIME';
    if (b.courseMealId) {
      const meal = await prisma.courseMeal.findUnique({ where: { id: b.courseMealId }, include: { course: true } });
      if (!meal || meal.course.userId !== userId) throw notFound('meal_not_found');
      status = b.skipped ? 'SKIPPED' : isOnTime(date, meal.time, new Date(), config.lateGraceMinutes) ? 'ON_TIME' : 'LATE';
    }
    const foodIds = b.items.filter((i): i is { foodId: string; quantity: number } => 'foodId' in i).map((i) => i.foodId);
    const foods = await prisma.foodItem.findMany({ where: { id: { in: foodIds } } });
    const items = b.items.map((i) => {
      if ('foodId' in i) {
        const f = foods.find((x) => x.id === i.foodId);
        if (!f) throw badRequest('food_not_found');
        const m = macrosFor(f, i.quantity);
        return { foodId: f.id, name: f.name, quantity: i.quantity, unit: f.unit, ...m };
      }
      return { foodId: null, name: i.name, quantity: i.quantity, unit: i.unit, calories: i.calories, protein: i.protein ?? 0, carbs: i.carbs ?? 0, fat: i.fat ?? 0 };
    });
    const sum = (k: 'calories' | 'protein' | 'carbs' | 'fat') => Math.round(items.reduce((a, i) => a + i[k], 0) * 10) / 10;

    // replace existing log for the same course meal & day
    if (b.courseMealId) await prisma.mealLog.deleteMany({ where: { userId, courseMealId: b.courseMealId, date } });
    const log = await prisma.mealLog.create({
      data: {
        userId,
        courseMealId: b.courseMealId ?? null,
        optionId: b.optionId ?? null,
        date,
        status,
        note: b.note ?? null,
        totalCalories: sum('calories'),
        totalProtein: sum('protein'),
        totalCarbs: sum('carbs'),
        totalFat: sum('fat'),
        items: { create: items },
      },
      include: { items: true },
    });
    emitToAdmins('activity', { userId, kind: 'meal' });
    res.status(201).json(log);
  }),
);

r.delete(
  '/meal-logs/:id',
  ah(async (req, res) => {
    await prisma.mealLog.deleteMany({ where: { id: req.params.id, userId: req.user!.id } });
    res.json({ ok: true });
  }),
);

// exercises
r.post(
  '/exercise-logs',
  ah(async (req, res) => {
    const b = z
      .object({
        courseExerciseId: z.string(),
        date: ymd.optional(),
        completed: z.boolean().default(true),
        completedSets: z.number().int().min(0).max(100).nullish(),
        completedReps: z.number().int().min(0).max(10000).nullish(),
        durationSec: z.number().int().min(0).max(86400).nullish(),
        note: optStr,
      })
      .parse(req.body);
    const userId = req.user!.id;
    const date = b.date ?? todayStr();
    const ce = await prisma.courseExercise.findUnique({ where: { id: b.courseExerciseId }, include: { course: true } });
    if (!ce || ce.course.userId !== userId) throw notFound('exercise_not_found');
    const status = ce.time && !isOnTime(date, ce.time, new Date(), config.lateGraceMinutes + 60) ? 'LATE' : 'ON_TIME';
    const data = { status, completed: b.completed, completedSets: b.completedSets ?? null, completedReps: b.completedReps ?? null, durationSec: b.durationSec ?? null, note: b.note ?? null, loggedAt: new Date() } as const;
    const log = await prisma.exerciseLog.upsert({
      where: { userId_courseExerciseId_date: { userId, courseExerciseId: ce.id, date } },
      create: { userId, courseExerciseId: ce.id, date, ...data },
      update: data,
    });
    emitToAdmins('activity', { userId, kind: 'exercise' });
    res.status(201).json(log);
  }),
);

r.delete(
  '/exercise-logs/:id',
  ah(async (req, res) => {
    await prisma.exerciseLog.deleteMany({ where: { id: req.params.id, userId: req.user!.id } });
    res.json({ ok: true });
  }),
);

// sleep
r.post(
  '/sleep-logs',
  ah(async (req, res) => {
    const b = z.object({ date: ymd.optional(), bedTime: hhmm, wakeTime: hhmm, quality: z.number().int().min(1).max(5).nullish(), note: optStr }).parse(req.body);
    const userId = req.user!.id;
    const date = b.date ?? todayStr();
    let duration = hm(b.wakeTime) - hm(b.bedTime);
    if (duration <= 0) duration += 1440;
    const course = await getActiveCourse(userId, date);
    let status: 'ON_TIME' | 'LATE' = 'ON_TIME';
    if (course?.sleep) {
      // compare bed times on a circular clock (late if > grace after planned)
      let diff = hm(b.bedTime) - hm(course.sleep.bedTime);
      if (diff < -720) diff += 1440;
      if (diff > 720) diff -= 1440;
      if (diff > config.lateGraceMinutes) status = 'LATE';
    }
    const data = { bedTime: b.bedTime, wakeTime: b.wakeTime, durationMin: duration, quality: b.quality ?? null, note: b.note ?? null, status };
    const log = await prisma.sleepLog.upsert({ where: { userId_date: { userId, date } }, create: { userId, date, ...data }, update: data });
    res.status(201).json(log);
  }),
);

// water
r.post(
  '/water',
  ah(async (req, res) => {
    const b = z.object({ amountMl: z.number().int().min(-2000).max(3000).refine((n) => n !== 0), date: ymd.optional() }).parse(req.body);
    const userId = req.user!.id;
    const date = b.date ?? todayStr();
    if (b.amountMl < 0) {
      // undo the last entry
      const last = await prisma.waterLog.findFirst({ where: { userId, date }, orderBy: { loggedAt: 'desc' } });
      if (last) await prisma.waterLog.delete({ where: { id: last.id } });
    } else {
      await prisma.waterLog.create({ data: { userId, date, amountMl: b.amountMl } });
    }
    const agg = await prisma.waterLog.aggregate({ where: { userId, date }, _sum: { amountMl: true } });
    res.json({ date, totalMl: agg._sum.amountMl ?? 0 });
  }),
);

// measurements
const measurementSchema = z.object({
  date: ymd.optional(),
  weightKg: z.number().min(20).max(400).nullish(),
  waistCm: z.number().min(10).max(300).nullish(),
  chestCm: z.number().min(10).max(300).nullish(),
  hipsCm: z.number().min(10).max(300).nullish(),
  armCm: z.number().min(5).max(150).nullish(),
  thighCm: z.number().min(5).max(200).nullish(),
  bodyFatPct: z.number().min(1).max(80).nullish(),
  note: optStr,
});

r.get(
  '/measurements',
  ah(async (req, res) => {
    res.json({ items: await prisma.bodyMeasurement.findMany({ where: { userId: req.user!.id }, orderBy: [{ date: 'asc' }, { createdAt: 'asc' }] }) });
  }),
);

r.post(
  '/measurements',
  ah(async (req, res) => {
    const b = measurementSchema.parse(req.body);
    const m = await prisma.bodyMeasurement.create({ data: { ...b, date: b.date ?? todayStr(), userId: req.user!.id } });
    emitToAdmins('activity', { userId: req.user!.id, kind: 'measurement' });
    res.status(201).json(m);
  }),
);

r.delete(
  '/measurements/:id',
  ah(async (req, res) => {
    await prisma.bodyMeasurement.deleteMany({ where: { id: req.params.id, userId: req.user!.id } });
    res.json({ ok: true });
  }),
);

// progress photos
r.get(
  '/photos',
  ah(async (req, res) => {
    const items = await prisma.progressPhoto.findMany({ where: { userId: req.user!.id }, orderBy: [{ date: 'asc' }, { createdAt: 'asc' }] });
    res.json({ items: items.map((p) => ({ ...p, url: fileUrl(p.fileKey) })) });
  }),
);

r.post(
  '/photos',
  upload.single('file'),
  ah(async (req, res) => {
    if (!req.file) throw badRequest('file_required');
    if (fileTypeFromMime(req.file.mimetype) !== 'image') {
      deleteFile(req.file.filename);
      throw badRequest('image_required');
    }
    const b = z.object({ pose: z.enum(['FRONT', 'SIDE', 'BACK', 'OTHER']).default('FRONT'), date: ymd.optional(), note: optStr }).parse(req.body);
    const p = await prisma.progressPhoto.create({ data: { userId: req.user!.id, pose: b.pose, date: b.date ?? todayStr(), note: b.note ?? null, fileKey: req.file.filename } });
    res.status(201).json({ ...p, url: fileUrl(p.fileKey) });
  }),
);

r.delete(
  '/photos/:id',
  ah(async (req, res) => {
    const p = await prisma.progressPhoto.findFirst({ where: { id: req.params.id, userId: req.user!.id } });
    if (p) {
      await prisma.progressPhoto.delete({ where: { id: p.id } });
      deleteFile(p.fileKey);
    }
    res.json({ ok: true });
  }),
);

// mood
r.post(
  '/mood',
  ah(async (req, res) => {
    const b = z.object({ date: ymd.optional(), mood: z.number().int().min(1).max(5), energy: z.number().int().min(1).max(5), note: optStr }).parse(req.body);
    const userId = req.user!.id;
    const date = b.date ?? todayStr();
    const m = await prisma.moodLog.upsert({
      where: { userId_date: { userId, date } },
      create: { userId, date, mood: b.mood, energy: b.energy, note: b.note ?? null },
      update: { mood: b.mood, energy: b.energy, note: b.note ?? null },
    });
    res.status(201).json(m);
  }),
);

// progress
r.get(
  '/progress',
  ah(async (req, res) => {
    const days = Math.min(365, Math.max(7, Number(req.query.days ?? 30) || 30));
    const { from, to } = lastNDays(days);
    const [adherence, series] = await Promise.all([userAdherence(req.user!.id, from, to), progressSeries(req.user!.id, from, to)]);
    const allWeights = await prisma.bodyMeasurement.findMany({ where: { userId: req.user!.id, weightKg: { not: null } }, orderBy: [{ date: 'asc' }, { createdAt: 'asc' }] });
    const start = req.user!.initialWeightKg ?? allWeights[0]?.weightKg ?? null;
    const current = allWeights.at(-1)?.weightKg ?? start;
    res.json({
      adherence,
      ...series,
      weight: { start, current, target: req.user!.targetWeightKg, change: start && current ? Math.round((current - start) * 10) / 10 : null },
    });
  }),
);

// lab tests
r.get(
  '/lab-tests',
  ah(async (req, res) => {
    const items = await prisma.labTest.findMany({ where: { userId: req.user!.id }, include: { files: true }, orderBy: { requestedAt: 'desc' } });
    res.json({ items: items.map((t) => ({ ...t, files: t.files.map((f) => ({ ...f, url: fileUrl(f.fileKey) })) })) });
  }),
);

r.post(
  '/lab-tests/:id/files',
  upload.array('files', 10),
  ah(async (req, res) => {
    const files = (req.files as Express.Multer.File[]) ?? [];
    if (!files.length) throw badRequest('file_required');
    const t = await prisma.labTest.findFirst({ where: { id: req.params.id, userId: req.user!.id } });
    if (!t) {
      files.forEach((f) => deleteFile(f.filename));
      throw notFound();
    }
    await prisma.labTestFile.createMany({ data: files.map((f) => ({ labTestId: t.id, fileKey: f.filename, fileName: Buffer.from(f.originalname, 'latin1').toString('utf8'), fileType: fileTypeFromMime(f.mimetype) })) });
    const updated = await prisma.labTest.update({ where: { id: t.id }, data: { status: 'UPLOADED', uploadedAt: new Date() }, include: { files: true } });
    await notifyAdmins({ type: 'lab', titleKey: 'admin_lab_title', bodyKey: 'admin_lab_body', vars: { name: req.user!.name, test: t.name }, data: { userId: req.user!.id, labTestId: t.id } });
    res.status(201).json({ ...updated, files: updated.files.map((f) => ({ ...f, url: fileUrl(f.fileKey) })) });
  }),
);

r.delete(
  '/lab-tests/:id/files/:fileId',
  ah(async (req, res) => {
    const f = await prisma.labTestFile.findFirst({ where: { id: req.params.fileId, labTestId: req.params.id, labTest: { userId: req.user!.id, status: { not: 'REVIEWED' } } } });
    if (f) {
      await prisma.labTestFile.delete({ where: { id: f.id } });
      deleteFile(f.fileKey);
      const left = await prisma.labTestFile.count({ where: { labTestId: req.params.id } });
      if (!left) await prisma.labTest.update({ where: { id: req.params.id }, data: { status: 'REQUESTED', uploadedAt: null } });
    }
    res.json({ ok: true });
  }),
);

export default r;
