import { createHash } from 'crypto'

/**
 * Hash a PIN using SHA-256.
 *
 * PINs are short (4–6 digits) and used for quick offline authentication
 * on a shared device — not for protecting user accounts on the internet.
 * SHA-256 is appropriate here: fast, deterministic, no salt needed because
 * the PIN space (4–6 digits) is small enough that we rate-limit attempts
 * at the device level rather than relying on hash cost.
 *
 * Admin PASSWORDS use bcrypt (see auth.ts) — they're longer strings that
 * protect internet-facing accounts and need brute-force resistance.
 */
export function hashPin(pin: string): string {
  return createHash('sha256').update(pin).digest('hex')
}

export function verifyPin(pin: string, hash: string): boolean {
  return hashPin(pin) === hash
}
