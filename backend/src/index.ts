import http from 'http';
import { config } from './config';
import { createApp } from './app';
import { initRealtime } from './realtime';
import { startScheduler } from './jobs/scheduler';
import { ensureAdmin } from './seed-admin';
import { seedLibraryIfEmpty } from './seed-data';
import { initPush } from './lib/push';

async function main() {
  await ensureAdmin();
  await seedLibraryIfEmpty();
  const app = createApp();
  const server = http.createServer(app);
  initRealtime(server);
  startScheduler();
  initPush();
  server.listen(config.port, () => console.log(`API listening on :${config.port}`));
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
