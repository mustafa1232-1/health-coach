import { prisma } from '../db';
import { dateRange, now, todayStr, hm, parseDate } from '../lib/time';
import { getActiveCourse, scheduledFor, FullCourse } from './courses';

export interface DayAdherence {
  date: string;
  meals: { scheduled: number; onTime: number; late: number; skipped: number; missed: number };
  exercises: { scheduled: number; onTime: number; late: number; missed: number };
  sleep: { scheduled: number; logged: number };
  calories: number;
  calorieTarget: number | null;
  waterMl: number;
  waterTarget: number | null;
  score: number | null; // 0..100, null if nothing scheduled
}

export interface AdherenceSummary {
  from: string;
  to: string;
  score: number | null;
  mealsOnTimePct: number | null;
  mealsLatePct: number | null;
  exerciseCompletionPct: number | null;
  sleepLoggedPct: number | null;
  avgCalories: number | null;
  avgWaterMl: number | null;
  streak: number;
  days: DayAdherence[];
}

const pct = (a: number, b: number) => (b ? Math.round((a / b) * 100) : null);

/**
 * Adherence for a user between from..to (inclusive, YYYY-MM-DD).
 * Items scheduled later today that are not yet due are not counted as missed.
 */
export async function userAdherence(userId: string, from: string, to: string, course?: FullCourse | null): Promise<AdherenceSummary> {
  const today = todayStr();
  if (to > today) to = today;
  course = course === undefined ? await getActiveCourse(userId) : course;
  const [mealLogs, exLogs, sleepLogs, waterLogs] = await Promise.all([
    prisma.mealLog.findMany({ where: { userId, date: { gte: from, lte: to } } }),
    prisma.exerciseLog.findMany({ where: { userId, date: { gte: from, lte: to } } }),
    prisma.sleepLog.findMany({ where: { userId, date: { gte: from, lte: to } } }),
    prisma.waterLog.groupBy({ by: ['date'], where: { userId, date: { gte: from, lte: to } }, _sum: { amountMl: true } }),
  ]);
  const nowMin = now().hour * 60 + now().minute;
  const courseStart = course?.startDate?.toISOString().slice(0, 10) ?? course?.createdAt.toISOString().slice(0, 10);

  const days: DayAdherence[] = [];
  for (const date of from <= to ? dateRange(from, to) : []) {
    const dayMealLogs = mealLogs.filter((l) => l.date === date);
    const dayExLogs = exLogs.filter((l) => l.date === date);
    const d: DayAdherence = {
      date,
      meals: { scheduled: 0, onTime: 0, late: 0, skipped: 0, missed: 0 },
      exercises: { scheduled: 0, onTime: 0, late: 0, missed: 0 },
      sleep: { scheduled: 0, logged: 0 },
      calories: Math.round(dayMealLogs.reduce((a, l) => a + l.totalCalories, 0)),
      calorieTarget: course?.dailyCalorieTarget ?? null,
      waterMl: waterLogs.find((w) => w.date === date)?._sum.amountMl ?? 0,
      waterTarget: course?.waterTargetMl ?? null,
      score: null,
    };
    const inCourse = course && courseStart && date >= courseStart && (!course.endDate || date <= course.endDate.toISOString().slice(0, 10));
    if (course && inCourse) {
      const s = scheduledFor(course, date);
      const isToday = date === today;
      for (const m of s.meals) {
        const due = !isToday || hm(m.time) + 60 <= nowMin;
        const log = dayMealLogs.find((l) => l.courseMealId === m.id);
        if (!log && !due) continue;
        d.meals.scheduled++;
        if (!log) d.meals.missed++;
        else if (log.status === 'ON_TIME') d.meals.onTime++;
        else if (log.status === 'LATE') d.meals.late++;
        else d.meals.skipped++;
      }
      for (const e of s.exercises) {
        const due = !isToday || (e.time ? hm(e.time) + 120 <= nowMin : nowMin >= 23 * 60);
        const log = dayExLogs.find((l) => l.courseExerciseId === e.id && l.completed);
        if (!log && !due) continue;
        d.exercises.scheduled++;
        if (!log) d.exercises.missed++;
        else if (log.status === 'LATE') d.exercises.late++;
        else d.exercises.onTime++;
      }
      if (s.sleep && !isToday) {
        d.sleep.scheduled = 1;
        d.sleep.logged = sleepLogs.some((l) => l.date === date) ? 1 : 0;
      } else if (s.sleep && isToday && sleepLogs.some((l) => l.date === date)) {
        d.sleep.scheduled = 1;
        d.sleep.logged = 1;
      }
      const total = d.meals.scheduled + d.exercises.scheduled + d.sleep.scheduled;
      if (total) {
        const pts = d.meals.onTime + d.meals.late * 0.5 + d.exercises.onTime + d.exercises.late * 0.75 + d.sleep.logged;
        d.score = Math.round((pts / total) * 100);
      }
    }
    days.push(d);
  }

  const sum = (f: (d: DayAdherence) => number) => days.reduce((a, d) => a + f(d), 0);
  const scored = days.filter((d) => d.score !== null);
  const mealSched = sum((d) => d.meals.scheduled);
  const exSched = sum((d) => d.exercises.scheduled);
  const sleepSched = sum((d) => d.sleep.scheduled);
  const daysWithCalories = days.filter((d) => d.calories > 0);
  const daysWithWater = days.filter((d) => d.waterMl > 0);

  // streak: consecutive days (ending yesterday or today) with score >= 70
  let streak = 0;
  for (let i = days.length - 1; i >= 0; i--) {
    const d = days[i];
    if (d.score === null) {
      if (d.date === today) continue;
      break;
    }
    if (d.score >= 70) streak++;
    else if (d.date !== today) break;
  }

  return {
    from,
    to,
    score: scored.length ? Math.round(scored.reduce((a, d) => a + (d.score ?? 0), 0) / scored.length) : null,
    mealsOnTimePct: pct(sum((d) => d.meals.onTime), mealSched),
    mealsLatePct: pct(sum((d) => d.meals.late), mealSched),
    exerciseCompletionPct: pct(sum((d) => d.exercises.onTime + d.exercises.late), exSched),
    sleepLoggedPct: pct(sum((d) => d.sleep.logged), sleepSched),
    avgCalories: daysWithCalories.length ? Math.round(sum((d) => d.calories) / daysWithCalories.length) : null,
    avgWaterMl: daysWithWater.length ? Math.round(sum((d) => d.waterMl) / daysWithWater.length) : null,
    streak,
    days,
  };
}

export function lastNDays(n: number) {
  const to = todayStr();
  const from = parseDate(to).minus({ days: n - 1 }).toISODate()!;
  return { from, to };
}
