import bcrypt from 'bcryptjs';
import { prisma } from './db';
import { config } from './config';
import { normalizePhone } from './lib/phone';

/** Creates / updates the super admin from ADMIN_PHONE + ADMIN_PASSWORD on boot. */
export async function ensureAdmin() {
  if (!config.admin.phone) {
    console.warn('[admin] ADMIN_PHONE not set — no super admin will be created');
    return;
  }
  const phone = normalizePhone(config.admin.phone);
  const existing = await prisma.user.findUnique({ where: { phone } });
  const passwordHash = config.admin.password ? await bcrypt.hash(config.admin.password, 10) : undefined;
  if (!existing) {
    await prisma.user.create({ data: { phone, name: config.admin.name, role: 'ADMIN', status: 'ACTIVE', passwordHash } });
    console.log(`[admin] super admin created for ${phone}`);
  } else if (existing.role !== 'ADMIN' || (passwordHash && !existing.passwordHash)) {
    await prisma.user.update({ where: { id: existing.id }, data: { role: 'ADMIN', status: 'ACTIVE', ...(existing.passwordHash ? {} : { passwordHash }) } });
  }
}
