import { prisma } from '../db';
import { fileUrl } from '../lib/storage';
import { getActiveCourse, presentCourse, scheduledFor } from './courses';

/** Full picture of a user's day: scheduled program items + what they logged. */
export async function buildDay(userId: string, date: string) {
  const course = await getActiveCourse(userId, date);
  const [mealLogs, exLogs, sleepLog, water, mood] = await Promise.all([
    prisma.mealLog.findMany({ where: { userId, date }, include: { items: true }, orderBy: { loggedAt: 'asc' } }),
    prisma.exerciseLog.findMany({ where: { userId, date } }),
    prisma.sleepLog.findUnique({ where: { userId_date: { userId, date } } }),
    prisma.waterLog.findMany({ where: { userId, date }, orderBy: { loggedAt: 'asc' } }),
    prisma.moodLog.findUnique({ where: { userId_date: { userId, date } } }),
  ]);
  const totals = mealLogs.reduce(
    (a, l) => ({ calories: a.calories + l.totalCalories, protein: a.protein + l.totalProtein, carbs: a.carbs + l.totalCarbs, fat: a.fat + l.totalFat }),
    { calories: 0, protein: 0, carbs: 0, fat: 0 },
  );
  const waterMl = water.reduce((a, w) => a + w.amountMl, 0);

  if (!course) {
    return { date, course: null, meals: [], exercises: [], sleep: null, sleepLog, extraMeals: mealLogs, water: { totalMl: waterMl, targetMl: 2500, logs: water }, mood, totals };
  }
  const pc = presentCourse(course);
  const s = scheduledFor(course, date);
  const mealIds = new Set(s.meals.map((m) => m.id));
  const exIds = new Set(s.exercises.map((e) => e.id));
  return {
    date,
    course: { id: course.id, title: course.title, description: course.description, dailyCalorieTarget: course.dailyCalorieTarget, waterTargetMl: course.waterTargetMl, proteinTargetG: course.proteinTargetG },
    meals: pc.meals.filter((m) => mealIds.has(m.id)).map((m) => ({ ...m, log: mealLogs.find((l) => l.courseMealId === m.id) ?? null })),
    exercises: pc.exercises.filter((e) => exIds.has(e.id)).map((e) => ({ ...e, log: exLogs.find((l) => l.courseExerciseId === e.id) ?? null })),
    sleep: course.sleep,
    sleepLog,
    extraMeals: mealLogs.filter((l) => !l.courseMealId || !mealIds.has(l.courseMealId)),
    water: { totalMl: waterMl, targetMl: course.waterTargetMl ?? 2500, logs: water },
    mood,
    totals: { calories: Math.round(totals.calories), protein: Math.round(totals.protein), carbs: Math.round(totals.carbs), fat: Math.round(totals.fat) },
  };
}

export async function progressSeries(userId: string, from: string, to: string) {
  const [measurements, mealLogs, moods, sleeps, photos] = await Promise.all([
    prisma.bodyMeasurement.findMany({ where: { userId, date: { gte: from, lte: to } }, orderBy: { date: 'asc' } }),
    prisma.mealLog.groupBy({ by: ['date'], where: { userId, date: { gte: from, lte: to } }, _sum: { totalCalories: true, totalProtein: true } }),
    prisma.moodLog.findMany({ where: { userId, date: { gte: from, lte: to } }, orderBy: { date: 'asc' } }),
    prisma.sleepLog.findMany({ where: { userId, date: { gte: from, lte: to } }, orderBy: { date: 'asc' } }),
    prisma.progressPhoto.findMany({ where: { userId }, orderBy: { date: 'asc' } }),
  ]);
  return {
    measurements,
    calories: mealLogs.map((m) => ({ date: m.date, calories: Math.round(m._sum.totalCalories ?? 0), protein: Math.round(m._sum.totalProtein ?? 0) })).sort((a, b) => a.date.localeCompare(b.date)),
    moods,
    sleeps,
    photos: photos.map((p) => ({ ...p, url: fileUrl(p.fileKey) })),
  };
}
