import { api } from './api.ts'
import type { Plan, LicenseStatus } from '@pos-saas/types'

// ─── Types ────────────────────────────────────────────────────────────────────

export interface Business {
  id: string
  publicId: string
  name: string
  contactName: string
  contactPhone: string
  address: string | null
  notes: string | null
  isActive: boolean
  createdAt: string
  license: {
    id: string
    publicId: string
    plan: Plan
    status: LicenseStatus
    expiresAt: string | null
    activatedAt: string | null
  } | null
  _count?: { users: number; products: number; customers: number }
}

export interface Device {
  id: string
  publicId: string
  label: string | null
  platform: string
  appVersion: string | null
  lastSeenAt: string | null
  revokedAt: string | null
  createdAt: string
  syncHealth: 'ok' | 'overdue' | 'never'
  license: {
    publicId: string
    plan: Plan
    business: { publicId: string; name: string }
  }
}

export interface AppLog {
  id: string
  level: 'INFO' | 'WARN' | 'ERROR'
  event: string
  detail: string | null
  createdAt: string
  syncedAt: string
  device: { publicId: string; label: string | null; platform: string } | null
  branch: { name: string } | null
}

export interface PaginatedResult<T> {
  items: T[]
  total: number
  page: number
  pageSize: number
}

// ─── Dashboard ────────────────────────────────────────────────────────────────

export async function fetchDashboardStats() {
  const [bizRes, deviceRes] = await Promise.all([
    api.get('/businesses?pageSize=1'),
    api.get('/devices'),
  ])
  const businesses: Business[] = bizRes.data.data.items
  const devices: Device[] = deviceRes.data.data

  return {
    totalBusinesses: bizRes.data.data.total as number,
    activeBusinesses: businesses.filter((b) => b.isActive).length,
    totalDevices: devices.length,
    overdueDevices: devices.filter((d) => d.syncHealth === 'overdue').length,
    planBreakdown: {
      STARTER: 0, PRO: 0, ENTERPRISE: 0,
    },
  }
}

// ─── Businesses ───────────────────────────────────────────────────────────────

export async function fetchBusinesses(params: {
  page?: number
  pageSize?: number
  search?: string
}): Promise<PaginatedResult<Business>> {
  const { data } = await api.get('/businesses', { params })
  return data.data
}

export async function fetchBusiness(id: string): Promise<Business> {
  const { data } = await api.get(`/businesses/${id}`)
  return data.data
}

export async function createBusiness(payload: {
  name: string
  contactName: string
  contactPhone: string
  address?: string
  notes?: string
  plan: Plan
}): Promise<Business> {
  const { data } = await api.post('/businesses', payload)
  return data.data
}

export async function updateBusiness(id: string, payload: Partial<{
  name: string
  contactName: string
  contactPhone: string
  address: string
  notes: string
}>): Promise<Business> {
  const { data } = await api.patch(`/businesses/${id}`, payload)
  return data.data
}

export async function deactivateBusiness(id: string): Promise<void> {
  await api.post(`/businesses/${id}/deactivate`)
}

// ─── Licenses ─────────────────────────────────────────────────────────────────

export async function updateLicense(licenseId: string, payload: {
  plan?: Plan
  status?: LicenseStatus
  deliveryEnabled?: boolean
  shiftReportsEnabled?: boolean
  promotionsEnabled?: boolean
  advancedReportsEnabled?: boolean
  branchManagementEnabled?: boolean
  maxBranches?: number
  maxUsers?: number
  maxDevices?: number
  expiresAt?: string
}) {
  const { data } = await api.patch(`/licenses/${licenseId}`, payload)
  return data.data
}

export async function revokeLicense(licenseId: string): Promise<void> {
  await api.post(`/licenses/${licenseId}/revoke`)
}

export async function generatePinReset(payload: {
  userId: string
  deviceId: string
}): Promise<{ resetCode: string; expiresAt: string; note: string }> {
  const { data } = await api.post('/licenses/pin-reset', payload)
  return data.data
}

// ─── Devices ──────────────────────────────────────────────────────────────────

export async function fetchDevices(params?: {
  businessId?: string
  licenseId?: string
}): Promise<Device[]> {
  const { data } = await api.get('/devices', { params })
  return data.data
}

export async function fetchDevice(deviceId: string): Promise<Device & { appLogs: AppLog[] }> {
  const { data } = await api.get(`/devices/${deviceId}`)
  return data.data
}

export async function revokeDevice(deviceId: string): Promise<void> {
  await api.post(`/devices/${deviceId}/revoke`)
}

export async function labelDevice(deviceId: string, label: string): Promise<void> {
  await api.patch(`/devices/${deviceId}/label`, { label })
}

// ─── Logs ─────────────────────────────────────────────────────────────────────

// ─── Users ────────────────────────────────────────────────────────────────────

export interface StaffUser {
  id: string
  name: string
  role: 'CASHIER' | 'MANAGER'
  branchId: string | null
  isActive: boolean
  createdAt: string
  branch?: { name: string } | null
}

export async function fetchUsers(businessId: string, branchId?: string): Promise<StaffUser[]> {
  const { data } = await api.get('/users', { params: { businessId, branchId } })
  return data.data
}

export async function createUser(payload: {
  businessId: string
  branchId?: string
  name: string
  role: 'CASHIER' | 'MANAGER'
  pin: string
}): Promise<StaffUser> {
  const { data } = await api.post('/users', payload)
  return data.data
}

export async function updateUser(userId: string, payload: Partial<{
  name: string
  role: 'CASHIER' | 'MANAGER'
  branchId: string | null
  isActive: boolean
}>): Promise<StaffUser> {
  const { data } = await api.patch(`/users/${userId}`, payload)
  return data.data
}

export async function setUserPin(userId: string, pin: string): Promise<void> {
  await api.post(`/users/${userId}/set-pin`, { pin })
}

export async function deactivateUser(userId: string): Promise<void> {
  await api.post(`/users/${userId}/deactivate`)
}

// ─── Branches ─────────────────────────────────────────────────────────────────

export interface Branch {
  id: string
  businessId: string
  name: string
  address: string | null
  phone: string | null
  isActive: boolean
  createdAt: string
  _count?: { users: number; sales: number }
}

export async function fetchBranches(businessId: string): Promise<Branch[]> {
  const { data } = await api.get('/branches', { params: { businessId } })
  return data.data
}

export async function createBranch(payload: {
  businessId: string
  name: string
  address?: string
  phone?: string
}): Promise<Branch> {
  const { data } = await api.post('/branches', payload)
  return data.data
}

export async function updateBranch(branchId: string, payload: Partial<{
  name: string
  address: string
  phone: string
}>): Promise<Branch> {
  const { data } = await api.patch(`/branches/${branchId}`, payload)
  return data.data
}

export async function deactivateBranch(branchId: string): Promise<void> {
  await api.post(`/branches/${branchId}/deactivate`)
}

// ─── Logs ─────────────────────────────────────────────────────────────────────

export async function fetchLogs(params: {
  businessId?: string
  deviceId?: string
  level?: string
  event?: string
  from?: string
  to?: string
  page?: number
  pageSize?: number
}): Promise<PaginatedResult<AppLog>> {
  const { data } = await api.get('/logs', { params })
  return data.data
}
