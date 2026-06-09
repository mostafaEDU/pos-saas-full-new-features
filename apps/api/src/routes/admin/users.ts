import type { FastifyInstance } from 'fastify'
import { z } from 'zod'
import { hashPin } from '../../utils/pinHash.js'
import { prisma } from '../../plugins/db.js'
import { addAdminHook } from '../../middleware/auth.js'

const createUserSchema = z.object({
  businessId: z.string().uuid(),
  branchId:   z.string().uuid().optional(),
  name:       z.string().min(2),
  role:       z.enum(['CASHIER', 'MANAGER']),
  pin:        z.string().min(4).max(6),
})

const updateUserSchema = z.object({
  name:      z.string().min(2).optional(),
  role:      z.enum(['CASHIER', 'MANAGER']).optional(),
  branchId:  z.string().uuid().nullable().optional(),
  isActive:  z.boolean().optional(),
})

export async function userRoutes(app: FastifyInstance) {
  addAdminHook(app)

  // GET /admin/users?businessId=&branchId=
  app.get('/users', async (request, reply) => {
    const { businessId, branchId } = request.query as Record<string, string>

    if (!businessId) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'businessId is required' },
      })
    }

    const users = await prisma.user.findMany({
      where: {
        businessId,
        ...(branchId && { branchId }),
      },
      select: {
        id: true, name: true, role: true,
        branchId: true, isActive: true, createdAt: true,
        branch: { select: { name: true } },
      },
      orderBy: { name: 'asc' },
    })

    return reply.send({ success: true, data: users })
  })

  // POST /admin/users — create a new cashier or manager
  app.post('/users', async (request, reply) => {
    const body = createUserSchema.safeParse(request.body)
    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const pinHash = hashPin(body.data.pin)  // SHA-256 — matches Flutter offline verification

    const user = await prisma.user.create({
      data: {
        businessId: body.data.businessId,
        branchId:   body.data.branchId,
        name:       body.data.name,
        role:       body.data.role,
        pinHash,
      },
      select: {
        id: true, name: true, role: true,
        branchId: true, isActive: true, createdAt: true,
      },
    })

    return reply.status(201).send({ success: true, data: user })
  })

  // PATCH /admin/users/:userId
  app.patch('/users/:userId', async (request, reply) => {
    const { userId } = request.params as { userId: string }
    const body = updateUserSchema.safeParse(request.body)

    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const user = await prisma.user.update({
      where: { id: userId },
      data:  body.data,
      select: {
        id: true, name: true, role: true,
        branchId: true, isActive: true,
      },
    })

    return reply.send({ success: true, data: user })
  })

  // POST /admin/users/:userId/set-pin — admin sets a brand new PIN for a user
  app.post('/users/:userId/set-pin', async (request, reply) => {
    const { userId } = request.params as { userId: string }
    const { pin }    = request.body as { pin: string }

    if (!pin || pin.length < 4 || pin.length > 6) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'PIN must be 4–6 digits' },
      })
    }

    const pinHash = hashPin(pin)  // SHA-256 — matches Flutter offline verification
    await prisma.user.update({
      where: { id: userId },
      data:  { pinHash },
    })

    return reply.send({ success: true, data: null })
  })

  // POST /admin/users/:userId/deactivate
  app.post('/users/:userId/deactivate', async (request, reply) => {
    const { userId } = request.params as { userId: string }
    await prisma.user.update({
      where: { id: userId },
      data:  { isActive: false },
    })
    return reply.send({ success: true, data: null })
  })
}
