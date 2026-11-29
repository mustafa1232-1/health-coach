import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../../db';
import { ah, badRequest } from '../../lib/errors';
import { upload, fileUrl, deleteFile } from '../../lib/storage';
import { optStr } from '../../lib/validate';

const r = Router();

// multipart bodies arrive as strings → coerce numbers/booleans
const num = z.preprocess((v) => (v === '' || v === null || v === undefined ? undefined : Number(v)), z.number().min(0).optional());
const int = z.preprocess((v) => (v === '' || v === null || v === undefined ? undefined : Number(v)), z.number().int().min(0).optional());
const bool = z.preprocess((v) => (v === 'true' ? true : v === 'false' ? false : v), z.boolean().optional());

// ---------- foods ----------
const foodSchema = z.object({
  name: z.string().trim().min(1).max(200),
  nameEn: optStr,
  unit: z.string().trim().min(1).max(20),
  unitAmount: num.default(1),
  calories: num.pipe(z.number().min(0)),
  protein: num,
  carbs: num,
  fat: num,
  category: optStr,
  imageUrl: optStr, // external URL allowed
  isActive: bool,
});
const presentFood = <T extends { imageUrl: string | null }>(f: T) => ({ ...f, imageUrl: fileUrl(f.imageUrl) });

r.get(
  '/foods',
  ah(async (req, res) => {
    const q = String(req.query.q ?? '').trim();
    const items = await prisma.foodItem.findMany({
      where: q ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { nameEn: { contains: q, mode: 'insensitive' } }, { category: { contains: q, mode: 'insensitive' } }] } : {},
      orderBy: [{ category: 'asc' }, { name: 'asc' }],
    });
    res.json({ items: items.map(presentFood) });
  }),
);

r.post(
  '/foods',
  upload.single('image'),
  ah(async (req, res) => {
    const b = foodSchema.parse(req.body);
    const f = await prisma.foodItem.create({ data: { ...b, unitAmount: b.unitAmount ?? 1, calories: b.calories!, imageUrl: req.file?.filename ?? b.imageUrl ?? null } });
    res.status(201).json(presentFood(f));
  }),
);

r.put(
  '/foods/:id',
  upload.single('image'),
  ah(async (req, res) => {
    const b = foodSchema.partial().parse(req.body);
    const old = await prisma.foodItem.findUniqueOrThrow({ where: { id: req.params.id } });
    if (req.file) deleteFile(old.imageUrl);
    const f = await prisma.foodItem.update({ where: { id: old.id }, data: { ...b, ...(req.file ? { imageUrl: req.file.filename } : {}) } });
    res.json(presentFood(f));
  }),
);

r.delete(
  '/foods/:id',
  ah(async (req, res) => {
    const used = await prisma.mealOptionItem.count({ where: { foodId: req.params.id } });
    if (used) {
      // keep history consistent: deactivate instead of delete
      await prisma.foodItem.update({ where: { id: req.params.id }, data: { isActive: false } });
      return res.json({ ok: true, deactivated: true });
    }
    const f = await prisma.foodItem.delete({ where: { id: req.params.id } });
    deleteFile(f.imageUrl);
    res.json({ ok: true });
  }),
);

// ---------- exercises ----------
const exSchema = z.object({
  name: z.string().trim().min(1).max(200),
  nameEn: optStr,
  description: optStr,
  muscleGroup: optStr,
  equipment: optStr,
  videoUrl: optStr, // external link (YouTube etc.) if no upload
  thumbnailUrl: optStr,
  defaultSets: int,
  defaultReps: int,
  defaultDurationSec: int,
  defaultRestSec: int,
  caloriesPerMin: num,
  isActive: bool,
});
const presentEx = <T extends { videoUrl: string | null; thumbnailUrl: string | null }>(e: T) => ({ ...e, videoUrl: fileUrl(e.videoUrl), thumbnailUrl: fileUrl(e.thumbnailUrl) });
const exUpload = upload.fields([
  { name: 'video', maxCount: 1 },
  { name: 'thumbnail', maxCount: 1 },
]);
const filesOf = (req: Express.Request) => (req.files ?? {}) as Record<string, Express.Multer.File[]>;

r.get(
  '/exercises',
  ah(async (req, res) => {
    const q = String(req.query.q ?? '').trim();
    const items = await prisma.exercise.findMany({
      where: q ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { nameEn: { contains: q, mode: 'insensitive' } }, { muscleGroup: { contains: q, mode: 'insensitive' } }] } : {},
      orderBy: [{ muscleGroup: 'asc' }, { name: 'asc' }],
    });
    res.json({ items: items.map(presentEx) });
  }),
);

r.post(
  '/exercises',
  exUpload,
  ah(async (req, res) => {
    const b = exSchema.parse(req.body);
    const f = filesOf(req);
    const video = f.video?.[0];
    if (video && !video.mimetype.startsWith('video/')) throw badRequest('video_required');
    const e = await prisma.exercise.create({
      data: { ...b, videoUrl: video?.filename ?? b.videoUrl ?? null, thumbnailUrl: f.thumbnail?.[0]?.filename ?? b.thumbnailUrl ?? null },
    });
    res.status(201).json(presentEx(e));
  }),
);

r.put(
  '/exercises/:id',
  exUpload,
  ah(async (req, res) => {
    const b = exSchema.partial().parse(req.body);
    const f = filesOf(req);
    const old = await prisma.exercise.findUniqueOrThrow({ where: { id: req.params.id } });
    const video = f.video?.[0];
    const thumb = f.thumbnail?.[0];
    if (video) deleteFile(old.videoUrl);
    if (thumb) deleteFile(old.thumbnailUrl);
    const e = await prisma.exercise.update({
      where: { id: old.id },
      data: { ...b, ...(video ? { videoUrl: video.filename } : {}), ...(thumb ? { thumbnailUrl: thumb.filename } : {}) },
    });
    res.json(presentEx(e));
  }),
);

r.delete(
  '/exercises/:id',
  ah(async (req, res) => {
    const used = await prisma.courseExercise.count({ where: { exerciseId: req.params.id } });
    if (used) {
      await prisma.exercise.update({ where: { id: req.params.id }, data: { isActive: false } });
      return res.json({ ok: true, deactivated: true });
    }
    const e = await prisma.exercise.delete({ where: { id: req.params.id } });
    deleteFile(e.videoUrl);
    deleteFile(e.thumbnailUrl);
    res.json({ ok: true });
  }),
);

export default r;
