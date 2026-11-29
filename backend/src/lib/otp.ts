import crypto from 'crypto';
import { config, isOtpStub } from '../config';
import { prisma } from '../db';
import { badRequest, HttpError } from './errors';

const hash = (s: string) => crypto.createHash('sha256').update(s).digest('hex');

async function call(pathname: string, body: unknown) {
  const res = await fetch(`${config.otp.baseUrl}/${pathname}`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${config.otp.apiKey}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  let json: Record<string, unknown> = {};
  try {
    json = (await res.json()) as Record<string, unknown>;
  } catch {
    /* ignore */
  }
  return { status: res.status, json };
}

const providerErrors: Record<number, string> = {
  401: 'otp_provider_auth',
  402: 'otp_provider_balance',
  404: 'otp_request_not_found',
  410: 'otp_expired',
  422: 'invalid_phone',
  429: 'otp_rate_limited',
  503: 'otp_provider_unavailable',
};

/** Sends an OTP and returns our OtpRequest id. */
export async function sendOtp(phone: string, purpose: 'login' | 'signup'): Promise<{ requestId: string; expiresIn: number; dev: boolean }> {
  // basic local rate limit: 1 per 60s per phone
  const recent = await prisma.otpRequest.findFirst({
    where: { phone, createdAt: { gt: new Date(Date.now() - 60_000) } },
  });
  if (recent) throw new HttpError(429, 'otp_rate_limited');

  if (isOtpStub()) {
    if (!config.otp.allowStub) throw new HttpError(503, 'otp_not_configured');
    const r = await prisma.otpRequest.create({
      data: { phone, purpose, codeHash: hash(config.otp.devCode), expiresAt: new Date(Date.now() + 300_000) },
    });
    console.log(`[otp:stub] code for ${phone} is ${config.otp.devCode}`);
    return { requestId: r.id, expiresIn: 300, dev: true };
  }

  const { status, json } = await call('send.php', { phone, channel: config.otp.channel });
  if (status !== 200 || !json.success) {
    console.warn('[otp] send failed', status, json);
    throw new HttpError(status === 429 ? 429 : 502, providerErrors[status] ?? 'otp_send_failed');
  }
  const expiresIn = Number(json.expires_in ?? 300);
  const r = await prisma.otpRequest.create({
    data: { phone, purpose, providerId: String(json.request_id), expiresAt: new Date(Date.now() + expiresIn * 1000) },
  });
  return { requestId: r.id, expiresIn, dev: false };
}

/** Verifies the code. Returns the verified phone. */
export async function verifyOtp(requestId: string, code: string): Promise<string> {
  const r = await prisma.otpRequest.findUnique({ where: { id: requestId } });
  if (!r) throw badRequest('otp_request_not_found');
  if (r.verifiedAt) throw badRequest('otp_already_used');
  if (r.expiresAt < new Date()) throw badRequest('otp_expired');
  if (r.attempts >= 5) throw new HttpError(429, 'otp_too_many_attempts');
  await prisma.otpRequest.update({ where: { id: r.id }, data: { attempts: { increment: 1 } } });

  let ok = false;
  if (r.codeHash) {
    ok = hash(code.trim()) === r.codeHash;
  } else if (r.providerId) {
    const { status, json } = await call('verify.php', { request_id: r.providerId, code: code.trim() });
    if (status !== 200) throw new HttpError(status === 429 ? 429 : 400, providerErrors[status] ?? 'otp_verify_failed');
    ok = json.verified === true;
  }
  if (!ok) throw badRequest('otp_invalid_code');
  await prisma.otpRequest.update({ where: { id: r.id }, data: { verifiedAt: new Date() } });
  return r.phone;
}
