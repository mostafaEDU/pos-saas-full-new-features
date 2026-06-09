import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { formatDistanceToNow } from 'date-fns'
import { Monitor, Tablet, ShieldOff } from 'lucide-react'
import toast from 'react-hot-toast'
import { fetchDevices, revokeDevice } from '../../services/endpoints.ts'
import {
  PageLoader, Badge, Table, Tr, Td, ConfirmDialog,
} from '../../components/ui/index.tsx'
import { PageHeader, PageShell } from '../../components/shared/PageHeader.tsx'
import { syncHealthBadge, planBadge } from '../../utils/badges.ts'
import { getErrorMessage } from '../../services/api.ts'

export function DevicesPage() {
  const navigate = useNavigate()
  const qc = useQueryClient()
  const [filter, setFilter]       = useState<'all' | 'overdue' | 'never'>('all')
  const [revokeTarget, setRevoke] = useState<string | null>(null)

  const { data: devices, isLoading } = useQuery({
    queryKey: ['devices'],
    queryFn: () => fetchDevices(),
  })

  const revokeMutation = useMutation({
    mutationFn: (id: string) => revokeDevice(id),
    onSuccess: () => {
      toast.success('Device revoked')
      qc.invalidateQueries({ queryKey: ['devices'] })
      setRevoke(null)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  if (isLoading) return <PageLoader />

  const filtered = devices?.filter((d) => {
    if (filter === 'overdue') return d.syncHealth === 'overdue'
    if (filter === 'never')   return d.syncHealth === 'never'
    return true
  }) ?? []

  const total   = devices?.length ?? 0
  const overdue = devices?.filter((d) => d.syncHealth === 'overdue').length ?? 0
  const never   = devices?.filter((d) => d.syncHealth === 'never').length ?? 0

  return (
    <PageShell>
      <PageHeader
        title="Devices"
        description={`${total} registered devices`}
      />

      {/* Filter tabs */}
      <div className="flex gap-2 mb-4">
        {[
          { key: 'all',     label: `All (${total})` },
          { key: 'overdue', label: `Sync overdue (${overdue})`, color: overdue > 0 ? 'text-red-600' : '' },
          { key: 'never',   label: `Never synced (${never})` },
        ].map(({ key, label, color }) => (
          <button
            key={key}
            onClick={() => setFilter(key as typeof filter)}
            className={`px-4 py-2 rounded-lg text-sm font-medium transition-colors ${
              filter === key
                ? 'bg-brand-600 text-white'
                : `bg-white border border-gray-200 text-gray-600 hover:bg-gray-50 ${color ?? ''}`
            }`}
          >
            {label}
          </button>
        ))}
      </div>

      <div className="card p-5">
        <Table
          headers={['Device', 'Business', 'Platform', 'App version', 'Last sync', 'Health']}
          isEmpty={filtered.length === 0}
          emptyMessage="No devices match this filter"
        >
          {filtered.map((d) => (
            <Tr key={d.id} onClick={() => navigate(`/devices/${d.id}`)}>
              <Td>
                <p className="font-medium text-gray-900">{d.label ?? '—'}</p>
                <p className="text-xs font-mono text-gray-400">{d.publicId}</p>
              </Td>
              <Td>
                <p>{d.license.business.name}</p>
                <div className="mt-0.5">
                  <Badge variant={planBadge(d.license.plan)}>{d.license.plan}</Badge>
                </div>
              </Td>
              <Td>
                <div className="flex items-center gap-1.5 text-gray-600">
                  {d.platform === 'android'
                    ? <Tablet className="w-3.5 h-3.5" />
                    : <Monitor className="w-3.5 h-3.5" />}
                  {d.platform}
                </div>
              </Td>
              <Td className="font-mono text-xs text-gray-500">
                {d.appVersion ? `v${d.appVersion}` : '—'}
              </Td>
              <Td className="text-xs text-gray-400">
                {d.lastSeenAt
                  ? formatDistanceToNow(new Date(d.lastSeenAt), { addSuffix: true })
                  : 'Never'}
              </Td>
              <Td>
                <div className="flex items-center justify-between gap-2">
                  <Badge variant={syncHealthBadge(d.syncHealth)}>{d.syncHealth}</Badge>
                  {!d.revokedAt && (
                    <button
                      className="p-1 text-gray-300 hover:text-red-500 transition-colors"
                      onClick={(e) => { e.stopPropagation(); setRevoke(d.id) }}
                      title="Revoke device"
                    >
                      <ShieldOff className="w-3.5 h-3.5" />
                    </button>
                  )}
                </div>
              </Td>
            </Tr>
          ))}
        </Table>
      </div>

      <ConfirmDialog
        open={!!revokeTarget}
        onClose={() => setRevoke(null)}
        onConfirm={() => revokeTarget && revokeMutation.mutate(revokeTarget)}
        isLoading={revokeMutation.isPending}
        title="Revoke device"
        description="This device will no longer be able to sync or activate. The POS app will be locked on the next sync attempt."
        confirmLabel="Revoke device"
      />
    </PageShell>
  )
}
