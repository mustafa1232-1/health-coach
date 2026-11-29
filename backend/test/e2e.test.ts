import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import request from 'supertest';
import { execSync } from 'child_process';

process.env.NODE_ENV = 'test';
process.env.DATABASE_URL = process.env.TEST_DATABASE_URL ?? 'postgresql://postgres:postgres@localhost:5432/coach_test';
process.env.ADMIN_PHONE = '07700000001';
process.env.ADMIN_PASSWORD = 'secret123';
process.env.OTP_API_KEY = '';
process.env.ENABLE_JOBS = 'false';
process.env.UPLOAD_DIR = '/tmp/coach-test-uploads';

// eslint-disable-next-line @typescript-eslint/no-explicit-any
let app: any;
let prisma: import('@prisma/client').PrismaClient;
let adminToken = '';
let userToken = '';
let userId = '';

beforeAll(async () => {
  execSync('npx prisma migrate reset --force --skip-seed --skip-generate', { env: process.env, stdio: 'ignore' });
  const { ensureAdmin } = await import('../src/seed-admin');
  const { seedLibraryIfEmpty } = await import('../src/seed-data');
  const { createApp } = await import('../src/app');
  prisma = (await import('../src/db')).prisma;
  await ensureAdmin();
  await seedLibraryIfEmpty();
  app = createApp();
}, 60_000);

afterAll(async () => {
  await prisma?.$disconnect();
});

describe('full flow', () => {
  it('admin logs in with password', async () => {
    const r = await request(app).post('/api/auth/password-login').send({ phone: '+9647700000001', password: 'secret123' });
    expect(r.status).toBe(200);
    expect(r.body.user.role).toBe('ADMIN');
    adminToken = r.body.token;
  });

  it('user signs up with OTP (stub) and is pending', async () => {
    const s = await request(app).post('/api/auth/otp/send').send({ phone: '0770 123 4567', purpose: 'signup' });
    expect(s.status).toBe(200);
    expect(s.body.dev).toBe(true);
    const bad = await request(app).post('/api/auth/signup').send({ requestId: s.body.requestId, code: '000000', name: 'Ali' });
    expect(bad.body.error).toBe('otp_invalid_code');
    const r = await request(app)
      .post('/api/auth/signup')
      .send({ requestId: s.body.requestId, code: '123456', name: 'علي', address: 'بغداد', heightCm: 175, weightKg: 92, targetWeightKg: 80, gender: 'MALE', birthDate: '1995-05-01', goal: 'lose_weight' });
    expect(r.status).toBe(201);
    expect(r.body.user.status).toBe('PENDING');
    userToken = r.body.token;
    userId = r.body.user.id;
    const blocked = await request(app).get('/api/me/today').set('Authorization', `Bearer ${userToken}`);
    expect(blocked.status).toBe(403);
    const n = await request(app).get('/api/me/notifications').set('Authorization', `Bearer ${adminToken}`);
    expect(n.body.items[0].type).toBe('signup');
  });

  it('admin activates with percent discount and payment is recorded', async () => {
    const r = await request(app)
      .post(`/api/admin/users/${userId}/activate`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ months: 3, basePrice: 135000, discountType: 'PERCENT', discountValue: 10 });
    expect(r.status).toBe(200);
    expect(r.body.finalPrice).toBe(121500);
    const me = await request(app).get('/api/me').set('Authorization', `Bearer ${userToken}`);
    expect(me.body.user.status).toBe('ACTIVE');
    expect(me.body.subscription.daysLeft).toBeGreaterThan(80);
    const notes = await request(app).get('/api/me/notifications').set('Authorization', `Bearer ${userToken}`);
    expect(notes.body.items.some((n: { type: string }) => n.type === 'activation')).toBe(true);
  });

  let mealId = '';
  let courseExerciseId = '';
  it('admin searches the user and creates a course', async () => {
    const s = await request(app).get('/api/admin/users/search?q=1234').set('Authorization', `Bearer ${adminToken}`);
    expect(s.body.items[0].id).toBe(userId);
    const foods = await request(app).get('/api/admin/foods?q=Boiled egg').set('Authorization', `Bearer ${adminToken}`);
    const egg = foods.body.items[0];
    const ex = await request(app).get('/api/admin/exercises?q=Plank').set('Authorization', `Bearer ${adminToken}`);
    const r = await request(app)
      .post('/api/admin/courses')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        userId,
        title: 'برنامج إنقاص الوزن',
        dailyCalorieTarget: 1800,
        meals: [{ name: 'الفطور', time: '00:00', options: [{ items: [{ foodId: egg.id, quantity: 3 }] }, { label: 'بديل', items: [{ foodId: egg.id, quantity: 2 }] }] }],
        exercises: [{ exerciseId: ex.body.items[0].id, time: '00:00', sets: 3, durationSec: 30 }],
        sleep: { bedTime: '23:00', wakeTime: '07:00' },
      });
    expect(r.status).toBe(201);
    expect(r.body.meals[0].options[0].macros.calories).toBe(234);
    mealId = r.body.meals[0].id;
    courseExerciseId = r.body.exercises[0].id;
  });

  it('user sees today and logs meal / exercise / water / weight / mood', async () => {
    const t = await request(app).get('/api/me/today').set('Authorization', `Bearer ${userToken}`);
    expect(t.status).toBe(200);
    expect(t.body.meals).toHaveLength(1);
    const foods = await request(app).get('/api/me/foods?q=بيض').set('Authorization', `Bearer ${userToken}`);
    const egg = foods.body.items.find((f: { nameEn: string }) => f.nameEn === 'Boiled egg');
    const log = await request(app).post('/api/me/meal-logs').set('Authorization', `Bearer ${userToken}`).send({ courseMealId: mealId, items: [{ foodId: egg.id, quantity: 2 }] });
    expect(log.status).toBe(201);
    expect(log.body.totalCalories).toBe(156);
    const extra = await request(app).post('/api/me/meal-logs').set('Authorization', `Bearer ${userToken}`).send({ items: [{ name: 'Snack', quantity: 1, unit: 'piece', calories: 200 }] });
    expect(extra.status).toBe(201);
    const ex = await request(app).post('/api/me/exercise-logs').set('Authorization', `Bearer ${userToken}`).send({ courseExerciseId, completedSets: 3 });
    expect(ex.status).toBe(201);
    const w = await request(app).post('/api/me/water').set('Authorization', `Bearer ${userToken}`).send({ amountMl: 250 });
    expect(w.body.totalMl).toBe(250);
    await request(app).post('/api/me/measurements').set('Authorization', `Bearer ${userToken}`).send({ weightKg: 90.5, waistCm: 100 }).expect(201);
    await request(app).post('/api/me/mood').set('Authorization', `Bearer ${userToken}`).send({ mood: 4, energy: 3 }).expect(201);
    const t2 = await request(app).get('/api/me/today').set('Authorization', `Bearer ${userToken}`);
    expect(t2.body.totals.calories).toBe(356);
    expect(t2.body.meals[0].log).not.toBeNull();
    const p = await request(app).get('/api/me/progress?days=7').set('Authorization', `Bearer ${userToken}`);
    expect(p.body.weight.change).toBe(-1.5);
  });

  it('admin sees adherence, user detail, report and dashboard', async () => {
    const d = await request(app).get(`/api/admin/users/${userId}`).set('Authorization', `Bearer ${adminToken}`);
    expect(d.status).toBe(200);
    expect(d.body.totalPaid).toBe(121500);
    expect(d.body.stats.weightChange).toBe(-1.5);
    const rep = await request(app).get(`/api/admin/users/${userId}/report`).set('Authorization', `Bearer ${adminToken}`);
    expect(rep.status).toBe(200);
    expect(rep.body.workouts.done).toBe(1);
    const dash = await request(app).get('/api/admin/dashboard?refresh=true').set('Authorization', `Bearer ${adminToken}`);
    expect(dash.status).toBe(200);
    expect(dash.body.users.active).toBe(1);
    expect(dash.body.revenue.thisMonth).toBe(121500);
  });

  it('chat with file and lab tests', async () => {
    const m = await request(app).post('/api/chat/messages').set('Authorization', `Bearer ${userToken}`).field('text', 'مرحبا').attach('file', Buffer.from('hello'), 'note.txt');
    expect(m.status).toBe(201);
    expect(m.body.fileType).toBe('file');
    const list = await request(app).get('/api/admin/chats').set('Authorization', `Bearer ${adminToken}`);
    expect(list.body.items[0].unread).toBe(1);
    const f = await request(app).get(`/api/files/${m.body.fileKey}`).set('Authorization', `Bearer ${adminToken}`);
    expect(f.status).toBe(200);
    await request(app).post(`/api/admin/chats/${userId}/messages`).set('Authorization', `Bearer ${adminToken}`).send({ text: 'أهلاً' }).expect(201);
    const lab = await request(app).post('/api/admin/lab-tests').set('Authorization', `Bearer ${adminToken}`).send({ userId, tests: [{ name: 'CBC' }, { name: 'Vitamin D' }] });
    expect(lab.body.items).toHaveLength(2);
    const up = await request(app).post(`/api/me/lab-tests/${lab.body.items[0].id}/files`).set('Authorization', `Bearer ${userToken}`).attach('files', Buffer.from([0xff, 0xd8, 0xff]), { filename: 'cbc.jpg', contentType: 'image/jpeg' });
    expect(up.body.status).toBe('UPLOADED');
    const rev = await request(app).patch(`/api/admin/lab-tests/${lab.body.items[0].id}`).set('Authorization', `Bearer ${adminToken}`).send({ status: 'REVIEWED', adminComment: 'سليم' });
    expect(rev.body.status).toBe('REVIEWED');
  });

  it('freeze / unfreeze / renew / templates / broadcast', async () => {
    await request(app).post(`/api/admin/users/${userId}/freeze`).set('Authorization', `Bearer ${adminToken}`).expect(200);
    const blocked = await request(app).get('/api/me/today').set('Authorization', `Bearer ${userToken}`);
    expect(blocked.status).toBe(403);
    await request(app).post(`/api/admin/users/${userId}/unfreeze`).set('Authorization', `Bearer ${adminToken}`).expect(200);
    const ren = await request(app).post(`/api/admin/users/${userId}/renew`).set('Authorization', `Bearer ${adminToken}`).send({ months: 1, basePrice: 50000, discountType: 'FIXED', discountValue: 5000 });
    expect(ren.body.finalPrice).toBe(45000);
    expect(ren.body.isRenewal).toBe(true);
    const courses = await request(app).get(`/api/admin/courses?userId=${userId}`).set('Authorization', `Bearer ${adminToken}`);
    const tpl = await request(app).post(`/api/admin/courses/${courses.body.items[0].id}/clone`).set('Authorization', `Bearer ${adminToken}`).send({ asTemplate: true, title: 'قالب' });
    expect(tpl.body.isTemplate).toBe(true);
    expect(tpl.body.meals[0].options).toHaveLength(2);
    const b = await request(app).post('/api/admin/broadcasts').set('Authorization', `Bearer ${adminToken}`).send({ title: 'مرحبا', body: 'رسالة للجميع', audience: 'active' });
    expect(b.body.sentCount).toBe(1);
  });

  it('weekly reports job stores reports', async () => {
    const { runWeeklyReports } = await import('../src/jobs/scheduler');
    expect(await runWeeklyReports(true)).toBe(1);
    const r = await request(app).get('/api/admin/weekly-reports').set('Authorization', `Bearer ${adminToken}`);
    expect(r.body.items).toHaveLength(1);
  });

  it('user cannot access admin routes', async () => {
    await request(app).get('/api/admin/dashboard').set('Authorization', `Bearer ${userToken}`).expect(403);
  });
});
