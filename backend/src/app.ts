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
      mediaDriver: env.MEDIA_STORAGE_DRIVER,
      timestamp: new Date().toISOString(),
    });
  });

  // Official Store & PayHere Compliance Policy Pages (hosted at LKR 0 alongside API)
  const renderLegalPage = (title: string, bodyHtml: string) => `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>${title} — BODY LABS FITNESS NETWORK</title>
  <style>
    body { background:#050608; color:#e5e7eb; font-family:system-ui,-apple-system,sans-serif; margin:0; padding:32px 18px; line-height:1.65; }
    .wrap { max-width:760px; margin:0 auto; background:#0e1117; border:1px solid #272e3f; border-radius:20px; padding:28px; }
    h1 { color:#ff2424; letter-spacing:1px; margin-top:0; }
    h2 { color:#ffffff; margin-top:24px; font-size:1.1rem; }
    a { color:#00d4ff; }
    .meta { color:#9ba3b4; font-size:0.9rem; }
  </style>
</head>
<body>
  <div class="wrap">
    <h1>${title}</h1>
    <p class="meta">BODY LABS FITNESS NETWORK (EST 2021) • Last Updated: December 2026</p>
    ${bodyHtml}
  </div>
</body>
</html>`;

  app.get('/privacy', (_req, res) => {
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.send(
      renderLegalPage(
        'Privacy Policy',
        `<h2>1. Information We Collect</h2>
        <p>We collect member registration details (name, phone number, branch, card/register number), member face portraits uploaded for front-desk membership verification, payment records, coach bookings, and event RSVPs.</p>
        <h2>2. How We Protect Your Data</h2>
        <p>Passwords are encrypted using Argon2id. Member face photos have EXIF/GPS metadata stripped automatically, are stored in private non-public storage, and are accessible only to authenticated gym owners of your registered branch and to your own account. Online payments are processed securely by PayHere Sri Lanka — we never store card numbers or CVV codes.</p>
        <h2>3. Account & Data Deletion</h2>
        <p>You may deactivate your account and permanently delete your stored face photo at any time from within the BODY LABS mobile app under Account Security, or by contacting your registered gym branch.</p>`
      )
    );
  });

  app.get('/terms', (_req, res) => {
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.send(
      renderLegalPage(
        'Terms of Service',
        `<h2>1. Membership & Access</h2>
        <p>Digital member passes and login credentials are issued strictly for registered members of BODY LABS FITNESS NETWORK branches and are non-transferable.</p>
        <h2>2. Monthly Fees & Coach Bookings</h2>
        <p>Monthly membership fees are payable before your branch's monthly due day via Cash, Desk Card, or PayHere online checkout. Coach session slots are confirmed upon verified payment.</p>
        <h2>3. Acceptable Use</h2>
        <p>Unauthorized attempts to access other branches, tamper with payment requests, or misuse member data are strictly prohibited and logged.</p>`
      )
    );
  });

  app.get('/refund-policy', (_req, res) => {
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.send(
      renderLegalPage(
        'Refund & Cancellation Policy',
        `<h2>1. Monthly Membership Payments</h2>
        <p>Completed monthly gym membership payments are non-refundable once the billing cycle has commenced. Duplicate or erroneous online charges verified by our branch management will be refunded within 7–14 working days.</p>
        <h2>2. Coach Session Bookings</h2>
        <p>Confirmed coaching sessions may be rescheduled directly with your branch at least 24 hours prior to the booked time slot. Unpaid pending slots expire automatically after 15 minutes.</p>`
      )
    );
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
