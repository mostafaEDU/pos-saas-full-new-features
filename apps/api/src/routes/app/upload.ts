import type { FastifyInstance } from 'fastify'
import multipart from '@fastify/multipart'
import { prisma } from '../../plugins/db.js'
import { addAppHook } from '../../middleware/auth.js'
import { uploadProductImage } from '../../utils/cloudinary.js'

export async function uploadRoutes(app: FastifyInstance) {
  addAppHook(app)

  await app.register(multipart, {
    limits: { fileSize: 5 * 1024 * 1024 }, // 5 MB
  })

  // POST /app/upload/product-image — upload product photo (Cloudinary when configured)
  app.post('/upload/product-image', async (request, reply) => {
    const { businessId } = request.user as { businessId: string }

    const data = await request.file()
    if (!data) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'No image file provided.' },
      })
    }

    const productId = (data.fields.productId as { value?: string } | undefined)?.value
    if (!productId) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'productId is required.' },
      })
    }

    const product = await prisma.product.findFirst({
      where: { id: productId, businessId },
    })
    if (!product) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Product not found.' },
      })
    }

    const buffer = await data.toBuffer()
    const imageUrl = await uploadProductImage(buffer, businessId, productId)

    if (imageUrl) {
      await prisma.product.update({
        where: { id: productId },
        data:  { imageUrl, updatedAt: new Date() },
      })
    }

    return reply.send({
      success: true,
      data: {
        imageUrl,
        cloudEnabled: imageUrl != null,
      },
    })
  })
}
