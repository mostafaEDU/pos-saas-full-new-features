import type { FastifyInstance } from 'fastify'
import { z } from 'zod'
import { randomBytes } from 'crypto'
import bcrypt from 'bcryptjs'
import { prisma } from '../../plugins/db.js'
import { addAdminHook } from '../../middleware/auth.js'
import { Plan, LicenseStatus } from '@pos-saas/types'

const updateLicenseSchema = z.object({
  plan: z.nativeEnum(Plan).optional(),
  status: z.nativeEnum(LicenseStatus).optional(),
  maxBranches: z.number().int().optional(),
  maxUsers: z.number().int().optional(),
  maxDevices: z.number().int().optional(),
  deliveryEnabled: z.boolean().optional(),
  shiftReportsEnabled: z.boolean().optional(),
  promotionsEnabled: z.boolean().optional(),
  advancedReportsEnabled: z.boolean().optional(),
  branchManagementEnabled: z.boolean().optional(),
  expiresAt: z.string().datetime().optional(),
})

const pinResetSchema = z.object({
  userId: z.string().uuid(),
  deviceId: z.string().uuid(),
})

export async function licenseRoutes(app: FastifyInstance) {
  addAdminHook(app)

  // GET /admin/licenses/:licenseId
  app.get('/licenses/:licenseId', async (request, reply) => {
    const { licenseId } = request.params as { licenseId: string }

    const license = await prisma.license.findUnique({
      where: { id: licenseId },
      include: {
        business: { select: { id: true, publicId: true, name: true } },
        devices: true,
      },
    })

    if (!license) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'License not found.' },
      })
    }

    return reply.send({ success: true, data: license })
  })

  // PATCH /admin/licenses/:licenseId — update plan, features, status
  app.patch('/licenses/:licenseId', async (request, reply) => {
    const { licenseId } = request.params as { licenseId: string }
    const body = updateLicenseSchema.safeParse(request.body)

    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const license = await prisma.license.update({
      where: { id: licenseId },
      data: {
        ...body.data,
        expiresAt: body.data.expiresAt ? new Date(body.data.expiresAt) : undefined,
        activatedAt: body.data.status === 'ACTIVE' ? new Date() : undefined,
      },
    })

    return reply.send({ success: true, data: license })
  })

  // POST /admin/licenses/:licenseId/revoke — revoke all tokens for a license
  app.post('/licenses/:licenseId/revoke', async (request, reply) => {
    const { licenseId } = request.params as { licenseId: string }

    await prisma.$transaction([
      prisma.license.update({
        where: { id: licenseId },
        data: { status: 'REVOKED' },
      }),
      prisma.licenseToken.updateMany({
        where: { licenseId, revokedAt: null },
        data: { revokedAt: new Date() },
      }),
    ])

    return reply.send({ success: true, data: null })
  })

  // POST /admin/licenses/pin-reset — generate a one-time PIN reset code
  // The code is returned to the admin and delivered to the user out-of-band (WhatsApp).
  // The device validates it locally without internet.
  app.post('/licenses/pin-reset', async (request, reply) => {
    const body = pinResetSchema.safeParse(request.body)
    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    // Generate a short human-friendly reset code (6 uppercase chars)
    const rawCode = randomBytes(3).toString('hex').toUpperCase()
    const hashedCode = await bcrypt.hash(rawCode, 10)

    const expiresAt = new Date(Date.now() + 24 * 60 * 60 * 1000) // 24 hours

    // Invalidate any existing unused reset codes for this user
    await prisma.pinReset.updateMany({
      where: { userId: body.data.userId, usedAt: null },
      data: { usedAt: new Date() }, // mark as used to invalidate
    })

    await prisma.pinReset.create({
      data: {
        userId: body.data.userId,
        deviceId: body.data.deviceId,
        resetCode: hashedCode,
        expiresAt,
      },
    })

    // Return the raw code to the admin — they send it to the user via WhatsApp
    return reply.send({
      success: true,
      data: {
        resetCode: rawCode,
        expiresAt,
        note: 'Send this code to the user via WhatsApp. It expires in 24 hours and can only be used once.',
      },
    })
  })
}
