import type { Server as HttpServer } from 'http';
import { Server } from 'socket.io';
import { verifyToken } from './lib/auth';
import { prisma } from './db';

let io: Server | null = null;
const online = new Map<string, number>();

export function initRealtime(server: HttpServer) {
  io = new Server(server, { cors: { origin: '*' }, maxHttpBufferSize: 1e6 });

  io.use(async (socket, next) => {
    try {
      const token = (socket.handshake.auth?.token as string) ?? (socket.handshake.query?.token as string);
      const p = verifyToken(token);
      const user = await prisma.user.findUnique({ where: { id: p.sub }, select: { id: true, role: true, name: true } });
      if (!user) return next(new Error('unauthorized'));
      socket.data.user = user;
      next();
    } catch {
      next(new Error('unauthorized'));
    }
  });

  io.on('connection', (socket) => {
    const user = socket.data.user as { id: string; role: string; name: string };
    socket.join(`user:${user.id}`);
    if (user.role === 'ADMIN') socket.join('admins');
    online.set(user.id, (online.get(user.id) ?? 0) + 1);
    io!.to('admins').emit('presence', { userId: user.id, online: true });

    // typing indicator: client sends { userId } (conversation owner)
    socket.on('typing', (p: { userId?: string }) => {
      const convo = user.role === 'ADMIN' ? p?.userId : user.id;
      if (!convo) return;
      if (user.role === 'ADMIN') io!.to(`user:${convo}`).emit('typing', { userId: convo, from: 'admin' });
      else io!.to('admins').emit('typing', { userId: convo, from: 'user' });
    });

    socket.on('disconnect', () => {
      const n = (online.get(user.id) ?? 1) - 1;
      if (n <= 0) {
        online.delete(user.id);
        io!.to('admins').emit('presence', { userId: user.id, online: false });
      } else online.set(user.id, n);
    });
  });
  return io;
}

export const isOnline = (userId: string) => online.has(userId);
export const onlineUserIds = () => [...online.keys()];

export function emitToUser(userId: string, event: string, payload: unknown) {
  io?.to(`user:${userId}`).emit(event, payload);
}

export function emitToAdmins(event: string, payload: unknown) {
  io?.to('admins').emit(event, payload);
}
