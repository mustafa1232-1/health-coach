import jwt from 'jsonwebtoken';
import type { NextFunction, Request, Response } from 'express';
import { Role, User } from '@prisma/client';
import { config } from '../config';
import { prisma } from '../db';
import { forbidden, unauthorized } from './errors';

export interface TokenPayload {
  sub: string;
  role: Role;
}

declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express {
    interface Request {
      user?: User;
    }
  }
}

export function signToken(user: Pick<User, 'id' | 'role'>) {
  return jwt.sign({ sub: user.id, role: user.role } satisfies TokenPayload, config.jwtSecret, {
    expiresIn: config.jwtExpiresIn as jwt.SignOptions['expiresIn'],
  });
}

export function verifyToken(token: string): TokenPayload {
  return jwt.verify(token, config.jwtSecret) as TokenPayload;
}

export function extractToken(req: Request): string | undefined {
  const h = req.headers.authorization;
  if (h?.startsWith('Bearer ')) return h.slice(7);
  if (typeof req.query.token === 'string') return req.query.token;
  return undefined;
}

const lastTouch = new Map<string, number>();

export async function authenticate(req: Request, _res: Response, next: NextFunction) {
  try {
    const token = extractToken(req);
    if (!token) throw unauthorized();
    let payload: TokenPayload;
    try {
      payload = verifyToken(token);
    } catch {
      throw unauthorized('invalid_token');
    }
    const user = await prisma.user.findUnique({ where: { id: payload.sub } });
    if (!user) throw unauthorized('user_not_found');
    req.user = user;
    // touch lastActiveAt at most every 5 minutes
    const t = Date.now();
    if ((lastTouch.get(user.id) ?? 0) < t - 5 * 60_000) {
      lastTouch.set(user.id, t);
      prisma.user.update({ where: { id: user.id }, data: { lastActiveAt: new Date() } }).catch(() => {});
    }
    next();
  } catch (e) {
    next(e);
  }
}

export function requireAdmin(req: Request, _res: Response, next: NextFunction) {
  if (req.user?.role !== 'ADMIN') return next(forbidden());
  next();
}

/** Users must be ACTIVE to use the program features */
export function requireActive(req: Request, _res: Response, next: NextFunction) {
  if (req.user?.role === 'ADMIN') return next();
  if (req.user?.status !== 'ACTIVE') return next(forbidden('account_not_active'));
  next();
}

export function publicUser(u: User) {
  // eslint-disable-next-line @typescript-eslint/no-unused-vars
  const { passwordHash, ...rest } = u;
  return rest;
}
