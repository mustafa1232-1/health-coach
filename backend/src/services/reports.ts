import { prisma } from '../db';
import { userAdherence } from './adherence';
import { getActiveCourse } from './courses';
import { bmi } from './nutrition';
import { parseDate } from '../lib/time';

const avg = (xs: number[]) => (xs.length ? Math.round((xs.reduce((a, b) => a + b, 0) / xs.length) * 10) / 10 : null);

/** Data for the weekly (or any range) user report. Rendered to PDF by the app. */
export async function buildWeeklyReport(userId: string, from: string, to: string) {
  const user = await prisma.user.findUniqueOrThrow({ where: { id: userId } });
  const course = await getActiveCourse(userId);
  const [adh, weights, moods, sleeps, labs, prevWeight] = await Promise.all([
    userAdherence(userId, from, to, course),
    prisma.bodyMeasurement.findMany({ where: { userId, date: { gte: from, lte: to } }, orderBy: [{ date: 'asc' }, { createdAt: 'asc' }] }),
    prisma.moodLog.findMany({ where: { userId, date: { gte: from, lte: to } } }),
    prisma.sleepLog.findMany({ where: { userId, date: { gte: from, lte: to } } }),
    prisma.labTest.findMany({ where: { userId, OR: [{ requestedAt: { gte: parseDate(from).toJSDate() } }, { status: { not: 'REVIEWED' } }] }, select: { name: true, status: true, adminComment: true } }),
    prisma.bodyMeasurement.findFirst({ where: { userId, date: { lt: from }, weightKg: { not: null } }, orderBy: [{ date: 'desc' }, { createdAt: 'desc' }] }),
  ]);
  const w = weights.filter((m) => m.weightKg != null);
  const startW = prevWeight?.weightKg ?? w[0]?.weightKg ?? user.initialWeightKg ?? null;
  const endW = w.at(-1)?.weightKg ?? startW;
  const lastM = weights.at(-1);
  const workoutsDone = adh.days.reduce((a, d) => a + d.exercises.onTime + d.exercises.late, 0);
  const workoutsScheduled = adh.days.reduce((a, d) => a + d.exercises.scheduled, 0);

  return {
    user: { id: user.id, name: user.name, phone: user.phone, heightCm: user.heightCm, goal: user.goal, targetWeightKg: user.targetWeightKg, initialWeightKg: user.initialWeightKg },
    course: course ? { title: course.title, dailyCalorieTarget: course.dailyCalorieTarget, waterTargetMl: course.waterTargetMl } : null,
    period: { from, to },
    adherence: { score: adh.score, mealsOnTimePct: adh.mealsOnTimePct, mealsLatePct: adh.mealsLatePct, exerciseCompletionPct: adh.exerciseCompletionPct, sleepLoggedPct: adh.sleepLoggedPct, streak: adh.streak },
    weight: { start: startW, end: endW, change: startW != null && endW != null ? Math.round((endW - startW) * 10) / 10 : null, bmi: bmi(endW, user.heightCm), totalChange: user.initialWeightKg && endW ? Math.round((endW - user.initialWeightKg) * 10) / 10 : null },
    measurements: lastM ? { waistCm: lastM.waistCm, chestCm: lastM.chestCm, hipsCm: lastM.hipsCm, armCm: lastM.armCm, thighCm: lastM.thighCm, bodyFatPct: lastM.bodyFatPct } : null,
    nutrition: { avgCalories: adh.avgCalories, target: course?.dailyCalorieTarget ?? null, days: adh.days.map((d) => ({ date: d.date, calories: d.calories, score: d.score })) },
    workouts: { done: workoutsDone, scheduled: workoutsScheduled },
    water: { avgMl: adh.avgWaterMl, targetMl: course?.waterTargetMl ?? null },
    sleep: { avgHours: avg(sleeps.map((s) => s.durationMin / 60)), avgQuality: avg(sleeps.filter((s) => s.quality).map((s) => s.quality!)), nights: sleeps.length },
    mood: { avgMood: avg(moods.map((m) => m.mood)), avgEnergy: avg(moods.map((m) => m.energy)), entries: moods.length },
    labs,
    generatedAt: new Date().toISOString(),
  };
}
