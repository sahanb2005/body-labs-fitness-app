import cors from 'cors';
import express from 'express';
import rateLimit from 'express-rate-limit';
import helmet from 'helmet';
import { env } from './config/env.js';
import { errorHandler } from './middleware/errorHandler.js';
import { authRouter } from './modules/auth/auth.routes.js';
import { branchesRouter } from './modules/branches/branches.routes.js';
import { clientsRouter } from './modules/clients/clients.routes.js';
import { coachesRouter } from './modules/coaches/coaches.routes.js';
import { eventsRouter } from './modules/events/events.routes.js';
import { mediaRouter } from './modules/media/media.routes.js';
import { paymentsRouter } from './modules/payments/payments.routes.js';

export function createApp() {
  const app = express();

  // Security headers
  app.use(
    helmet({
      crossOriginResourcePolicy: { policy: 'cross-origin' },
    })
  );

  // Strict CORS configuration
  const origins =
    env.CORS_ORIGINS === '*'
      ? true
      : env.CORS_ORIGINS.split(',')
          .map((o) => o.trim())
          .filter(Boolean);

  app.use(
    cors({
      origin: origins,
      credentials: true,
      methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
      allowedHeaders: ['Content-Type', 'Authorization'],
    })
  );

  // Global API rate limit
  app.use(
    '/api',
    rateLimit({
      windowMs: 60 * 1000,
      max: env.NODE_ENV === 'test' ? 2000 : 180,
      standardHeaders: true,
      legacyHeaders: false,
      message: { error: 'Too many requests. Please slow down.' },
    })
  );

  // Body parsers with strict size caps (PayHere sends form-urlencoded)
  app.use(express.json({ limit: '1mb' }));
  app.use(express.urlencoded({ extended: true, limit: '1mb' }));

  app.get('/api/health', (_req, res) => {
    res.json({
      service: 'BODY LABS FITNESS NETWORK API',
      status: 'ok',
      environment: env.NODE_ENV,
      payhereSandbox: env.PAYHERE_SANDBOX,
      timestamp: new Date().toISOString(),
    });
  });

  app.use('/api/auth', authRouter);
  app.use('/api/branches', branchesRouter);
  app.use('/api/clients', clientsRouter);
  app.use('/api/payments', paymentsRouter);
  app.use('/api/coaches', coachesRouter);
  app.use('/api/events', eventsRouter);
  app.use('/api/media', mediaRouter);

  app.use((_req, res) => {
    res.status(404).json({ error: 'Endpoint not found' });
  });

  app.use(errorHandler);

  return app;
}
