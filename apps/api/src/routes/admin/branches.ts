import type { FastifyInstance } from 'fastify'
import { z } from 'zod'
import { prisma } from '../../plugins/db.js'
import { addAdminHook } from '../../middleware/auth.js'

const branchSchema = z.object({
  name:    z.string().min(2),
  address: z.string().optional(),
  phone:   z.string().optional(),
})

export async function branchRoutes(app: FastifyInstance) {
  addAdminHook(app)

  // GET /admin/branches?businessId=
  app.get('/branches', async (request, reply) => {
    const { businessId } = request.query as { businessId?: string }

    if (!businessId) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'businessId is required' },
      })
    }

    const branches = await prisma.branch.findMany({
      where:   { businessId },
      include: { _count: { select: { users: true, sales: true } } },
      orderBy: { name: 'asc' },
    })

    return reply.send({ success: true, data: branches })
  })

  // POST /admin/branches
  app.post('/branches', async (request, reply) => {
    const { businessId } = request.body as any
    const body = branchSchema.safeParse(request.body)

    if (!body.success || !businessId) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.success ? 'businessId required' : body.error.issues[0].message },
      })
    }

    const branch = await prisma.branch.create({
      data: { businessId, ...body.data },
    })

    return reply.status(201).send({ success: true, data: branch })
  })

  // PATCH /admin/branches/:branchId
  app.patch('/branches/:branchId', async (request, reply) => {
    const { branchId } = request.params as { branchId: string }
    const body = branchSchema.partial().safeParse(request.body)

    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const branch = await prisma.branch.update({
      where: { id: branchId },
      data:  body.data,
    })

    return reply.send({ success: true, data: branch })
  })

  // POST /admin/branches/:branchId/deactivate
  app.post('/branches/:branchId/deactivate', async (request, reply) => {
    const { branchId } = request.params as { branchId: string }
    await prisma.branch.update({
      where: { id: branchId },
      data:  { isActive: false },
    })
    return reply.send({ success: true, data: null })
  })
}
