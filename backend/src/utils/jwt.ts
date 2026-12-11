import crypto from 'crypto';
import jwt, { SignOptions } from 'jsonwebtoken';
import { env } from '../config/env.js';

export type UserRole = 'OWNER' | 'CLIENT';

export interface AccessTokenPayload {
  sub: string;
  username: string;
  role: UserRole;
  type: 'access';
}

export interface OtpProofTokenPayload {
  sub: string;
  phone: string;
  purpose: string;
  type: 'otp_proof';
}

export function signAccessToken(payload: Omit<AccessTokenPayload, 'type'>): string {
  const options: SignOptions = {
    expiresIn: env.JWT_ACCESS_EXPIRES_IN as SignOptions['expiresIn'],
    issuer: 'body-labs-api',
    audience: 'body-labs-mobile',
  };

  return jwt.sign({ ...payload, type: 'access' }, env.JWT_ACCESS_SECRET, options);
}

export function verifyAccessToken(token: string): AccessTokenPayload {
  const decoded = jwt.verify(token, env.JWT_ACCESS_SECRET, {
    issuer: 'body-labs-api',
    audience: 'body-labs-mobile',
  }) as AccessTokenPayload;

  if (!decoded || decoded.type !== 'access' || !decoded.sub || !decoded.role) {
    throw new Error('Invalid access token payload');
  }

  return decoded;
}

export function signOtpProofToken(payload: Omit<OtpProofTokenPayload, 'type'>): string {
  return jwt.sign({ ...payload, type: 'otp_proof' }, env.JWT_ACCESS_SECRET, {
    expiresIn: '10m',
    issuer: 'body-labs-api',
    audience: 'body-labs-otp',
  });
}

export function verifyOtpProofToken(token: string): OtpProofTokenPayload {
  const decoded = jwt.verify(token, env.JWT_ACCESS_SECRET, {
    issuer: 'body-labs-api',
    audience: 'body-labs-otp',
  }) as OtpProofTokenPayload;

  if (!decoded || decoded.type !== 'otp_proof' || !decoded.sub || !decoded.phone) {
    throw new Error('Invalid OTP verification token');
  }

  return decoded;
}

export function generateOpaqueRefreshToken(): string {
  return crypto.randomBytes(48).toString('base64url');
}

export function hashRefreshToken(token: string): string {
  return crypto
    .createHmac('sha256', env.JWT_REFRESH_SECRET)
    .update(token)
    .digest('hex');
}

export function refreshTokenExpiryDate(): Date {
  const expiresAt = new Date();
  expiresAt.setDate(expiresAt.getDate() + env.JWT_REFRESH_EXPIRES_DAYS);
  return expiresAt;
}
