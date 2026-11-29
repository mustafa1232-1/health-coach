import type { FoodItem } from '@prisma/client';

export interface Macro {
  calories: number;
  protein: number;
  carbs: number;
  fat: number;
}

const r1 = (n: number) => Math.round(n * 10) / 10;

/** Macros for `quantity` units of a food (food values are per `unitAmount` units). */
export function macrosFor(food: Pick<FoodItem, 'calories' | 'protein' | 'carbs' | 'fat' | 'unitAmount'>, quantity: number): Macro {
  const f = quantity / (food.unitAmount || 1);
  return { calories: r1(food.calories * f), protein: r1(food.protein * f), carbs: r1(food.carbs * f), fat: r1(food.fat * f) };
}

export function sumMacros(list: Macro[]): Macro {
  return list.reduce(
    (a, m) => ({ calories: r1(a.calories + m.calories), protein: r1(a.protein + m.protein), carbs: r1(a.carbs + m.carbs), fat: r1(a.fat + m.fat) }),
    { calories: 0, protein: 0, carbs: 0, fat: 0 },
  );
}

/** Mifflin-St Jeor BMR + activity → suggested daily calories */
export function suggestCalories(p: { gender?: string | null; weightKg?: number | null; heightCm?: number | null; age?: number | null; activityLevel?: string | null; goal?: string | null }) {
  if (!p.weightKg || !p.heightCm || !p.age) return null;
  const bmr = 10 * p.weightKg + 6.25 * p.heightCm - 5 * p.age + (p.gender === 'FEMALE' ? -161 : 5);
  const factor: Record<string, number> = { sedentary: 1.2, light: 1.375, moderate: 1.55, active: 1.725, very_active: 1.9 };
  let tdee = bmr * (factor[p.activityLevel ?? 'light'] ?? 1.375);
  if (p.goal === 'lose_weight') tdee -= 500;
  if (p.goal === 'gain_muscle') tdee += 300;
  return { bmr: Math.round(bmr), tdee: Math.round(tdee) };
}

export function bmi(weightKg?: number | null, heightCm?: number | null) {
  if (!weightKg || !heightCm) return null;
  return Math.round((weightKg / (heightCm / 100) ** 2) * 10) / 10;
}

export function ageFrom(birth?: Date | null) {
  if (!birth) return null;
  const d = new Date();
  let a = d.getFullYear() - birth.getFullYear();
  if (d < new Date(d.getFullYear(), birth.getMonth(), birth.getDate())) a--;
  return a;
}
