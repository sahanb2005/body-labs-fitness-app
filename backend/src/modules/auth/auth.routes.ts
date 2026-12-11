import crypto from 'crypto';
import { Router } from 'express';
import rateLimit from 'express-rate-limit';
import { z } from 'zod';
import { prisma } from '../../config/prisma.js';
import { extractClientIp, requireAuth } from '../../middleware/auth.js';
import { AppError } from '../../middleware/errorHandler.js';
import { recordAuditLog } from '../../utils/audit.js';
import {
  generateOpaqueRefreshToken,
  hashRefreshToken,
  refreshTokenExpiryDate,
  signAccessToken,
  UserRole,
} from '../../utils/jwt.js';
import { deleteSecureImage } from '../../utils/media.js';
import { hashPassword, verifyPassword } from '../../utils/password.js';

export const authRouter = Router();

const authRateLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 15,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many authentication attempts. Please try again in 15 minutes.' },
});

const registerOwnerSchema = z.object({
  fullName: z.string().trim().min(2).max(100),
  username: z
    .string()
    .trim()
    .min(3)
    .max(40)
    .regex(/^[a-zA-Z0-9._-]+$/, 'Username may contain letters, numbers, dots, underscores, hyphens'),
  email: z.string().trim().email().optional(),
  phone: z.string().trim().min(7).max(20).optional(),
  password: z
    .string()
    .min(8, 'Password must be at least 8 characters')
    .max(128),
  initialBranch: z
    .object({
      name: z.string().trim().min(2).max(100),
      code: z
        .string()
        .trim()
        .min(2)
        .max(10)
        .regex(/^[A-Za-z0-9]+$/),
      address: z.string().trim().min(3).max(200),
      phone: z.string().trim().min(7).max(20),
      defaultMonthlyFeeLkr: z.coerce.number().int().min(500).max(500000).default(6500),
      monthEndDueDay: z.coerce.number().int().min(1).max(31).default(28),
    })
    .optional(),
});

const loginSchema = z.object({
  identifier: z.string().trim().min(2).max(100), // username or email
  password: z.string().min(1).max(128),
});

const refreshSchema = z.object({
  refreshToken: z.string().min(20),
});

const changePasswordSchema = z.object({
  currentPassword: z.string().min(1).max(128),
  newPassword: z.string().min(8, 'New password must be at least 8 characters').max(128),
});

const deleteAccountSchema = z.object({
  password: z.string().min(1).max(128),
});

async function issueTokenPair(user: { id: string; username: string; role: string }) {
  const accessToken = signAccessToken({
    sub: user.id,
    username: user.username,
    role: user.role as UserRole,
  });

  const refreshToken = generateOpaqueRefreshToken();
  const tokenHash = hashRefreshToken(refreshToken);
  const familyId = crypto.randomUUID();

  await prisma.refreshToken.create({
    data: {
      userId: user.id,
      familyId,
      tokenHash,
      expiresAt: refreshTokenExpiryDate(),
    },
  });

  return { accessToken, refreshToken };
}

authRouter.post('/register-owner', authRateLimiter, async (req, res, next) => {
  try {
    const data = registerOwnerSchema.parse(req.body);
    const normalizedUsername = data.username.toLowerCase();
    const normalizedEmail = data.email?.toLowerCase();

    const passwordHash = hashPassword(data.password);

    const result = await prisma.$transaction(async (tx) => {
      const user = await tx.user.create({
        data: {
          fullName: data.fullName,
          username: normalizedUsername,
          email: normalizedEmail ?? null,
          phone: data.phone ?? null,
          passwordHash,
          role: 'OWNER',
          mustChangePassword: false,
        },
        select: {
          id: true,
          username: true,
          email: true,
          fullName: true,
          phone: true,
          role: true,
          mustChangePassword: true,
        },
      });

      let branch = null;
      if (data.initialBranch) {
        branch = await tx.branch.create({
          data: {
            ownerId: user.id,
            name: data.initialBranch.name,
            code: data.initialBranch.code.toUpperCase(),
            address: data.initialBranch.address,
            phone: data.initialBranch.phone,
            defaultMonthlyFeeLkr: data.initialBranch.defaultMonthlyFeeLkr,
            monthEndDueDay: data.initialBranch.monthEndDueDay,
          },
        });
      }

      return { user, branch };
    });

    const tokens = await issueTokenPair(result.user);

    await recordAuditLog({
      actorUserId: result.user.id,
      action: 'OWNER_REGISTERED',
      entityType: 'User',
      entityId: result.user.id,
      metadata: { username: result.user.username, hasInitialBranch: !!result.branch },
      ipAddress: extractClientIp(req),
    });

    res.status(201).json({
      user: result.user,
      branch: result.branch,
      ...tokens,
    });
  } catch (err) {
    next(err);
  }
});

authRouter.post('/login', authRateLimiter, async (req, res, next) => {
  try {
    const data = loginSchema.parse(req.body);
    const normalized = data.identifier.toLowerCase();

    const user = await prisma.user.findFirst({
      where: {
        OR: [{ username: normalized }, { email: normalized }],
      },
      include: {
        clientProfile: {
          include: {
            branch: true,
          },
        },
        ownedBranches: {
          where: { isActive: true },
          orderBy: { createdAt: 'asc' },
        },
      },
    });

    if (!user || !user.isActive || !verifyPassword(data.password, user.passwordHash)) {
      await recordAuditLog({
        actorUserId: user?.id ?? null,
        action: 'LOGIN_FAILED',
        entityType: 'User',
        entityId: user?.id ?? null,
        metadata: { identifier: normalized },
        ipAddress: extractClientIp(req),
      });
      throw new AppError(401, 'Invalid username or password');
    }

    const tokens = await issueTokenPair(user);

    await recordAuditLog({
      actorUserId: user.id,
      action: 'LOGIN_SUCCESS',
      entityType: 'User',
      entityId: user.id,
      metadata: { role: user.role },
      ipAddress: extractClientIp(req),
    });

    res.json({
      user: {
        id: user.id,
        username: user.username,
        email: user.email,
        fullName: user.fullName,
        phone: user.phone,
        role: user.role,
        mustChangePassword: user.mustChangePassword,
      },
      ownedBranches: user.role === 'OWNER' ? user.ownedBranches : undefined,
      clientProfile:
        user.role === 'CLIENT' && user.clientProfile
          ? {
              ...user.clientProfile,
              faceImageUrl: user.clientProfile.faceImageKey
                ? `/api/media/faces/${user.clientProfile.id}`
                : null,
            }
          : undefined,
      ...tokens,
    });
  } catch (err) {
    next(err);
  }
});

authRouter.post('/refresh', async (req, res, next) => {
  try {
    const { refreshToken } = refreshSchema.parse(req.body);
    const tokenHash = hashRefreshToken(refreshToken);

    const stored = await prisma.refreshToken.findUnique({
      where: { tokenHash },
      include: { user: true },
    });

    if (!stored) {
      throw new AppError(401, 'Invalid refresh token');
    }

    // Reuse detection: if an already-revoked refresh token is presented, revoke the entire family!
    if (stored.revokedAt) {
      await prisma.refreshToken.updateMany({
        where: { familyId: stored.familyId, revokedAt: null },
        data: { revokedAt: new Date() },
      });

      await recordAuditLog({
        actorUserId: stored.userId,
        action: 'REFRESH_TOKEN_REUSE_DETECTED',
        entityType: 'RefreshToken',
        entityId: stored.id,
        metadata: { familyId: stored.familyId },
        ipAddress: extractClientIp(req),
      });

      throw new AppError(401, 'Session compromised or expired. Please log in again.');
    }

    if (stored.expiresAt < new Date() || !stored.user.isActive) {
      throw new AppError(401, 'Refresh token expired');
    }

    const nextRefreshToken = generateOpaqueRefreshToken();
    const nextTokenHash = hashRefreshToken(nextRefreshToken);

    await prisma.$transaction([
      prisma.refreshToken.update({
        where: { id: stored.id },
        data: {
          revokedAt: new Date(),
          replacedByHash: nextTokenHash,
        },
      }),
      prisma.refreshToken.create({
        data: {
          userId: stored.userId,
          familyId: stored.familyId,
          tokenHash: nextTokenHash,
          expiresAt: refreshTokenExpiryDate(),
        },
      }),
    ]);

    const accessToken = signAccessToken({
      sub: stored.user.id,
      username: stored.user.username,
      role: stored.user.role as UserRole,
    });

    res.json({
      accessToken,
      refreshToken: nextRefreshToken,
    });
  } catch (err) {
    next(err);
  }
});

authRouter.post('/logout', async (req, res, next) => {
  try {
    const parsed = refreshSchema.safeParse(req.body);
    if (parsed.success) {
      const tokenHash = hashRefreshToken(parsed.data.refreshToken);
      await prisma.refreshToken.updateMany({
        where: { tokenHash, revokedAt: null },
        data: { revokedAt: new Date() },
      });
    }
    res.json({ message: 'Logged out successfully' });
  } catch (err) {
    next(err);
  }
});

authRouter.post('/change-password', requireAuth, async (req, res, next) => {
  try {
    const data = changePasswordSchema.parse(req.body);
    const user = await prisma.user.findUnique({ where: { id: req.user!.id } });
    if (!user) {
      throw new AppError(404, 'User not found');
    }

    if (!verifyPassword(data.currentPassword, user.passwordHash)) {
      throw new AppError(400, 'Current password is incorrect');
    }

    const newHash = hashPassword(data.newPassword);

    await prisma.$transaction([
      prisma.user.update({
        where: { id: user.id },
        data: { passwordHash: newHash, mustChangePassword: false },
      }),
      // Revoke all existing sessions upon password change
      prisma.refreshToken.updateMany({
        where: { userId: user.id, revokedAt: null },
        data: { revokedAt: new Date() },
      }),
    ]);

    const tokens = await issueTokenPair(user);

    await recordAuditLog({
      actorUserId: user.id,
      action: 'PASSWORD_CHANGED',
      entityType: 'User',
      entityId: user.id,
      ipAddress: extractClientIp(req),
    });

    res.json({
      message: 'Password updated successfully',
      ...tokens,
    });
  } catch (err) {
    next(err);
  }
});

authRouter.get('/me', requireAuth, async (req, res, next) => {
  try {
    const user = await prisma.user.findUnique({
      where: { id: req.user!.id },
      select: {
        id: true,
        username: true,
        email: true,
        fullName: true,
        phone: true,
        role: true,
        mustChangePassword: true,
        createdAt: true,
        ownedBranches: {
          where: { isActive: true },
          orderBy: { createdAt: 'asc' },
        },
        clientProfile: {
          include: {
            branch: true,
          },
        },
      },
    });

    if (!user) {
      throw new AppError(404, 'User not found');
    }

    res.json({
      user: {
        id: user.id,
        username: user.username,
        email: user.email,
        fullName: user.fullName,
        phone: user.phone,
        role: user.role,
        mustChangePassword: user.mustChangePassword,
        createdAt: user.createdAt,
      },
      ownedBranches: user.role === 'OWNER' ? user.ownedBranches : undefined,
      clientProfile:
        user.role === 'CLIENT' && user.clientProfile
          ? {
              ...user.clientProfile,
              faceImageUrl: user.clientProfile.faceImageKey
                ? `/api/media/faces/${user.clientProfile.id}`
                : null,
            }
          : undefined,
    });
  } catch (err) {
    next(err);
  }
});

// App Store & Google Play Compliance: authenticated self-service account deactivation/deletion
authRouter.delete('/account', requireAuth, async (req, res, next) => {
  try {
    const { password } = deleteAccountSchema.parse(req.body);
    const user = await prisma.user.findUnique({
      where: { id: req.user!.id },
      include: { clientProfile: true },
    });
    if (!user) throw new AppError(404, 'User not found');

    if (!verifyPassword(password, user.passwordHash)) {
      throw new AppError(400, 'Password is incorrect');
    }

    const faceKeyToRemove = user.clientProfile?.faceImageKey ?? null;

    await prisma.$transaction(async (tx) => {
      await tx.refreshToken.updateMany({
        where: { userId: user.id, revokedAt: null },
        data: { revokedAt: new Date() },
      });

      if (user.clientProfile) {
        await tx.clientProfile.update({
          where: { id: user.clientProfile.id },
          data: {
            status: 'INACTIVE',
            faceImageKey: null,
          },
        });
      }

      await tx.user.update({
        where: { id: user.id },
        data: { isActive: false },
      });
    });

    if (faceKeyToRemove) {
      await deleteSecureImage('faces', faceKeyToRemove);
    }

    await recordAuditLog({
      actorUserId: user.id,
      action: 'ACCOUNT_DEACTIVATED_BY_USER',
      entityType: 'User',
      entityId: user.id,
      metadata: { role: user.role },
      ipAddress: extractClientIp(req),
    });

    res.json({ message: 'Account deactivated and face data removed successfully' });
  } catch (err) {
    next(err);
  }
});
