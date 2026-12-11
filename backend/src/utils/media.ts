import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import multer from 'multer';
import sharp from 'sharp';
import { env } from '../config/env.js';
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

/**
 * Validates actual image bytes via sharp, strips all EXIF/GPS metadata,
 * normalizes dimensions, converts to compact WebP, and writes under a random UUID.
 */
export async function saveSecureImage(
  buffer: Buffer,
  category: MediaCategory
): Promise<string> {
  const dir = getMediaDirectory(category);
  const key = `${crypto.randomUUID()}.webp`;
  const targetPath = path.join(dir, key);

  const dimensions =
    category === 'events'
      ? { width: 1200, height: 675, fit: 'cover' as const }
      : { width: 512, height: 512, fit: 'cover' as const };

  try {
    // sharp.rotate() auto-orients and omits EXIF metadata by default when withMetadata() is not called
    await sharp(buffer)
      .rotate()
      .resize(dimensions.width, dimensions.height, { fit: dimensions.fit, position: 'attention' })
      .webp({ quality: 84 })
      .toFile(targetPath);
  } catch {
    throw new AppError(400, 'Uploaded file is not a valid image');
  }

  return key;
}

export function resolveSafeMediaPath(category: MediaCategory, key: string): string | null {
  // Strict UUID + .webp filename allowlist prevents any path traversal
  if (!/^[a-f0-9-]{36}\.webp$/i.test(key)) {
    return null;
  }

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

export function deleteSecureImage(category: MediaCategory, key?: string | null): void {
  if (!key) return;
  const fullPath = resolveSafeMediaPath(category, key);
  if (fullPath) {
    try {
      fs.unlinkSync(fullPath);
    } catch {
      // ignore missing files
    }
  }
}
