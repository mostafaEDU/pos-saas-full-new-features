import type { FastifyInstance } from 'fastify'
import { z } from 'zod'
import bcrypt from 'bcryptjs'
import { prisma } from '../../plugins/db.js'
import { requireAppAuth } from '../../middleware/auth.js'
import { hashPin, verifyPin } from '../../utils/pinHash.js'

const loginSchema = z.object({
  pin: z.string().min(4).max(6),
  deviceId: z.string(),    // DEV-XXXXXX public ID
  branchId: z.string().uuid(),
})

const pinResetSchema = z.object({
  userId: z.string().uuid(),
  deviceId: z.string(),
  resetCode: z.string().length(6),
  newPin: z.string().min(4).max(6),
})

const changePinSchema = z.object({
  currentPin: z.string().min(4).max(6),
  newPin:     z.string().min(4).max(6),
})

export async function appAuthRoutes(app: FastifyInstance) {

  // POST /app/auth/login — PIN login, returns a session JWT
  app.post('/auth/login', async (request, reply) => {
    const body = loginSchema.safeParse(request.body)
    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const device = await prisma.device.findUnique({
      where: { publicId: body.data.deviceId },
      include: {
        license: {
          include: { business: { select: { id: true, isActive: true } } },
        },
      },
    })

    if (!device || device.revokedAt || device.license.status !== 'ACTIVE') {
      await prisma.appLog.create({
        data: {
          businessId: device?.license.businessId ?? 'unknown',
          deviceId: device?.id,
          level: 'WARN',
          event: 'LOGIN_FAILED',
          detail: 'Device not found, revoked, or license inactive',
          createdAt: new Date(),
        },
      }).catch(() => {}) // best-effort log

      return reply.status(401).send({
        success: false,
        error: { code: 'DEVICE_NOT_AUTHORIZED', message: 'Device not authorized.' },
      })
    }

    // Find active users for this branch
    const branch = await prisma.branch.findUnique({
      where: { id: body.data.branchId },
      include: {
        users: {
          where: { isActive: true },
          select: { id: true, name: true, role: true, pinHash: true, branchId: true },
        },
      },
    })

    if (!branch || branch.businessId !== device.license.businessId) {
      return reply.status(404).send({
        success: false,
        error: { code: 'BRANCH_NOT_FOUND', message: 'Branch not found.' },
      })
    }

    // PINs use SHA-256 — same algorithm as Flutter's SecureStorageService.hashPin()
    // bcrypt stays only for admin passwords (internet-facing, brute-force resistant)
    let matchedUser: typeof branch.users[0] | null = null
    for (const user of branch.users) {
      if (verifyPin(body.data.pin, user.pinHash)) {
        matchedUser = user
        break
      }
    }

    if (!matchedUser) {
      return reply.status(401).send({
        success: false,
        error: { code: 'INVALID_PIN', message: 'Incorrect PIN.' },
      })
    }

    // Update device last seen
    await prisma.device.update({
      where: { id: device.id },
      data: { lastSeenAt: new Date() },
    })

    // Log successful login
    await prisma.appLog.create({
      data: {
        businessId: device.license.businessId,
        branchId: body.data.branchId,
        deviceId: device.id,
        level: 'INFO',
        event: 'LOGIN_SUCCESS',
        detail: `User ${matchedUser.name} (${matchedUser.role})`,
        createdAt: new Date(),
      },
    }).catch(() => {})

    const sessionToken = app.jwt.sign(
      {
        userId: matchedUser.id,
        businessId: device.license.businessId,
        branchId: body.data.branchId,
        deviceId: device.id,
        role: matchedUser.role,
      },
      { expiresIn: '12h' }
    )

    return reply.send({
      success: true,
      data: {
        sessionToken,
        user: {
          id: matchedUser.id,
          name: matchedUser.name,
          role: matchedUser.role,
        },
      },
    })
  })

  // POST /app/auth/pin-reset — validate one-time reset code, set new PIN
  // Works offline on the device — this endpoint is called when the device is online
  // and the user has the reset code from the admin (via WhatsApp).
  app.post('/auth/pin-reset', async (request, reply) => {
    const body = pinResetSchema.safeParse(request.body)
    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const device = await prisma.device.findUnique({
      where: { publicId: body.data.deviceId },
    })

    if (!device) {
      return reply.status(404).send({
        success: false,
        error: { code: 'DEVICE_NOT_FOUND', message: 'Device not found.' },
      })
    }

    const reset = await prisma.pinReset.findFirst({
      where: {
        userId: body.data.userId,
        deviceId: device.id,
        usedAt: null,
        expiresAt: { gte: new Date() },
      },
    })

    if (!reset) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_RESET_CODE', message: 'Reset code is invalid or expired.' },
      })
    }

    const codeValid = await bcrypt.compare(body.data.resetCode, reset.resetCode)
    if (!codeValid) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_RESET_CODE', message: 'Reset code is invalid or expired.' },
      })
    }

    const newPinHash = hashPin(body.data.newPin)  // SHA-256, same as Flutter

    await prisma.$transaction([
      prisma.user.update({
        where: { id: body.data.userId },
        data: { pinHash: newPinHash },
      }),
      prisma.pinReset.update({
        where: { id: reset.id },
        data: { usedAt: new Date() },
      }),
    ])

    await prisma.appLog.create({
      data: {
        businessId: (await prisma.user.findUnique({ where: { id: body.data.userId }, select: { businessId: true } }))!.businessId,
        deviceId: device.id,
        level: 'INFO',
        event: 'PIN_RESET',
        detail: `PIN reset for user ${body.data.userId}`,
        createdAt: new Date(),
      },
    }).catch(() => {})

    return reply.send({ success: true, data: { pinHash: newPinHash } })
  })

  // POST /app/auth/change-pin — logged-in user changes their own PIN
  app.post('/auth/change-pin', { preHandler: requireAppAuth }, async (request, reply) => {
    const body = changePinSchema.safeParse(request.body)
    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const { userId } = request.user as { userId: string }

    const user = await prisma.user.findUnique({
      where:  { id: userId },
      select: { id: true, pinHash: true, businessId: true },
    })

    if (!user) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'User not found.' },
      })
    }

    if (!verifyPin(body.data.currentPin, user.pinHash)) {
      return reply.status(401).send({
        success: false,
        error: { code: 'INVALID_PIN', message: 'Current PIN is incorrect.' },
      })
    }

    if (body.data.currentPin === body.data.newPin) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'New PIN must be different from current PIN.' },
      })
    }

    const newPinHash = hashPin(body.data.newPin)
    await prisma.user.update({
      where: { id: userId },
      data:  { pinHash: newPinHash },
    })

    return reply.send({ success: true, data: { pinHash: newPinHash } })
  })

  // GET /app/auth/me — get current session user info (requires session token)
  app.get('/auth/me', { preHandler: requireAppAuth }, async (request, reply) => {
    const { userId } = request.user as { userId: string }

    const user = await prisma.user.findUnique({
      where: { id: userId },
      select: {
        id: true,
        name: true,
        role: true,
        businessId: true,
        branchId: true,
        createdAt: true,
      },
    })

    return reply.send({ success: true, data: user })
  })
}
