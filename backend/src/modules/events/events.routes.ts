import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../../config/prisma.js';
import { extractClientIp, requireAuth, requireRole } from '../../middleware/auth.js';
import { AppError } from '../../middleware/errorHandler.js';
import { recordAuditLog } from '../../utils/audit.js';
import { deleteSecureImage, imageUploadMiddleware, saveSecureImage } from '../../utils/media.js';

export const eventsRouter = Router();

const createEventSchema = z.object({
  branchId: z.string().uuid().optional().or(z.literal('')),
  title: z.string().trim().min(3).max(140),
  description: z.string().trim().min(5).max(1500),
  category: z
    .enum(['COMPETITION', 'CHALLENGE', 'WORKSHOP', 'SPECIAL_EVENT'])
    .default('SPECIAL_EVENT'),
  eventDate: z.string().datetime({ offset: true }).or(z.string().min(10)),
  location: z.string().trim().min(2).max(200),
  maxCapacity: z.coerce.number().int().min(1).max(5000).optional(),
});

eventsRouter.get('/', requireAuth, async (req, res, next) => {
  try {
    let ownerId: string;
    let clientId: string | null = null;
    let clientBranchId: string | null = null;

    if (req.user!.role === 'OWNER') {
      ownerId = req.user!.id;
    } else {
      const client = await prisma.clientProfile.findUnique({
        where: { userId: req.user!.id },
        include: { branch: { select: { id: true, ownerId: true } } },
      });
      if (!client) throw new AppError(404, 'Client profile not found');
      ownerId = client.branch.ownerId;
      clientId = client.id;
      clientBranchId = client.branchId;
    }

    const branchIdFilter =
      req.user!.role === 'OWNER' &&
      typeof req.query.branchId === 'string' &&
      req.query.branchId.trim() !== ''
        ? req.query.branchId.trim()
        : undefined;

    const events = await prisma.gymEvent.findMany({
      where: {
        ownerId,
        isActive: true,
        ...(req.user!.role === 'CLIENT'
          ? { OR: [{ branchId: clientBranchId }, { branchId: null }] }
          : branchIdFilter
            ? { OR: [{ branchId: branchIdFilter }, { branchId: null }] }
            : {}),
      },
      include: {
        branch: { select: { id: true, name: true, code: true } },
        rsvps: {
          where: { status: 'GOING' },
          select: { clientId: true },
        },
      },
      orderBy: { eventDate: 'asc' },
    });

    res.json({
      events: events.map((e) => ({
        id: e.id,
        title: e.title,
        description: e.description,
        category: e.category,
        eventDate: e.eventDate,
        location: e.location,
        maxCapacity: e.maxCapacity,
        branch: e.branch,
        isNetworkWide: e.branchId === null,
        bannerUrl: e.bannerKey ? `/api/media/events/${e.id}` : null,
        rsvpCount: e.rsvps.length,
        isGoing: clientId ? e.rsvps.some((r) => r.clientId === clientId) : false,
        createdAt: e.createdAt,
      })),
    });
  } catch (err) {
    next(err);
  }
});

eventsRouter.post(
  '/',
  requireAuth,
  requireRole('OWNER'),
  imageUploadMiddleware.single('banner'),
  async (req, res, next) => {
    let savedBannerKey: string | null = null;
    try {
      const data = createEventSchema.parse(req.body);
      let branchId: string | null = null;

      if (data.branchId && data.branchId.trim() !== '') {
        const branch = await prisma.branch.findFirst({
          where: { id: data.branchId, ownerId: req.user!.id, isActive: true },
        });
        if (!branch) throw new AppError(404, 'Branch not found');
        branchId = branch.id;
      }

      const parsedDate = new Date(data.eventDate);
      if (Number.isNaN(parsedDate.getTime())) {
        throw new AppError(400, 'Invalid eventDate format');
      }

      if (req.file) {
        savedBannerKey = await saveSecureImage(req.file.buffer, 'events');
      }

      const event = await prisma.gymEvent.create({
        data: {
          ownerId: req.user!.id,
          branchId,
          title: data.title,
          description: data.description,
          category: data.category,
          eventDate: parsedDate,
          location: data.location,
          maxCapacity: data.maxCapacity ?? null,
          bannerKey: savedBannerKey,
        },
        include: {
          branch: { select: { id: true, name: true, code: true } },
        },
      });

      await recordAuditLog({
        actorUserId: req.user!.id,
        action: 'EVENT_CREATED',
        entityType: 'GymEvent',
        entityId: event.id,
        metadata: { title: event.title, branchId },
        ipAddress: extractClientIp(req),
      });

      res.status(201).json({
        event: {
          ...event,
          bannerUrl: event.bannerKey ? `/api/media/events/${event.id}` : null,
          rsvpCount: 0,
        },
      });
    } catch (err) {
      if (savedBannerKey) deleteSecureImage('events', savedBannerKey);
      next(err);
    }
  }
);

eventsRouter.delete('/:eventId', requireAuth, requireRole('OWNER'), async (req, res, next) => {
  try {
    const existing = await prisma.gymEvent.findFirst({
      where: { id: String(req.params.eventId), ownerId: req.user!.id },
    });
    if (!existing) throw new AppError(404, 'Event not found');

    await prisma.gymEvent.update({
      where: { id: existing.id },
      data: { isActive: false },
    });

    res.json({ deleted: true });
  } catch (err) {
    next(err);
  }
});

eventsRouter.post('/:eventId/rsvp', requireAuth, requireRole('CLIENT'), async (req, res, next) => {
  try {
    const client = await prisma.clientProfile.findUnique({
      where: { userId: req.user!.id },
      include: { branch: true },
    });
    if (!client) throw new AppError(404, 'Client profile not found');

    const event = await prisma.gymEvent.findFirst({
      where: {
        id: String(req.params.eventId),
        ownerId: client.branch.ownerId,
        isActive: true,
        OR: [{ branchId: client.branchId }, { branchId: null }],
      },
    });
    if (!event) throw new AppError(404, 'Event not found');

    const existing = await prisma.eventRsvp.findUnique({
      where: { eventId_clientId: { eventId: event.id, clientId: client.id } },
    });

    const nextStatus = existing?.status === 'GOING' ? 'CANCELLED' : 'GOING';

    if (nextStatus === 'GOING' && event.maxCapacity) {
      const goingCount = await prisma.eventRsvp.count({
        where: { eventId: event.id, status: 'GOING' },
      });
      if (goingCount >= event.maxCapacity) {
        throw new AppError(409, 'This event has reached maximum capacity');
      }
    }

    const rsvp = existing
      ? await prisma.eventRsvp.update({
          where: { id: existing.id },
          data: { status: nextStatus },
        })
      : await prisma.eventRsvp.create({
          data: {
            eventId: event.id,
            clientId: client.id,
            status: 'GOING',
          },
        });

    const rsvpCount = await prisma.eventRsvp.count({
      where: { eventId: event.id, status: 'GOING' },
    });

    res.json({
      isGoing: rsvp.status === 'GOING',
      rsvpCount,
    });
  } catch (err) {
    next(err);
  }
});
