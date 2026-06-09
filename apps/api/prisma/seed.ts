import { PrismaClient } from '@prisma/client'
import bcrypt from 'bcryptjs'
import { createHash } from 'crypto'
import { config } from 'dotenv'
config()

const prisma = new PrismaClient()

// PINs use SHA-256 (fast, offline-verifiable by the Flutter app)
// Admin passwords use bcrypt (brute-force resistant, server-side only)
function hashPin(pin: string): string {
  return createHash('sha256').update(pin).digest('hex')
}

async function main() {
  console.log('🌱 Seeding database...')

  // ── Super admin (bcrypt for password — internet-facing account) ───────────
  const adminEmail    = process.env.SUPER_ADMIN_EMAIL    ?? 'admin@yourcompany.com'
  const adminPassword = process.env.SUPER_ADMIN_PASSWORD ?? 'admin123456'
  const adminHash     = await bcrypt.hash(adminPassword, 10)

  const admin = await prisma.adminUser.upsert({
    where:  { email: adminEmail },
    update: { passwordHash: adminHash, isActive: true },
    create: { email: adminEmail, passwordHash: adminHash, name: 'Super Admin' },
  })

  console.log(`✅ Admin user ready`)
  console.log(`   Email:    ${admin.email}`)
  console.log(`   Password: ${adminPassword}`)

  // ── Sample business ───────────────────────────────────────────────────────
  const existingBiz = await prisma.business.findFirst({
    where: { publicId: 'BUS-000001' },
  })

  if (!existingBiz) {
    const business = await prisma.business.create({
      data: {
        publicId:     'BUS-000001',
        name:         'Ahmad General Store',
        contactName:  'Ahmad Karimi',
        contactPhone: '+93-700-123456',
        address:      'Kabul, Afghanistan',
        license: {
          create: {
            publicId:    'LIC-DEV00001',
            plan:        'STARTER',
            status:      'ACTIVE',
            activatedAt: new Date(),
          },
        },
        branches: {
          create: { name: 'Main Branch', address: 'Kabul City Center' },
        },
      },
      include: { branches: true, license: true },
    })

    // PINs are SHA-256 hashed — must match Flutter's SecureStorageService.hashPin()
    await prisma.user.create({
      data: {
        businessId: business.id,
        branchId:   business.branches[0].id,
        name:       'Ahmad (Manager)',
        role:       'MANAGER',
        pinHash:    hashPin('123456'),
      },
    })

    await prisma.user.create({
      data: {
        businessId: business.id,
        branchId:   business.branches[0].id,
        name:       'Fatima (Cashier)',
        role:       'CASHIER',
        pinHash:    hashPin('654321'),
      },
    })

    // Sample categories
    const [beverages, snacks] = await Promise.all([
      prisma.category.create({ data: { businessId: business.id, name: 'Beverages' } }),
      prisma.category.create({ data: { businessId: business.id, name: 'Snacks' } }),
    ])

    const supplier = await prisma.supplier.create({
      data: {
        businessId:    business.id,
        name:          'Kabul Wholesale Co.',
        contactPerson: 'Rahmat',
        contactPhone:  '+93-799-000111',
      },
    })

    await prisma.product.createMany({
      data: [
        {
          businessId: business.id, categoryId: beverages.id, supplierId: supplier.id,
          name: 'Water 1.5L',     barcode: '6281003014547',
          shelfPrice: 20, costPrice: 14, stockQty: 100, lowStockAt: 10,
        },
        {
          businessId: business.id, categoryId: beverages.id, supplierId: supplier.id,
          name: 'Coca Cola 330ml', barcode: '5000112637922',
          shelfPrice: 35, costPrice: 25, stockQty: 60, lowStockAt: 10,
        },
        {
          businessId: business.id, categoryId: snacks.id, supplierId: supplier.id,
          name: 'Lays Classic 40g', barcode: '6221007502027',
          shelfPrice: 50, costPrice: 35, stockQty: 40, lowStockAt: 5,
        },
      ],
    })

    console.log(`\n✅ Sample business created`)
    console.log(`   Business:    ${business.name} (${business.publicId})`)
    console.log(`   License key: LIC-DEV00001`)
    console.log(`   Manager PIN: 123456  (name: Ahmad)`)
    console.log(`   Cashier PIN: 654321  (name: Fatima)`)
  } else {
    console.log('ℹ️  Sample business already exists — skipping')
  }

  console.log('\n✅ Seed complete\n')
}

main()
  .catch((e) => { console.error('❌ Seed failed:', e); process.exit(1) })
  .finally(() => prisma.$disconnect())
