import { useState } from 'react'
import { useParams, useNavigate } from 'react-router-dom'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { ArrowLeft, Pencil, Check, X } from 'lucide-react'
import { format, formatDistanceToNow } from 'date-fns'
import toast from 'react-hot-toast'
import { fetchDevice, revokeDevice, labelDevice } from '../../services/endpoints.ts'
import {
  PageLoader, Badge, ConfirmDialog, Spinner,
} from '../../components/ui/index.tsx'
import { PageShell } from '../../components/shared/PageHeader.tsx'
import { syncHealthBadge, planBadge } from '../../utils/badges.ts'
import { getErrorMessage } from '../../services/api.ts'
import { clsx } from 'clsx'

export function DeviceDetailPage() {
  const { id } = useParams<{ id: string }>()
  const navigate = useNavigate()
  const qc = useQueryClient()

  const [showRevoke, setShowRevoke] = useState(false)
  const [editingLabel, setEditingLabel] = useState(false)
  const [labelValue, setLabelValue] = useState('')

  const { data: device, isLoading } = useQuery({
    queryKey: ['device', id],
    queryFn: () => fetchDevice(id!),
    enabled: !!id,
  })

  const revokeMutation = useMutation({
    mutationFn: () => revokeDevice(id!),
    onSuccess: () => {
      toast.success('Device revoked')
      qc.invalidateQueries({ queryKey: ['device', id] })
      qc.invalidateQueries({ queryKey: ['devices'] })
      setShowRevoke(false)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  const labelMutation = useMutation({
    mutationFn: (label: string) => labelDevice(id!, label),
    onSuccess: () => {
      toast.success('Label updated')
      qc.invalidateQueries({ queryKey: ['device', id] })
      setEditingLabel(false)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  if (isLoading) return <PageLoader />
  if (!device) return <PageShell><p className="text-gray-500">Device not found.</p></PageShell>

  const logLevelColor: Record<string, string> = {
    INFO:  'text-blue-600',
    WARN:  'text-yellow-600',
    ERROR: 'text-red-600',
  }

  return (
    <PageShell>
      <button
        onClick={() => navigate('/devices')}
        className="flex items-center gap-2 text-sm text-gray-500 hover:text-gray-800 mb-6 transition-colors"
      >
        <ArrowLeft className="w-4 h-4" /> Back to devices
      </button>

      <div className="flex items-start justify-between mb-6">
        <div className="flex items-center gap-3">
          {editingLabel ? (
            <div className="flex items-center gap-2">
              <input
                className="input text-lg font-bold py-1"
                value={labelValue}
                onChange={(e) => setLabelValue(e.target.value)}
                autoFocus
                onKeyDown={(e) => {
                  if (e.key === 'Enter') labelMutation.mutate(labelValue)
                  if (e.key === 'Escape') setEditingLabel(false)
                }}
              />
              <button
                className="p-1.5 text-green-600 hover:bg-green-50 rounded"
                onClick={() => labelMutation.mutate(labelValue)}
                disabled={labelMutation.isPending}
              >
                {labelMutation.isPending ? <Spinner size="sm" /> : <Check className="w-4 h-4" />}
              </button>
              <button
                className="p-1.5 text-gray-400 hover:bg-gray-100 rounded"
                onClick={() => setEditingLabel(false)}
              >
                <X className="w-4 h-4" />
              </button>
            </div>
          ) : (
            <div className="flex items-center gap-2">
              <h1 className="text-xl font-bold text-gray-900">
                {device.label ?? device.publicId}
              </h1>
              <button
                className="p-1 text-gray-300 hover:text-gray-600 transition-colors"
                onClick={() => { setLabelValue(device.label ?? ''); setEditingLabel(true) }}
              >
                <Pencil className="w-3.5 h-3.5" />
              </button>
            </div>
          )}
          <Badge variant={syncHealthBadge((device as any).syncHealth ?? 'never')}>
            {(device as any).syncHealth ?? 'unknown'}
          </Badge>
          {device.revokedAt && <Badge variant="red">Revoked</Badge>}
        </div>

        {!device.revokedAt && (
          <button className="btn-danger text-sm" onClick={() => setShowRevoke(true)}>
            Revoke device
          </button>
        )}
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* Info */}
        <div className="space-y-4">
          <div className="card p-5">
            <h2 className="text-sm font-semibold text-gray-900 mb-3">Device info</h2>
            <dl className="space-y-2 text-sm">
              {[
                ['Public ID',    <span className="font-mono text-xs">{device.publicId}</span>],
                ['Platform',     device.platform],
                ['App version',  device.appVersion ? `v${device.appVersion}` : '—'],
                ['Last seen',    device.lastSeenAt
                  ? formatDistanceToNow(new Date(device.lastSeenAt), { addSuffix: true })
                  : 'Never'],
                ['Registered',   format(new Date(device.createdAt), 'dd MMM yyyy')],
              ].map(([label, value]) => (
                <div key={String(label)} className="flex justify-between items-start gap-2">
                  <dt className="text-gray-500 flex-shrink-0">{label}</dt>
                  <dd className="text-gray-900 text-right">{value}</dd>
                </div>
              ))}
            </dl>
          </div>

          <div className="card p-5">
            <h2 className="text-sm font-semibold text-gray-900 mb-3">License</h2>
            <dl className="space-y-2 text-sm">
              <div className="flex justify-between">
                <dt className="text-gray-500">Business</dt>
                <dd className="text-gray-900">{device.license.business.name}</dd>
              </div>
              <div className="flex justify-between">
                <dt className="text-gray-500">Plan</dt>
                <dd><Badge variant={planBadge(device.license.plan)}>{device.license.plan}</Badge></dd>
              </div>
              <div className="flex justify-between">
                <dt className="text-gray-500">License key</dt>
                <dd className="font-mono text-xs text-gray-500">{device.license.publicId}</dd>
              </div>
            </dl>
          </div>
        </div>

        {/* Logs */}
        <div className="lg:col-span-2 card p-5">
          <h2 className="text-sm font-semibold text-gray-900 mb-4">
            Recent logs ({device.appLogs.length})
          </h2>
          {device.appLogs.length === 0 ? (
            <p className="text-sm text-gray-400 text-center py-8">No logs yet</p>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-xs">
                <thead>
                  <tr className="border-b border-gray-100">
                    {['Time', 'Level', 'Event', 'Detail'].map((h) => (
                      <th key={h} className="text-left font-semibold text-gray-500 uppercase tracking-wide py-2 px-2 first:pl-0">
                        {h}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {device.appLogs.map((log) => (
                    <tr key={log.id} className="border-b border-gray-50 last:border-0">
                      <td className="py-2 px-2 first:pl-0 text-gray-400 whitespace-nowrap">
                        {format(new Date(log.createdAt), 'dd MMM HH:mm:ss')}
                      </td>
                      <td className="py-2 px-2">
                        <span className={clsx('font-semibold', logLevelColor[log.level])}>
                          {log.level}
                        </span>
                      </td>
                      <td className="py-2 px-2 text-gray-700 font-medium whitespace-nowrap">
                        {log.event}
                      </td>
                      <td className="py-2 px-2 text-gray-400 max-w-xs truncate">
                        {log.detail ?? '—'}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      </div>

      <ConfirmDialog
        open={showRevoke}
        onClose={() => setShowRevoke(false)}
        onConfirm={() => revokeMutation.mutate()}
        isLoading={revokeMutation.isPending}
        title="Revoke device"
        description="This device will be locked on its next sync. The POS app will stop accepting new sales. This cannot be undone without contacting the system admin."
        confirmLabel="Revoke device"
      />
    </PageShell>
  )
}
