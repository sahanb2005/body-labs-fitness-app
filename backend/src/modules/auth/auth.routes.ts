import crypto from 'crypto';
import { Router } from 'express';
import rateLimit from 'express-rate-limit';
import { z } from 'zod';
import { env } from '../../config/env.js';
import { prisma } from '../../config/prisma.js';
import { extractClientIp, requireAuth, requireRole } from '../../middleware/auth.js';
import { AppError } from '../../middleware/errorHandler.js';
import { recordAuditLog } from '../../utils/audit.js';
import {
  generateOpaqueRefreshToken,
  hashRefreshToken,
  refreshTokenExpiryDate,
  signAccessToken,
  signOtpProofToken,
  UserRole,
  verifyOtpProofToken,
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

const otpRateLimiter = rateLimit({
  windowMs: 10 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 200 : 6,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: 'Too many OTP requests. Please wait a few minutes and try again.' },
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
  otpVerificationToken: z.string().optional(),
});

const requestOtpSchema = z.object({
  phone: z.string().trim().min(7).max(20),
  purpose: z.enum(['OWNER_SECURITY_VERIFY', 'PHONE_VERIFY']).default('OWNER_SECURITY_VERIFY'),
});

const verifyOtpSchema = z.object({
  phone: z.string().trim().min(7).max(20),
  code: z.string().trim().regex(/^\d{6}$/, 'Verification code must be 6 digits'),
  purpose: z.enum(['OWNER_SECURITY_VERIFY', 'PHONE_VERIFY']).default('OWNER_SECURITY_VERIFY'),
});

const ownerSecuritySetupSchema = z.object({
  otpVerificationToken: z.string().min(20, 'Phone verification is required before updating owner credentials'),
  fullName: z.string().trim().min(2).max(100).optional(),
  newUsername: z
    .string()
    .trim()
    .min(3)
    .max(50)
    .regex(/^[a-zA-Z0-9._@-]+$/, 'Username may contain letters, numbers, @, dots, underscores, hyphens')
    .optional(),
  newPassword: z
    .string()
    .min(8, 'New password must be at least 8 characters')
    .max(128)
    .optional(),
  email: z.string().trim().email().optional().or(z.literal('')),
  bankName: z.string().trim().max(100).optional().or(z.literal('')),
  bankBranch: z.string().trim().max(100).optional().or(z.literal('')),
  bankAccountHolder: z.string().trim().max(120).optional().or(z.literal('')),
  bankAccountNumber: z.string().trim().max(40).optional().or(z.literal('')),
});

const clientOnboardingSchema = z.object({
  phone: z.string().trim().min(7).max(20).optional(),
  email: z.string().trim().email().optional().or(z.literal('')),
  nicNumber: z.string().trim().max(30).optional().or(z.literal('')),
  emergencyContact: z.string().trim().max(60).optional().or(z.literal('')),
  bankName: z.string().trim().max(100).optional().or(z.literal('')),
  bankBranch: z.string().trim().max(100).optional().or(z.literal('')),
  bankAccountHolder: z.string().trim().max(120).optional().or(z.literal('')),
  bankAccountNumber: z.string().trim().max(40).optional().or(z.literal('')),
  currentPassword: z.string().min(1).max(128).optional(),
  newPassword: z.string().min(8, 'New password must be at least 8 characters').max(128).optional(),
});

const deleteAccountSchema = z.object({
  password: z.string().min(1).max(128),
});

function hashOtpCode(userId: string, phone: string, code: string): string {
  return crypto
    .createHmac('sha256', env.JWT_ACCESS_SECRET)
    .update(`${userId}:${phone.replace(/\s+/g, '')}:${code}`)
    .digest('hex');
}

function serializeUser(user: {
  id: string;
  username: string;
  email: string | null;
  fullName: string;
  phone: string | null;
  role: string;
  phoneVerified: boolean;
  profileCompleted: boolean;
  mustChangePassword: boolean;
  bankName: string | null;
  bankBranch: string | null;
  bankAccountHolder: string | null;
  bankAccountNumber: string | null;
  createdAt?: Date;
}) {
  return {
    id: user.id,
    username: user.username,
    email: user.email,
    fullName: user.fullName,
    phone: user.phone,
    role: user.role,
    phoneVerified: user.phoneVerified,
    profileCompleted: user.profileCompleted,
    mustChangePassword: user.mustChangePassword,
    bankName: user.bankName,
    bankBranch: user.bankBranch,
    bankAccountHolder: user.bankAccountHolder,
    bankAccountNumber: user.bankAccountNumber,
    ...(user.createdAt ? { createdAt: user.createdAt } : {}),
  };
}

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

// ==========================================
// PUBLIC REGISTRATION DISABLED (SINGLE-OWNER EXCLUSIVE APP)
// ==========================================

authRouter.post('/register-owner', (_req, _res, next) => {
  next(
    new AppError(
      403,
      'Public registration is disabled. BODY LABS FITNESS NETWORK is restricted to the authorized gym owner and owner-registered members.'
    )
  );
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
      user: serializeUser(user),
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

// ==========================================
// PHONE OTP SECURITY VERIFICATION (FOR OWNER CREDENTIAL UPDATES)
// ==========================================

authRouter.post('/otp/request', requireAuth, otpRateLimiter, async (req, res, next) => {
  try {
    const data = requestOtpSchema.parse(req.body);
    const cleanPhone = data.phone.replace(/\s+/g, '');
    const code = String(crypto.randomInt(100000, 1000000));
    const codeHash = hashOtpCode(req.user!.id, cleanPhone, code);
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000); // 5 minutes

    await prisma.$transaction([
      prisma.otpVerification.updateMany({
        where: {
          userId: req.user!.id,
          purpose: data.purpose,
          consumedAt: null,
        },
        data: { consumedAt: new Date() },
      }),
      prisma.otpVerification.create({
        data: {
          userId: req.user!.id,
          phone: cleanPhone,
          codeHash,
          purpose: data.purpose,
          expiresAt,
        },
      }),
    ]);

    await recordAuditLog({
      actorUserId: req.user!.id,
      action: 'OTP_REQUESTED',
      entityType: 'OtpVerification',
      metadata: { phone: cleanPhone, purpose: data.purpose },
      ipAddress: extractClientIp(req),
    });

    const isDevOrTest = env.NODE_ENV !== 'production';
    if (isDevOrTest) {
      console.log(`[BODY LABS OTP] Phone ${cleanPhone} -> Verification Code: ${code}`);
    }

    res.json({
      message: '6-digit verification code generated',
      phone: cleanPhone,
      expiresInSeconds: 300,
      // In non-production or before live SMS gateway is wired, expose preview code for seamless owner verification
      ...(isDevOrTest ? { devOtpCode: code } : {}),
    });
  } catch (err) {
    next(err);
  }
});

authRouter.post('/otp/verify', requireAuth, otpRateLimiter, async (req, res, next) => {
  try {
    const data = verifyOtpSchema.parse(req.body);
    const cleanPhone = data.phone.replace(/\s+/g, '');

    const otp = await prisma.otpVerification.findFirst({
      where: {
        userId: req.user!.id,
        phone: cleanPhone,
        purpose: data.purpose,
        consumedAt: null,
      },
      orderBy: { createdAt: 'desc' },
    });

    if (!otp || otp.expiresAt < new Date()) {
      throw new AppError(400, 'Verification code expired or not found. Please request a new code.');
    }

    if (otp.attempts >= 5) {
      throw new AppError(429, 'Too many wrong attempts. Please request a new verification code.');
    }

    const expectedHash = hashOtpCode(req.user!.id, cleanPhone, data.code);
    const isMatch = crypto.timingSafeEqual(
      Buffer.from(expectedHash, 'hex'),
      Buffer.from(otp.codeHash, 'hex')
    );

    if (!isMatch) {
      await prisma.otpVerification.update({
        where: { id: otp.id },
        data: { attempts: { increment: 1 } },
      });
      throw new AppError(400, 'Invalid 6-digit verification code');
    }

    await prisma.$transaction([
      prisma.otpVerification.update({
        where: { id: otp.id },
        data: { consumedAt: new Date() },
      }),
      prisma.user.update({
        where: { id: req.user!.id },
        data: { phone: cleanPhone, phoneVerified: true },
      }),
    ]);

    const otpVerificationToken = signOtpProofToken({
      sub: req.user!.id,
      phone: cleanPhone,
      purpose: data.purpose,
    });

    await recordAuditLog({
      actorUserId: req.user!.id,
      action: 'PHONE_VERIFIED_OTP',
      entityType: 'User',
      entityId: req.user!.id,
      metadata: { phone: cleanPhone },
      ipAddress: extractClientIp(req),
    });

    res.json({
      verified: true,
      phone: cleanPhone,
      otpVerificationToken,
    });
  } catch (err) {
    next(err);
  }
});

// ==========================================
// OWNER VERIFIED SECURITY & CREDENTIALS UPDATE
// ==========================================

authRouter.patch(
  '/owner/setup',
  requireAuth,
  requireRole('OWNER'),
  async (req, res, next) => {
    try {
      const data = ownerSecuritySetupSchema.parse(req.body);

      let proof;
      try {
        proof = verifyOtpProofToken(data.otpVerificationToken);
      } catch {
        throw new AppError(403, 'Phone verification expired. Please verify your phone number again.');
      }

      if (proof.sub !== req.user!.id) {
        throw new AppError(403, 'Verification token does not match current owner');
      }

      const existing = await prisma.user.findUnique({ where: { id: req.user!.id } });
      if (!existing) throw new AppError(404, 'Owner account not found');

      if (existing.mustChangePassword && !data.newPassword) {
        throw new AppError(400, 'Please set a new strong password (minimum 8 characters)');
      }

      const nextUsername = data.newUsername ? data.newUsername.toLowerCase() : existing.username;
      const nextPasswordHash = data.newPassword ? hashPassword(data.newPassword) : existing.passwordHash;

      const updated = await prisma.$transaction(async (tx) => {
        const u = await tx.user.update({
          where: { id: existing.id },
          data: {
            username: nextUsername,
            passwordHash: nextPasswordHash,
            fullName: data.fullName ?? existing.fullName,
            phone: proof.phone,
            phoneVerified: true,
            email: data.email !== undefined ? (data.email || null) : existing.email,
            bankName: data.bankName !== undefined ? (data.bankName || null) : existing.bankName,
            bankBranch: data.bankBranch !== undefined ? (data.bankBranch || null) : existing.bankBranch,
            bankAccountHolder:
              data.bankAccountHolder !== undefined
                ? (data.bankAccountHolder || null)
                : existing.bankAccountHolder,
            bankAccountNumber:
              data.bankAccountNumber !== undefined
                ? (data.bankAccountNumber || null)
                : existing.bankAccountNumber,
            mustChangePassword: false,
            profileCompleted: true,
          },
        });

        if (data.newPassword || data.newUsername) {
          await tx.refreshToken.updateMany({
            where: { userId: existing.id, revokedAt: null },
            data: { revokedAt: new Date() },
          });
        }
        return u;
      });

      const tokens = await issueTokenPair(updated);

      await recordAuditLog({
        actorUserId: updated.id,
        action: 'OWNER_SECURITY_PROFILE_UPDATED',
        entityType: 'User',
        entityId: updated.id,
        metadata: {
          usernameChanged: nextUsername !== existing.username,
          passwordChanged: Boolean(data.newPassword),
          verifiedPhone: proof.phone,
        },
        ipAddress: extractClientIp(req),
      });

      res.json({
        message: 'Owner credentials and profile updated securely',
        user: serializeUser(updated),
        ...tokens,
      });
    } catch (err) {
      next(err);
    }
  }
);

// ==========================================
// CLIENT FIRST-TIME ONBOARDING & PROFILE UPDATE
// ==========================================

authRouter.patch(
  '/client/onboarding',
  requireAuth,
  requireRole('CLIENT'),
  async (req, res, next) => {
    try {
      const data = clientOnboardingSchema.parse(req.body);

      const user = await prisma.user.findUnique({
        where: { id: req.user!.id },
        include: { clientProfile: true },
      });
      if (!user || !user.clientProfile) {
        throw new AppError(404, 'Client profile not found');
      }

      let nextPasswordHash = user.passwordHash;
      let passwordChanged = false;
      if (data.newPassword) {
        if (!data.currentPassword || !verifyPassword(data.currentPassword, user.passwordHash)) {
          throw new AppError(400, 'Current password is required and must be correct to set a new password');
        }
        nextPasswordHash = hashPassword(data.newPassword);
        passwordChanged = true;
      }

      const updated = await prisma.$transaction(async (tx) => {
        const u = await tx.user.update({
          where: { id: user.id },
          data: {
            phone: data.phone ?? user.phone,
            email: data.email !== undefined ? (data.email || null) : user.email,
            bankName: data.bankName !== undefined ? (data.bankName || null) : user.bankName,
            bankBranch: data.bankBranch !== undefined ? (data.bankBranch || null) : user.bankBranch,
            bankAccountHolder:
              data.bankAccountHolder !== undefined
                ? (data.bankAccountHolder || null)
                : user.bankAccountHolder,
            bankAccountNumber:
              data.bankAccountNumber !== undefined
                ? (data.bankAccountNumber || null)
                : user.bankAccountNumber,
            passwordHash: nextPasswordHash,
            mustChangePassword: passwordChanged ? false : user.mustChangePassword,
            profileCompleted: true,
          },
        });

        await tx.clientProfile.update({
          where: { id: user.clientProfile!.id },
          data: {
            phone: data.phone ?? user.clientProfile!.phone,
            nicNumber:
              data.nicNumber !== undefined ? (data.nicNumber || null) : user.clientProfile!.nicNumber,
            emergencyContact:
              data.emergencyContact !== undefined
                ? (data.emergencyContact || null)
                : user.clientProfile!.emergencyContact,
          },
        });

        if (passwordChanged) {
          await tx.refreshToken.updateMany({
            where: { userId: user.id, revokedAt: null },
            data: { revokedAt: new Date() },
          });
        }

        return u;
      });

      const tokens = passwordChanged ? await issueTokenPair(updated) : undefined;

      await recordAuditLog({
        actorUserId: updated.id,
        action: 'CLIENT_ONBOARDING_COMPLETED',
        entityType: 'User',
        entityId: updated.id,
        metadata: { passwordChanged },
        ipAddress: extractClientIp(req),
      });

      res.json({
        message: 'Profile updated successfully',
        user: serializeUser(updated),
        ...(tokens ?? {}),
      });
    } catch (err) {
      next(err);
    }
  }
);

authRouter.post('/change-password', requireAuth, async (req, res, next) => {
  try {
    const data = changePasswordSchema.parse(req.body);
    const user = await prisma.user.findUnique({ where: { id: req.user!.id } });
    if (!user) {
      throw new AppError(404, 'User not found');
    }

    // Owner password changes require phone OTP verification proof
    if (user.role === 'OWNER') {
      if (!data.otpVerificationToken) {
        throw new AppError(403, 'Owner password updates require phone OTP verification first');
      }
      try {
        const proof = verifyOtpProofToken(data.otpVerificationToken);
        if (proof.sub !== user.id) throw new Error('Mismatch');
      } catch {
        throw new AppError(403, 'Invalid or expired phone verification token');
      }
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
      include: {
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
      user: serializeUser(user),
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
