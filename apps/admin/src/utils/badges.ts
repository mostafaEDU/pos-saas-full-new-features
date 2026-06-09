import type { Plan, LicenseStatus } from '@pos-saas/types'

export function planBadge(plan: Plan): 'gray' | 'blue' | 'green' {
  return { STARTER: 'gray', PRO: 'blue', ENTERPRISE: 'green' }[plan] as 'gray' | 'blue' | 'green'
}

export function statusBadge(status: LicenseStatus): 'green' | 'red' | 'yellow' | 'gray' {
  return {
    ACTIVE: 'green',
    SUSPENDED: 'yellow',
    REVOKED: 'red',
    EXPIRED: 'gray',
  }[status] as 'green' | 'red' | 'yellow' | 'gray'
}

export function syncHealthBadge(health: 'ok' | 'overdue' | 'never'): 'green' | 'red' | 'gray' {
  return { ok: 'green', overdue: 'red', never: 'gray' }[health] as 'green' | 'red' | 'gray'
}
