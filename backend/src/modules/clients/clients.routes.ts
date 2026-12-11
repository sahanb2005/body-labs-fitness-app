import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../../config/prisma.js';
import { extractClientIp, requireAuth, requireRole } from '../../middleware/auth.js';
import { AppError } from '../../middleware/errorHandler.js';
import { recordAuditLog } from '../../utils/audit.js';
import { deleteSecureImage, imageUploadMiddleware, saveSecureImage } from '../../utils/media.js';
import { generateTemporaryPassword, hashPassword } from '../../utils/password.js';

export const clientsRouter = Router();

const createClientSchema = z.object({
  branchId: z.string().uuid(),
  fullName: z.string().trim().min(2).max(100),
  phone: z.string().trim().min(7).max(20),
  cardNumber: z.string().trim().min(2).max(40).optional(),
  username: z
    .string()
    .trim()
    .min(3)
    .max(40)
    .regex(/^[a-zA-Z0-9._-]+$/)
    .optional(),
  password: z.string().min(6).max(128).optional(),
  email: z.string().trim().email().optional().or(z.literal('')),
  nicNumber: z.string().trim().max(30).optional(),
  emergencyContact: z.string().trim().max(60).optional(),
  monthlyFeeLkr: z.coerce.number().int().min(500).max(500000).optional(),
});

const updateClientSchema = z.object({
  fullName: z.string().trim().min(2).max(100).optional(),
  phone: z.string().trim().min(7).max(20).optional(),
  cardNumber: z.string().trim().min(2).max(40).optional(),
  nicNumber: z.string().trim().max(30).optional(),
  emergencyContact: z.string().trim().max(60).optional(),
  monthlyFeeLkr: z.coerce.number().int().min(500).max(500000).optional(),
  status: z.enum(['ACTIVE', 'PAUSED', 'INACTIVE']).optional(),
});

clientsRouter.use(requireAuth, requireRole('OWNER'));

async function generateUniqueCardNumber(branchId: string, branchCode: string): Promise<string> {
  const count = await prisma.clientProfile.count({ where: { branchId } });
  for (let offset = 1; offset <= 100; offset++) {
    const candidate = `BL-${branchCode.toUpperCase()}-${String(count + offset).padStart(4, '0')}`;
    const exists = await prisma.clientProfile.findUnique({ where: { cardNumber: candidate } });
    if (!exists) return candidate;
  }
  return `BL-${branchCode.toUpperCase()}-${Date.now().toString().slice(-5)}`;
}

async function generateUniqueUsername(fullName: string, cardNumber: string): Promise<string> {
  const slug = fullName
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '.')
    .replace(/^\.+|\.+$/g, '')
    .slice(0, 14);
  const suffix = cardNumber.replace(/[^a-zA-Z0-9]/g, '').toLowerCase().slice(-4);
  const base = `${slug || 'member'}.${suffix}`;

  const existing = await prisma.user.findUnique({ where: { username: base } });
  if (!existing) return base;

  return `${base}${Math.floor(10 + Math.random() * 89)}`;
}

function formatClientDetail(
  client: {
    id: string;
    userId: string;
    branchId: string;
    cardNumber: string;
    fullName: string;
    phone: string;
    nicNumber: string | null;
    emergencyContact: string | null;
    faceImageKey: string | null;
    monthlyFeeLkr: number;
    joinDate: Date;
    status: string;
    createdAt: Date;
    user: { username: string; email: string | null; mustChangePassword: boolean };
    branch: { id: string; name: string; code: string; monthEndDueDay: number };
    payments: Array<{
      id: string;
      billingYear: number;
      billingMonth: number;
      amountLkr: number;
      method: string;
      status: string;
      receiptNo: string;
      paidAt: Date | null;
      notes: string | null;
    }>;
  },
  year: number,
  month: number
) {
  const paidPayments = client.payments.filter((p) => p.status === 'PAID');
  const currentMonthPayment = paidPayments.find(
    (p) => p.billingYear === year && p.billingMonth === month
  );

  const yearMatrix = Array.from({ length: 12 }, (_, idx) => {
    const m = idx + 1;
    const payment = paidPayments.find((p) => p.billingYear === year && p.billingMonth === m);
    return {
      year,
      month: m,
      paid: Boolean(payment),
      paymentId: payment?.id ?? null,
      method: payment?.method ?? null,
      amountLkr: payment?.amountLkr ?? null,
      paidAt: payment?.paidAt ?? null,
      receiptNo: payment?.receiptNo ?? null,
    };
  });

  return {
    id: client.id,
    userId: client.userId,
    branchId: client.branchId,
    branch: client.branch,
    cardNumber: client.cardNumber,
    fullName: client.fullName,
    phone: client.phone,
    nicNumber: client.nicNumber,
    emergencyContact: client.emergencyContact,
    monthlyFeeLkr: client.monthlyFeeLkr,
    joinDate: client.joinDate,
    status: client.status,
    username: client.user.username,
    email: client.user.email,
    mustChangePassword: client.user.mustChangePassword,
    faceImageUrl: client.faceImageKey ? `/api/media/faces/${client.id}` : null,
    currentMonthPaid: Boolean(currentMonthPayment),
    currentMonthPayment: currentMonthPayment ?? null,
    yearMatrix,
    payments: client.payments,
  };
}

clientsRouter.post('/', imageUploadMiddleware.single('faceImage'), async (req, res, next) => {
  let savedFaceKey: string | null = null;
  try {
    const data = createClientSchema.parse(req.body);

    const branch = await prisma.branch.findFirst({
      where: { id: data.branchId, ownerId: req.user!.id, isActive: true },
    });
    if (!branch) {
      throw new AppError(404, 'Branch not found or not owned by you');
    }

    const cardNumber = data.cardNumber
      ? data.cardNumber.toUpperCase()
      : await generateUniqueCardNumber(branch.id, branch.code);

    const username = data.username
      ? data.username.toLowerCase()
      : await generateUniqueUsername(data.fullName, cardNumber);

    const temporaryPassword = data.password || generateTemporaryPassword();
    const passwordHash = hashPassword(temporaryPassword);

    if (req.file) {
      savedFaceKey = await saveSecureImage(req.file.buffer, 'faces');
    }

    const created = await prisma.$transaction(async (tx) => {
      const user = await tx.user.create({
        data: {
          username,
          email: data.email ? data.email.toLowerCase() : null,
          passwordHash,
          role: 'CLIENT',
          fullName: data.fullName,
          phone: data.phone,
          mustChangePassword: true,
        },
      });

      const client = await tx.clientProfile.create({
        data: {
          userId: user.id,
          branchId: branch.id,
          cardNumber,
          fullName: data.fullName,
          phone: data.phone,
          nicNumber: data.nicNumber || null,
          emergencyContact: data.emergencyContact || null,
          faceImageKey: savedFaceKey,
          monthlyFeeLkr: data.monthlyFeeLkr ?? branch.defaultMonthlyFeeLkr,
        },
        include: {
          branch: { select: { id: true, name: true, code: true, monthEndDueDay: true } },
          user: { select: { username: true, email: true, mustChangePassword: true } },
        },
      });

      return client;
    });

    await recordAuditLog({
      actorUserId: req.user!.id,
      action: 'CLIENT_REGISTERED',
      entityType: 'ClientProfile',
      entityId: created.id,
      metadata: {
        branchId: branch.id,
        cardNumber: created.cardNumber,
        username: created.user.username,
        hasFacePhoto: Boolean(savedFaceKey),
      },
      ipAddress: extractClientIp(req),
    });

    res.status(201).json({
      client: {
        ...created,
        username: created.user.username,
        email: created.user.email,
        faceImageUrl: created.faceImageKey ? `/api/media/faces/${created.id}` : null,
      },
      credentials: {
        username: created.user.username,
        temporaryPassword,
      },
    });
  } catch (err) {
    if (savedFaceKey) {
      deleteSecureImage('faces', savedFaceKey);
    }
    next(err);
  }
});

clientsRouter.get('/', async (req, res, next) => {
  try {
    const now = new Date();
    const year = Number(req.query.year) || now.getFullYear();
    const month = Number(req.query.month) || now.getMonth() + 1;
    const branchId =
      typeof req.query.branchId === 'string' && req.query.branchId.trim() !== ''
        ? req.query.branchId.trim()
        : undefined;
    const q = typeof req.query.q === 'string' ? req.query.q.trim().toLowerCase() : '';
    const status = typeof req.query.status === 'string' ? req.query.status.trim() : undefined;

    const ownerBranches = await prisma.branch.findMany({
      where: { ownerId: req.user!.id, isActive: true },
      select: { id: true },
    });
    const allowedIds = ownerBranches.map((b) => b.id);
    if (branchId && !allowedIds.includes(branchId)) {
      throw new AppError(403, 'Branch does not belong to this owner');
    }

    const clients = await prisma.clientProfile.findMany({
      where: {
        branchId: branchId ? branchId : { in: allowedIds },
        ...(status ? { status } : {}),
      },
      include: {
        branch: { select: { id: true, name: true, code: true, monthEndDueDay: true } },
        user: { select: { username: true, email: true, mustChangePassword: true } },
        payments: {
          where: { status: 'PAID' },
          orderBy: [{ billingYear: 'desc' }, { billingMonth: 'desc' }],
        },
      },
      orderBy: { createdAt: 'desc' },
    });

    let filtered = clients;
    if (q) {
      filtered = clients.filter(
        (c) =>
          c.cardNumber.toLowerCase().includes(q) ||
          c.fullName.toLowerCase().includes(q) ||
          c.phone.toLowerCase().includes(q) ||
          c.user.username.toLowerCase().includes(q)
      );
      // Prioritize exact or prefix cardNumber match at top for fast desk checkout
      filtered.sort((a, b) => {
        const aExact = a.cardNumber.toLowerCase() === q ? 0 : a.cardNumber.toLowerCase().startsWith(q) ? 1 : 2;
        const bExact = b.cardNumber.toLowerCase() === q ? 0 : b.cardNumber.toLowerCase().startsWith(q) ? 1 : 2;
        return aExact - bExact;
      });
    }

    res.json({
      billingYear: year,
      billingMonth: month,
      clients: filtered.map((c) => {
        const currentPaid = c.payments.find(
          (p) => p.billingYear === year && p.billingMonth === month
        );
        return {
          id: c.id,
          branchId: c.branchId,
          branch: c.branch,
          cardNumber: c.cardNumber,
          fullName: c.fullName,
          phone: c.phone,
          monthlyFeeLkr: c.monthlyFeeLkr,
          status: c.status,
          joinDate: c.joinDate,
          username: c.user.username,
          faceImageUrl: c.faceImageKey ? `/api/media/faces/${c.id}` : null,
          currentMonthPaid: Boolean(currentPaid),
          lastPayment: c.payments[0] ?? null,
          totalPaymentsCount: c.payments.length,
        };
      }),
    });
  } catch (err) {
    next(err);
  }
});

clientsRouter.get('/by-card/:cardNumber', async (req, res, next) => {
  try {
    const now = new Date();
    const year = Number(req.query.year) || now.getFullYear();
    const month = Number(req.query.month) || now.getMonth() + 1;
    const cardNumber = String(req.params.cardNumber).trim().toUpperCase();

    const client = await prisma.clientProfile.findFirst({
      where: {
        cardNumber,
        branch: { ownerId: req.user!.id },
      },
      include: {
        branch: { select: { id: true, name: true, code: true, monthEndDueDay: true } },
        user: { select: { username: true, email: true, mustChangePassword: true } },
        payments: {
          orderBy: [{ billingYear: 'desc' }, { billingMonth: 'desc' }],
        },
      },
    });

    if (!client) {
      throw new AppError(404, `No member found with card number ${cardNumber}`);
    }

    res.json({ client: formatClientDetail(client, year, month) });
  } catch (err) {
    next(err);
  }
});

clientsRouter.get('/:clientId', async (req, res, next) => {
  try {
    const now = new Date();
    const year = Number(req.query.year) || now.getFullYear();
    const month = Number(req.query.month) || now.getMonth() + 1;

    const client = await prisma.clientProfile.findFirst({
      where: {
        id: String(req.params.clientId),
        branch: { ownerId: req.user!.id },
      },
      include: {
        branch: { select: { id: true, name: true, code: true, monthEndDueDay: true } },
        user: { select: { username: true, email: true, mustChangePassword: true } },
        payments: {
          orderBy: [{ billingYear: 'desc' }, { billingMonth: 'desc' }],
        },
      },
    });

    if (!client) {
      throw new AppError(404, 'Client not found');
    }

    res.json({ client: formatClientDetail(client, year, month) });
  } catch (err) {
    next(err);
  }
});

clientsRouter.patch('/:clientId', async (req, res, next) => {
  try {
    const data = updateClientSchema.parse(req.body);
    const existing = await prisma.clientProfile.findFirst({
      where: { id: String(req.params.clientId), branch: { ownerId: req.user!.id } },
    });
    if (!existing) {
      throw new AppError(404, 'Client not found');
    }

    const updated = await prisma.clientProfile.update({
      where: { id: existing.id },
      data: {
        ...data,
        ...(data.cardNumber ? { cardNumber: data.cardNumber.toUpperCase() } : {}),
      },
    });

    await recordAuditLog({
      actorUserId: req.user!.id,
      action: 'CLIENT_UPDATED',
      entityType: 'ClientProfile',
      entityId: updated.id,
      ipAddress: extractClientIp(req),
    });

    res.json({
      client: {
        ...updated,
        faceImageUrl: updated.faceImageKey ? `/api/media/faces/${updated.id}` : null,
      },
    });
  } catch (err) {
    next(err);
  }
});

clientsRouter.post(
  '/:clientId/face',
  imageUploadMiddleware.single('faceImage'),
  async (req, res, next) => {
    try {
      if (!req.file) {
        throw new AppError(400, 'Please upload a faceImage file');
      }

      const existing = await prisma.clientProfile.findFirst({
        where: { id: String(req.params.clientId), branch: { ownerId: req.user!.id } },
      });
      if (!existing) {
        throw new AppError(404, 'Client not found');
      }

      const newKey = await saveSecureImage(req.file.buffer, 'faces');
      await prisma.clientProfile.update({
        where: { id: existing.id },
        data: { faceImageKey: newKey },
      });

      if (existing.faceImageKey) {
        deleteSecureImage('faces', existing.faceImageKey);
      }

      await recordAuditLog({
        actorUserId: req.user!.id,
        action: 'CLIENT_FACE_UPDATED',
        entityType: 'ClientProfile',
        entityId: existing.id,
        ipAddress: extractClientIp(req),
      });

      res.json({
        faceImageUrl: `/api/media/faces/${existing.id}`,
      });
    } catch (err) {
      next(err);
    }
  }
);

clientsRouter.post('/:clientId/reset-credentials', async (req, res, next) => {
  try {
    const existing = await prisma.clientProfile.findFirst({
      where: { id: String(req.params.clientId), branch: { ownerId: req.user!.id } },
      include: { user: true },
    });
    if (!existing) {
      throw new AppError(404, 'Client not found');
    }

    const temporaryPassword = generateTemporaryPassword();
    const passwordHash = hashPassword(temporaryPassword);

    await prisma.$transaction([
      prisma.user.update({
        where: { id: existing.userId },
        data: { passwordHash, mustChangePassword: true },
      }),
      prisma.refreshToken.updateMany({
        where: { userId: existing.userId, revokedAt: null },
        data: { revokedAt: new Date() },
      }),
    ]);

    await recordAuditLog({
      actorUserId: req.user!.id,
      action: 'CLIENT_PASSWORD_RESET',
      entityType: 'ClientProfile',
      entityId: existing.id,
      ipAddress: extractClientIp(req),
    });

    res.json({
      credentials: {
        username: existing.user.username,
        temporaryPassword,
      },
    });
  } catch (err) {
    next(err);
  }
});
