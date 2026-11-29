import cron from 'node-cron';
import { Prisma } from '@prisma/client';
import { prisma } from '../db';
import { config } from '../config';
import { now, hm, fmtHm, tz } from '../lib/time';
import { notifyAdmins, notifyUser } from '../lib/notify';
import { courseInclude, scheduledFor } from '../services/courses';
import { expireSubscriptions, daysLeft } from '../services/subscriptions';
import { buildWeeklyReport } from '../services/reports';
import { invalidateDashboard } from '../services/analytics';

/** Returns true the first time a key is claimed (dedup across restarts / instances). */
async function claim(key: string) {
  try {
    await prisma.jobRun.create({ data: { key } });
    return true;
  } catch (e) {
    if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === 'P2002') return false;
    throw e;
  }
}

/** true if `target` minute-of-day is within the last `window` minutes up to now */
const due = (target: number, nowMin: number, window = 3) => {
  const t = ((target % 1440) + 1440) % 1440;
  const d = (nowMin - t + 1440) % 1440;
  return d >= 0 && d < window;
};

export async function runReminders() {
  const n = now();
  const date = n.toISODate()!;
  const nowMin = n.hour * 60 + n.minute;
  const courses = await prisma.course.findMany({
    where: { isTemplate: false, isActive: true, user: { status: 'ACTIVE', role: 'USER' } },
    include: { ...courseInclude, user: { select: { id: true, locale: true } } },
  });
  for (const c of courses) {
    if (!c.userId) continue;
    if (c.startDate && c.startDate.toISOString().slice(0, 10) > date) continue;
    if (c.endDate && c.endDate.toISOString().slice(0, 10) < date) continue;
    const s = scheduledFor(c, date);
    for (const m of s.meals) {
      if (due(hm(m.time) - m.reminderMinutesBefore, nowMin) && (await claim(`meal:${m.id}:${date}`))) {
        await notifyUser(c.userId, { type: 'reminder_meal', titleKey: 'meal_title', bodyKey: 'meal_body', vars: { meal: m.name, time: m.time }, data: { mealId: m.id, date } });
      }
    }
    for (const e of s.exercises) {
      if (!e.time) continue;
      if (due(hm(e.time) - e.reminderMinutesBefore, nowMin) && (await claim(`ex:${e.id}:${date}`))) {
        await notifyUser(c.userId, { type: 'reminder_exercise', titleKey: 'exercise_title', bodyKey: 'exercise_body', vars: { name: e.exercise.name, time: e.time }, data: { courseExerciseId: e.id, date } });
      }
    }
    if (s.sleep && due(hm(s.sleep.bedTime) - s.sleep.reminderMinutesBefore, nowMin) && (await claim(`sleep:${c.id}:${date}`))) {
      await notifyUser(c.userId, { type: 'reminder_sleep', titleKey: 'sleep_title', bodyKey: 'sleep_body', vars: { time: s.sleep.bedTime } });
    }
    // water nudges at 11:00, 14:00, 17:00, 20:00 if behind the pro-rata target
    const target = c.waterTargetMl ?? 0;
    for (const [hour, frac] of [[11, 0.25], [14, 0.5], [17, 0.7], [20, 0.9]] as const) {
      if (target && due(hour * 60, nowMin)) {
        const agg = await prisma.waterLog.aggregate({ where: { userId: c.userId, date }, _sum: { amountMl: true } });
        const done = agg._sum.amountMl ?? 0;
        if (done < target * frac && (await claim(`water:${c.userId}:${date}:${hour}`))) {
          await notifyUser(c.userId, { type: 'water', titleKey: 'water_title', bodyKey: 'water_body', vars: { done, target }, store: false });
        }
      }
    }
  }

  // mood check-in at 21:30
  if (due(21 * 60 + 30, nowMin) && (await claim(`mood:${date}`))) {
    const users = await prisma.user.findMany({ where: { role: 'USER', status: 'ACTIVE', moodLogs: { none: { date } } }, select: { id: true } });
    for (const u of users) await notifyUser(u.id, { type: 'mood', titleKey: 'mood_title', bodyKey: 'mood_body', store: false });
  }
  // weekly weigh-in: Friday 09:00
  if (n.weekday === 5 && due(9 * 60, nowMin) && (await claim(`weigh:${date}`))) {
    const users = await prisma.user.findMany({ where: { role: 'USER', status: 'ACTIVE' }, select: { id: true } });
    for (const u of users) await notifyUser(u.id, { type: 'weigh_in', titleKey: 'weigh_title', bodyKey: 'weigh_body' });
  }
}

export async function runDaily() {
  const n = now();
  const date = n.toISODate()!;
  if (!(await claim(`daily:${date}`))) return;
  // subscriptions ending within 3 days
  const ending = await prisma.subscription.findMany({ where: { status: 'ACTIVE', endDate: { gt: new Date(), lte: n.plus({ days: 3 }).toJSDate() } } });
  for (const s of ending) {
    const dl = daysLeft(s) ?? 0;
    if (await claim(`expiring:${s.id}:${dl}`)) {
      await notifyUser(s.userId, { type: 'subscription', titleKey: 'expiring_title', bodyKey: 'expiring_body', vars: { days: dl } });
    }
  }
  if (ending.length) await notifyAdmins({ type: 'subscription', titleKey: 'admin_expiring_title', bodyKey: 'admin_expiring_body', vars: { count: ending.length } });
  // cleanup old dedup keys and otp requests
  await prisma.jobRun.deleteMany({ where: { createdAt: { lt: n.minus({ days: 10 }).toJSDate() } } });
  await prisma.otpRequest.deleteMany({ where: { createdAt: { lt: n.minus({ days: 2 }).toJSDate() } } });
}

/** Friday evening: build weekly reports (Saturday → Friday) for active users. */
export async function runWeeklyReports(force = false) {
  const n = now();
  const weekEnd = n.toISODate()!;
  const weekStart = n.minus({ days: 6 }).toISODate()!;
  if (!force && !(await claim(`weekly:${weekEnd}`))) return 0;
  const users = await prisma.user.findMany({ where: { role: 'USER', status: 'ACTIVE' }, select: { id: true } });
  for (const u of users) {
    const data = await buildWeeklyReport(u.id, weekStart, weekEnd);
    await prisma.weeklyReport.upsert({
      where: { userId_weekStart: { userId: u.id, weekStart } },
      create: { userId: u.id, weekStart, weekEnd, data: data as unknown as Prisma.InputJsonValue },
      update: { weekEnd, data: data as unknown as Prisma.InputJsonValue },
    });
  }
  if (users.length) await notifyAdmins({ type: 'report', titleKey: 'admin_weekly_title', bodyKey: 'admin_weekly_body', vars: { count: users.length } });
  return users.length;
}

let running = false;
const safe = (name: string, fn: () => Promise<unknown>) => async () => {
  if (running && name === 'reminders') return;
  if (name === 'reminders') running = true;
  try {
    await fn();
  } catch (e) {
    console.error(`[job:${name}]`, e);
  } finally {
    if (name === 'reminders') running = false;
  }
};

export function startScheduler() {
  if (!config.enableJobs) return console.log('[jobs] disabled');
  cron.schedule('* * * * *', safe('reminders', runReminders), { timezone: tz() });
  cron.schedule('5 * * * *', safe('expire', async () => {
    if (await expireSubscriptions()) invalidateDashboard();
  }), { timezone: tz() });
  cron.schedule('0 10 * * *', safe('daily', runDaily), { timezone: tz() });
  cron.schedule('0 20 * * 5', safe('weekly', () => runWeeklyReports()), { timezone: tz() });
  // run expiry once on boot
  safe('expire', expireSubscriptions)();
  console.log(`[jobs] scheduler started (${tz()}, now ${fmtHm(now().hour * 60 + now().minute)})`);
}
