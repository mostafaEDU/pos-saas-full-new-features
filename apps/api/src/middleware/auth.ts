import type { FastifyRequest, FastifyReply, FastifyInstance } from 'fastify'
import { prisma } from '../plugins/db.js'
import { verifyLicenseToken } from '../utils/licenseToken.js'

// ─── Admin panel auth ─────────────────────────────────────────────────────────

export async function requireAdminAuth(
  request: FastifyRequest,
  reply: FastifyReply
): Promise<void> {
  try {
    await request.jwtVerify()
    const payload = request.user as { adminUserId: string; role: string }

    if (payload.role !== 'SUPER_ADMIN') {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'Admin access required.' },
      })
    }

    const admin = await prisma.adminUser.findUnique({
      where:  { id: payload.adminUserId },
      select: { id: true, isActive: true },
    })

    if (!admin || !admin.isActive) {
      return reply.status(401).send({
        success: false,
        error: { code: 'UNAUTHORIZED', message: 'Account inactive or not found.' },
      })
    }
  } catch {
    return reply.status(401).send({
      success: false,
      error: { code: 'UNAUTHORIZED', message: 'Invalid or expired token.' },
    })
  }
}

// ─── POS session auth ─────────────────────────────────────────────────────────
// Used for routes that require an active PIN session (sales, sync, etc.)
// Token payload: { userId, businessId, branchId, deviceId, role }

export async function requireAppAuth(
  request: FastifyRequest,
  reply: FastifyReply
): Promise<void> {
  try {
    await request.jwtVerify()
    const payload = request.user as {
      userId: string
      businessId: string
      branchId: string
      deviceId: string
      role: string
    }

    if (!payload.userId || !payload.businessId || !payload.deviceId) {
      throw new Error('Malformed session token')
    }
  } catch {
    return reply.status(401).send({
      success: false,
      error: { code: 'UNAUTHORIZED', message: 'Invalid or expired session.' },
    })
  }
}

// ─── License token auth ───────────────────────────────────────────────────────
// Used for activation-time data seeding routes (/app/branches, /app/data/*).
// The device presents the license JWT it just received from /app/license/activate.
// No PIN session exists yet at this point.
// Token payload: { businessId, licenseId, deviceId, plan, capabilities, ... }

export async function requireLicenseAuth(
  request: FastifyRequest,
  reply: FastifyReply
): Promise<void> {
  const authHeader = request.headers.authorization
  if (!authHeader?.startsWith('Bearer ')) {
    return reply.status(401).send({
      success: false,
      error: { code: 'UNAUTHORIZED', message: 'License token required.' },
    })
  }

  const token   = authHeader.slice(7)
  const payload = verifyLicenseToken(token)

  if (!payload) {
    return reply.status(401).send({
      success: false,
      error: { code: 'UNAUTHORIZED', message: 'Invalid or expired license token.' },
    })
  }

  // Verify the license is still active on the server
  const license = await prisma.license.findUnique({
    where:  { id: payload.licenseId },
    select: { status: true },
  })

  if (!license || license.status !== 'ACTIVE') {
    return reply.status(403).send({
      success: false,
      error: { code: 'LICENSE_INVALID', message: 'License is no longer active.' },
    })
  }

  // Attach businessId to request so route handlers can use it
  ;(request as any).licensePayload = payload
  ;(request as any).user = { businessId: payload.businessId, deviceId: payload.deviceId }
}

// ─── Manager-only guard ───────────────────────────────────────────────────────

export async function requireManager(
  request: FastifyRequest,
  reply: FastifyReply
): Promise<void> {
  const payload = request.user as { role: string }
  if (payload.role !== 'MANAGER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Manager access required.' },
    })
  }
}

// ─── Hooks ────────────────────────────────────────────────────────────────────

export function addAdminHook(app: FastifyInstance): void {
  app.addHook('preHandler', requireAdminAuth)
}

export function addAppHook(app: FastifyInstance): void {
  app.addHook('preHandler', requireAppAuth)
}

export function addLicenseHook(app: FastifyInstance): void {
  app.addHook('preHandler', requireLicenseAuth)
}
