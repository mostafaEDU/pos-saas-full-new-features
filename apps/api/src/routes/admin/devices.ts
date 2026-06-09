import type { FastifyInstance } from 'fastify'
import { prisma } from '../../plugins/db.js'
import { addAdminHook } from '../../middleware/auth.js'

export async function deviceRoutes(app: FastifyInstance) {
  addAdminHook(app)

  // GET /admin/devices?businessId=&licenseId=
  app.get('/devices', async (request, reply) => {
    const { businessId, licenseId } = request.query as Record<string, string>

    const devices = await prisma.device.findMany({
      where: {
        ...(licenseId && { licenseId }),
        ...(businessId && { license: { businessId } }),
        revokedAt: null,
      },
      include: {
        license: {
          select: {
            publicId: true,
            plan: true,
            business: { select: { publicId: true, name: true } },
          },
        },
      },
      orderBy: { lastSeenAt: 'desc' },
    })

    // Add a computed sync health status to each device
    const now = Date.now()
    const OVERDUE_MS = 3 * 24 * 60 * 60 * 1000 // 3 days

    const devicesWithHealth = devices.map((d: any) => ({
      ...d,
      syncHealth: !d.lastSeenAt
        ? 'never'
        : now - d.lastSeenAt.getTime() > OVERDUE_MS
        ? 'overdue'
        : 'ok',
    }))

    return reply.send({ success: true, data: devicesWithHealth })
  })

  // GET /admin/devices/:deviceId
  app.get('/devices/:deviceId', async (request, reply) => {
    const { deviceId } = request.params as { deviceId: string }

    const device = await prisma.device.findUnique({
      where: { id: deviceId },
      include: {
        license: {
          include: {
            business: { select: { publicId: true, name: true } },
          },
        },
        appLogs: {
          orderBy: { createdAt: 'desc' },
          take: 50,
        },
      },
    })

    if (!device) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Device not found.' },
      })
    }

    return reply.send({ success: true, data: device })
  })

  // POST /admin/devices/:deviceId/revoke
  app.post('/devices/:deviceId/revoke', async (request, reply) => {
    const { deviceId } = request.params as { deviceId: string }

    await prisma.$transaction([
      prisma.device.update({
        where: { id: deviceId },
        data: { revokedAt: new Date() },
      }),
      prisma.licenseToken.updateMany({
        where: { deviceId, revokedAt: null },
        data: { revokedAt: new Date() },
      }),
    ])

    return reply.send({ success: true, data: null })
  })

  // PATCH /admin/devices/:deviceId/label — rename a device for easier identification
  app.patch('/devices/:deviceId/label', async (request, reply) => {
    const { deviceId } = request.params as { deviceId: string }
    const { label } = request.body as { label: string }

    if (!label || label.trim().length < 1) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'Label is required.' },
      })
    }

    const device = await prisma.device.update({
      where: { id: deviceId },
      data: { label: label.trim() },
    })

    return reply.send({ success: true, data: device })
  })
}
