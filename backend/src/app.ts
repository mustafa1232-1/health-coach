import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import morgan from 'morgan';
import compression from 'compression';
import { errorHandler } from './lib/errors';
import { authenticate, requireAdmin } from './lib/auth';
import authRoutes from './routes/auth';
import meRoutes from './routes/me';
import fileRoutes from './routes/files';
import { userChat, adminChat } from './routes/chat';
import adminUsers from './routes/admin/users';
import adminCourses from './routes/admin/courses';
import adminLibrary from './routes/admin/library';
import adminMisc from './routes/admin/misc';
import { prisma } from './db';
import { fileUrl } from './lib/storage';
import { ah, notFound } from './lib/errors';
import { runWeeklyReports } from './jobs/scheduler';

export function createApp() {
  const app = express();
  app.set('trust proxy', 1);
  app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
  app.use(cors());
  app.use(compression());
  app.use(express.json({ limit: '2mb' }));
  if (process.env.NODE_ENV !== 'test') app.use(morgan('tiny'));

  app.get('/', (_req, res) => res.json({ name: 'health-coach-api', ok: true }));
  app.get('/health', async (_req, res) => {
    await prisma.$queryRaw`SELECT 1`;
    res.json({ ok: true, time: new Date().toISOString() });
  });

  app.use('/api/auth', authRoutes);
  app.use('/api/me', meRoutes);
  app.use('/api/files', fileRoutes);
  app.use('/api/chat', userChat);

  // exercise details are readable by any signed-in user (video demo screen)
  app.get(
    '/api/exercises/:id',
    authenticate,
    ah(async (req, res) => {
      const e = await prisma.exercise.findUnique({ where: { id: req.params.id } });
      if (!e) throw notFound();
      res.json({ ...e, videoUrl: fileUrl(e.videoUrl), thumbnailUrl: fileUrl(e.thumbnailUrl) });
    }),
  );

  const admin = express.Router();
  admin.use(authenticate, requireAdmin);
  admin.use('/users', adminUsers);
  admin.use('/courses', adminCourses);
  admin.use('/chats', adminChat);
  admin.use('/', adminLibrary);
  admin.use('/', adminMisc);
  admin.post('/weekly-reports/run', ah(async (_req, res) => res.json({ count: await runWeeklyReports(true) })));
  app.use('/api/admin', admin);

  app.use((_req, res) => res.status(404).json({ error: 'not_found' }));
  app.use(errorHandler);
  return app;
}
