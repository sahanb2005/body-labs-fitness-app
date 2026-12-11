import { createApp } from './app.js';
import { env } from './config/env.js';
import { prisma } from './config/prisma.js';

const app = createApp();

const server = app.listen(env.PORT, env.HOST, () => {
  console.log(
    `[BODY LABS API] Listening on http://${env.HOST}:${env.PORT} (${env.NODE_ENV}, PayHere sandbox=${env.PAYHERE_SANDBOX})`
  );
});

async function shutdown() {
  console.log('[BODY LABS API] Graceful shutdown...');
  server.close(async () => {
    await prisma.$disconnect();
    process.exit(0);
  });
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
