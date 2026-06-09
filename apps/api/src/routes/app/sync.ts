import type { FastifyInstance } from 'fastify'
import { z } from 'zod'
import { prisma } from '../../plugins/db.js'
import { addAppHook } from '../../middleware/auth.js'

// ─── Payload schemas ──────────────────────────────────────────────────────────

const saleItemSchema = z.object({
  id:          z.string().uuid(),
  productId:   z.string().uuid(),
  productName: z.string(),
  unitPrice:   z.number().int().nonnegative(),
  quantity:    z.number().int().positive(),
  discount:    z.number().int().nonnegative().default(0),
  total:       z.number().int().nonnegative(),
})

const saleSchema = z.object({
  id:            z.string().uuid(),
  branchId:      z.string().uuid(),
  userId:        z.string().uuid(),
  customerId:    z.string().uuid().optional(),
  sessionId:     z.string().uuid().optional(),
  status:        z.enum(['COMPLETED', 'REFUNDED', 'HELD']).default('COMPLETED'),
  paymentMethod: z.enum(['CASH']).default('CASH'),
  subtotal:      z.number().int().nonnegative(),
  discountAmount: z.number().int().nonnegative().default(0),
  total:         z.number().int().nonnegative(),
  note:          z.string().optional(),
  createdAt:     z.string().datetime(),
  items:         z.array(saleItemSchema),
})

const inventoryMovementSchema = z.object({
  id:        z.string().uuid(),
  productId: z.string().uuid(),
  branchId:  z.string().uuid(),
  type:      z.enum(['SALE', 'REFUND', 'ADJUSTMENT', 'INITIAL']),
  delta:     z.number().int(),
  note:      z.string().optional(),
  saleId:    z.string().uuid().optional(),
  createdAt: z.string().datetime(),
})

const debtEventSchema = z.object({
  id:         z.string().uuid(),
  customerId: z.string().uuid(),
  saleId:     z.string().uuid().optional(),
  type:       z.enum(['CHARGE', 'PAYMENT']),
  amount:     z.number().int().positive(),
  note:       z.string().optional(),
  createdAt:  z.string().datetime(),
})

// New customers created on the device (offline)
const customerSchema = z.object({
  id:        z.string().uuid(),
  name:      z.string().min(1),
  phone:     z.string().optional(),
  address:   z.string().optional(),
  notes:     z.string().optional(),
  createdAt: z.string().datetime(),
})

// Products created or edited on the device (manager)
const productSchema = z.object({
  id:         z.string().uuid(),
  name:       z.string().min(1),
  barcode:    z.string().optional(),
  shelfPrice: z.number().int().nonnegative(),
  costPrice:  z.number().int().nonnegative().optional(),
  stockQty:   z.number().int().nonnegative(),
  lowStockAt: z.number().int().nonnegative().optional(),
  categoryId: z.string().uuid().optional(),
  supplierId: z.string().uuid().optional(),
  imageUrl:   z.string().url().optional().nullable(),
  isActive:   z.boolean().default(true),
  createdAt:  z.string().datetime(),
})

// Deliveries attached to sales
const deliverySchema = z.object({
  id:           z.string().uuid(),
  saleId:       z.string().uuid(),
  customerName: z.string(),
  phone:        z.string(),
  address:      z.string(),
  deliveryFee:  z.number().int().nonnegative(),
  status:       z.enum(['PENDING', 'DISPATCHED', 'DELIVERED', 'FAILED']),
  note:         z.string().optional(),
  createdAt:    z.string().datetime(),
})

// Shift sessions (Pro/Enterprise)
const shiftSessionSchema = z.object({
  id:          z.string().uuid(),
  branchId:    z.string().uuid(),
  userId:      z.string().uuid(),
  openingCash: z.number().int().nonnegative(),
  closingCash: z.number().int().nonnegative().optional(),
  startedAt:   z.string().datetime(),
  endedAt:     z.string().datetime().optional(),
})

const appLogSchema = z.object({
  id:       z.string().uuid(),
  branchId: z.string().uuid().optional(),
  level:    z.enum(['INFO', 'WARN', 'ERROR']),
  event:    z.enum([
    'SALE_CREATED', 'SALE_REFUNDED', 'SYNC_SUCCESS', 'SYNC_FAILED',
    'LOGIN_SUCCESS', 'LOGIN_FAILED', 'PIN_RESET', 'LICENSE_VALIDATED',
    'LICENSE_EXPIRED', 'INVENTORY_ADJUSTED', 'DEBT_PAYMENT', 'APP_ERROR',
  ]),
  detail:    z.string().optional(),
  createdAt: z.string().datetime(),
})

const syncPayloadSchema = z.object({
  devicePublicId:      z.string(),
  hardwareId:          z.string(),
  appVersion:          z.string().optional(),
  sales:               z.array(saleSchema).default([]),
  inventoryMovements:  z.array(inventoryMovementSchema).default([]),
  debtEvents:          z.array(debtEventSchema).default([]),
  customers:           z.array(customerSchema).default([]),
  products:            z.array(productSchema).default([]),
  deliveries:          z.array(deliverySchema).default([]),
  shiftSessions:       z.array(shiftSessionSchema).default([]),
  logs:                z.array(appLogSchema).default([]),
})

// ─── Route ────────────────────────────────────────────────────────────────────

export async function syncRoutes(app: FastifyInstance) {
  addAppHook(app)

  // POST /app/sync
  // The Flutter app POSTs all pending local records in one batch.
  // Every entity uses UUIDs generated on the device — no server round-trip needed.
  // Duplicate IDs are silently skipped (idempotent).
  app.post('/sync', async (request, reply) => {
    const { businessId, deviceId: sessionDeviceId } = request.user as {
      businessId: string
      deviceId:   string
    }

    const body = syncPayloadSchema.safeParse(request.body)
    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const { sales, inventoryMovements, debtEvents, customers,
            products, deliveries, shiftSessions, logs } = body.data

    const results = {
      sales:              { accepted: 0, skipped: 0 },
      inventoryMovements: { accepted: 0, skipped: 0 },
      debtEvents:         { accepted: 0, skipped: 0 },
      customers:          { accepted: 0, skipped: 0 },
      products:           { accepted: 0, skipped: 0 },
      deliveries:         { accepted: 0, skipped: 0 },
      shiftSessions:      { accepted: 0, skipped: 0 },
      logs:               { accepted: 0 },
    }

    // ── Customers (new ones created offline) ──────────────────────────────────
    for (const customer of customers) {
      const exists = await prisma.customer.findUnique({ where: { id: customer.id } })
      if (exists) { results.customers.skipped++; continue }

      await prisma.customer.create({
        data: {
          id:         customer.id,
          businessId,
          name:       customer.name,
          phone:      customer.phone,
          address:    customer.address,
          notes:      customer.notes,
          isActive:   true,
          createdAt:  new Date(customer.createdAt),
          updatedAt:  new Date(customer.createdAt),
        },
      })
      results.customers.accepted++
    }

    // ── Products (new/updated products from manager offline) ──────────────────
    for (const product of products) {
      const exists = await prisma.product.findUnique({ where: { id: product.id } })
      if (exists) {
        // Update if it already exists (manager may have edited it offline)
        await prisma.product.update({
          where: { id: product.id },
          data: {
            name:       product.name,
            barcode:    product.barcode,
            shelfPrice: product.shelfPrice,
            costPrice:  product.costPrice,
            lowStockAt: product.lowStockAt,
            categoryId: product.categoryId,
            supplierId: product.supplierId,
            imageUrl:   product.imageUrl ?? undefined,
            isActive:   product.isActive,
            updatedAt:  new Date(),
          },
        })
        results.products.skipped++ // counts as "already existed"
        continue
      }

      await prisma.product.create({
        data: {
          id:         product.id,
          businessId,
          name:       product.name,
          barcode:    product.barcode,
          shelfPrice: product.shelfPrice,
          costPrice:  product.costPrice,
          stockQty:   product.stockQty,
          lowStockAt: product.lowStockAt,
          categoryId: product.categoryId,
          supplierId: product.supplierId,
          imageUrl:   product.imageUrl ?? undefined,
          isActive:   product.isActive,
          createdAt:  new Date(product.createdAt),
          updatedAt:  new Date(product.createdAt),
        },
      })
      results.products.accepted++
    }

    // ── Sales (append-only — device UUIDs guarantee no collision) ────────────
    for (const sale of sales) {
      const exists = await prisma.sale.findUnique({ where: { id: sale.id } })
      if (exists) { results.sales.skipped++; continue }

      await prisma.sale.create({
        data: {
          id:             sale.id,
          businessId,
          branchId:       sale.branchId,
          userId:         sale.userId,
          customerId:     sale.customerId,
          sessionId:      sale.sessionId,
          status:         sale.status,
          paymentMethod:  sale.paymentMethod,
          subtotal:       sale.subtotal,
          discountAmount: sale.discountAmount,
          total:          sale.total,
          note:           sale.note,
          createdAt:      new Date(sale.createdAt),
          deviceId:       sessionDeviceId,
          syncStatus:     'SYNCED',
          syncedAt:       new Date(),
          items: {
            create: sale.items.map((item) => ({
              id:          item.id,
              productId:   item.productId,
              productName: item.productName,
              unitPrice:   item.unitPrice,
              quantity:    item.quantity,
              discount:    item.discount,
              total:       item.total,
            })),
          },
        },
      })
      results.sales.accepted++
    }

    // ── Inventory movements (delta events — never raw overwrites) ────────────
    for (const movement of inventoryMovements) {
      const exists = await prisma.inventoryMovement.findUnique({ where: { id: movement.id } })
      if (exists) { results.inventoryMovements.skipped++; continue }

      await prisma.$transaction(async (tx: any) => {
        await tx.inventoryMovement.create({
          data: {
            id:         movement.id,
            businessId,
            productId:  movement.productId,
            branchId:   movement.branchId,
            type:       movement.type,
            delta:      movement.delta,
            note:       movement.note,
            saleId:     movement.saleId,
            createdAt:  new Date(movement.createdAt),
            deviceId:   sessionDeviceId,
            syncStatus: 'SYNCED',
            syncedAt:   new Date(),
          },
        })
        // Apply delta to server-side stock — server is the source of truth
        await tx.product.update({
          where: { id: movement.productId },
          data:  { stockQty: { increment: movement.delta } },
        })
      })
      results.inventoryMovements.accepted++
    }

    // ── Debt events (event log — balance always derived, never stored raw) ────
    for (const event of debtEvents) {
      const exists = await prisma.debtEvent.findUnique({ where: { id: event.id } })
      if (exists) { results.debtEvents.skipped++; continue }

      await prisma.debtEvent.create({
        data: {
          id:         event.id,
          businessId,
          customerId: event.customerId,
          saleId:     event.saleId,
          type:       event.type,
          amount:     event.amount,
          note:       event.note,
          createdAt:  new Date(event.createdAt),
          deviceId:   sessionDeviceId,
          syncStatus: 'SYNCED',
          syncedAt:   new Date(),
        },
      })
      results.debtEvents.accepted++
    }

    // ── Deliveries ────────────────────────────────────────────────────────────
    for (const delivery of deliveries) {
      const exists = await prisma.delivery.findUnique({ where: { id: delivery.id } })
      if (exists) {
        // Update status if delivery already exists (status changes offline)
        await prisma.delivery.update({
          where: { id: delivery.id },
          data:  { status: delivery.status, updatedAt: new Date() },
        })
        results.deliveries.skipped++
        continue
      }

      // Verify the linked sale exists before creating the delivery
      const saleExists = await prisma.sale.findUnique({
        where: { id: delivery.saleId }, select: { id: true },
      })
      if (!saleExists) { results.deliveries.skipped++; continue }

      await prisma.delivery.create({
        data: {
          id:           delivery.id,
          saleId:       delivery.saleId,
          customerName: delivery.customerName,
          phone:        delivery.phone,
          address:      delivery.address,
          deliveryFee:  delivery.deliveryFee,
          status:       delivery.status,
          note:         delivery.note,
          createdAt:    new Date(delivery.createdAt),
          updatedAt:    new Date(delivery.createdAt),
        },
      })
      results.deliveries.accepted++
    }

    // ── Shift sessions (Pro/Enterprise) ───────────────────────────────────────
    for (const session of shiftSessions) {
      const exists = await prisma.shiftSession.findUnique({ where: { id: session.id } })
      if (exists) {
        // Update closing cash if session ended
        if (session.endedAt && session.closingCash != null) {
          await prisma.shiftSession.update({
            where: { id: session.id },
            data:  { closingCash: session.closingCash, endedAt: new Date(session.endedAt) },
          })
        }
        results.shiftSessions.skipped++
        continue
      }

      await prisma.shiftSession.create({
        data: {
          id:          session.id,
          businessId,
          branchId:    session.branchId,
          userId:      session.userId,
          openingCash: session.openingCash,
          closingCash: session.closingCash ?? 0,
          startedAt:   new Date(session.startedAt),
          endedAt:     session.endedAt ? new Date(session.endedAt) : null,
        },
      })
      results.shiftSessions.accepted++
    }

    // ── App logs (best-effort — never block sync if logs fail) ────────────────
    for (const log of logs) {
      try {
        await prisma.appLog.create({
          data: {
            id:         log.id,
            businessId,
            branchId:   log.branchId,
            deviceId:   sessionDeviceId,
            level:      log.level,
            event:      log.event,
            detail:     log.detail,
            createdAt:  new Date(log.createdAt),
          },
        })
        results.logs.accepted++
      } catch {
        // Swallow — logs must never block a sync
      }
    }

    // Mark device as seen
    await prisma.device.update({
      where: { id: sessionDeviceId },
      data:  { lastSeenAt: new Date() },
    })

    // Push catalog updates so devices pick up admin PIN resets and cloud images
    const [updatedUsers, productCatalog] = await Promise.all([
      prisma.user.findMany({
        where:   { businessId, isActive: true },
        select:  {
          id: true, name: true, role: true,
          pinHash: true, branchId: true, isActive: true,
        },
      }),
      prisma.product.findMany({
        where:  { businessId, isActive: true },
        select: {
          id: true, name: true, barcode: true,
          shelfPrice: true, costPrice: true,
          stockQty: true, lowStockAt: true,
          categoryId: true, supplierId: true,
          imageUrl: true, isActive: true,
        },
      }),
    ])

    return reply.send({
      success: true,
      data: {
        results,
        syncedAt: new Date().toISOString(),
        catalog: {
          users:    updatedUsers,
          products: productCatalog,
        },
      },
    })
  })
}
