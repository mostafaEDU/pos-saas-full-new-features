import { PrismaClient } from '@prisma/client'
import { env } from '../config.js'

export const prisma = new PrismaClient({
  log: env.isDev ? ['query', 'warn', 'error'] : ['warn', 'error'],
})

export async function connectDB(): Promise<void> {
  await prisma.$connect()
}

export async function disconnectDB(): Promise<void> {
  await prisma.$disconnect()
}
