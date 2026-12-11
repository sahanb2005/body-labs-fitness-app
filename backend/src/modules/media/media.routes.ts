import { Router } from 'express';
import { prisma } from '../../config/prisma.js';
import { requireAuth } from '../../middleware/auth.js';
import { AppError } from '../../middleware/errorHandler.js';
import { resolveSafeMediaPath } from '../../utils/media.js';

export const mediaRouter = Router();

// All media endpoints require valid JWT auth and strict tenant/owner verification
mediaRouter.use(requireAuth);

mediaRouter.get('/faces/:clientId', async (req, res, next) => {
  try {
    const client = await prisma.clientProfile.findUnique({
      where: { id: String(req.params.clientId) },
      include: { branch: { select: { ownerId: true } } },
    });
    if (!client || !client.faceImageKey) {
      throw new AppError(404, 'Face photo not found');
    }

    const isOwner = req.user!.role === 'OWNER' && client.branch.ownerId === req.user!.id;
    const isSelf = req.user!.role === 'CLIENT' && client.userId === req.user!.id;
    if (!isOwner && !isSelf) {
      throw new AppError(403, 'Not authorized to view this face image');
    }

    const filePath = resolveSafeMediaPath('faces', client.faceImageKey);
    if (!filePath) {
      throw new AppError(404, 'Face photo file missing');
    }

    res.setHeader('Content-Type', 'image/webp');
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.sendFile(filePath);
  } catch (err) {
    next(err);
  }
});

mediaRouter.get('/coaches/:coachId', async (req, res, next) => {
  try {
    const coach = await prisma.coach.findUnique({
      where: { id: String(req.params.coachId) },
      include: { branch: { select: { id: true, ownerId: true } } },
    });
    if (!coach || !coach.photoKey) {
      throw new AppError(404, 'Coach photo not found');
    }

    if (req.user!.role === 'OWNER') {
      if (coach.branch.ownerId !== req.user!.id) {
        throw new AppError(403, 'Not authorized');
      }
    } else {
      const client = await prisma.clientProfile.findUnique({
        where: { userId: req.user!.id },
        select: { branchId: true },
      });
      if (!client || client.branchId !== coach.branchId) {
        throw new AppError(403, 'Not authorized');
      }
    }

    const filePath = resolveSafeMediaPath('coaches', coach.photoKey);
    if (!filePath) throw new AppError(404, 'Coach photo missing');

    res.setHeader('Content-Type', 'image/webp');
    res.setHeader('Cache-Control', 'private, max-age=600');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.sendFile(filePath);
  } catch (err) {
    next(err);
  }
});

mediaRouter.get('/events/:eventId', async (req, res, next) => {
  try {
    const event = await prisma.gymEvent.findUnique({
      where: { id: String(req.params.eventId) },
    });
    if (!event || !event.bannerKey) {
      throw new AppError(404, 'Event banner not found');
    }

    if (req.user!.role === 'OWNER') {
      if (event.ownerId !== req.user!.id) throw new AppError(403, 'Not authorized');
    } else {
      const client = await prisma.clientProfile.findUnique({
        where: { userId: req.user!.id },
        include: { branch: { select: { ownerId: true } } },
      });
      if (!client || client.branch.ownerId !== event.ownerId) {
        throw new AppError(403, 'Not authorized');
      }
    }

    const filePath = resolveSafeMediaPath('events', event.bannerKey);
    if (!filePath) throw new AppError(404, 'Event banner missing');

    res.setHeader('Content-Type', 'image/webp');
    res.setHeader('Cache-Control', 'private, max-age=600');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.sendFile(filePath);
  } catch (err) {
    next(err);
  }
});
