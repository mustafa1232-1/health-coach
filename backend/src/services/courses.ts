import type { Prisma } from '@prisma/client';
import { prisma } from '../db';
import { fileUrl } from '../lib/storage';
import { parseDate, weekday } from '../lib/time';
import { macrosFor, sumMacros } from './nutrition';

export const courseInclude = {
  meals: {
    orderBy: [{ time: 'asc' }, { order: 'asc' }],
    include: { options: { orderBy: { order: 'asc' }, include: { items: { include: { food: true } } } } },
  },
  exercises: { orderBy: [{ order: 'asc' }], include: { exercise: true } },
  sleep: true,
} satisfies Prisma.CourseInclude;

export type FullCourse = Prisma.CourseGetPayload<{ include: typeof courseInclude }>;

/** Adds computed calories + resolved file urls */
export function presentCourse(c: FullCourse) {
  return {
    ...c,
    meals: c.meals.map((m) => ({
      ...m,
      options: m.options.map((o) => {
        const items = o.items.map((it) => ({ ...it, food: { ...it.food, imageUrl: fileUrl(it.food.imageUrl) }, macros: macrosFor(it.food, it.quantity) }));
        return { ...o, items, macros: sumMacros(items.map((i) => i.macros)) };
      }),
    })),
    exercises: c.exercises.map((e) => ({
      ...e,
      exercise: { ...e.exercise, videoUrl: fileUrl(e.exercise.videoUrl), thumbnailUrl: fileUrl(e.exercise.thumbnailUrl) },
    })),
  };
}

export async function getActiveCourse(userId: string, date?: string) {
  const courses = await prisma.course.findMany({
    where: { userId, isTemplate: false, isActive: true },
    include: courseInclude,
    orderBy: { createdAt: 'desc' },
  });
  if (!date) return courses[0] ?? null;
  const d = parseDate(date);
  return (
    courses.find((c) => (!c.startDate || parseDate(c.startDate.toISOString().slice(0, 10)) <= d) && (!c.endDate || parseDate(c.endDate.toISOString().slice(0, 10)) >= d)) ?? null
  );
}

export function scheduledFor(course: FullCourse, date: string) {
  const wd = weekday(date);
  return {
    meals: course.meals.filter((m) => m.daysOfWeek.includes(wd)),
    exercises: course.exercises.filter((e) => e.daysOfWeek.includes(wd)),
    sleep: course.sleep,
  };
}

// ---------- input schema for create / update (full replace of children) ----------

export interface CourseInput {
  title: string;
  description?: string | null;
  startDate?: string | null;
  endDate?: string | null;
  isActive?: boolean;
  dailyCalorieTarget?: number | null;
  waterTargetMl?: number | null;
  proteinTargetG?: number | null;
  meals?: {
    name: string;
    time: string;
    reminderMinutesBefore?: number;
    daysOfWeek?: number[];
    notes?: string | null;
    options: { label?: string | null; isPrimary?: boolean; items: { foodId: string; quantity: number; note?: string | null }[] }[];
  }[];
  exercises?: {
    exerciseId: string;
    time?: string | null;
    reminderMinutesBefore?: number;
    daysOfWeek?: number[];
    sets?: number | null;
    reps?: number | null;
    durationSec?: number | null;
    restSec?: number | null;
    notes?: string | null;
  }[];
  sleep?: { bedTime: string; wakeTime: string; reminderMinutesBefore?: number; notes?: string | null } | null;
}

function childrenCreate(input: CourseInput) {
  return {
    meals: {
      create: (input.meals ?? []).map((m, i) => ({
        name: m.name,
        time: m.time,
        reminderMinutesBefore: m.reminderMinutesBefore ?? 30,
        daysOfWeek: m.daysOfWeek ?? [1, 2, 3, 4, 5, 6, 7],
        notes: m.notes ?? null,
        order: i,
        options: {
          create: m.options.map((o, j) => ({
            label: o.label ?? null,
            isPrimary: o.isPrimary ?? j === 0,
            order: j,
            items: { create: o.items.map((it) => ({ foodId: it.foodId, quantity: it.quantity, note: it.note ?? null })) },
          })),
        },
      })),
    },
    exercises: {
      create: (input.exercises ?? []).map((e, i) => ({
        exerciseId: e.exerciseId,
        time: e.time ?? null,
        reminderMinutesBefore: e.reminderMinutesBefore ?? 15,
        daysOfWeek: e.daysOfWeek ?? [1, 2, 3, 4, 5, 6, 7],
        sets: e.sets ?? null,
        reps: e.reps ?? null,
        durationSec: e.durationSec ?? null,
        restSec: e.restSec ?? 60,
        notes: e.notes ?? null,
        order: i,
      })),
    },
    ...(input.sleep ? { sleep: { create: { ...input.sleep, reminderMinutesBefore: input.sleep.reminderMinutesBefore ?? 30 } } } : {}),
  };
}

const toDate = (s?: string | null) => (s ? new Date(`${s}T00:00:00Z`) : null);

function baseFields(input: CourseInput) {
  return {
    title: input.title,
    description: input.description ?? null,
    startDate: toDate(input.startDate),
    endDate: toDate(input.endDate),
    isActive: input.isActive ?? true,
    dailyCalorieTarget: input.dailyCalorieTarget ?? null,
    waterTargetMl: input.waterTargetMl ?? 2500,
    proteinTargetG: input.proteinTargetG ?? null,
  };
}

export async function createCourse(input: CourseInput, opts: { userId?: string | null; isTemplate?: boolean }) {
  return prisma.$transaction(async (tx) => {
    if (opts.userId && (input.isActive ?? true)) {
      // a user has one active program at a time
      await tx.course.updateMany({ where: { userId: opts.userId, isTemplate: false, isActive: true }, data: { isActive: false } });
    }
    return tx.course.create({
      data: { ...baseFields(input), userId: opts.userId ?? null, isTemplate: !!opts.isTemplate, ...childrenCreate(input) },
      include: courseInclude,
    });
  });
}

/** Replaces the whole course content. Logs keep working because they SetNull on delete. */
export async function updateCourse(id: string, input: CourseInput) {
  return prisma.$transaction(async (tx) => {
    const existing = await tx.course.findUniqueOrThrow({ where: { id } });
    if (existing.userId && (input.isActive ?? true)) {
      await tx.course.updateMany({ where: { userId: existing.userId, isTemplate: false, isActive: true, id: { not: id } }, data: { isActive: false } });
    }
    await tx.courseMeal.deleteMany({ where: { courseId: id } });
    await tx.courseExercise.deleteMany({ where: { courseId: id } });
    await tx.sleepPlan.deleteMany({ where: { courseId: id } });
    return tx.course.update({ where: { id }, data: { ...baseFields(input), ...childrenCreate(input) }, include: courseInclude });
  });
}

export function courseToInput(c: FullCourse): CourseInput {
  return {
    title: c.title,
    description: c.description,
    isActive: true,
    dailyCalorieTarget: c.dailyCalorieTarget,
    waterTargetMl: c.waterTargetMl,
    proteinTargetG: c.proteinTargetG,
    meals: c.meals.map((m) => ({
      name: m.name,
      time: m.time,
      reminderMinutesBefore: m.reminderMinutesBefore,
      daysOfWeek: m.daysOfWeek,
      notes: m.notes,
      options: m.options.map((o) => ({ label: o.label, isPrimary: o.isPrimary, items: o.items.map((i) => ({ foodId: i.foodId, quantity: i.quantity, note: i.note })) })),
    })),
    exercises: c.exercises.map((e) => ({
      exerciseId: e.exerciseId,
      time: e.time,
      reminderMinutesBefore: e.reminderMinutesBefore,
      daysOfWeek: e.daysOfWeek,
      sets: e.sets,
      reps: e.reps,
      durationSec: e.durationSec,
      restSec: e.restSec,
      notes: e.notes,
    })),
    sleep: c.sleep ? { bedTime: c.sleep.bedTime, wakeTime: c.sleep.wakeTime, reminderMinutesBefore: c.sleep.reminderMinutesBefore, notes: c.sleep.notes } : null,
  };
}
