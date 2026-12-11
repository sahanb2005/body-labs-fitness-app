import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import sharp from 'sharp';
import request from 'supertest';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../src/app.js';
import { env } from '../src/config/env.js';
import { prisma } from '../src/config/prisma.js';
import { hashPassword } from '../src/utils/password.js';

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

describe('BODY LABS API — Single-Owner Security, OTP & Core Workflow Verification', () => {
  let ownerToken = '';
  let ownerRefresh = '';
  let owner2Token = '';
  let branchId = '';
  let clientId = '';
  let clientCardNumber = '';
  let clientUsername = '';
  let clientTempPassword = '';
  let clientNewPassword = 'ClientNewPass@2026!';
  let clientToken = '';
  let coachId = '';
  let packageId = '';
  let slotId = '';
  let eventId = '';

  const suffix = crypto.randomBytes(3).toString('hex');
  const owner1Username = `owner_${suffix}`;
  const owner2Username = `owner2_${suffix}`;

  beforeAll(async () => {
    await prisma.$connect();

    // Provision isolated test owners directly in DB (public registration is disabled!)
    const owner1 = await prisma.user.create({
      data: {
        fullName: 'Test Owner One',
        username: owner1Username,
        passwordHash: hashPassword('1234'),
        role: 'OWNER',
        mustChangePassword: true,
        profileCompleted: false,
        phoneVerified: false,
      },
    });
    const branch = await prisma.branch.create({
      data: {
        ownerId: owner1.id,
        name: 'Body Labs Test Branch',
        code: `T${suffix.slice(0, 4).toUpperCase()}`,
        address: '100 Main St, Colombo',
        phone: '+94771234567',
        defaultMonthlyFeeLkr: 7000,
        monthEndDueDay: 25,
      },
    });
    branchId = branch.id;

    await prisma.user.create({
      data: {
        fullName: 'Test Owner Two',
        username: owner2Username,
        passwordHash: hashPassword('StrongPassword456!'),
        role: 'OWNER',
        mustChangePassword: false,
        profileCompleted: true,
      },
    });
  });

  afterAll(async () => {
    await prisma.user.deleteMany({
      where: {
        username: {
          in: [owner1Username, `updated_${owner1Username}`, owner2Username, clientUsername].filter(Boolean),
        },
      },
    });
    await prisma.$disconnect();
  });

  it('returns healthy status with Helmet security headers and blocks public registration', async () => {
    const res = await request(app).get('/api/health');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
    expect(res.headers['x-content-type-options']).toBe('nosniff');

    // Public owner self-registration must be strictly disabled (403)
    const regBlocked = await request(app)
      .post('/api/auth/register-owner')
      .send({ fullName: 'Intruder', username: 'hacker123', password: 'Password123!' });
    expect(regBlocked.status).toBe(403);
  });

  it('verifies default owner login, phone OTP security gate, and refresh token reuse detection', async () => {
    // 1. Default seeded single owner IsharaBody@2021 / 1234 can authenticate case-insensitively
    const seededLogin = await request(app)
      .post('/api/auth/login')
      .send({ identifier: 'IsharaBody@2021', password: '1234' });
    expect(seededLogin.status).toBe(200);
    expect(seededLogin.body.user.role).toBe('OWNER');

    // 2. Log in test owner 1 & test owner 2
    const login1 = await request(app)
      .post('/api/auth/login')
      .send({ identifier: owner1Username, password: '1234' });
    expect(login1.status).toBe(200);
    expect(login1.body.user.mustChangePassword).toBe(true);
    ownerToken = login1.body.accessToken;
    ownerRefresh = login1.body.refreshToken;

    const login2 = await request(app)
      .post('/api/auth/login')
      .send({ identifier: owner2Username, password: 'StrongPassword456!' });
    expect(login2.status).toBe(200);
    owner2Token = login2.body.accessToken;

    // 3. Owner cannot update credentials without verified phone OTP proof
    const noOtpUpdate = await request(app)
      .patch('/api/auth/owner/setup')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        otpVerificationToken: 'invalid_token_should_fail_validation_check',
        newPassword: 'OwnerUpdated@2026!',
      });
    expect(noOtpUpdate.status).toBe(403);

    // 4. Request 6-digit phone OTP -> wrong OTP rejected -> valid OTP unlocks credential update
    const otpReq = await request(app)
      .post('/api/auth/otp/request')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ phone: '+94771112233', purpose: 'OWNER_SECURITY_VERIFY' });
    expect(otpReq.status).toBe(200);
    expect(otpReq.body.devOtpCode).toMatch(/^\d{6}$/);

    const badOtp = await request(app)
      .post('/api/auth/otp/verify')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ phone: '+94771112233', code: '000000', purpose: 'OWNER_SECURITY_VERIFY' });
    expect(badOtp.status).toBe(400);

    const goodOtp = await request(app)
      .post('/api/auth/otp/verify')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ phone: '+94771112233', code: otpReq.body.devOtpCode, purpose: 'OWNER_SECURITY_VERIFY' });
    expect(goodOtp.status).toBe(200);
    expect(goodOtp.body.otpVerificationToken).toBeTruthy();

    const setupRes = await request(app)
      .patch('/api/auth/owner/setup')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        otpVerificationToken: goodOtp.body.otpVerificationToken,
        newUsername: `updated_${owner1Username}`,
        newPassword: 'OwnerUpdated@2026!',
        email: `owner_${suffix}@bodylabs.lk`,
        bankName: 'Commercial Bank',
      });
    expect(setupRes.status).toBe(200);
    expect(setupRes.body.user.phoneVerified).toBe(true);
    expect(setupRes.body.user.profileCompleted).toBe(true);
    expect(setupRes.body.user.mustChangePassword).toBe(false);
    ownerToken = setupRes.body.accessToken;
    ownerRefresh = setupRes.body.refreshToken;

    // 5. Refresh token rotation + reuse detection
    const rotated = await request(app)
      .post('/api/auth/refresh')
      .send({ refreshToken: ownerRefresh });
    expect(rotated.status).toBe(200);
    const secondRefresh = rotated.body.refreshToken;
    expect(secondRefresh).not.toBe(ownerRefresh);

    const replay = await request(app)
      .post('/api/auth/refresh')
      .send({ refreshToken: ownerRefresh });
    expect(replay.status).toBe(401);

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
      .field('email', `nimal_${suffix}@example.com`)
      .field('monthlyFeeLkr', '7000')
      .attach('faceImage', samplePng, { filename: 'face.png', contentType: 'image/png' });

    expect(createRes.status).toBe(201);
    clientId = createRes.body.client.id;
    clientCardNumber = createRes.body.client.cardNumber;
    clientUsername = createRes.body.credentials.username;
    clientTempPassword = createRes.body.credentials.temporaryPassword;
    expect(createRes.body.client.faceImageUrl).toBe(`/api/media/faces/${clientId}`);

    const unauthFace = await request(app).get(`/api/media/faces/${clientId}`);
    expect(unauthFace.status).toBe(401);

    const crossFace = await request(app)
      .get(`/api/media/faces/${clientId}`)
      .set('Authorization', `Bearer ${owner2Token}`);
    expect(crossFace.status).toBe(403);

    const ownerFace = await request(app)
      .get(`/api/media/faces/${clientId}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(ownerFace.status).toBe(200);
    expect(ownerFace.headers['content-type']).toContain('image/webp');

    const crossClient = await request(app)
      .get(`/api/clients/${clientId}`)
      .set('Authorization', `Bearer ${owner2Token}`);
    expect(crossClient.status).toBe(404);
  });

  it('shows unpaid client on Month-End Radar, marks payment by card lookup, and blocks double payment', async () => {
    const now = new Date();
    const year = now.getFullYear();
    const month = now.getMonth() + 1;

    const unpaidBefore = await request(app)
      .get(`/api/payments/unpaid?branchId=${branchId}&year=${year}&month=${month}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(unpaidBefore.status).toBe(200);
    expect(unpaidBefore.body.unpaidClients.some((c: { clientId: string }) => c.clientId === clientId)).toBe(true);

    const byCard = await request(app)
      .get(`/api/clients/by-card/${encodeURIComponent(clientCardNumber)}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(byCard.status).toBe(200);
    expect(byCard.body.client.id).toBe(clientId);

    const markRes = await request(app)
      .post('/api/payments/mark')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ clientId, billingYear: year, billingMonth: month, method: 'CASH' });
    expect(markRes.status).toBe(201);

    const dupRes = await request(app)
      .post('/api/payments/mark')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ clientId, billingYear: year, billingMonth: month, method: 'CARD' });
    expect(dupRes.status).toBe(409);

    const unpaidAfter = await request(app)
      .get(`/api/payments/unpaid?branchId=${branchId}&year=${year}&month=${month}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(unpaidAfter.status).toBe(200);
    expect(unpaidAfter.body.unpaidClients.some((c: { clientId: string }) => c.clientId === clientId)).toBe(false);
  });

  it('logs in client, completes first-time onboarding profile, and verifies PayHere webhook', async () => {
    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ identifier: clientUsername, password: clientTempPassword });
    expect(loginRes.status).toBe(200);
    expect(loginRes.body.user.role).toBe('CLIENT');
    expect(loginRes.body.user.profileCompleted).toBe(false);
    clientToken = loginRes.body.accessToken;

    // Client completes first-time onboarding (phone, email, optional bank details, personal password)
    const onboardRes = await request(app)
      .patch('/api/auth/client/onboarding')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({
        phone: '+94779998889',
        email: `nimal.updated_${suffix}@example.com`,
        emergencyContact: '+94711112222',
        bankName: 'Sampath Bank',
        currentPassword: clientTempPassword,
        newPassword: clientNewPassword,
      });
    expect(onboardRes.status).toBe(200);
    expect(onboardRes.body.user.profileCompleted).toBe(true);
    expect(onboardRes.body.user.mustChangePassword).toBe(false);
    clientToken = onboardRes.body.accessToken;

    const selfFace = await request(app)
      .get(`/api/media/faces/${clientId}`)
      .set('Authorization', `Bearer ${clientToken}`);
    expect(selfFace.status).toBe(200);

    const forbiddenBranches = await request(app)
      .get('/api/branches')
      .set('Authorization', `Bearer ${clientToken}`);
    expect(forbiddenBranches.status).toBe(403);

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
      .send({ slots: [{ slotDate: tomorrow, startTime: '09:00', endTime: '10:00' }] });
    expect(slotRes.status).toBe(201);
    slotId = slotRes.body.slots[0].id;

    const book1 = await request(app)
      .post('/api/coaches/bookings/initiate')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ packageId, slotId });
    expect(book1.status).toBe(201);

    const book2 = await request(app)
      .post('/api/coaches/bookings/initiate')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ packageId, slotId });
    expect(book2.status).toBe(409);

    const confirmRes = await request(app)
      .post('/api/payments/payhere/sandbox-confirm')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ orderId: book1.body.orderId, outcome: 'SUCCESS' });
    expect(confirmRes.status).toBe(200);
    expect(confirmRes.body.status).toBe('CONFIRMED');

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

    const badDelete = await request(app)
      .delete('/api/auth/account')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ password: 'WrongPassword!' });
    expect(badDelete.status).toBe(400);

    const okDelete = await request(app)
      .delete('/api/auth/account')
      .set('Authorization', `Bearer ${clientToken}`)
      .send({ password: clientNewPassword });
    expect(okDelete.status).toBe(200);

    const relogin = await request(app)
      .post('/api/auth/login')
      .send({ identifier: clientUsername, password: clientNewPassword });
    expect(relogin.status).toBe(401);
  });
});
