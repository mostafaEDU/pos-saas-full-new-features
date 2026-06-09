import type { FastifyInstance } from 'fastify'
import bcrypt from 'bcryptjs'
import { z } from 'zod'
import { prisma } from '../../plugins/db.js'

const loginSchema = z.object({
  email: z.string().email(),
  password: z.string().min(8),
})

export async function adminAuthRoutes(app: FastifyInstance) {
  // POST /admin/auth/login
  app.post('/auth/login', async (request, reply) => {
    const body = loginSchema.safeParse(request.body)
    if (!body.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: body.error.issues[0].message },
      })
    }

    const admin = await prisma.adminUser.findUnique({
      where: { email: body.data.email },
    })

    if (!admin || !admin.isActive) {
      return reply.status(401).send({
        success: false,
        error: { code: 'INVALID_CREDENTIALS', message: 'Invalid email or password.' },
      })
    }

    const passwordValid = await bcrypt.compare(body.data.password, admin.passwordHash)
    if (!passwordValid) {
      return reply.status(401).send({
        success: false,
        error: { code: 'INVALID_CREDENTIALS', message: 'Invalid email or password.' },
      })
    }

    const token = app.jwt.sign(
      { adminUserId: admin.id, role: 'SUPER_ADMIN' },
      { expiresIn: '12h' }
    )

    return reply.send({
      success: true,
      data: {
        token,
        admin: { id: admin.id, name: admin.name, email: admin.email },
      },
    })
  })

  // POST /admin/auth/logout  (client just discards the token — stateless)
  app.post('/auth/logout', async (_request, reply) => {
    return reply.send({ success: true, data: null })
  })
}
