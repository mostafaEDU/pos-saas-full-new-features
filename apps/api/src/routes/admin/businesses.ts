import type { FastifyInstance } from 'fastify'
import { z } from 'zod'
import { prisma } from '../../plugins/db.js'
import { addAdminHook } from '../../middleware/auth.js'
import { generateId, nextBusinessPublicId } from '../../utils/ids.js'
import { hashPin } from '../../utils/pinHash.js'
import { generateRandomPin } from '../../utils/pinGenerator.js'
import { Plan } from '@pos-saas/types'

const createBusinessSchema = z.object({
  name: z.string().min(2),
  contactName: z.string().min(2),
  contactPhone: z.string().min(7),
  address: z.string().optional(),
  notes: z.string().optional(),
  plan: z.nativeEnum(Plan).default(Plan.STARTER),
})

export async function businessRoutes(app: FastifyInstance) {
  addAdminHook(app)

  // GET /admin/businesses
  app.get('/businesses', async (request, reply) => {
    const { page = '1', pageSize = '20', search } = request.query as Record<string, string>
    const skip = (parseInt(page) - 1) * parseInt(pageSize)

    const where = search
      ? { OR: [{ name: { contains: search } }, { contactName: { contains: search } }] }
      : {}

    const [items, total] = await Promise.all([
      prisma.business.findMany({
        where,
        skip,
        take: parseInt(pageSize),
        include: { license: { select: { plan: true, status: true, expiresAt: true } } },
        orderBy: { createdAt: 'desc' },
      }),
      prisma.business.count({ where }),
    ])

    return reply.send({
      success: true,
      data: { items, total, page: parseInt(page), pageSize: parseInt(pageSize) },
    })
  })

  // GET /admin/businesses/:id
  app.get('/businesses/:id', async (request, reply) => {
    const { id } = request.params as { id: string }

    const business = await prisma.business.findUnique({
      where: { id },
      include: {
        license: { include: { devices: true } },
        branches: true,
        _count: { select: { users: true, products: true, customers: true } },
      },
    })

    if (!business) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Business not found.' },
      })
    }

    return reply.send({ success: true, data: business })
  })

  // POST /admin/businesses — register a new client business + create their license
  app.post('/businesses', async (request, reply) => {
    const body = createBusinessSchema.safeParse(request.body)
    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const publicId        = await nextBusinessPublicId()
    const licensePublicId = generateId('LIC')
    const managerPin      = generateRandomPin()

    const business = await prisma.$transaction(async (tx: any) => {
      const biz = await tx.business.create({
        data: {
          publicId,
          name: body.data.name,
          contactName: body.data.contactName,
          contactPhone: body.data.contactPhone,
          address: body.data.address,
          notes: body.data.notes,
        },
      })

      await tx.license.create({
        data: {
          publicId: licensePublicId,
          businessId: biz.id,
          plan: body.data.plan,
          status: 'ACTIVE',
        },
      })

      const branch = await tx.branch.create({
        data: {
          businessId: biz.id,
          name: 'Main Branch',
        },
      })

      await tx.user.create({
        data: {
          businessId: biz.id,
          branchId:   branch.id,
          name:       `${body.data.contactName} (Manager)`,
          role:       'MANAGER',
          pinHash:    hashPin(managerPin),
        },
      })

      return biz
    })

    const result = await prisma.business.findUnique({
      where: { id: business.id },
      include: { license: true, branches: true },
    })

    return reply.status(201).send({
      success: true,
      data: {
        ...result,
        initialCredentials: {
          licenseKey: licensePublicId,
          managerPin,
          note: 'Save these credentials now — the manager PIN is shown only once.',
        },
      },
    })
  })

  // PATCH /admin/businesses/:id
  app.patch('/businesses/:id', async (request, reply) => {
    const { id } = request.params as { id: string }
    const body = createBusinessSchema.partial().safeParse(request.body)

    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const { plan: _plan, ...updateData } = body.data

    const business = await prisma.business.update({
      where: { id },
      data: updateData,
    })

    return reply.send({ success: true, data: business })
  })

  // POST /admin/businesses/:id/deactivate
  app.post('/businesses/:id/deactivate', async (request, reply) => {
    const { id } = request.params as { id: string }

    await prisma.business.update({
      where: { id },
      data: { isActive: false },
    })

    return reply.send({ success: true, data: null })
  })
}
