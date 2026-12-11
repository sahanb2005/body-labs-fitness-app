import crypto from 'crypto';
import { Router } from 'express';
import { z } from 'zod';
import { env } from '../../config/env.js';
import { prisma } from '../../config/prisma.js';
import { extractClientIp, requireAuth, requireRole } from '../../middleware/auth.js';
import { AppError } from '../../middleware/errorHandler.js';
import { recordAuditLog } from '../../utils/audit.js';
import { generateReceiptNumber } from '../../utils/password.js';
import {
  buildPayHereCheckoutPayload,
  formatPayHereAmount,
  verifyPayHereWebhookSignature,
} from '../../utils/payhere.js';

export const paymentsRouter = Router();

const markPaymentSchema = z.object({
  clientId: z.string().uuid(),
  billingYear: z.coerce.number().int().min(2021).max(2100),
  billingMonth: z.coerce.number().int().min(1).max(12),
  method: z.enum(['CASH', 'CARD']),
  amountLkr: z.coerce.number().int().min(100).max(1000000).optional(),
  notes: z.string().trim().max(300).optional(),
});

const initiateMonthlyOnlineSchema = z.object({
  billingYear: z.coerce.number().int().min(2021).max(2100),
  billingMonth: z.coerce.number().int().min(1).max(12),
});

const sandboxConfirmSchema = z.object({
  orderId: z.string().min(5),
  outcome: z.enum(['SUCCESS', 'FAILED']).default('SUCCESS'),
});

const MONTH_NAMES = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

function computeUnpaidMonths(
  joinDate: Date,
  targetYear: number,
  targetMonth: number,
  paidKeys: Set<string>
): Array<{ year: number; month: number; label: string }> {
  const unpaid: Array<{ year: number; month: number; label: string }> = [];
  // Inspect up to 12 months back (starting from join month, whichever is later)
  const joinYear = joinDate.getFullYear();
  const joinMonth = joinDate.getMonth() + 1;

  let startYear = targetYear;
  let startMonth = targetMonth - 11;
  while (startMonth <= 0) {
    startMonth += 12;
    startYear -= 1;
  }

  if (joinYear > startYear || (joinYear === startYear && joinMonth > startMonth)) {
    startYear = joinYear;
    startMonth = joinMonth;
  }

  let y = startYear;
  let m = startMonth;
  while (y < targetYear || (y === targetYear && m <= targetMonth)) {
    const key = `${y}-${m}`;
    if (!paidKeys.has(key)) {
      unpaid.push({ year: y, month: m, label: `${MONTH_NAMES[m - 1]} ${y}` });
    }
    m += 1;
    if (m > 12) {
      m = 1;
      y += 1;
    }
  }
  return unpaid;
}

/**
 * Shared idempotent order settlement logic used by both the genuine PayHere webhook
 * and the dev/sandbox simulator.
 */
async function settlePayHereOrder(params: {
  orderId: string;
  paymentId: string;
  amountFormatted: string;
  currency: string;
  statusCode: string;
  ipAddress: string;
}): Promise<{ settledType: 'MONTHLY' | 'COACH' | 'UNKNOWN'; status: string }> {
  const isSuccess = params.statusCode === '2';

  if (params.orderId.startsWith('MONTHLY-')) {
    const payment = await prisma.monthlyPayment.findUnique({
      where: { payhereOrderId: params.orderId },
    });
    if (!payment) {
      throw new AppError(404, 'Monthly payment order not found');
    }

    if (formatPayHereAmount(payment.amountLkr) !== params.amountFormatted) {
      throw new AppError(400, 'Payment amount mismatch');
    }
    if (params.currency !== env.PAYHERE_CURRENCY) {
      throw new AppError(400, 'Payment currency mismatch');
    }

    if (payment.status === 'PAID') {
      return { settledType: 'MONTHLY', status: 'PAID' };
    }

    const updated = await prisma.monthlyPayment.update({
      where: { id: payment.id },
      data: {
        status: isSuccess ? 'PAID' : 'FAILED',
        payherePaymentId: params.paymentId,
        paidAt: isSuccess ? new Date() : null,
      },
    });

    await recordAuditLog({
      actorUserId: null,
      action: isSuccess ? 'ONLINE_MONTHLY_PAYMENT_PAID' : 'ONLINE_MONTHLY_PAYMENT_FAILED',
      entityType: 'MonthlyPayment',
      entityId: updated.id,
      metadata: {
        orderId: params.orderId,
        payherePaymentId: params.paymentId,
        statusCode: params.statusCode,
        amountLkr: updated.amountLkr,
      },
      ipAddress: params.ipAddress,
    });

    return { settledType: 'MONTHLY', status: updated.status };
  }

  if (params.orderId.startsWith('COACH-')) {
    const booking = await prisma.coachBooking.findUnique({
      where: { payhereOrderId: params.orderId },
    });
    if (!booking) {
      throw new AppError(404, 'Coach booking order not found');
    }

    if (formatPayHereAmount(booking.amountLkr) !== params.amountFormatted) {
      throw new AppError(400, 'Booking payment amount mismatch');
    }
    if (params.currency !== env.PAYHERE_CURRENCY) {
      throw new AppError(400, 'Booking payment currency mismatch');
    }

    if (booking.status === 'CONFIRMED') {
      return { settledType: 'COACH', status: 'CONFIRMED' };
    }

    if (isSuccess) {
      await prisma.coachBooking.update({
        where: { id: booking.id },
        data: {
          status: 'CONFIRMED',
          payherePaymentId: params.paymentId,
          confirmedAt: new Date(),
        },
      });
    } else {
      await prisma.$transaction([
        prisma.coachBooking.update({
          where: { id: booking.id },
          data: { status: 'CANCELLED', payherePaymentId: params.paymentId },
        }),
        prisma.coachSlot.update({
          where: { id: booking.slotId },
          data: { isBooked: false },
        }),
      ]);
    }

    await recordAuditLog({
      actorUserId: null,
      action: isSuccess ? 'COACH_BOOKING_PAID_CONFIRMED' : 'COACH_BOOKING_PAYMENT_FAILED',
      entityType: 'CoachBooking',
      entityId: booking.id,
      metadata: {
        orderId: params.orderId,
        payherePaymentId: params.paymentId,
        statusCode: params.statusCode,
      },
      ipAddress: params.ipAddress,
    });

    return { settledType: 'COACH', status: isSuccess ? 'CONFIRMED' : 'CANCELLED' };
  }

  return { settledType: 'UNKNOWN', status: 'IGNORED' };
}

// ==========================================
// OWNER ENDPOINTS
// ==========================================

paymentsRouter.post('/mark', requireAuth, requireRole('OWNER'), async (req, res, next) => {
  try {
    const data = markPaymentSchema.parse(req.body);

    const client = await prisma.clientProfile.findFirst({
      where: {
        id: data.clientId,
        branch: { ownerId: req.user!.id },
      },
      include: { branch: true },
    });
    if (!client) {
      throw new AppError(404, 'Client not found in your branches');
    }

    const existing = await prisma.monthlyPayment.findUnique({
      where: {
        clientId_billingYear_billingMonth: {
          clientId: client.id,
          billingYear: data.billingYear,
          billingMonth: data.billingMonth,
        },
      },
    });

    if (existing && existing.status === 'PAID') {
      throw new AppError(
        409,
        `Payment for ${MONTH_NAMES[data.billingMonth - 1]} ${data.billingYear} is already marked as PAID (${existing.receiptNo})`
      );
    }

    const amountLkr = data.amountLkr ?? client.monthlyFeeLkr;
    const receiptNo = existing?.receiptNo || generateReceiptNumber('BLR');

    const payment = existing
      ? await prisma.monthlyPayment.update({
          where: { id: existing.id },
          data: {
            amountLkr,
            method: data.method,
            status: 'PAID',
            markedByUserId: req.user!.id,
            notes: data.notes ?? null,
            paidAt: new Date(),
          },
        })
      : await prisma.monthlyPayment.create({
          data: {
            clientId: client.id,
            branchId: client.branchId,
            billingYear: data.billingYear,
            billingMonth: data.billingMonth,
            amountLkr,
            method: data.method,
            status: 'PAID',
            receiptNo,
            markedByUserId: req.user!.id,
            notes: data.notes ?? null,
            paidAt: new Date(),
          },
        });

    await recordAuditLog({
      actorUserId: req.user!.id,
      action: 'MONTHLY_PAYMENT_MARKED',
      entityType: 'MonthlyPayment',
      entityId: payment.id,
      metadata: {
        clientId: client.id,
        cardNumber: client.cardNumber,
        billingYear: data.billingYear,
        billingMonth: data.billingMonth,
        method: data.method,
        amountLkr,
        receiptNo: payment.receiptNo,
      },
      ipAddress: extractClientIp(req),
    });

    res.status(201).json({
      payment,
      client: {
        id: client.id,
        fullName: client.fullName,
        cardNumber: client.cardNumber,
      },
    });
  } catch (err) {
    next(err);
  }
});

/**
 * Month-End Unpaid / Overdue Visual Face Radar
 * Returns unpaid active members with faceImageUrl, cardNumber, overdue months, and balance due.
 */
paymentsRouter.get('/unpaid', requireAuth, requireRole('OWNER'), async (req, res, next) => {
  try {
    const now = new Date();
    const year = Number(req.query.year) || now.getFullYear();
    const month = Number(req.query.month) || now.getMonth() + 1;
    const mode = req.query.mode === 'overdue_only' ? 'overdue_only' : 'all_unpaid';
    const branchId =
      typeof req.query.branchId === 'string' && req.query.branchId.trim() !== ''
        ? req.query.branchId.trim()
        : undefined;

    const ownerBranches = await prisma.branch.findMany({
      where: { ownerId: req.user!.id, isActive: true },
    });
    const allowedIds = ownerBranches.map((b) => b.id);
    if (branchId && !allowedIds.includes(branchId)) {
      throw new AppError(403, 'Branch does not belong to this owner');
    }

    const clients = await prisma.clientProfile.findMany({
      where: {
        branchId: branchId ? branchId : { in: allowedIds },
        status: 'ACTIVE',
      },
      include: {
        branch: { select: { id: true, name: true, code: true, monthEndDueDay: true } },
        payments: {
          where: { status: 'PAID' },
          select: { billingYear: true, billingMonth: true, paidAt: true, method: true },
        },
      },
      orderBy: { cardNumber: 'asc' },
    });

    const currentYear = now.getFullYear();
    const currentMonth = now.getMonth() + 1;
    const currentDay = now.getDate();

    const unpaidList = [];

    for (const client of clients) {
      // Skip members who joined strictly after the inspected billing month
      const jYear = client.joinDate.getFullYear();
      const jMonth = client.joinDate.getMonth() + 1;
      if (jYear > year || (jYear === year && jMonth > month)) {
        continue;
      }

      const paidKeys = new Set(client.payments.map((p) => `${p.billingYear}-${p.billingMonth}`));
      const isCurrentMonthPaid = paidKeys.has(`${year}-${month}`);
      const unpaidMonths = computeUnpaidMonths(client.joinDate, year, month, paidKeys);

      if (isCurrentMonthPaid && unpaidMonths.length === 0) {
        continue;
      }

      const isTargetPast = year < currentYear || (year === currentYear && month < currentMonth);
      const isMonthEndReached =
        year === currentYear && month === currentMonth && currentDay >= client.branch.monthEndDueDay;
      const hasPriorMonthsUnpaid = unpaidMonths.some(
        (u) => u.year < currentYear || (u.year === currentYear && u.month < currentMonth)
      );
      const isPastDue = isTargetPast || isMonthEndReached || hasPriorMonthsUnpaid;

      if (mode === 'overdue_only' && !isPastDue) {
        continue;
      }

      unpaidList.push({
        clientId: client.id,
        cardNumber: client.cardNumber,
        fullName: client.fullName,
        phone: client.phone,
        monthlyFeeLkr: client.monthlyFeeLkr,
        branch: client.branch,
        faceImageUrl: client.faceImageKey ? `/api/media/faces/${client.id}` : null,
        isPastDue,
        unpaidMonthsCount: unpaidMonths.length,
        totalDueLkr: unpaidMonths.length * client.monthlyFeeLkr,
        unpaidMonths,
      });
    }

    // Highest overdue priority first
    unpaidList.sort((a, b) => {
      if (b.unpaidMonthsCount !== a.unpaidMonthsCount) {
        return b.unpaidMonthsCount - a.unpaidMonthsCount;
      }
      return a.cardNumber.localeCompare(b.cardNumber);
    });

    res.json({
      billingYear: year,
      billingMonth: month,
      billingMonthLabel: `${MONTH_NAMES[month - 1]} ${year}`,
      mode,
      count: unpaidList.length,
      totalOutstandingLkr: unpaidList.reduce((sum, u) => sum + u.totalDueLkr, 0),
      unpaidClients: unpaidList,
    });
  } catch (err) {
    next(err);
  }
});

paymentsRouter.get('/history', requireAuth, requireRole('OWNER'), async (req, res, next) => {
  try {
    const branchId =
      typeof req.query.branchId === 'string' && req.query.branchId.trim() !== ''
        ? req.query.branchId.trim()
        : undefined;
    const limit = Math.min(100, Math.max(1, Number(req.query.limit) || 40));

    const ownerBranches = await prisma.branch.findMany({
      where: { ownerId: req.user!.id },
      select: { id: true },
    });
    const allowedIds = ownerBranches.map((b) => b.id);
    if (branchId && !allowedIds.includes(branchId)) {
      throw new AppError(403, 'Branch does not belong to this owner');
    }

    const payments = await prisma.monthlyPayment.findMany({
      where: {
        branchId: branchId ? branchId : { in: allowedIds },
        status: 'PAID',
      },
      include: {
        client: { select: { id: true, fullName: true, cardNumber: true, faceImageKey: true } },
        branch: { select: { id: true, name: true, code: true } },
      },
      orderBy: { paidAt: 'desc' },
      take: limit,
    });

    res.json({
      payments: payments.map((p) => ({
        ...p,
        client: {
          ...p.client,
          faceImageUrl: p.client.faceImageKey ? `/api/media/faces/${p.client.id}` : null,
        },
      })),
    });
  } catch (err) {
    next(err);
  }
});

// ==========================================
// CLIENT ENDPOINTS
// ==========================================

paymentsRouter.get('/my', requireAuth, requireRole('CLIENT'), async (req, res, next) => {
  try {
    const now = new Date();
    const year = Number(req.query.year) || now.getFullYear();
    const month = Number(req.query.month) || now.getMonth() + 1;

    const client = await prisma.clientProfile.findUnique({
      where: { userId: req.user!.id },
      include: {
        branch: true,
        payments: {
          orderBy: [{ billingYear: 'desc' }, { billingMonth: 'desc' }],
        },
      },
    });
    if (!client) {
      throw new AppError(404, 'Client profile not found');
    }

    const paidPayments = client.payments.filter((p) => p.status === 'PAID');
    const paidKeys = new Set(paidPayments.map((p) => `${p.billingYear}-${p.billingMonth}`));
    const currentMonthPaid = paidKeys.has(`${year}-${month}`);
    const unpaidMonths = computeUnpaidMonths(client.joinDate, year, month, paidKeys);

    const yearMatrix = Array.from({ length: 12 }, (_, idx) => {
      const m = idx + 1;
      const p = paidPayments.find((item) => item.billingYear === year && item.billingMonth === m);
      return {
        year,
        month: m,
        label: MONTH_NAMES[m - 1].slice(0, 3),
        paid: Boolean(p),
        method: p?.method ?? null,
        amountLkr: p?.amountLkr ?? null,
        receiptNo: p?.receiptNo ?? null,
        paidAt: p?.paidAt ?? null,
      };
    });

    res.json({
      billingYear: year,
      billingMonth: month,
      currentMonthPaid,
      monthlyFeeLkr: client.monthlyFeeLkr,
      monthEndDueDay: client.branch.monthEndDueDay,
      unpaidMonths,
      yearMatrix,
      payments: client.payments,
      payhereSandbox: env.PAYHERE_SANDBOX,
    });
  } catch (err) {
    next(err);
  }
});

paymentsRouter.post(
  '/online/monthly/initiate',
  requireAuth,
  requireRole('CLIENT'),
  async (req, res, next) => {
    try {
      const data = initiateMonthlyOnlineSchema.parse(req.body);
      const client = await prisma.clientProfile.findUnique({
        where: { userId: req.user!.id },
        include: { branch: true, user: true },
      });
      if (!client) {
        throw new AppError(404, 'Client profile not found');
      }

      const existing = await prisma.monthlyPayment.findUnique({
        where: {
          clientId_billingYear_billingMonth: {
            clientId: client.id,
            billingYear: data.billingYear,
            billingMonth: data.billingMonth,
          },
        },
      });

      if (existing && existing.status === 'PAID') {
        throw new AppError(409, 'This month is already paid');
      }

      const orderId = `MONTHLY-${client.branch.code}-${data.billingYear}${String(data.billingMonth).padStart(2, '0')}-${crypto.randomBytes(3).toString('hex').toUpperCase()}`;
      const receiptNo = existing?.receiptNo || generateReceiptNumber('BLO');

      const payment = existing
        ? await prisma.monthlyPayment.update({
            where: { id: existing.id },
            data: {
              amountLkr: client.monthlyFeeLkr,
              method: 'ONLINE_PAYHERE',
              status: 'PENDING',
              payhereOrderId: orderId,
            },
          })
        : await prisma.monthlyPayment.create({
            data: {
              clientId: client.id,
              branchId: client.branchId,
              billingYear: data.billingYear,
              billingMonth: data.billingMonth,
              amountLkr: client.monthlyFeeLkr,
              method: 'ONLINE_PAYHERE',
              status: 'PENDING',
              receiptNo,
              payhereOrderId: orderId,
            },
          });

      const checkout = buildPayHereCheckoutPayload({
        orderId,
        items: `Body Labs Monthly Fee - ${MONTH_NAMES[data.billingMonth - 1]} ${data.billingYear} (${client.cardNumber})`,
        amountLkr: payment.amountLkr,
        fullName: client.fullName,
        email: client.user.email,
        phone: client.phone,
        address: client.branch.address,
      });

      await recordAuditLog({
        actorUserId: req.user!.id,
        action: 'ONLINE_MONTHLY_PAYMENT_INITIATED',
        entityType: 'MonthlyPayment',
        entityId: payment.id,
        metadata: { orderId, amountLkr: payment.amountLkr },
        ipAddress: extractClientIp(req),
      });

      res.status(201).json({
        paymentId: payment.id,
        orderId,
        checkout,
      });
    } catch (err) {
      next(err);
    }
  }
);

// ==========================================
// PAYHERE WEBHOOK & SANDBOX ENDPOINTS
// ==========================================

paymentsRouter.post('/payhere/notify', async (req, res, next) => {
  try {
    const body = req.body as Record<string, string>;
    const merchant_id = String(body.merchant_id ?? '');
    const order_id = String(body.order_id ?? '');
    const payment_id = String(body.payment_id ?? '');
    const payhere_amount = String(body.payhere_amount ?? '');
    const payhere_currency = String(body.payhere_currency ?? '');
    const status_code = String(body.status_code ?? '');
    const md5sig = String(body.md5sig ?? '');

    if (!merchant_id || !order_id || !payhere_amount || !payhere_currency || !status_code || !md5sig) {
      throw new AppError(400, 'Missing PayHere webhook fields');
    }

    const validSig = verifyPayHereWebhookSignature({
      merchant_id,
      order_id,
      payhere_amount,
      payhere_currency,
      status_code,
      md5sig,
    });

    if (!validSig) {
      await recordAuditLog({
        actorUserId: null,
        action: 'PAYHERE_INVALID_SIGNATURE',
        entityType: 'PaymentWebhook',
        entityId: order_id,
        metadata: { merchant_id, status_code },
        ipAddress: extractClientIp(req),
      });
      throw new AppError(403, 'Invalid PayHere webhook signature');
    }

    const result = await settlePayHereOrder({
      orderId: order_id,
      paymentId: payment_id || `PH-${Date.now()}`,
      amountFormatted: payhere_amount,
      currency: payhere_currency,
      statusCode: status_code,
      ipAddress: extractClientIp(req),
    });

    res.status(200).json({ received: true, ...result });
  } catch (err) {
    next(err);
  }
});

/**
 * Sandbox/Demo payment completion endpoint.
 * Strictly disabled in production mode (NODE_ENV === 'production' || !PAYHERE_SANDBOX).
 */
paymentsRouter.post(
  '/payhere/sandbox-confirm',
  requireAuth,
  requireRole('CLIENT'),
  async (req, res, next) => {
    try {
      if (env.NODE_ENV === 'production' || !env.PAYHERE_SANDBOX) {
        throw new AppError(403, 'Sandbox confirmation is disabled in production');
      }

      const { orderId, outcome } = sandboxConfirmSchema.parse(req.body);
      const client = await prisma.clientProfile.findUnique({ where: { userId: req.user!.id } });
      if (!client) {
        throw new AppError(404, 'Client profile not found');
      }

      let amountLkr = 0;
      if (orderId.startsWith('MONTHLY-')) {
        const payment = await prisma.monthlyPayment.findFirst({
          where: { payhereOrderId: orderId, clientId: client.id },
        });
        if (!payment) throw new AppError(404, 'Order not found for your account');
        amountLkr = payment.amountLkr;
      } else if (orderId.startsWith('COACH-')) {
        const booking = await prisma.coachBooking.findFirst({
          where: { payhereOrderId: orderId, clientId: client.id },
        });
        if (!booking) throw new AppError(404, 'Booking order not found for your account');
        amountLkr = booking.amountLkr;
      } else {
        throw new AppError(400, 'Unsupported order prefix');
      }

      const result = await settlePayHereOrder({
        orderId,
        paymentId: `SANDBOX-${crypto.randomBytes(4).toString('hex').toUpperCase()}`,
        amountFormatted: formatPayHereAmount(amountLkr),
        currency: env.PAYHERE_CURRENCY,
        statusCode: outcome === 'SUCCESS' ? '2' : '-2',
        ipAddress: extractClientIp(req),
      });

      res.json({
        sandbox: true,
        orderId,
        ...result,
      });
    } catch (err) {
      next(err);
    }
  }
);

paymentsRouter.get('/payhere/return', (_req, res) => {
  res.setHeader('Content-Type', 'text/html');
  res.send(`<!doctype html>
<html><body style="background:#050608;color:#fff;font-family:sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;text-align:center;">
<div><h1 style="color:#00E676;">Payment Submitted</h1><p style="color:#9BA3B4;">BODY LABS FITNESS NETWORK is verifying your payment. You may return to the app.</p></div>
</body></html>`);
});

paymentsRouter.get('/payhere/cancel', (_req, res) => {
  res.setHeader('Content-Type', 'text/html');
  res.send(`<!doctype html>
<html><body style="background:#050608;color:#fff;font-family:sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;text-align:center;">
<div><h1 style="color:#FF2424;">Payment Cancelled</h1><p style="color:#9BA3B4;">No charge was completed. You may close this window and retry anytime.</p></div>
</body></html>`);
});
