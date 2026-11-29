import { initializeApp, cert, App } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { config } from '../config';
import { prisma } from '../db';

let app: App | null = null;
let initTried = false;

export function initPush() {
  if (initTried) return app;
  initTried = true;
  const raw = config.firebaseServiceAccount.trim();
  if (!raw) {
    console.log('[push] FIREBASE_SERVICE_ACCOUNT not set: push notifications are disabled (in-app only)');
    return null;
  }
  try {
    const json = JSON.parse(raw.startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8'));
    app = initializeApp({ credential: cert(json) });
    console.log('[push] Firebase initialised');
  } catch (e) {
    console.error('[push] invalid FIREBASE_SERVICE_ACCOUNT', e);
  }
  return app;
}

export async function sendPush(userIds: string[], title: string, body: string, data: Record<string, string> = {}) {
  const a = initPush();
  if (!a || userIds.length === 0) return;
  const devices = await prisma.device.findMany({ where: { userId: { in: userIds } } });
  if (!devices.length) return;
  const tokens = devices.map((d) => d.fcmToken);
  for (let i = 0; i < tokens.length; i += 500) {
    const chunk = tokens.slice(i, i + 500);
    try {
      const res = await getMessaging(a).sendEachForMulticast({
        tokens: chunk,
        notification: { title, body },
        data,
        android: { priority: 'high', notification: { channelId: 'coach_default', sound: 'default' } },
        apns: { payload: { aps: { sound: 'default' } } },
      });
      const dead: string[] = [];
      res.responses.forEach((r, idx) => {
        const code = r.error?.code ?? '';
        if (code.includes('registration-token-not-registered') || code.includes('invalid-argument')) dead.push(chunk[idx]);
      });
      if (dead.length) await prisma.device.deleteMany({ where: { fcmToken: { in: dead } } });
    } catch (e) {
      console.error('[push] send failed', e);
    }
  }
}
