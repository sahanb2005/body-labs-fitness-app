import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import multer from 'multer';
import sharp from 'sharp';
import { env } from '../config/env.js';
import { prisma } from '../config/prisma.js';
import { AppError } from '../middleware/errorHandler.js';

export type MediaCategory = 'faces' | 'coaches' | 'events';

const ALLOWED_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);
const MAX_UPLOAD_BYTES = 6 * 1024 * 1024; // 6 MB

export function getMediaDirectory(category: MediaCategory): string {
  const dir = path.resolve(process.cwd(), env.MEDIA_STORAGE_DIR, category);
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }
  return dir;
}

export const imageUploadMiddleware = multer({
  storage: multer.memoryStorage(),
  limits: {
    fileSize: MAX_UPLOAD_BYTES,
    files: 1,
  },
  fileFilter: (_req, file, cb) => {
    if (!ALLOWED_MIME_TYPES.has(file.mimetype)) {
      cb(new AppError(400, 'Only JPEG, PNG, and WebP images are allowed'));
      return;
    }
    cb(null, true);
  },
});

function isValidKey(key: string): boolean {
  return /^[a-f0-9-]{36}\.webp$/i.test(key);
}

// ==========================================
// ZERO-DEPENDENCY AWS SIGV4 CLOUDFLARE R2 CLIENT
// ==========================================

function sha256Hex(data: Buffer | string): string {
  return crypto.createHash('sha256').update(data).digest('hex');
}

function hmacSha256(key: Buffer | string, data: string): Buffer {
  return crypto.createHmac('sha256', key).update(data).digest();
}

function getR2Config() {
  if (!env.R2_ACCOUNT_ID || !env.R2_ACCESS_KEY_ID || !env.R2_SECRET_ACCESS_KEY || !env.R2_BUCKET_NAME) {
    throw new AppError(500, 'Cloudflare R2 storage is selected but R2_* env variables are missing');
  }
  return {
    accountId: env.R2_ACCOUNT_ID,
    accessKeyId: env.R2_ACCESS_KEY_ID,
    secretAccessKey: env.R2_SECRET_ACCESS_KEY,
    bucket: env.R2_BUCKET_NAME,
    host: `${env.R2_ACCOUNT_ID}.r2.cloudflarestorage.com`,
  };
}

async function signedR2Request(
  method: 'PUT' | 'GET' | 'DELETE',
  objectPath: string,
  body?: Buffer,
  contentType?: string
): Promise<Response> {
  const cfg = getR2Config();
  const now = new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, '');
  const dateStamp = amzDate.slice(0, 8);
  const region = 'auto';
  const service = 's3';

  const canonicalUri = `/${cfg.bucket}/${objectPath}`;
  const payloadHash = sha256Hex(body ?? '');

  const headers: Record<string, string> = {
    host: cfg.host,
    'x-amz-content-sha256': payloadHash,
    'x-amz-date': amzDate,
  };
  if (contentType) {
    headers['content-type'] = contentType;
  }

  const sortedKeys = Object.keys(headers).sort();
  const canonicalHeaders = sortedKeys.map((k) => `${k}:${headers[k]}\n`).join('');
  const signedHeaders = sortedKeys.join(';');

  const canonicalRequest = [
    method,
    canonicalUri,
    '',
    canonicalHeaders,
    signedHeaders,
    payloadHash,
  ].join('\n');

  const credentialScope = `${dateStamp}/${region}/${service}/aws4_request`;
  const stringToSign = [
    'AWS4-HMAC-SHA256',
    amzDate,
    credentialScope,
    sha256Hex(canonicalRequest),
  ].join('\n');

  const kDate = hmacSha256(`AWS4${cfg.secretAccessKey}`, dateStamp);
  const kRegion = hmacSha256(kDate, region);
  const kService = hmacSha256(kRegion, service);
  const kSigning = hmacSha256(kService, 'aws4_request');
  const signature = crypto.createHmac('sha256', kSigning).update(stringToSign).digest('hex');

  const authHeader = `AWS4-HMAC-SHA256 Credential=${cfg.accessKeyId}/${credentialScope}, SignedHeaders=${signedHeaders}, Signature=${signature}`;

  const fetchHeaders: Record<string, string> = {
    Authorization: authHeader,
    'x-amz-content-sha256': payloadHash,
    'x-amz-date': amzDate,
  };
  if (contentType) {
    fetchHeaders['Content-Type'] = contentType;
  }

  return fetch(`https://${cfg.host}${canonicalUri}`, {
    method,
    headers: fetchHeaders,
    body: body ? new Uint8Array(body) : undefined,
  });
}

// ==========================================
// PUBLIC STORAGE API (LOCAL DISK OR CLOUDFLARE R2)
// ==========================================

/**
 * Validates actual image bytes via sharp, strips all EXIF/GPS metadata,
 * normalizes dimensions, converts to compact WebP, and writes under a random UUID
 * to either local private storage or Cloudflare R2.
 */
export async function saveSecureImage(
  buffer: Buffer,
  category: MediaCategory
): Promise<string> {
  const key = `${crypto.randomUUID()}.webp`;

  const dimensions =
    category === 'events'
      ? { width: 1200, height: 675, fit: 'cover' as const }
      : { width: 512, height: 512, fit: 'cover' as const };

  let webpBuffer: Buffer;
  try {
    // sharp.rotate() auto-orients and strips EXIF metadata by default
    webpBuffer = await sharp(buffer)
      .rotate()
      .resize(dimensions.width, dimensions.height, { fit: dimensions.fit, position: 'attention' })
      .webp({ quality: 84 })
      .toBuffer();
  } catch {
    throw new AppError(400, 'Uploaded file is not a valid image');
  }

  if (env.MEDIA_STORAGE_DRIVER === 'db') {
    await prisma.mediaAsset.create({
      data: {
        key,
        category,
        contentType: 'image/webp',
        data: new Uint8Array(webpBuffer),
      },
    });
    return key;
  }

  if (env.MEDIA_STORAGE_DRIVER === 'r2') {
    const res = await signedR2Request('PUT', `${category}/${key}`, webpBuffer, 'image/webp');
    if (!res.ok) {
      throw new AppError(502, `Failed to upload image to cloud storage (${res.status})`);
    }
    return key;
  }

  const dir = getMediaDirectory(category);
  const targetPath = path.join(dir, key);
  fs.writeFileSync(targetPath, webpBuffer);
  return key;
}

export function resolveSafeMediaPath(category: MediaCategory, key: string): string | null {
  if (!isValidKey(key)) return null;

  const dir = getMediaDirectory(category);
  const fullPath = path.resolve(dir, key);
  if (!fullPath.startsWith(dir + path.sep)) {
    return null;
  }

  if (!fs.existsSync(fullPath)) {
    return null;
  }

  return fullPath;
}

export async function readSecureImageBuffer(
  category: MediaCategory,
  key: string
): Promise<Buffer | null> {
  if (!isValidKey(key)) return null;

  if (env.MEDIA_STORAGE_DRIVER === 'db') {
    const asset = await prisma.mediaAsset.findUnique({
      where: { key },
      select: { data: true, category: true },
    });
    if (!asset || asset.category !== category) return null;
    return Buffer.from(asset.data);
  }

  if (env.MEDIA_STORAGE_DRIVER === 'r2') {
    const res = await signedR2Request('GET', `${category}/${key}`);
    if (!res.ok) return null;
    const arr = await res.arrayBuffer();
    return Buffer.from(arr);
  }

  const fullPath = resolveSafeMediaPath(category, key);
  if (!fullPath) return null;
  return fs.readFileSync(fullPath);
}

export async function deleteSecureImage(
  category: MediaCategory,
  key?: string | null
): Promise<void> {
  if (!key || !isValidKey(key)) return;

  if (env.MEDIA_STORAGE_DRIVER === 'db') {
    await prisma.mediaAsset.deleteMany({ where: { key } }).catch(() => {});
    return;
  }

  if (env.MEDIA_STORAGE_DRIVER === 'r2') {
    try {
      await signedR2Request('DELETE', `${category}/${key}`);
    } catch {
      // ignore cloud cleanup error
    }
    return;
  }

  const fullPath = resolveSafeMediaPath(category, key);
  if (fullPath) {
    try {
      fs.unlinkSync(fullPath);
    } catch {
      // ignore missing files
    }
  }
}
