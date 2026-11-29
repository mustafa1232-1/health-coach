import { Router, Request } from 'express';
import { z } from 'zod';
import { prisma } from '../db';
import { ah, badRequest, notFound } from '../lib/errors';
import { authenticate, requireAdmin } from '../lib/auth';
import { upload, fileTypeFromMime, fileUrl } from '../lib/storage';
import { emitToAdmins, emitToUser, isOnline } from '../realtime';
import { notifyAdmins, notifyUser } from '../lib/notify';
import type { Message } from '@prisma/client';

export const presentMessage = (m: Message) => ({ ...m, fileUrl: fileUrl(m.fileKey) });

async function listMessages(userId: string, req: Request) {
  const before = typeof req.query.before === 'string' ? new Date(req.query.before) : undefined;
  const limit = Math.min(100, Number(req.query.limit ?? 50) || 50);
  const items = await prisma.message.findMany({
    where: { userId, ...(before ? { createdAt: { lt: before } } : {}) },
    orderBy: { createdAt: 'desc' },
    take: limit,
  });
  return items.reverse().map(presentMessage);
}

async function createMessage(userId: string, req: Request) {
  const sender = req.user!;
  const text = typeof req.body?.text === 'string' ? req.body.text.trim().slice(0, 5000) : '';
  const f = req.file;
  if (!text && !f) throw badRequest('empty_message');
  const msg = await prisma.message.create({
    data: {
      userId,
      senderId: sender.id,
      text: text || null,
      fileKey: f?.filename ?? null,
      fileName: f ? Buffer.from(f.originalname, 'latin1').toString('utf8') : null,
      fileType: f ? fileTypeFromMime(f.mimetype) : null,
      fileSize: f?.size ?? null,
    },
  });
  const out = presentMessage(msg);
  emitToUser(userId, 'message', out);
  emitToAdmins('message', out);
  const preview = text || (f ? `📎 ${out.fileName}` : '');
  if (sender.role === 'ADMIN') {
    if (!isOnline(userId)) await notifyUser(userId, { type: 'chat', titleKey: 'chat_title', body: preview, store: false });
  } else {
    await notifyAdmins({ type: 'chat', titleKey: 'admin_chat_title', vars: { name: sender.name }, body: preview, store: false, data: { userId } });
  }
  return out;
}

async function markRead(userId: string, readerIsAdmin: boolean) {
  // mark messages from the other side as read
  const where = readerIsAdmin ? { userId, senderId: userId, readAt: null } : { userId, senderId: { not: userId }, readAt: null };
  const r = await prisma.message.updateMany({ where, data: { readAt: new Date() } });
  if (r.count) {
    const payload = { userId, by: readerIsAdmin ? 'admin' : 'user', at: new Date().toISOString() };
    emitToUser(userId, 'read', payload);
    emitToAdmins('read', payload);
  }
}

// ---------- user side ----------
export const userChat = Router();
userChat.use(authenticate);

userChat.get('/messages', ah(async (req, res) => res.json({ items: await listMessages(req.user!.id, req) })));
userChat.post('/messages', upload.single('file'), ah(async (req, res) => res.status(201).json(await createMessage(req.user!.id, req))));
userChat.post('/read', ah(async (req, res) => {
  await markRead(req.user!.id, false);
  res.json({ ok: true });
}));
userChat.get('/unread', ah(async (req, res) => {
  const n = await prisma.message.count({ where: { userId: req.user!.id, senderId: { not: req.user!.id }, readAt: null } });
  res.json({ unread: n });
}));

// ---------- admin side ----------
export const adminChat = Router();
adminChat.use(authenticate, requireAdmin);

adminChat.get(
  '/',
  ah(async (req, res) => {
    const q = String(req.query.q ?? '').trim();
    // latest message per conversation
    const latest = await prisma.$queryRaw<{ userId: string; id: string }[]>`
      SELECT DISTINCT ON ("userId") "userId", id FROM "Message" ORDER BY "userId", "createdAt" DESC`;
    const msgs = await prisma.message.findMany({ where: { id: { in: latest.map((l) => l.id) } } });
    const unread = await prisma.message.groupBy({ by: ['userId'], where: { readAt: null, sender: { role: 'USER' } }, _count: { _all: true } });
    const users = await prisma.user.findMany({
      where: { role: 'USER', ...(q ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { phone: { contains: q } }] } : { id: { in: latest.map((l) => l.userId) } }) },
      select: { id: true, name: true, phone: true, avatarUrl: true, status: true },
    });
    const items = users
      .map((u) => {
        const m = msgs.find((x) => x.userId === u.id);
        return {
          user: { ...u, avatarUrl: fileUrl(u.avatarUrl) },
          lastMessage: m ? presentMessage(m) : null,
          unread: unread.find((x) => x.userId === u.id)?._count._all ?? 0,
          online: isOnline(u.id),
        };
      })
      .sort((a, b) => (b.lastMessage?.createdAt.getTime() ?? 0) - (a.lastMessage?.createdAt.getTime() ?? 0));
    res.json({ items });
  }),
);

adminChat.get('/unread', ah(async (_req, res) => {
  const n = await prisma.message.count({ where: { readAt: null, sender: { role: 'USER' } } });
  res.json({ unread: n });
}));

const userParam = async (id: string) => {
  const u = await prisma.user.findUnique({ where: { id } });
  if (!u || u.role !== 'USER') throw notFound('user_not_found');
  return u;
};

adminChat.get('/:userId/messages', ah(async (req, res) => {
  await userParam(req.params.userId);
  res.json({ items: await listMessages(req.params.userId, req), online: isOnline(req.params.userId) });
}));
adminChat.post('/:userId/messages', upload.single('file'), ah(async (req, res) => {
  await userParam(req.params.userId);
  res.status(201).json(await createMessage(req.params.userId, req));
}));
adminChat.post('/:userId/read', ah(async (req, res) => {
  await markRead(req.params.userId, true);
  res.json({ ok: true });
}));
adminChat.delete('/messages/:id', ah(async (req, res) => {
  z.string().parse(req.params.id);
  const m = await prisma.message.findUnique({ where: { id: req.params.id } });
  if (m && m.senderId === req.user!.id) {
    await prisma.message.delete({ where: { id: m.id } });
    emitToUser(m.userId, 'message_deleted', { id: m.id });
    emitToAdmins('message_deleted', { id: m.id, userId: m.userId });
  }
  res.json({ ok: true });
}));
