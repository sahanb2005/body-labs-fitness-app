import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../../config/prisma.js';
import { extractClientIp, requireAuth, requireRole } from '../../middleware/auth.js';
import { AppError } from '../../middleware/errorHandler.js';
import { recordAuditLog } from '../../utils/audit.js';

export const branchesRouter = Router();

const createBranchSchema = z.object({
  name: z.string().trim().min(2).max(100),
  code: z
    .string()
    .trim()
    .min(2)
    .max(10)
    .regex(/^[A-Za-z0-9]+$/, 'Branch code must be alphanumeric'),
  address: z.string().trim().min(3).max(200),
  phone: z.string().trim().min(7).max(20),
  defaultMonthlyFeeLkr: z.coerce.number().int().min(500).max(500000).default(6500),
  monthEndDueDay: z.coerce.number().int().min(1).max(31).default(28),
});

const updateBranchSchema = createBranchSchema.partial();

branchesRouter.use(requireAuth, requireRole('OWNER'));

branchesRouter.get('/', async (req, res, next) => {
  try {
    const now = new Date();
    const year = Number(req.query.year) || now.getFullYear();
    const month = Number(req.query.month) || now.getMonth() + 1;

    const branches = await prisma.branch.findMany({
      where: { ownerId: req.user!.id, isActive: true },
      orderBy: { createdAt: 'asc' },
      include: {
        _count: {
          select: {
            clients: { where: { status: 'ACTIVE' } },
            coaches: { where: { isActive: true } },
          },
        },
        payments: {
          where: { billingYear: year, billingMonth: month, status: 'PAID' },
          select: { amountLkr: true, clientId: true },
        },
      },
    });

    const enriched = branches.map((b) => {
      const paidClientIds = new Set(b.payments.map((p) => p.clientId));
      const revenueLkr = b.payments.reduce((sum, p) => sum + p.amountLkr, 0);
      const activeClients = b._count.clients;
      const paidCount = paidClientIds.size;
      const unpaidCount = Math.max(0, activeClients - paidCount);

      return {
        id: b.id,
        name: b.name,
        code: b.code,
        address: b.address,
        phone: b.phone,
        defaultMonthlyFeeLkr: b.defaultMonthlyFeeLkr,
        monthEndDueDay: b.monthEndDueDay,
        createdAt: b.createdAt,
        stats: {
          activeClients,
          coachesCount: b._count.coaches,
          paidCount,
          unpaidCount,
          revenueLkr,
        },
      };
    });

    res.json({ branches: enriched, billingYear: year, billingMonth: month });
  } catch (err) {
    next(err);
  }
});

branchesRouter.post('/', async (req, res, next) => {
  try {
    const data = createBranchSchema.parse(req.body);
    const branch = await prisma.branch.create({
      data: {
        ownerId: req.user!.id,
        name: data.name,
        code: data.code.toUpperCase(),
        address: data.address,
        phone: data.phone,
        defaultMonthlyFeeLkr: data.defaultMonthlyFeeLkr,
        monthEndDueDay: data.monthEndDueDay,
      },
    });

    await recordAuditLog({
      actorUserId: req.user!.id,
      action: 'BRANCH_CREATED',
      entityType: 'Branch',
      entityId: branch.id,
      metadata: { code: branch.code, name: branch.name },
      ipAddress: extractClientIp(req),
    });

    res.status(201).json({ branch });
  } catch (err) {
    next(err);
  }
});

branchesRouter.patch('/:branchId', async (req, res, next) => {
  try {
    const data = updateBranchSchema.parse(req.body);
    const existing = await prisma.branch.findFirst({
      where: { id: String(req.params.branchId), ownerId: req.user!.id },
    });
    if (!existing) {
      throw new AppError(404, 'Branch not found');
    }

    const branch = await prisma.branch.update({
      where: { id: existing.id },
      data: {
        ...data,
        ...(data.code ? { code: data.code.toUpperCase() } : {}),
      },
    });

    await recordAuditLog({
      actorUserId: req.user!.id,
      action: 'BRANCH_UPDATED',
      entityType: 'Branch',
      entityId: branch.id,
      ipAddress: extractClientIp(req),
    });

    res.json({ branch });
  } catch (err) {
    next(err);
  }
});

branchesRouter.get('/dashboard', async (req, res, next) => {
  try {
    const now = new Date();
    const year = Number(req.query.year) || now.getFullYear();
    const month = Number(req.query.month) || now.getMonth() + 1;
    const branchIdFilter =
      typeof req.query.branchId === 'string' && req.query.branchId.trim() !== ''
        ? req.query.branchId.trim()
        : undefined;

    const ownerBranches = await prisma.branch.findMany({
      where: { ownerId: req.user!.id, isActive: true },
    });

    const allowedBranchIds = ownerBranches.map((b) => b.id);
    if (branchIdFilter && !allowedBranchIds.includes(branchIdFilter)) {
      throw new AppError(403, 'Branch does not belong to this owner');
    }

    const targetBranchIds = branchIdFilter ? [branchIdFilter] : allowedBranchIds;

    const [activeClients, payments, confirmedBookings, upcomingEvents] = await Promise.all([
      prisma.clientProfile.findMany({
        where: { branchId: { in: targetBranchIds }, status: 'ACTIVE' },
        select: { id: true, monthlyFeeLkr: true, branchId: true, joinDate: true },
      }),
      prisma.monthlyPayment.findMany({
        where: {
          branchId: { in: targetBranchIds },
          billingYear: year,
          billingMonth: month,
          status: 'PAID',
        },
        include: {
          client: { select: { id: true, fullName: true, cardNumber: true, faceImageKey: true } },
          branch: { select: { name: true, code: true } },
        },
        orderBy: { paidAt: 'desc' },
      }),
      prisma.coachBooking.count({
        where: {
          status: 'CONFIRMED',
          package: { coach: { branchId: { in: targetBranchIds } } },
        },
      }),
      prisma.gymEvent.count({
        where: {
          ownerId: req.user!.id,
          isActive: true,
          eventDate: { gte: now },
          ...(branchIdFilter ? { OR: [{ branchId: branchIdFilter }, { branchId: null }] } : {}),
        },
      }),
    ]);

    const paidSet = new Set(payments.map((p) => p.clientId));
    const totalRevenueLkr = payments.reduce((sum, p) => sum + p.amountLkr, 0);
    const cashLkr = payments
      .filter((p) => p.method === 'CASH')
      .reduce((sum, p) => sum + p.amountLkr, 0);
    const cardLkr = payments
      .filter((p) => p.method === 'CARD')
      .reduce((sum, p) => sum + p.amountLkr, 0);
    const onlineLkr = payments
      .filter((p) => p.method === 'ONLINE_PAYHERE')
      .reduce((sum, p) => sum + p.amountLkr, 0);

    const unpaidClients = activeClients.filter((c) => !paidSet.has(c.id));
    const pendingRevenueLkr = unpaidClients.reduce((sum, c) => sum + c.monthlyFeeLkr, 0);

    res.json({
      billingYear: year,
      billingMonth: month,
      branchesCount: ownerBranches.length,
      kpis: {
        activeClients: activeClients.length,
        paidCount: paidSet.size,
        unpaidCount: unpaidClients.length,
        collectionRatePercent:
          activeClients.length > 0
            ? Math.round((paidSet.size / activeClients.length) * 100)
            : 0,
        totalRevenueLkr,
        pendingRevenueLkr,
        methodBreakdown: {
          cashLkr,
          cardLkr,
          onlineLkr,
        },
        confirmedCoachBookings: confirmedBookings,
        upcomingEvents,
      },
      recentPayments: payments.slice(0, 8).map((p) => ({
        id: p.id,
        receiptNo: p.receiptNo,
        amountLkr: p.amountLkr,
        method: p.method,
        paidAt: p.paidAt,
        billingYear: p.billingYear,
        billingMonth: p.billingMonth,
        branchCode: p.branch.code,
        client: {
          id: p.client.id,
          fullName: p.client.fullName,
          cardNumber: p.client.cardNumber,
          faceImageUrl: p.client.faceImageKey ? `/api/media/faces/${p.client.id}` : null,
        },
      })),
    });
  } catch (err) {
    next(err);
  }
});
