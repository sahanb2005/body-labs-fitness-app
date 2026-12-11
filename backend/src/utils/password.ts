import crypto from 'crypto';

// Node.js 24+ ships native OpenSSL Argon2id (`crypto.argon2Sync`), not yet declared in @types/node@22
type Argon2SyncFn = (
  algorithm: 'argon2d' | 'argon2i' | 'argon2id',
  parameters: {
    message: string | Buffer;
    nonce: Buffer;
    parallelism: number;
    tagLength: number;
    memory: number;
    passes: number;
  }
) => Buffer;

const argon2Sync = (crypto as unknown as { argon2Sync: Argon2SyncFn }).argon2Sync;

// OWASP recommended Argon2id parameters for Node 24 native OpenSSL Argon2
const ARGON2_MEMORY = 19456; // 19 MiB
const ARGON2_PASSES = 2;
const ARGON2_PARALLELISM = 1;
const ARGON2_TAG_LENGTH = 32;

export function hashPassword(password: string): string {
  const nonce = crypto.randomBytes(16);
  const derived = argon2Sync('argon2id', {
    message: password,
    nonce,
    memory: ARGON2_MEMORY,
    passes: ARGON2_PASSES,
    parallelism: ARGON2_PARALLELISM,
    tagLength: ARGON2_TAG_LENGTH,
  });

  const saltB64 = nonce.toString('base64url');
  const hashB64 = derived.toString('base64url');
  return `$argon2id$v=19$m=${ARGON2_MEMORY},t=${ARGON2_PASSES},p=${ARGON2_PARALLELISM}$${saltB64}$${hashB64}`;
}

export function verifyPassword(password: string, storedHash: string): boolean {
  try {
    const parts = storedHash.split('$');
    // ['', 'argon2id', 'v=19', 'm=...,t=...,p=...', saltB64, hashB64]
    if (parts.length !== 6 || parts[1] !== 'argon2id') {
      return false;
    }

    const paramsMap: Record<string, number> = {};
    for (const pair of parts[3].split(',')) {
      const [k, v] = pair.split('=');
      paramsMap[k] = Number(v);
    }

    const memory = paramsMap['m'];
    const passes = paramsMap['t'];
    const parallelism = paramsMap['p'];
    if (!memory || !passes || !parallelism) {
      return false;
    }

    const nonce = Buffer.from(parts[4], 'base64url');
    const expected = Buffer.from(parts[5], 'base64url');

    const derived = argon2Sync('argon2id', {
      message: password,
      nonce,
      memory,
      passes,
      parallelism,
      tagLength: expected.length,
    });

    if (derived.length !== expected.length) {
      return false;
    }

    return crypto.timingSafeEqual(derived, expected);
  } catch {
    return false;
  }
}

export function generateTemporaryPassword(): string {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const bytes = crypto.randomBytes(8);
  let code = '';
  for (let i = 0; i < 8; i++) {
    code += alphabet[bytes[i] % alphabet.length];
  }
  return `BL-${code.slice(0, 4)}-${code.slice(4)}`;
}

export function generateReceiptNumber(prefix = 'BLR'): string {
  const now = new Date();
  const y = now.getFullYear().toString().slice(-2);
  const m = String(now.getMonth() + 1).padStart(2, '0');
  const d = String(now.getDate()).padStart(2, '0');
  const rand = crypto.randomBytes(3).toString('hex').toUpperCase();
  return `${prefix}-${y}${m}${d}-${rand}`;
}
