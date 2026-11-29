import { DateTime } from 'luxon';
import { config } from '../config';

export const tz = () => config.timezone;
export const now = () => DateTime.now().setZone(tz());
export const todayStr = () => now().toISODate()!;
export const toDateStr = (d: DateTime) => d.setZone(tz()).toISODate()!;
export const parseDate = (s: string) => DateTime.fromISO(s, { zone: tz() });

/** minutes since midnight for "HH:mm" */
export function hm(s: string): number {
  const [h, m] = s.split(':').map(Number);
  return h * 60 + (m || 0);
}

export function fmtHm(mins: number): string {
  const m = ((mins % 1440) + 1440) % 1440;
  return `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
}

/** ISO weekday 1..7 of a YYYY-MM-DD */
export const weekday = (date: string) => parseDate(date).weekday;

/** list of date strings from..to inclusive */
export function dateRange(from: string, to: string): string[] {
  const out: string[] = [];
  let d = parseDate(from);
  const end = parseDate(to);
  while (d <= end) {
    out.push(d.toISODate()!);
    d = d.plus({ days: 1 });
  }
  return out;
}

export const daysAgo = (n: number) => now().minus({ days: n }).toISODate()!;

/** Is the log time (Date) on time compared to scheduled HH:mm for date? */
export function isOnTime(date: string, scheduled: string, loggedAt: Date, graceMinutes: number): boolean {
  const sched = parseDate(date).startOf('day').plus({ minutes: hm(scheduled) });
  const logged = DateTime.fromJSDate(loggedAt).setZone(tz());
  return logged <= sched.plus({ minutes: graceMinutes });
}
