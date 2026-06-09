import { randomBytes } from 'crypto'
import { prisma } from '../plugins/db.js'

// Generates a random uppercase hex ID with a prefix
// e.g. generateId('LIC') => 'LIC-3F9A2B1C'
export function generateId(prefix: string, length = 8): string {
  const hex = randomBytes(length / 2).toString('hex').toUpperCase()
  return `${prefix}-${hex}`
}

// Generates a sequential BUS-000001 style ID
export async function nextBusinessPublicId(): Promise<string> {
  const count = await prisma.business.count()
  const padded = String(count + 1).padStart(6, '0')
  return `BUS-${padded}`
}

// Generates a sequential DEV-000001 style ID
export async function nextDevicePublicId(): Promise<string> {
  const count = await prisma.device.count()
  const padded = String(count + 1).padStart(6, '0')
  return `DEV-${padded}`
}
