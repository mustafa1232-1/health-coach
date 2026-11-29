import fs from 'fs';
import path from 'path';
import crypto from 'crypto';
import multer from 'multer';
import { config } from '../config';

fs.mkdirSync(config.uploadDir, { recursive: true });

export function fileTypeFromMime(mime: string): 'image' | 'video' | 'audio' | 'file' {
  if (mime.startsWith('image/')) return 'image';
  if (mime.startsWith('video/')) return 'video';
  if (mime.startsWith('audio/')) return 'audio';
  return 'file';
}

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => cb(null, config.uploadDir),
  filename: (_req, file, cb) => {
    const ext = path.extname(file.originalname || '').toLowerCase().replace(/[^.a-z0-9]/g, '').slice(0, 8);
    cb(null, `${Date.now().toString(36)}-${crypto.randomBytes(12).toString('hex')}${ext}`);
  },
});

const BLOCKED = /\.(exe|bat|cmd|sh|js|msi|apk|html?|php)$/i;

export const upload = multer({
  storage,
  limits: { fileSize: config.maxUploadMb * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (BLOCKED.test(file.originalname || '')) return cb(new Error('blocked_file_type'));
    cb(null, true);
  },
});

export function filePath(key: string) {
  const safe = path.basename(key);
  return path.join(config.uploadDir, safe);
}

export function deleteFile(key?: string | null) {
  if (!key || /^https?:/.test(key)) return;
  fs.promises.unlink(filePath(key)).catch(() => {});
}

/** Files are served via /api/files/:key (auth required). External URLs are passed through. */
export function fileUrl(key?: string | null): string | null {
  if (!key) return null;
  if (/^https?:\/\//.test(key)) return key;
  return `${config.publicBaseUrl}/api/files/${key}`;
}
