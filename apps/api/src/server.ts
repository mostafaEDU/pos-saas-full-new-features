import Fastify from 'fastify'
import cors from '@fastify/cors'
import helmet from '@fastify/helmet'
import rateLimit from '@fastify/rate-limit'
import jwt from '@fastify/jwt'

import { env } from './config.js'
import { connectDB, disconnectDB } from './plugins/db.js'

// ── Admin routes ──────────────────────────────────────────────────────────────
import { adminAuthRoutes } from './routes/admin/auth.js'
import { businessRoutes }  from './routes/admin/businesses.js'
import { licenseRoutes }   from './routes/admin/licenses.js'
import { deviceRoutes }    from './routes/admin/devices.js'
import { logsRoutes }      from './routes/admin/logs.js'
import { userRoutes }      from './routes/admin/users.js'
import { branchRoutes }    from './routes/admin/branches.js'

// ── App (POS device) routes ───────────────────────────────────────────────────
import { appAuthRoutes }          from './routes/app/auth.js'
import { licenseActivationRoutes } from './routes/app/license.js'
import { appDataRoutes }          from './routes/app/data.js'
import { syncRoutes }             from './routes/app/sync.js'
import { uploadRoutes }           from './routes/app/upload.js'

export async function buildServer() {
  const app = Fastify({
    logger: {
      level: env.isDev ? 'debug' : 'warn',
      transport: env.isDev
        ? { target: 'pino-pretty', options: { colorize: true } }
        : undefined,
    },
  })

  // ── Security ──────────────────────────────────────────────────────────────
  await app.register(helmet, { contentSecurityPolicy: false })

  await app.register(cors, {
    origin:         env.CORS_ORIGINS,
    methods:        ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'],
    allowedHeaders: ['Content-Type', 'Authorization'],
  })

  await app.register(rateLimit, {
    max:        env.RATE_LIMIT_MAX,
    timeWindow: env.RATE_LIMIT_WINDOW_MS,
    errorResponseBuilder: () => ({
      success: false,
      error: { code: 'RATE_LIMITED', message: 'Too many requests. Please slow down.' },
    }),
  })

  await app.register(jwt, { secret: env.JWT_SECRET })

  // ── Health check ──────────────────────────────────────────────────────────
  app.get('/health', async () => ({
    success: true,
    data: {
      status:    'ok',
      timestamp: new Date().toISOString(),
      version:   process.env.npm_package_version ?? '1.0.0',
    },
  }))

  // ── Admin panel routes (/admin/*) ─────────────────────────────────────────
  // These are only called from the admin panel (your company's internal tool).
  // All routes require a super-admin JWT.
  await app.register(async (adminApp) => {
    await adminApp.register(adminAuthRoutes)  // POST /admin/auth/login
    await adminApp.register(businessRoutes)   // CRUD /admin/businesses
    await adminApp.register(licenseRoutes)    // CRUD /admin/licenses
    await adminApp.register(deviceRoutes)     // CRUD /admin/devices
    await adminApp.register(logsRoutes)       // GET  /admin/logs
    await adminApp.register(userRoutes)       // CRUD /admin/users
    await adminApp.register(branchRoutes)     // CRUD /admin/branches
  }, { prefix: '/admin' })

  // ── POS device routes (/app/*) ────────────────────────────────────────────
  // These are called from the Flutter POS app on the device.
  await app.register(async (posApp) => {
    await posApp.register(appAuthRoutes)           // POST /app/auth/login|pin-reset|me
    await posApp.register(licenseActivationRoutes) // POST /app/license/activate|refresh
    await posApp.register(appDataRoutes)           // GET  /app/branches|data/*
    await posApp.register(syncRoutes)              // POST /app/sync
    await posApp.register(uploadRoutes)            // POST /app/upload/*
  }, { prefix: '/app' })

  // ── Global error handler ──────────────────────────────────────────────────
  app.setErrorHandler((error, _req, reply) => {
    app.log.error(error)
    const statusCode = error.statusCode ?? 500
    const code = statusCode === 429 ? 'RATE_LIMITED'
      : statusCode >= 500 ? 'INTERNAL_ERROR'
      : 'REQUEST_ERROR'

    return reply.status(statusCode).send({
      success: false,
      error: {
        code,
        message: env.isProd && statusCode >= 500
          ? 'Something went wrong. Please try again.'
          : error.message,
      },
    })
  })

  app.setNotFoundHandler((_req, reply) => {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Route not found.' },
    })
  })

  return app
}

// ── Bootstrap ─────────────────────────────────────────────────────────────────
async function main() {
  const app = await buildServer()
  await connectDB()
  app.log.info('Database connected')
  await app.listen({ port: env.PORT, host: env.HOST })

  const signals: NodeJS.Signals[] = ['SIGINT', 'SIGTERM']
  for (const signal of signals) {
    process.on(signal, async () => {
      app.log.info(`Received ${signal} — shutting down gracefully`)
      await app.close()
      await disconnectDB()
      process.exit(0)
    })
  }
}

main().catch((err) => {
  console.error('Fatal error during startup:', err)
  process.exit(1)
})
