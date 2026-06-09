import type { FastifyInstance } from 'fastify'
import { prisma } from '../../plugins/db.js'
import { addAdminHook } from '../../middleware/auth.js'

export async function logsRoutes(app: FastifyInstance) {
  addAdminHook(app)

  // GET /admin/logs?businessId=&deviceId=&level=&event=&from=&to=&page=&pageSize=
  app.get('/logs', async (request, reply) => {
    const {
      businessId,
      deviceId,
      level,
      event,
      from,
      to,
      page = '1',
      pageSize = '50',
    } = request.query as Record<string, string>

    const skip = (parseInt(page) - 1) * parseInt(pageSize)

    const where = {
      ...(businessId && { businessId }),
      ...(deviceId && { deviceId }),
      ...(level && { level: level as any }),
      ...(event && { event: event as any }),
      ...(from || to
        ? {
            createdAt: {
              ...(from && { gte: new Date(from) }),
              ...(to && { lte: new Date(to) }),
            },
          }
        : {}),
    }

    const [items, total] = await Promise.all([
      prisma.appLog.findMany({
        where,
        skip,
        take: parseInt(pageSize),
        include: {
          device: { select: { publicId: true, label: true, platform: true } },
          branch: { select: { name: true } },
        },
        orderBy: { createdAt: 'desc' },
      }),
      prisma.appLog.count({ where }),
    ])

    return reply.send({
      success: true,
      data: { items, total, page: parseInt(page), pageSize: parseInt(pageSize) },
    })
  })
}
