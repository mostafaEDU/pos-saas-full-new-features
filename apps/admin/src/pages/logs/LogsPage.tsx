import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { format } from 'date-fns'
import { clsx } from 'clsx'
import { fetchLogs } from '../../services/endpoints.ts'
import { PageLoader, Pagination } from '../../components/ui/index.tsx'
import { PageHeader, PageShell } from '../../components/shared/PageHeader.tsx'

const LEVELS  = ['', 'INFO', 'WARN', 'ERROR']
const EVENTS  = [
  '', 'SALE_CREATED', 'SALE_REFUNDED', 'SYNC_SUCCESS', 'SYNC_FAILED',
  'LOGIN_SUCCESS', 'LOGIN_FAILED', 'PIN_RESET', 'LICENSE_VALIDATED',
  'LICENSE_EXPIRED', 'INVENTORY_ADJUSTED', 'DEBT_PAYMENT', 'APP_ERROR',
]

const levelColor: Record<string, string> = {
  INFO:  'badge-blue',
  WARN:  'badge-yellow',
  ERROR: 'badge-red',
}

export function LogsPage() {
  const [page, setPage]         = useState(1)
  const [level, setLevel]       = useState('')
  const [event, setEvent]       = useState('')
  const [deviceId, setDeviceId] = useState('')
  const [businessId, setBizId]  = useState('')

  const { data, isLoading } = useQuery({
    queryKey: ['logs', { page, level, event, deviceId, businessId }],
    queryFn: () => fetchLogs({
      page,
      pageSize: 50,
      level: level || undefined,
      event: event || undefined,
      deviceId: deviceId || undefined,
      businessId: businessId || undefined,
    }),
  })

  return (
    <PageShell>
      <PageHeader
        title="Application logs"
        description="All logs synced from POS devices across all businesses"
      />

      {/* Filters */}
      <div className="card p-4 mb-4">
        <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
          <div>
            <label className="label text-xs">Level</label>
            <select className="input text-sm py-1.5" value={level} onChange={(e) => { setLevel(e.target.value); setPage(1) }}>
              {LEVELS.map((l) => <option key={l} value={l}>{l || 'All levels'}</option>)}
            </select>
          </div>
          <div>
            <label className="label text-xs">Event</label>
            <select className="input text-sm py-1.5" value={event} onChange={(e) => { setEvent(e.target.value); setPage(1) }}>
              {EVENTS.map((e) => <option key={e} value={e}>{e || 'All events'}</option>)}
            </select>
          </div>
          <div>
            <label className="label text-xs">Business ID</label>
            <input
              className="input text-sm py-1.5 font-mono"
              placeholder="UUID..."
              value={businessId}
              onChange={(e) => { setBizId(e.target.value); setPage(1) }}
            />
          </div>
          <div>
            <label className="label text-xs">Device ID</label>
            <input
              className="input text-sm py-1.5 font-mono"
              placeholder="UUID..."
              value={deviceId}
              onChange={(e) => { setDeviceId(e.target.value); setPage(1) }}
            />
          </div>
        </div>
      </div>

      {isLoading ? (
        <PageLoader />
      ) : (
        <div className="card p-5">
          <p className="text-xs text-gray-400 mb-4">{data?.total ?? 0} log entries</p>
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead>
                <tr className="border-b border-gray-100">
                  {['Timestamp (device)', 'Level', 'Event', 'Device', 'Branch', 'Detail'].map((h) => (
                    <th key={h} className="text-left font-semibold text-gray-500 uppercase tracking-wide py-2 px-2 first:pl-0 whitespace-nowrap">
                      {h}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {data?.items.length === 0 && (
                  <tr>
                    <td colSpan={6} className="text-center py-12 text-gray-400">
                      No logs match the current filters
                    </td>
                  </tr>
                )}
                {data?.items.map((log) => (
                  <tr key={log.id} className="border-b border-gray-50 last:border-0 hover:bg-gray-50">
                    <td className="py-2 px-2 first:pl-0 text-gray-400 whitespace-nowrap font-mono">
                      {format(new Date(log.createdAt), 'dd MMM HH:mm:ss')}
                    </td>
                    <td className="py-2 px-2">
                      <span className={clsx('badge text-xs', levelColor[log.level] ?? 'badge-gray')}>
                        {log.level}
                      </span>
                    </td>
                    <td className="py-2 px-2 font-medium text-gray-800 whitespace-nowrap">
                      {log.event}
                    </td>
                    <td className="py-2 px-2 text-gray-500 whitespace-nowrap">
                      {log.device?.label ?? log.device?.publicId ?? '—'}
                      {log.device && (
                        <span className="text-gray-300 ml-1">({log.device.platform})</span>
                      )}
                    </td>
                    <td className="py-2 px-2 text-gray-500">
                      {log.branch?.name ?? '—'}
                    </td>
                    <td className="py-2 px-2 text-gray-400 max-w-xs truncate">
                      {log.detail ?? '—'}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <Pagination page={page} pageSize={50} total={data?.total ?? 0} onChange={setPage} />
        </div>
      )}
    </PageShell>
  )
}
