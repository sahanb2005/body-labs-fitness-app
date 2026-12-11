import crypto from 'crypto';
import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../../config/prisma.js';
import { extractClientIp, requireAuth, requireRole } from '../../middleware/auth.js';
import { AppError } from '../../middleware/errorHandler.js';
import { recordAuditLog } from '../../utils/audit.js';
import { deleteSecureImage, imageUploadMiddleware, saveSecureImage } from '../../utils/media.js';
import { buildPayHereCheckoutPayload } from '../../utils/payhere.js';

export const coachesRouter = Router();

const createCoachSchema = z.object({
  branchId: z.string().uuid(),
  name: z.string().trim().min(2).max(100),
  specialty: z.string().trim().min(2).max(120),
  bio: z.string().trim().min(5).max(600),
  experienceYears: z.coerce.number().int().min(0).max(50).default(3),
});

const createPackageSchema = z.object({
  title: z.string().trim().min(2).max(120),
  description: z.string().trim().min(5).max(600),
  sessionsCount: z.coerce.number().int().min(1).max(100).default(1),
  durationMinutes: z.coerce.number().int().min(15).max(240).default(60),
  priceLkr: z.coerce.number().int().min(500).max(1000000),
});

const createSlotsSchema = z.object({
  slots: z
    .array(
      z.object({
        slotDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'slotDate must be YYYY-MM-DD'),
        startTime: z.string().regex(/^\d{2}:\d{2}$/, 'startTime must be HH:mm'),
        endTime: z.string().regex(/^\d{2}:\d{2}$/, 'endTime must be HH:mm'),
      })
    )
    .min(1)
    .max(60),
});

const initiateBookingSchema = z.object({
  packageId: z.string().uuid(),
  slotId: z.string().uuid(),
  notes: z.string().trim().max(300).optional(),
});

const PENDING_BOOKING_TTL_MS = 15 * 60 * 1000; // 15 minutes

/**
 * Automatically releases coach slots that were locked by a PENDING_PAYMENT booking
 * when a client abandoned checkout / closed the app without completing payment.
 */
async function releaseExpiredPendingBookings(): Promise<void> {
  const cutoff = new Date(Date.now() - PENDING_BOOKING_TTL_MS);
  const expired = await prisma.coachBooking.findMany({
    where: {
      status: 'PENDING_PAYMENT',
      bookedAt: { lt: cutoff },
    },
    select: { id: true, slotId: true },
  });

  if (expired.length === 0) return;

  await prisma.$transaction([
    prisma.coachBooking.updateMany({
      where: { id: { in: expired.map((b) => b.id) }, status: 'PENDING_PAYMENT' },
      data: { status: 'CANCELLED', notes: 'Auto-cancelled: payment session expired' },
    }),
    prisma.coachSlot.updateMany({
      where: { id: { in: expired.map((b) => b.slotId) } },
      data: { isBooked: false },
    }),
  ]);
}

// ==========================================
// SHARED (OWNER + CLIENT) — LIST COACHES, PACKAGES & AVAILABLE SLOTS
// ==========================================

coachesRouter.get('/', requireAuth, async (req, res, next) => {
  try {
    await releaseExpiredPendingBookings();
    const todayIso = new Date().toISOString().slice(0, 10);
    let targetBranchIds: string[] = [];

    if (req.user!.role === 'OWNER') {
      const branches = await prisma.branch.findMany({
        where: { ownerId: req.user!.id, isActive: true },
        select: { id: true },
      });
      const allowed = branches.map((b) => b.id);
      const requestedBranch =
        typeof req.query.branchId === 'string' && req.query.branchId.trim() !== ''
          ? req.query.branchId.trim()
          : undefined;
      if (requestedBranch && !allowed.includes(requestedBranch)) {
        throw new AppError(403, 'Branch does not belong to this owner');
      }
      targetBranchIds = requestedBranch ? [requestedBranch] : allowed;
    } else {
      const client = await prisma.clientProfile.findUnique({
        where: { userId: req.user!.id },
        select: { branchId: true },
      });
      if (!client) throw new AppError(404, 'Client profile not found');
      targetBranchIds = [client.branchId];
    }

    const coaches = await prisma.coach.findMany({
      where: {
        branchId: { in: targetBranchIds },
        isActive: true,
      },
      include: {
        branch: { select: { id: true, name: true, code: true } },
        packages: {
          where: { isActive: true },
          orderBy: { priceLkr: 'asc' },
        },
        slots: {
          where: {
            slotDate: { gte: todayIso },
            ...(req.user!.role === 'CLIENT' ? { isBooked: false } : {}),
          },
          orderBy: [{ slotDate: 'asc' }, { startTime: 'asc' }],
        },
      },
      orderBy: { createdAt: 'desc' },
    });

    res.json({
      coaches: coaches.map((c) => ({
        ...c,
        photoUrl: c.photoKey ? `/api/media/coaches/${c.id}` : null,
      })),
    });
  } catch (err) {
    next(err);
  }
});

// ==========================================
// OWNER ENDPOINTS — MANAGE COACHES, PACKAGES, SLOTS & BOOKINGS
// ==========================================

coachesRouter.post(
  '/',
  requireAuth,
  requireRole('OWNER'),
  imageUploadMiddleware.single('photo'),
  async (req, res, next) => {
    let savedPhotoKey: string | null = null;
    try {
      const data = createCoachSchema.parse(req.body);
      const branch = await prisma.branch.findFirst({
        where: { id: data.branchId, ownerId: req.user!.id, isActive: true },
      });
      if (!branch) throw new AppError(404, 'Branch not found');

      if (req.file) {
        savedPhotoKey = await saveSecureImage(req.file.buffer, 'coaches');
      }

      const coach = await prisma.coach.create({
        data: {
          branchId: branch.id,
          name: data.name,
          specialty: data.specialty,
          bio: data.bio,
          experienceYears: data.experienceYears,
          photoKey: savedPhotoKey,
        },
        include: {
          branch: { select: { id: true, name: true, code: true } },
        },
      });

      await recordAuditLog({
        actorUserId: req.user!.id,
        action: 'COACH_CREATED',
        entityType: 'Coach',
        entityId: coach.id,
        metadata: { name: coach.name, branchId: branch.id },
        ipAddress: extractClientIp(req),
      });

      res.status(201).json({
        coach: {
          ...coach,
          photoUrl: coach.photoKey ? `/api/media/coaches/${coach.id}` : null,
        },
      });
    } catch (err) {
      if (savedPhotoKey) deleteSecureImage('coaches', savedPhotoKey);
      next(err);
    }
  }
);

coachesRouter.post(
  '/:coachId/packages',
  requireAuth,
  requireRole('OWNER'),
  async (req, res, next) => {
    try {
      const data = createPackageSchema.parse(req.body);
      const coach = await prisma.coach.findFirst({
        where: { id: String(req.params.coachId), branch: { ownerId: req.user!.id } },
      });
      if (!coach) throw new AppError(404, 'Coach not found');

      const pkg = await prisma.coachPackage.create({
        data: {
          coachId: coach.id,
          title: data.title,
          description: data.description,
          sessionsCount: data.sessionsCount,
          durationMinutes: data.durationMinutes,
          priceLkr: data.priceLkr,
        },
      });

      await recordAuditLog({
        actorUserId: req.user!.id,
        action: 'COACH_PACKAGE_CREATED',
        entityType: 'CoachPackage',
        entityId: pkg.id,
        metadata: { coachId: coach.id, title: pkg.title, priceLkr: pkg.priceLkr },
        ipAddress: extractClientIp(req),
      });

      res.status(201).json({ package: pkg });
    } catch (err) {
      next(err);
    }
  }
);

coachesRouter.post(
  '/:coachId/slots',
  requireAuth,
  requireRole('OWNER'),
  async (req, res, next) => {
    try {
      const data = createSlotsSchema.parse(req.body);
      const coach = await prisma.coach.findFirst({
        where: { id: String(req.params.coachId), branch: { ownerId: req.user!.id } },
      });
      if (!coach) throw new AppError(404, 'Coach not found');

      const createdSlots = [];
      for (const s of data.slots) {
        const existing = await prisma.coachSlot.findUnique({
          where: {
            coachId_slotDate_startTime: {
              coachId: coach.id,
              slotDate: s.slotDate,
              startTime: s.startTime,
            },
          },
        });
        if (!existing) {
          const created = await prisma.coachSlot.create({
            data: {
              coachId: coach.id,
              slotDate: s.slotDate,
              startTime: s.startTime,
              endTime: s.endTime,
            },
          });
          createdSlots.push(created);
        }
      }

      res.status(201).json({ slots: createdSlots });
    } catch (err) {
      next(err);
    }
  }
);

coachesRouter.delete(
  '/slots/:slotId',
  requireAuth,
  requireRole('OWNER'),
  async (req, res, next) => {
    try {
      const slot = await prisma.coachSlot.findFirst({
        where: {
          id: String(req.params.slotId),
          coach: { branch: { ownerId: req.user!.id } },
        },
      });
      if (!slot) throw new AppError(404, 'Slot not found');
      if (slot.isBooked) {
        throw new AppError(409, 'Cannot delete a slot that is already booked');
      }

      await prisma.coachSlot.delete({ where: { id: slot.id } });
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  }
);

coachesRouter.delete(
  '/:coachId',
  requireAuth,
  requireRole('OWNER'),
  async (req, res, next) => {
    try {
      const coach = await prisma.coach.findFirst({
        where: { id: String(req.params.coachId), branch: { ownerId: req.user!.id } },
      });
      if (!coach) throw new AppError(404, 'Coach not found');
      await prisma.coach.update({ where: { id: coach.id }, data: { isActive: false } });
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  }
);

coachesRouter.delete(
  '/packages/:packageId',
  requireAuth,
  requireRole('OWNER'),
  async (req, res, next) => {
    try {
      const pkg = await prisma.coachPackage.findFirst({
        where: { id: String(req.params.packageId), coach: { branch: { ownerId: req.user!.id } } },
      });
      if (!pkg) throw new AppError(404, 'Package not found');
      await prisma.coachPackage.update({ where: { id: pkg.id }, data: { isActive: false } });
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  }
);

coachesRouter.get(
  '/bookings',
  requireAuth,
  requireRole('OWNER'),
  async (req, res, next) => {
    try {
      const branchId =
        typeof req.query.branchId === 'string' && req.query.branchId.trim() !== ''
          ? req.query.branchId.trim()
          : undefined;

      const bookings = await prisma.coachBooking.findMany({
        where: {
          package: {
            coach: {
              branch: {
                ownerId: req.user!.id,
                ...(branchId ? { id: branchId } : {}),
              },
            },
          },
        },
        include: {
          client: { select: { id: true, fullName: true, cardNumber: true, phone: true, faceImageKey: true } },
          package: {
            include: {
              coach: { select: { id: true, name: true, specialty: true } },
            },
          },
          slot: true,
        },
        orderBy: { bookedAt: 'desc' },
      });

      res.json({
        bookings: bookings.map((b) => ({
          ...b,
          client: {
            ...b.client,
            faceImageUrl: b.client.faceImageKey ? `/api/media/faces/${b.client.id}` : null,
          },
        })),
      });
    } catch (err) {
      next(err);
    }
  }
);

// ==========================================
// CLIENT ENDPOINTS — BOOK COACH PACKAGE + AVAILABLE SLOT
// ==========================================

coachesRouter.post(
  '/bookings/initiate',
  requireAuth,
  requireRole('CLIENT'),
  async (req, res, next) => {
    try {
      await releaseExpiredPendingBookings();
      const data = initiateBookingSchema.parse(req.body);

      const client = await prisma.clientProfile.findUnique({
        where: { userId: req.user!.id },
        include: { branch: true, user: true },
      });
      if (!client) throw new AppError(404, 'Client profile not found');

      const pkg = await prisma.coachPackage.findFirst({
        where: {
          id: data.packageId,
          isActive: true,
          coach: { branchId: client.branchId, isActive: true },
        },
        include: { coach: true },
      });
      if (!pkg) {
        throw new AppError(404, 'Coach package not found for your branch');
      }

      const orderId = `COACH-${client.branch.code}-${crypto.randomBytes(4).toString('hex').toUpperCase()}`;

      // Atomic slot lock prevents race-condition double booking!
      const booking = await prisma.$transaction(async (tx) => {
        const updatedSlot = await tx.coachSlot.updateMany({
          where: {
            id: data.slotId,
            coachId: pkg.coachId,
            isBooked: false,
          },
          data: { isBooked: true },
        });

        if (updatedSlot.count === 0) {
          throw new AppError(409, 'This coach date/time slot is no longer available');
        }

        return tx.coachBooking.create({
          data: {
            clientId: client.id,
            packageId: pkg.id,
            slotId: data.slotId,
            amountLkr: pkg.priceLkr,
            paymentMethod: 'ONLINE_PAYHERE',
            status: 'PENDING_PAYMENT',
            payhereOrderId: orderId,
            notes: data.notes ?? null,
          },
          include: {
            package: { include: { coach: true } },
            slot: true,
          },
        });
      });

      const checkout = buildPayHereCheckoutPayload({
        orderId,
        items: `${pkg.title} with Coach ${pkg.coach.name} (${booking.slot.slotDate} ${booking.slot.startTime})`,
        amountLkr: pkg.priceLkr,
        fullName: client.fullName,
        email: client.user.email,
        phone: client.phone,
        address: client.branch.address,
      });

      await recordAuditLog({
        actorUserId: req.user!.id,
        action: 'COACH_BOOKING_INITIATED',
        entityType: 'CoachBooking',
        entityId: booking.id,
        metadata: { orderId, packageId: pkg.id, slotId: data.slotId, amountLkr: pkg.priceLkr },
        ipAddress: extractClientIp(req),
      });

      res.status(201).json({
        booking,
        orderId,
        checkout,
      });
    } catch (err) {
      next(err);
    }
  }
);

coachesRouter.post(
  '/bookings/:bookingId/cancel',
  requireAuth,
  requireRole('CLIENT'),
  async (req, res, next) => {
    try {
      const client = await prisma.clientProfile.findUnique({ where: { userId: req.user!.id } });
      if (!client) throw new AppError(404, 'Client profile not found');

      const booking = await prisma.coachBooking.findFirst({
        where: { id: String(req.params.bookingId), clientId: client.id },
      });
      if (!booking) throw new AppError(404, 'Booking not found');
      if (booking.status !== 'PENDING_PAYMENT') {
        throw new AppError(400, 'Only unpaid pending bookings can be cancelled online');
      }

      await prisma.$transaction([
        prisma.coachBooking.update({
          where: { id: booking.id },
          data: { status: 'CANCELLED' },
        }),
        prisma.coachSlot.update({
          where: { id: booking.slotId },
          data: { isBooked: false },
        }),
      ]);

      res.json({ cancelled: true });
    } catch (err) {
      next(err);
    }
  }
);

coachesRouter.get(
  '/bookings/my',
  requireAuth,
  requireRole('CLIENT'),
  async (req, res, next) => {
    try {
      const client = await prisma.clientProfile.findUnique({ where: { userId: req.user!.id } });
      if (!client) throw new AppError(404, 'Client profile not found');

      const bookings = await prisma.coachBooking.findMany({
        where: { clientId: client.id },
        include: {
          package: {
            include: {
              coach: { select: { id: true, name: true, specialty: true, photoKey: true } },
            },
          },
          slot: true,
        },
        orderBy: { bookedAt: 'desc' },
      });

      res.json({
        bookings: bookings.map((b) => ({
          ...b,
          package: {
            ...b.package,
            coach: {
              ...b.package.coach,
              photoUrl: b.package.coach.photoKey
                ? `/api/media/coaches/${b.package.coach.id}`
                : null,
            },
          },
        })),
      });
    } catch (err) {
      next(err);
    }
  }
);
