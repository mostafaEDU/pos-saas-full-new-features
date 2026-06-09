// ─── Plan & Licensing ────────────────────────────────────────────────────────

export enum Plan {
  STARTER = 'STARTER',
  PRO = 'PRO',
  ENTERPRISE = 'ENTERPRISE',
}

export enum LicenseStatus {
  ACTIVE = 'ACTIVE',
  SUSPENDED = 'SUSPENDED',
  REVOKED = 'REVOKED',
  EXPIRED = 'EXPIRED',
}

export interface PlanCapabilities {
  maxBranches: number        // -1 = unlimited
  maxUsers: number           // -1 = unlimited
  maxDevices: number         // -1 = unlimited
  deliveryEnabled: boolean
  shiftReportsEnabled: boolean
  promotionsEnabled: boolean
  advancedReportsEnabled: boolean
  branchManagementEnabled: boolean
}

export const PLAN_CAPABILITIES: Record<Plan, PlanCapabilities> = {
  [Plan.STARTER]: {
    maxBranches: 1,
    maxUsers: 3,
    maxDevices: 2,
    deliveryEnabled: false,
    shiftReportsEnabled: false,
    promotionsEnabled: false,
    advancedReportsEnabled: false,
    branchManagementEnabled: false,
  },
  [Plan.PRO]: {
    maxBranches: 3,
    maxUsers: 10,
    maxDevices: 5,
    deliveryEnabled: true,
    shiftReportsEnabled: true,
    promotionsEnabled: true,
    advancedReportsEnabled: true,
    branchManagementEnabled: true,
  },
  [Plan.ENTERPRISE]: {
    maxBranches: -1,
    maxUsers: -1,
    maxDevices: -1,
    deliveryEnabled: true,
    shiftReportsEnabled: true,
    promotionsEnabled: true,
    advancedReportsEnabled: true,
    branchManagementEnabled: true,
  },
}

// ─── User Roles ───────────────────────────────────────────────────────────────

export enum UserRole {
  CASHIER = 'CASHIER',
  MANAGER = 'MANAGER',
  SUPER_ADMIN = 'SUPER_ADMIN', // your company only — admin panel
}

// ─── Sync ─────────────────────────────────────────────────────────────────────

export enum SyncStatus {
  PENDING = 'PENDING',
  SYNCED = 'SYNCED',
  FAILED = 'FAILED',
}

export enum SyncEntityType {
  SALE = 'SALE',
  SALE_ITEM = 'SALE_ITEM',
  INVENTORY_MOVEMENT = 'INVENTORY_MOVEMENT',
  DEBT_EVENT = 'DEBT_EVENT',
  CUSTOMER = 'CUSTOMER',
  PRODUCT = 'PRODUCT',
  APP_LOG = 'APP_LOG',
  SETTINGS = 'SETTINGS',
}

// ─── Sales ────────────────────────────────────────────────────────────────────

export enum SaleStatus {
  COMPLETED = 'COMPLETED',
  REFUNDED = 'REFUNDED',
  HELD = 'HELD',
}

export enum PaymentMethod {
  CASH = 'CASH',
  // MOBILE_WALLET = 'MOBILE_WALLET',  // future module
}

// ─── Delivery ─────────────────────────────────────────────────────────────────

export enum DeliveryStatus {
  PENDING = 'PENDING',
  DISPATCHED = 'DISPATCHED',
  DELIVERED = 'DELIVERED',
  FAILED = 'FAILED',
}

// ─── Logs ─────────────────────────────────────────────────────────────────────

export enum LogLevel {
  INFO = 'INFO',
  WARN = 'WARN',
  ERROR = 'ERROR',
}

export enum LogEvent {
  SALE_CREATED = 'SALE_CREATED',
  SALE_REFUNDED = 'SALE_REFUNDED',
  SYNC_SUCCESS = 'SYNC_SUCCESS',
  SYNC_FAILED = 'SYNC_FAILED',
  LOGIN_SUCCESS = 'LOGIN_SUCCESS',
  LOGIN_FAILED = 'LOGIN_FAILED',
  PIN_RESET = 'PIN_RESET',
  LICENSE_VALIDATED = 'LICENSE_VALIDATED',
  LICENSE_EXPIRED = 'LICENSE_EXPIRED',
  INVENTORY_ADJUSTED = 'INVENTORY_ADJUSTED',
  DEBT_PAYMENT = 'DEBT_PAYMENT',
  APP_ERROR = 'APP_ERROR',
}

// ─── License JWT payload (validated locally on device) ───────────────────────

export interface LicenseTokenPayload {
  businessId: string
  licenseId: string
  deviceId: string
  plan: Plan
  capabilities: PlanCapabilities
  issuedAt: number   // unix timestamp
  expiresAt: number  // unix timestamp — 14 day grace window from last sync
}

// ─── API response envelope ────────────────────────────────────────────────────

export interface ApiResponse<T = unknown> {
  success: boolean
  data?: T
  error?: {
    code: string
    message: string
  }
}

export interface PaginatedResponse<T> {
  items: T[]
  total: number
  page: number
  pageSize: number
}
