import { Router } from 'express';
import bcrypt from 'bcryptjs';
import rateLimit from 'express-rate-limit';
import { z } from 'zod';
import { prisma } from '../db';
import { ah, badRequest, HttpError, unauthorized } from '../lib/errors';
import { publicUser, signToken } from '../lib/auth';
import { isValidPhone, normalizePhone } from '../lib/phone';
import { sendOtp, verifyOtp } from '../lib/otp';
import { config, isOtpStub } from '../config';
import { notifyAdmins } from '../lib/notify';
import { emitToAdmins } from '../realtime';
import { optStr, ymd } from '../lib/validate';

const r = Router();
const limiter = rateLimit({ windowMs: 15 * 60_000, limit: 30, standardHeaders: true, legacyHeaders: false });

r.get('/config', (_req, res) => res.json({ otpDevMode: isOtpStub() && config.otp.allowStub, otpConfigured: !isOtpStub() }));

const phoneSchema = z.string().transform(normalizePhone).refine(isValidPhone, 'invalid_phone');

r.post(
  '/otp/send',
  limiter,
  ah(async (req, res) => {
    const { phone, purpose } = z.object({ phone: phoneSchema, purpose: z.enum(['login', 'signup']) }).parse(req.body);
    const existing = await prisma.user.findUnique({ where: { phone } });
    if (purpose === 'login' && !existing) throw new HttpError(404, 'user_not_found');
    if (existing?.role === 'ADMIN') throw new HttpError(403, 'use_password_login');
    if (purpose === 'signup' && existing) throw new HttpError(409, 'phone_already_registered');
    const out = await sendOtp(phone, purpose);
    res.json({ ...out, phone });
  }),
);

const signupSchema = z.object({
  requestId: z.string(),
  code: z.string().min(4).max(8),
  name: z.string().trim().min(2).max(100),
  address: optStr,
  gender: z.enum(['MALE', 'FEMALE']).nullish(),
  birthDate: ymd.nullish(),
  heightCm: z.number().min(50).max(260).nullish(),
  weightKg: z.number().min(20).max(400).nullish(),
  targetWeightKg: z.number().min(20).max(400).nullish(),
  goal: z.string().max(50).nullish(),
  activityLevel: z.string().max(50).nullish(),
  healthConditions: optStr,
  allergies: optStr,
  medications: optStr,
  injuries: optStr,
  notes: optStr,
  locale: z.enum(['ar', 'en']).optional(),
});

r.post(
  '/signup',
  limiter,
  ah(async (req, res) => {
    const b = signupSchema.parse(req.body);
    const phone = await verifyOtp(b.requestId, b.code);
    if (await prisma.user.findUnique({ where: { phone } })) throw new HttpError(409, 'phone_already_registered');
    const user = await prisma.user.create({
      data: {
        phone,
        name: b.name,
        address: b.address ?? null,
        gender: b.gender ?? null,
        birthDate: b.birthDate ? new Date(`${b.birthDate}T00:00:00Z`) : null,
        heightCm: b.heightCm ?? null,
        initialWeightKg: b.weightKg ?? null,
        targetWeightKg: b.targetWeightKg ?? null,
        goal: b.goal ?? null,
        activityLevel: b.activityLevel ?? null,
        healthConditions: b.healthConditions ?? null,
        allergies: b.allergies ?? null,
        medications: b.medications ?? null,
        injuries: b.injuries ?? null,
        notes: b.notes ?? null,
        locale: b.locale ?? 'ar',
      },
    });
    if (b.weightKg) {
      await prisma.bodyMeasurement.create({ data: { userId: user.id, date: new Date().toISOString().slice(0, 10), weightKg: b.weightKg } });
    }
    await notifyAdmins({ type: 'signup', titleKey: 'admin_new_signup_title', bodyKey: 'admin_new_signup_body', vars: { name: user.name, phone }, data: { userId: user.id } });
    emitToAdmins('signup', { userId: user.id });
    res.status(201).json({ token: signToken(user), user: publicUser(user) });
  }),
);

r.post(
  '/login',
  limiter,
  ah(async (req, res) => {
    const b = z.object({ requestId: z.string(), code: z.string().min(4).max(8) }).parse(req.body);
    const phone = await verifyOtp(b.requestId, b.code);
    const user = await prisma.user.findUnique({ where: { phone } });
    if (!user) throw new HttpError(404, 'user_not_found');
    if (user.role === 'ADMIN') throw new HttpError(403, 'use_password_login');
    res.json({ token: signToken(user), user: publicUser(user) });
  }),
);

/** Password login (admin only). */
r.post(
  '/password-login',
  limiter,
  ah(async (req, res) => {
    const b = z.object({ phone: phoneSchema, password: z.string().min(1) }).parse(req.body);
    const user = await prisma.user.findUnique({ where: { phone: b.phone } });
    if (!user || !user.passwordHash || !(await bcrypt.compare(b.password, user.passwordHash))) throw unauthorized('invalid_credentials');
    res.json({ token: signToken(user), user: publicUser(user) });
  }),
);

r.use((_req, _res, next) => next(badRequest('unknown_auth_route')));

export default r;
