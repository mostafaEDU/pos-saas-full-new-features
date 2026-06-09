import { useQuery } from '@tanstack/react-query'
import { Building2, Smartphone, AlertTriangle, Activity } from 'lucide-react'
import { formatDistanceToNow } from 'date-fns'
import { fetchBusinesses, fetchDevices, fetchLogs } from '../../services/endpoints.ts'
import { StatCard, PageLoader, Badge } from '../../components/ui/index.tsx'
import { PageHeader, PageShell } from '../../components/shared/PageHeader.tsx'
import { planBadge, syncHealthBadge } from '../../utils/badges.ts'

export function DashboardPage() {
  const { data: businesses, isLoading: bizLoading } = useQuery({
    queryKey: ['businesses', { page: 1, pageSize: 5 }],
    queryFn: () => fetchBusinesses({ page: 1, pageSize: 5 }),
  })

  const { data: devices, isLoading: devLoading } = useQuery({
    queryKey: ['devices'],
    queryFn: () => fetchDevices(),
  })

  const { data: recentLogs } = useQuery({
    queryKey: ['logs', { level: 'ERROR', pageSize: 8 }],
    queryFn: () => fetchLogs({ level: 'ERROR', pageSize: 8 }),
  })

  if (bizLoading || devLoading) return <PageLoader />

  const totalBusinesses  = businesses?.total ?? 0
  const activeBusinesses = businesses?.items.filter((b) => b.isActive).length ?? 0
  const totalDevices     = devices?.length ?? 0
  const overdueDevices   = devices?.filter((d) => d.syncHealth === 'overdue').length ?? 0
  const neverDevices     = devices?.filter((d) => d.syncHealth === 'never').length ?? 0

  return (
    <PageShell>
      <PageHeader
        title="Dashboard"
        description="Overview of all businesses, devices, and system health"
      />

      {/* ── Stats ── */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-4 mb-8">
        <StatCard
          label="Total businesses"
          value={totalBusinesses}
          sub={`${activeBusinesses} active`}
          icon={<Building2 className="w-5 h-5" />}
          accent="blue"
        />
        <StatCard
          label="Registered devices"
          value={totalDevices}
          sub={`${totalDevices - overdueDevices - neverDevices} synced ok`}
          icon={<Smartphone className="w-5 h-5" />}
          accent="green"
        />
        <StatCard
          label="Sync overdue"
          value={overdueDevices}
          sub="Not synced in 3+ days"
          icon={<AlertTriangle className="w-5 h-5" />}
          accent={overdueDevices > 0 ? 'red' : 'green'}
        />
        <StatCard
          label="Recent errors"
          value={recentLogs?.total ?? 0}
          sub="Last 50 error logs"
          icon={<Activity className="w-5 h-5" />}
          accent={recentLogs && recentLogs.total > 0 ? 'yellow' : 'green'}
        />
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        {/* ── Recent businesses ── */}
        <div className="card p-5">
          <h2 className="text-sm font-semibold text-gray-900 mb-4">Recent businesses</h2>
          {businesses?.items.length === 0 ? (
            <p className="text-sm text-gray-400 text-center py-6">No businesses yet</p>
          ) : (
            <div className="space-y-2">
              {businesses?.items.map((b) => (
                <div key={b.id} className="flex items-center justify-between py-2 border-b border-gray-50 last:border-0">
                  <div>
                    <p className="text-sm font-medium text-gray-900">{b.name}</p>
                    <p className="text-xs text-gray-400">{b.publicId} · {b.contactPhone}</p>
                  </div>
                  <div className="flex items-center gap-2">
                    {b.license && <Badge variant={planBadge(b.license.plan)}>{b.license.plan}</Badge>}
                    {!b.isActive && <Badge variant="red">Inactive</Badge>}
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>

        {/* ── Device health ── */}
        <div className="card p-5">
          <h2 className="text-sm font-semibold text-gray-900 mb-4">Device health</h2>
          {!devices || devices.length === 0 ? (
            <p className="text-sm text-gray-400 text-center py-6">No devices registered</p>
          ) : (
            <div className="space-y-2">
              {devices.slice(0, 8).map((d) => (
                <div key={d.id} className="flex items-center justify-between py-2 border-b border-gray-50 last:border-0">
                  <div>
                    <p className="text-sm font-medium text-gray-900">
                      {d.label ?? d.publicId}
                    </p>
                    <p className="text-xs text-gray-400">
                      {d.license.business.name} · {d.platform}
                    </p>
                  </div>
                  <div className="flex items-center gap-2">
                    <Badge variant={syncHealthBadge(d.syncHealth)}>
                      {d.syncHealth === 'ok'
                        ? d.lastSeenAt
                          ? formatDistanceToNow(new Date(d.lastSeenAt), { addSuffix: true })
                          : 'ok'
                        : d.syncHealth}
                    </Badge>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>

      {/* ── Recent errors ── */}
      {recentLogs && recentLogs.items.length > 0 && (
        <div className="card p-5 mt-6">
          <h2 className="text-sm font-semibold text-gray-900 mb-4">Recent errors</h2>
          <div className="space-y-2">
            {recentLogs.items.map((log) => (
              <div key={log.id} className="flex items-start gap-3 py-2 border-b border-gray-50 last:border-0">
                <Badge variant="red">{log.level}</Badge>
                <div className="min-w-0">
                  <p className="text-sm font-medium text-gray-900">{log.event}</p>
                  {log.detail && <p className="text-xs text-gray-500 truncate">{log.detail}</p>}
                  <p className="text-xs text-gray-400 mt-0.5">
                    {log.device?.label ?? log.device?.publicId ?? 'Unknown device'} ·{' '}
                    {formatDistanceToNow(new Date(log.createdAt), { addSuffix: true })}
                  </p>
                </div>
              </div>
            ))}
          </div>
        </div>
      )}
    </PageShell>
  )
}
