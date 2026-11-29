import { z } from 'zod';

export const hhmm = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'HH:mm');
export const ymd = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'YYYY-MM-DD');
export const days = z.array(z.number().int().min(1).max(7)).min(1);
export const optStr = z.string().trim().max(5000).nullish();
export const page = (q: Record<string, unknown>) => {
  const p = Math.max(1, Number(q.page ?? 1) || 1);
  const size = Math.min(100, Math.max(1, Number(q.pageSize ?? 30) || 30));
  return { skip: (p - 1) * size, take: size, page: p, pageSize: size };
};
