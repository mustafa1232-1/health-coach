import { Router } from 'express';
import fs from 'fs';
import { authenticate } from '../lib/auth';
import { filePath } from '../lib/storage';

const r = Router();
r.get('/:key', authenticate, (req, res) => {
  const p = filePath(req.params.key);
  if (!fs.existsSync(p)) return res.status(404).json({ error: 'not_found' });
  res.setHeader('Cache-Control', 'private, max-age=31536000, immutable');
  res.sendFile(p, { root: '/' === p[0] ? undefined : process.cwd() });
});
export default r;
