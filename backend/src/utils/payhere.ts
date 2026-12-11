import crypto from 'crypto';
import { env } from '../config/env.js';

function md5Upper(input: string): string {
  return crypto.createHash('md5').update(input).digest('hex').toUpperCase();
}

export function formatPayHereAmount(amountLkr: number): string {
  return Number(amountLkr).toFixed(2);
}

/**
 * Official PayHere Checkout Hash Formula:
 * UPPER(MD5(merchant_id + order_id + amount_formatted + currency + UPPER(MD5(merchant_secret))))
 */
export function generatePayHereCheckoutHash(
  orderId: string,
  amountLkr: number,
  currency: string = env.PAYHERE_CURRENCY
): string {
  const hashedSecret = md5Upper(env.PAYHERE_MERCHANT_SECRET);
  const amountFormatted = formatPayHereAmount(amountLkr);
  return md5Upper(`${env.PAYHERE_MERCHANT_ID}${orderId}${amountFormatted}${currency}${hashedSecret}`);
}

/**
 * Official PayHere Notify Webhook md5sig Verification:
 * UPPER(MD5(merchant_id + order_id + payhere_amount + payhere_currency + status_code + UPPER(MD5(merchant_secret))))
 */
export function verifyPayHereWebhookSignature(params: {
  merchant_id: string;
  order_id: string;
  payhere_amount: string;
  payhere_currency: string;
  status_code: string;
  md5sig: string;
}): boolean {
  if (params.merchant_id !== env.PAYHERE_MERCHANT_ID) {
    return false;
  }

  const hashedSecret = md5Upper(env.PAYHERE_MERCHANT_SECRET);
  const expectedSig = md5Upper(
    `${params.merchant_id}${params.order_id}${params.payhere_amount}${params.payhere_currency}${params.status_code}${hashedSecret}`
  );

  const provided = Buffer.from(params.md5sig.toUpperCase(), 'utf8');
  const expected = Buffer.from(expectedSig, 'utf8');

  if (provided.length !== expected.length) {
    return false;
  }

  return crypto.timingSafeEqual(provided, expected);
}

export interface PayHereCheckoutPayload {
  sandbox: boolean;
  checkoutUrl: string;
  merchant_id: string;
  return_url: string;
  cancel_url: string;
  notify_url: string;
  order_id: string;
  items: string;
  currency: string;
  amount: string;
  first_name: string;
  last_name: string;
  email: string;
  phone: string;
  address: string;
  city: string;
  country: string;
  hash: string;
}

export function buildPayHereCheckoutPayload(input: {
  orderId: string;
  items: string;
  amountLkr: number;
  fullName: string;
  email?: string | null;
  phone: string;
  address: string;
}): PayHereCheckoutPayload {
  const nameParts = input.fullName.trim().split(/\s+/);
  const firstName = nameParts[0] || 'Athlete';
  const lastName = nameParts.slice(1).join(' ') || 'Member';
  const amountFormatted = formatPayHereAmount(input.amountLkr);
  const hash = generatePayHereCheckoutHash(input.orderId, input.amountLkr, env.PAYHERE_CURRENCY);

  return {
    sandbox: env.PAYHERE_SANDBOX,
    checkoutUrl: env.PAYHERE_SANDBOX
      ? 'https://sandbox.payhere.lk/pay/checkout'
      : 'https://www.payhere.lk/pay/checkout',
    merchant_id: env.PAYHERE_MERCHANT_ID,
    return_url: `${env.APP_PUBLIC_BASE_URL}/api/payments/payhere/return?order_id=${encodeURIComponent(input.orderId)}`,
    cancel_url: `${env.APP_PUBLIC_BASE_URL}/api/payments/payhere/cancel?order_id=${encodeURIComponent(input.orderId)}`,
    notify_url: `${env.APP_PUBLIC_BASE_URL}/api/payments/payhere/notify`,
    order_id: input.orderId,
    items: input.items,
    currency: env.PAYHERE_CURRENCY,
    amount: amountFormatted,
    first_name: firstName,
    last_name: lastName,
    email: input.email || `${input.orderId.toLowerCase()}@bodylabs.lk`,
    phone: input.phone,
    address: input.address,
    city: 'Colombo',
    country: 'Sri Lanka',
    hash,
  };
}
