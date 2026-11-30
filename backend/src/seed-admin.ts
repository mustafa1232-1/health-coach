import bcrypt from 'bcryptjs';
import crypto from 'crypto';
import { prisma } from './db';
import { config } from './config';
import { normalizePhone } from './lib/phone';

const PW_KEY = 'admin_env_password_fingerprint';

/**
 * Creates / updates the super admin from ADMIN_PHONE + ADMIN_PASSWORD on boot.
 * ADMIN_PASSWORD is applied whenever its value changes in the environment, so the owner
 * can reset the password from Railway. A password changed inside the app is kept until
 * ADMIN_PASSWORD is changed again.
 */
export async function ensureAdmin() {
  if (!config.admin.phone) {
    console.warn('[admin] ADMIN_PHONE not set — no super admin will be created');
    return;
  }
  const phone = normalizePhone(config.admin.phone);
  let admin = await prisma.user.findUnique({ where: { phone } });

  if (!admin) {
    // Single super admin: if ADMIN_PHONE changed, move the current admin to the new number.
    const current = await prisma.user.findFirst({ where: { role: 'ADMIN' }, orderBy: { createdAt: 'asc' } });
    if (current) {
      admin = await prisma.user.update({ where: { id: current.id }, data: { phone } });
      console.log(`[admin] super admin phone changed to ${phone}`);
    } else {
      admin = await prisma.user.create({ data: { phone, name: config.admin.name, role: 'ADMIN', status: 'ACTIVE' } });
      console.log(`[admin] super admin created for ${phone}`);
    }
  } else if (admin.role !== 'ADMIN' || admin.status !== 'ACTIVE') {
    admin = await prisma.user.update({ where: { id: admin.id }, data: { role: 'ADMIN', status: 'ACTIVE' } });
  }

  const pw = config.admin.password;
  if (!pw) return;
  const fingerprint = crypto.createHmac('sha256', 'admin-pw').update(pw).digest('hex');
  const applied = await prisma.setting.findUnique({ where: { key: PW_KEY } });
  if (admin.passwordHash && applied?.value === fingerprint) return;
  await prisma.user.update({ where: { id: admin.id }, data: { passwordHash: await bcrypt.hash(pw, 10) } });
  await prisma.setting.upsert({ where: { key: PW_KEY }, create: { key: PW_KEY, value: fingerprint }, update: { value: fingerprint } });
  console.log('[admin] password set from ADMIN_PASSWORD');
}
