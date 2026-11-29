import 'dotenv/config';

function bool(v: string | undefined, def = false) {
  if (v === undefined || v === '') return def;
  return ['1', 'true', 'yes', 'on'].includes(v.toLowerCase());
}

export const config = {
  port: Number(process.env.PORT ?? 3000),
  env: process.env.NODE_ENV ?? 'development',
  jwtSecret: process.env.JWT_SECRET ?? 'dev-secret-change-me',
  jwtExpiresIn: process.env.JWT_EXPIRES_IN ?? '60d',
  timezone: process.env.APP_TZ ?? 'Asia/Baghdad',
  currency: process.env.CURRENCY ?? 'IQD',
  uploadDir: process.env.UPLOAD_DIR ?? './uploads',
  maxUploadMb: Number(process.env.MAX_UPLOAD_MB ?? 100),
  publicBaseUrl: process.env.PUBLIC_BASE_URL ?? '',
  admin: {
    phone: process.env.ADMIN_PHONE ?? '',
    password: process.env.ADMIN_PASSWORD ?? '',
    name: process.env.ADMIN_NAME ?? 'Coach',
  },
  otp: {
    apiKey: process.env.OTP_API_KEY ?? '',
    baseUrl: process.env.OTP_BASE_URL ?? 'https://otp.baghdadscript.com/api',
    channel: (process.env.OTP_CHANNEL ?? 'whatsapp') as 'whatsapp' | 'sms',
    // when no api key is set we use a dev stub: the code is DEV_OTP_CODE (default 123456)
    devCode: process.env.DEV_OTP_CODE ?? '123456',
    // the stub lets anyone log in with the dev code: off by default in production
    allowStub: bool(process.env.OTP_ALLOW_DEV_STUB, (process.env.NODE_ENV ?? 'development') !== 'production'),
  },
  firebaseServiceAccount: process.env.FIREBASE_SERVICE_ACCOUNT ?? '', // JSON or base64 JSON
  lateGraceMinutes: Number(process.env.LATE_GRACE_MINUTES ?? 60),
  enableJobs: bool(process.env.ENABLE_JOBS, true),
};

export const isOtpStub = () => !config.otp.apiKey;
