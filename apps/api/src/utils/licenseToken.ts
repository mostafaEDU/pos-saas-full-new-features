import { createSigner, createVerifier } from 'fast-jwt'
import type { LicenseTokenPayload, Plan } from '@pos-saas/types'
import { PLAN_CAPABILITIES } from '@pos-saas/types'
import { env } from '../config.js'

// Local type matching the Prisma License model fields we need
type LicenseForToken = {
  id: string
  businessId: string
  plan: string
  maxBranches: number | null
  maxUsers: number | null
  maxDevices: number | null
  deliveryEnabled: boolean | null
  shiftReportsEnabled: boolean | null
  promotionsEnabled: boolean | null
  advancedReportsEnabled: boolean | null
  branchManagementEnabled: boolean | null
  activatedAt: Date | null
}

// License tokens are JWTs signed with our secret.
// The POS app validates them locally — no internet required.
// On every successful sync, a fresh token is issued extending the grace window.

const GRACE_MS = env.LICENSE_GRACE_DAYS * 24 * 60 * 60 * 1000

export function issueLicenseToken(
  license: LicenseForToken,
  deviceId: string
): string {
  const plan = license.plan as Plan
  const capabilities = {
    ...PLAN_CAPABILITIES[plan],
    // Apply per-license overrides
    ...(license.maxBranches !== null && { maxBranches: license.maxBranches }),
    ...(license.maxUsers !== null && { maxUsers: license.maxUsers }),
    ...(license.maxDevices !== null && { maxDevices: license.maxDevices }),
    ...(license.deliveryEnabled !== null && { deliveryEnabled: license.deliveryEnabled }),
    ...(license.shiftReportsEnabled !== null && { shiftReportsEnabled: license.shiftReportsEnabled }),
    ...(license.promotionsEnabled !== null && { promotionsEnabled: license.promotionsEnabled }),
    ...(license.advancedReportsEnabled !== null && { advancedReportsEnabled: license.advancedReportsEnabled }),
    ...(license.branchManagementEnabled !== null && { branchManagementEnabled: license.branchManagementEnabled }),
  }

  const now = Date.now()
  const payload: LicenseTokenPayload = {
    businessId: license.businessId,
    licenseId: license.id,
    deviceId,
    plan,
    capabilities,
    issuedAt: Math.floor(now / 1000),
    expiresAt: Math.floor((now + GRACE_MS) / 1000),
  }

  // Simple HS256 signing — upgrade to RS256 in production for extra security
  const sign = createSigner({ key: env.JWT_SECRET, expiresIn: GRACE_MS })
  return sign(payload)
}

export function verifyLicenseToken(token: string): LicenseTokenPayload | null {
  try {
    const verify = createVerifier({ key: env.JWT_SECRET })
    return verify(token) as LicenseTokenPayload
  } catch {
    return null
  }
}
