import { prisma } from '../db';
import { sendPush } from './push';
import { tr } from './i18n';
import { emitToUser } from '../realtime';

export interface NotifyOptions {
  type: string;
  titleKey?: string;
  bodyKey?: string;
  title?: string;
  body?: string;
  vars?: Record<string, string | number>;
  data?: Record<string, string>;
  /** store in in-app inbox (default true) */
  store?: boolean;
}

/** Create in-app notification + realtime event + push, localised per user. */
export async function notifyUsers(userIds: string[], o: NotifyOptions) {
  if (!userIds.length) return 0;
  const users = await prisma.user.findMany({ where: { id: { in: userIds } }, select: { id: true, locale: true } });
  // group by locale so we can send pushes in batches
  const byLocale = new Map<string, string[]>();
  for (const u of users) {
    const l = u.locale === 'en' ? 'en' : 'ar';
    byLocale.set(l, [...(byLocale.get(l) ?? []), u.id]);
  }
  for (const [locale, ids] of byLocale) {
    const title = o.title ?? tr(o.titleKey ?? '', locale, o.vars);
    const body = o.body ?? tr(o.bodyKey ?? '', locale, o.vars);
    if (o.store !== false) {
      await prisma.notification.createMany({
        data: ids.map((userId) => ({ userId, type: o.type, title, body, data: o.data ?? {} })),
      });
    }
    for (const id of ids) emitToUser(id, 'notification', { type: o.type, title, body, data: o.data ?? {} });
    await sendPush(ids, title, body, { type: o.type, ...(o.data ?? {}) });
  }
  return users.length;
}

export const notifyUser = (userId: string, o: NotifyOptions) => notifyUsers([userId], o);

export async function notifyAdmins(o: NotifyOptions) {
  const admins = await prisma.user.findMany({ where: { role: 'ADMIN' }, select: { id: true } });
  return notifyUsers(admins.map((a) => a.id), o);
}
