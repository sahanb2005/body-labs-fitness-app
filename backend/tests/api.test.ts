import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import sharp from 'sharp';
import request from 'supertest';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../src/app.js';
import { env } from '../src/config/env.js';
import { prisma } from '../src/config/prisma.js';

const app = createApp();

function computePayHereMd5Sig(params: {
  merchant_id: string;
  order_id: string;
  payhere_amount: string;
  payhere_currency: string;
  status_code: string;
}): string {
  const md5Upper = (v: string) => crypto.createHash('md5').update(v).digest('hex').toUpperCase();
  const hashedSecret = md5Upper(env.PAYHERE_MERCHANT_SECRET);
  return md5Upper(
    `${params.merchant_id}${params.order_id}${params.payhere_amount}${params.payhere_currency}${params.status_code}${hashedSecret}`
  );
}

describe('BODY LABS API — Security & Core Workflow Verification', () => {
  let ownerToken = '';
  let ownerRefresh = '';
  let owner2Token = '';
  let branchId = '';
  let clientId = '';
  let clientCardNumber = '';
  let clientUsername = '';
  let clientTempPassword = '';
  let clientToken = '';
  let coachId = '';
  let packageId = '';
  let slotId = '';
  let eventId = '';

  const suffix = crypto.randomBytes(3).toString('hex');

  beforeAll(async () => {
    await prisma.$connect();
  });

  afterAll(async () => {
    // Clean up test records so local dev DB remains tidy
    await prisma.user.deleteMany({
      where: {
        username: {
          in: [`owner_${suffix}`, `owner2_${suffix}`, clientUsername].filter(Boolean),
        },
      },
    });
    await prisma.$disconnect();
  });

  it('returns healthy status with Helmet security headers', async () => {
    const res = await request(app).get('/api/health');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
    expect(res.headers['x-content-type-options']).toBe('nosniff');
  });

  it('registers two owners and enforces refresh token rotation with reuse detection', async () => {
    const res1 = await request(app)
      .post('/api/auth/register-owner')
      .send({
        fullName: 'Test Owner One',
        username: `owner_${suffix}`,
        password: 'StrongPassword123!',
        initialBranch: {
          name: 'Body Labs Test Branch',
          code: `T${suffix.slice(0, 4).toUpperCase()}`,
          address: '100 Main St, Colombo',
          phone: '+94771234567',
          defaultMonthlyFeeLkr: 7000,
          monthEndDueDay: 25,
        },
      });
    expect(res1.status).toBe(201);
    expect(res1.body.accessToken).toBeTruthy();
    expect(res1.body.refreshToken).toBeTruthy();
    expect(res1.body.branch?.id).toBeTruthy();

    ownerToken = res1.body.accessToken;
    ownerRefresh = res1.body.refreshToken;
    branchId = res1.body.branch.id;

    // Register second owner to test strict cross-tenant isolation
    const res2 = await request(app)
      .post('/api/auth/register-owner')
      .send({
        fullName: 'Test Owner Two',
        username: `owner2_${suffix}`,
        password: 'StrongPassword456!',
      });
    expect(res2.status).toBe(201);
    owner2Token = res2.body.accessToken;

    // Rotate refresh token
    const rotated = await request(app)
      .post('/api/auth/refresh')
      .send({ refreshToken: ownerRefresh });
    expect(rotated.status).toBe(200);
    const secondRefresh = rotated.body.refreshToken;
    expect(secondRefresh).not.toBe(ownerRefresh);

    // Replay old revoked refresh token -> must fail AND revoke whole family!
    const replay = await request(app)
      .post('/api/auth/refresh')
      .send({ refreshToken: ownerRefresh });
    expect(replay.status).toBe(401);

    // Even the rotated token from the compromised family is now revoked!
    const afterCompromise = await request(app)
      .post('/api/auth/refresh')
      .send({ refreshToken: secondRefresh });
    expect(afterCompromise.status).toBe(401);
  });

  it('registers client with face photo, protects photo access, and blocks cross-owner access', async () => {
    const samplePng = await sharp({
      create: { width: 100, height: 100, channels: 3, background: { r: 255, g: 36, b: 36 } },
    })
      .png()
      .toBuffer();

    const createRes = await request(app)
      .post('/api/clients')
      .set('Authorization', `Bearer ${ownerToken}`)
      .field('branchId', branchId)
      .field('fullName', 'Nimal Athlete')
      .field('phone', '+94779998888')
      .field('monthlyFeeLkr', '7000')
      .attach('faceImage', samplePng, { filename: 'face.png', contentType: 'image/png' });

    expect(createRes.status).toBe(201);
    clientId = createRes.body.client.id;
    clientCardNumber = createRes.body.client.cardNumber;
    clientUsername = createRes.body.credentials.username;
    clientTempPassword = createRes.body.credentials.temporaryPassword;
    expect(createRes.body.client.faceImageUrl).toBe(`/api/media/faces/${clientId}`);

    // Unauthenticated face access blocked (401)
    const unauthFace = await request(app).get(`/api/media/faces/${clientId}`);
    expect(unauthFace.status).toBe(401);

    // Cross-tenant Owner 2 face access blocked (403)
    const crossFace = await request(app)
      .get(`/api/media/faces/${clientId}`)
      .set('Authorization', `Bearer ${owner2Token}`);
    expect(crossFace.status).toBe(403);

    // Legitimate Owner 1 face access succeeds with WebP image
    const ownerFace = await request(app)
      .get(`/api/media/faces/${clientId}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(ownerFace.status).toBe(200);
    expect(ownerFace.headers['content-type']).toContain('image/webp');

    // Cross-tenant Owner 2 cannot view Owner 1's client profile
    const crossClient = await request(app)
      .get(`/api/clients/${clientId}`)
      .set('Authorization', `Bearer ${owner2Token}`);
    expect(crossClient.status).toBe(404);
  });

  it('shows unpaid client on Month-End Radar, marks payment by card lookup, and blocks double payment', async () => {
    const now = new Date();
    const year = now.getFullYear();
    const month = now.getMonth() + 1;

    // 1. Appears in Unpaid Radar before paying
    const unpaidBefore = await request(app)
      .get(`/api/payments/unpaid?branchId=${branchId}&year=${year}&month=${month}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(unpaidBefore.status).toBe(200);
    expect(unpaidBefore.body.unpaidClients.some((c: { clientId: string }) => c.clientId === clientId)).toBe(true);

    // 2. Owner searches client by Card Number
    const byCard = await request(app)
      .get(`/api/clients/by-card/${encodeURIComponent(clientCardNumber)}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(byCard.status).toBe(200);
    expect(byCard.body.client.id).toBe(clientId);
    expect(byCard.body.client.currentMonthPaid).toBe(false);

    // 3. Owner marks current month as paid (CASH)
    const markRes = await request(app)
      .post('/api/payments/mark')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        clientId,
        billingYear: year,
        billingMonth: month,
        method: 'CASH',
      });
    expect(markRes.status).toBe(201);
    expect(markRes.body.payment.status).toBe('PAID');

    // 4. Duplicate payment for same month blocked (409)
    const dupRes = await request(app)
      .post('/api/payments/mark')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        clientId,
        billingYear: year,
        billingMonth: month,
        method: 'CARD',
      });
    expect(dupRes.status).toBe(409);

    // 5. No longer in Unpaid Radar for current month
    const unpaidAfter = await request(app)
      .get(`/api/payments/unpaid?branchId=${branchId}&year=${year}&month=${month}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(unpaidAfter.status).toBe(200);
    expect(unpaidAfter.body.unpaidClients.some((c: { clientId: string }) => c.clientId === clientId)).toBe(false);
  });

  it('logs in client with owner credentials and verifies PayHere signature + online settlement', async () => {
    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ identifier: clientUsername, password: clientTempPassword });
    expect(loginRes.status).toBe(200);
    expect(loginRes.body.user.role).toBe('CLIENT');
    expect(loginRes.body.user.mustChangePassword).toBe(true);
    clientToken = loginRes.body.accessToken;

    // Client can view their own face photo
    const selfFace = await request(app)
      .get(`/api/media/faces/${clientId}`)
      .set('Authorization', `Bearer ${clientToken}`);
    expect(selfFace.status).toBe(200);

    // Client cannot access Owner endpoints (403)
    const forbiddenBranches = await request(app)
      .get('/api/branches')
      .set('Authorization', `Bearer ${clientToken}`);
    expect(forbiddenBranches.status).toBe(403);

    // Initiate online payment for next month
    const nextDate = new Date();
    nextDate.setMonth(nextDate.getMonth() + 1);
    const nextYear = nextDate.getFullYear();
    const nextMonth = nextDate.getMonth() + 1;

    const initRes = await request(app)
      .post('/api/payments/online/monthly/initiate')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ billingYear: nextYear, billingMonth: nextMonth });
    expect(initRes.status).toBe(201);
    const { orderId, checkout } = initRes.body;
    expect(checkout.hash).toHaveLength(32);

    // Tampered webhook signature rejected (403)
    const badWebhook = await request(app)
      .post('/api/payments/payhere/notify')
      .type('form')
      .send({
        merchant_id: env.PAYHERE_MERCHANT_ID,
        order_id: orderId,
        payment_id: 'PH-TEST-1',
        payhere_amount: checkout.amount,
        payhere_currency: checkout.currency,
        status_code: '2',
        md5sig: 'DEADBEEF000000000000000000000000',
      });
    expect(badWebhook.status).toBe(403);

    // Authentic PayHere webhook signature settles payment to PAID
    const validSig = computePayHereMd5Sig({
      merchant_id: env.PAYHERE_MERCHANT_ID,
      order_id: orderId,
      payhere_amount: checkout.amount,
      payhere_currency: checkout.currency,
      status_code: '2',
    });
    const goodWebhook = await request(app)
      .post('/api/payments/payhere/notify')
      .type('form')
      .send({
        merchant_id: env.PAYHERE_MERCHANT_ID,
        order_id: orderId,
        payment_id: 'PH-TEST-VALID',
        payhere_amount: checkout.amount,
        payhere_currency: checkout.currency,
        status_code: '2',
        md5sig: validSig,
      });
    expect(goodWebhook.status).toBe(200);
    expect(goodWebhook.body.status).toBe('PAID');
  });

  it('creates coach packages & slots, enforces atomic booking lock, and handles special events RSVP', async () => {
    const coachRes = await request(app)
      .post('/api/coaches')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        branchId,
        name: 'Coach Apex',
        specialty: 'Strength',
        bio: 'Certified national lifting coach.',
        experienceYears: 5,
      });
    expect(coachRes.status).toBe(201);
    coachId = coachRes.body.coach.id;

    const pkgRes = await request(app)
      .post(`/api/coaches/${coachId}/packages`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        title: 'Power Session',
        description: '1-on-1 squat & deadlift form check',
        sessionsCount: 1,
        durationMinutes: 60,
        priceLkr: 4000,
      });
    expect(pkgRes.status).toBe(201);
    packageId = pkgRes.body.package.id;

    const tomorrow = new Date(Date.now() + 86400000).toISOString().slice(0, 10);
    const slotRes = await request(app)
      .post(`/api/coaches/${coachId}/slots`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        slots: [{ slotDate: tomorrow, startTime: '09:00', endTime: '10:00' }],
      });
    expect(slotRes.status).toBe(201);
    slotId = slotRes.body.slots[0].id;

    // Client initiates coach booking
    const book1 = await request(app)
      .post('/api/coaches/bookings/initiate')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ packageId, slotId });
    expect(book1.status).toBe(201);

    // Double booking the exact same slot is blocked atomically (409)
    const book2 = await request(app)
      .post('/api/coaches/bookings/initiate')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ packageId, slotId });
    expect(book2.status).toBe(409);

    // Sandbox confirm settles the coach booking to CONFIRMED
    const confirmRes = await request(app)
      .post('/api/payments/payhere/sandbox-confirm')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ orderId: book1.body.orderId, outcome: 'SUCCESS' });
    expect(confirmRes.status).toBe(200);
    expect(confirmRes.body.status).toBe('CONFIRMED');

    // Special Event + Client RSVP
    const eventRes = await request(app)
      .post('/api/events')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        branchId,
        title: 'Midnight Bench Challenge',
        description: 'Max rep challenge under neon lights.',
        category: 'COMPETITION',
        eventDate: new Date(Date.now() + 7 * 86400000).toISOString(),
        location: 'Main Floor',
      });
    expect(eventRes.status).toBe(201);
    eventId = eventRes.body.event.id;

    const rsvpRes = await request(app)
      .post(`/api/events/${eventId}/rsvp`)
      .set('Authorization', `Bearer ${clientToken}`);
    expect(rsvpRes.status).toBe(200);
    expect(rsvpRes.body.isGoing).toBe(true);
    expect(rsvpRes.body.rsvpCount).toBe(1);

    // Verify files exist in private storage
    expect(fs.existsSync(path.resolve(process.cwd(), env.MEDIA_STORAGE_DIR, 'faces'))).toBe(true);
  });

  it('serves compliance legal pages and supports password-verified account deactivation', async () => {
    const [priv, terms, refund] = await Promise.all([
      request(app).get('/privacy'),
      request(app).get('/terms'),
      request(app).get('/refund-policy'),
    ]);
    expect(priv.status).toBe(200);
    expect(priv.text).toContain('Privacy Policy');
    expect(terms.status).toBe(200);
    expect(refund.status).toBe(200);

    // Wrong password rejected
    const badDelete = await request(app)
      .delete('/api/auth/account')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ password: 'WrongPassword!' });
    expect(badDelete.status).toBe(400);

    // Valid password deactivates account & removes face image
    const okDelete = await request(app)
      .delete('/api/auth/account')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ password: clientTempPassword });
    expect(okDelete.status).toBe(200);

    // Deactivated account cannot log in again
    const relogin = await request(app)
      .post('/api/auth/login')
      .send({ identifier: clientUsername, password: clientTempPassword });
    expect(relogin.status).toBe(401);
  });
});
