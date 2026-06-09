import type { FastifyInstance } from 'fastify'
import { prisma } from '../../plugins/db.js'
import { addLicenseHook } from '../../middleware/auth.js'

// All routes here are called during device activation — before any PIN session exists.
// They are protected by the license JWT returned from POST /app/license/activate.
// The Flutter app must set: Authorization: Bearer <licenseToken>

export async function appDataRoutes(app: FastifyInstance) {
  addLicenseHook(app)

  // GET /app/branches
  app.get('/branches', async (request, reply) => {
    const { businessId } = request.user as { businessId: string }

    const branches = await prisma.branch.findMany({
      where:   { businessId, isActive: true },
      select:  { id: true, name: true, address: true, phone: true },
      orderBy: { name: 'asc' },
    })

    return reply.send({ success: true, data: branches })
  })

  // GET /app/data/users?branchId=
  app.get('/data/users', async (request, reply) => {
    const { businessId } = request.user as { businessId: string }
    const { branchId }   = request.query as { branchId?: string }

    const users = await prisma.user.findMany({
      where: {
        businessId,
        isActive: true,
        ...(branchId && { OR: [{ branchId }, { branchId: null }] }),
      },
      select: {
        id: true, name: true, role: true,
        pinHash: true, branchId: true, isActive: true,
      },
    })

    return reply.send({ success: true, data: users })
  })

  // GET /app/data/categories
  app.get('/data/categories', async (request, reply) => {
    const { businessId } = request.user as { businessId: string }

    const categories = await prisma.category.findMany({
      where:   { businessId },
      select:  { id: true, name: true },
      orderBy: { name: 'asc' },
    })

    return reply.send({ success: true, data: categories })
  })

  // GET /app/data/suppliers
  app.get('/data/suppliers', async (request, reply) => {
    const { businessId } = request.user as { businessId: string }

    const suppliers = await prisma.supplier.findMany({
      where:   { businessId, isActive: true },
      select:  { id: true, name: true, contactPerson: true, contactPhone: true },
      orderBy: { name: 'asc' },
    })

    return reply.send({ success: true, data: suppliers })
  })

  // GET /app/data/products
  app.get('/data/products', async (request, reply) => {
    const { businessId } = request.user as { businessId: string }

    const products = await prisma.product.findMany({
      where:   { businessId, isActive: true },
      select: {
        id: true, name: true, barcode: true,
        shelfPrice: true, costPrice: true,
        stockQty: true, lowStockAt: true,
        categoryId: true, supplierId: true,
        expiryDate: true, imageUrl: true, isActive: true,
      },
      orderBy: { name: 'asc' },
    })

    return reply.send({ success: true, data: products })
  })

  // GET /app/data/customers
  app.get('/data/customers', async (request, reply) => {
    const { businessId } = request.user as { businessId: string }

    const customers = await prisma.customer.findMany({
      where:   { businessId, isActive: true },
      select:  { id: true, name: true, phone: true, address: true, notes: true, isActive: true },
      orderBy: { name: 'asc' },
    })

    return reply.send({ success: true, data: customers })
  })
}
