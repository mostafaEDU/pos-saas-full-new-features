import { useState } from 'react'
import { useParams, useNavigate } from 'react-router-dom'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { ArrowLeft, Smartphone, Copy, Check, KeyRound, ShieldOff } from 'lucide-react'
import { formatDistanceToNow, format } from 'date-fns'
import toast from 'react-hot-toast'
import { Plan } from '@pos-saas/types'
import {
  fetchBusiness, fetchDevices, updateLicense,
  revokeLicense, generatePinReset,
} from '../../services/endpoints.ts'
import {
  PageLoader, Badge, ConfirmDialog, Modal, Spinner,
} from '../../components/ui/index.tsx'
import { PageShell } from '../../components/shared/PageHeader.tsx'
import { planBadge, statusBadge, syncHealthBadge } from '../../utils/badges.ts'
import { getErrorMessage } from '../../services/api.ts'

export function BusinessDetailPage() {
  const { id } = useParams<{ id: string }>()
  const navigate = useNavigate()
  const qc = useQueryClient()

  const [showRevoke, setShowRevoke]     = useState(false)
  const [showPinReset, setShowPinReset] = useState(false)
  const [pinResetResult, setPinResetResult] = useState<{ resetCode: string; expiresAt: string } | null>(null)
  const [copied, setCopied] = useState(false)

  const { data: business, isLoading } = useQuery({
    queryKey: ['business', id],
    queryFn: () => fetchBusiness(id!),
    enabled: !!id,
  })

  const { data: devices } = useQuery({
    queryKey: ['devices', { businessId: id }],
    queryFn: () => fetchDevices({ businessId: id }),
    enabled: !!id,
  })

  const updateMutation = useMutation({
    mutationFn: (payload: Parameters<typeof updateLicense>[1]) =>
      updateLicense(business!.license!.id, payload),
    onSuccess: () => {
      toast.success('License updated')
      qc.invalidateQueries({ queryKey: ['business', id] })
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  const revokeMutation = useMutation({
    mutationFn: () => revokeLicense(business!.license!.id),
    onSuccess: () => {
      toast.success('License revoked — device will be locked on next sync')
      qc.invalidateQueries({ queryKey: ['business', id] })
      setShowRevoke(false)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  const pinResetMutation = useMutation({
    mutationFn: generatePinReset,
    onSuccess: (data) => {
      setPinResetResult(data)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  function copyCode() {
    if (pinResetResult) {
      navigator.clipboard.writeText(pinResetResult.resetCode)
      setCopied(true)
      setTimeout(() => setCopied(false), 2000)
    }
  }

  if (isLoading) return <PageLoader />
  if (!business) return <PageShell><p className="text-gray-500">Business not found.</p></PageShell>

  const license = business.license
  const features = [
    { key: 'deliveryEnabled',          label: 'Delivery module' },
    { key: 'shiftReportsEnabled',      label: 'Shift session reports' },
    { key: 'promotionsEnabled',        label: 'Promotions & discounts' },
    { key: 'advancedReportsEnabled',   label: 'Advanced reports' },
    { key: 'branchManagementEnabled',  label: 'Branch management' },
  ] as const

  return (
    <PageShell>
      {/* Back */}
      <button
        onClick={() => navigate('/businesses')}
        className="flex items-center gap-2 text-sm text-gray-500 hover:text-gray-800 mb-6 transition-colors"
      >
        <ArrowLeft className="w-4 h-4" /> Back to businesses
      </button>

      {/* Header */}
      <div className="flex items-start justify-between mb-6">
        <div>
          <div className="flex items-center gap-3">
            <h1 className="text-xl font-bold text-gray-900">{business.name}</h1>
            {license && <Badge variant={planBadge(license.plan)}>{license.plan}</Badge>}
            {!business.isActive && <Badge variant="red">Inactive</Badge>}
          </div>
          <p className="text-sm text-gray-400 mt-0.5">{business.publicId}</p>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* ── Left column ── */}
        <div className="space-y-4">
          {/* Contact info */}
          <div className="card p-5">
            <h2 className="text-sm font-semibold text-gray-900 mb-3">Contact</h2>
            <dl className="space-y-2 text-sm">
              <div className="flex justify-between">
                <dt className="text-gray-500">Person</dt>
                <dd className="text-gray-900 font-medium">{business.contactName}</dd>
              </div>
              <div className="flex justify-between">
                <dt className="text-gray-500">Phone</dt>
                <dd className="text-gray-900">{business.contactPhone}</dd>
              </div>
              {business.address && (
                <div className="flex justify-between">
                  <dt className="text-gray-500">Address</dt>
                  <dd className="text-gray-900 text-right max-w-[160px]">{business.address}</dd>
                </div>
              )}
              <div className="flex justify-between">
                <dt className="text-gray-500">Registered</dt>
                <dd className="text-gray-400 text-xs">
                  {format(new Date(business.createdAt), 'dd MMM yyyy')}
                </dd>
              </div>
            </dl>
          </div>

          {/* License key */}
          {license && (
            <div className="card p-5">
              <h2 className="text-sm font-semibold text-gray-900 mb-3">License</h2>
              <dl className="space-y-2 text-sm">
                <div className="flex justify-between">
                  <dt className="text-gray-500">Key</dt>
                  <dd className="font-mono text-xs bg-gray-100 px-2 py-0.5 rounded">{license.publicId}</dd>
                </div>
                <div className="flex justify-between">
                  <dt className="text-gray-500">Status</dt>
                  <dd><Badge variant={statusBadge(license.status)}>{license.status}</Badge></dd>
                </div>
                {license.activatedAt && (
                  <div className="flex justify-between">
                    <dt className="text-gray-500">Activated</dt>
                    <dd className="text-gray-400 text-xs">
                      {format(new Date(license.activatedAt), 'dd MMM yyyy')}
                    </dd>
                  </div>
                )}
              </dl>

              <div className="mt-4 pt-4 border-t space-y-2">
                {/* Plan change */}
                <div>
                  <label className="label text-xs">Change plan</label>
                  <select
                    className="input text-xs py-1.5"
                    value={license.plan}
                    onChange={(e) => updateMutation.mutate({ plan: e.target.value as Plan })}
                    disabled={updateMutation.isPending}
                  >
                    <option value={Plan.STARTER}>Starter</option>
                    <option value={Plan.PRO}>Pro</option>
                    <option value={Plan.ENTERPRISE}>Enterprise</option>
                  </select>
                </div>

                <button
                  className="btn-danger w-full justify-center text-xs py-1.5"
                  onClick={() => setShowRevoke(true)}
                  disabled={license.status === 'REVOKED'}
                >
                  <ShieldOff className="w-3.5 h-3.5" />
                  Revoke license
                </button>
              </div>
            </div>
          )}
        </div>

        {/* ── Middle column — feature flags ── */}
        <div className="space-y-4">
          {license && (
            <div className="card p-5">
              <h2 className="text-sm font-semibold text-gray-900 mb-1">Feature flags</h2>
              <p className="text-xs text-gray-400 mb-4">Override plan defaults for this business</p>
              <div className="space-y-3">
                {features.map(({ key, label }) => {
                  const val = (license as any)[key] as boolean | null
                  return (
                    <div key={key} className="flex items-center justify-between">
                      <span className="text-sm text-gray-700">{label}</span>
                      <button
                        onClick={() => updateMutation.mutate({ [key]: !val })}
                        disabled={updateMutation.isPending}
                        className={`relative inline-flex h-5 w-9 flex-shrink-0 rounded-full border-2 border-transparent transition-colors duration-200 focus:outline-none ${
                          val ? 'bg-brand-600' : 'bg-gray-200'
                        }`}
                      >
                        <span
                          className={`pointer-events-none inline-block h-4 w-4 rounded-full bg-white shadow transition-transform duration-200 ${
                            val ? 'translate-x-4' : 'translate-x-0'
                          }`}
                        />
                      </button>
                    </div>
                  )
                })}
              </div>

              <div className="mt-4 pt-4 border-t space-y-3">
                <p className="text-xs font-medium text-gray-600">Limits</p>
                {[
                  { key: 'maxBranches', label: 'Max branches' },
                  { key: 'maxUsers',    label: 'Max users' },
                  { key: 'maxDevices',  label: 'Max devices' },
                ].map(({ key, label }) => (
                  <div key={key} className="flex items-center justify-between gap-3">
                    <label className="text-sm text-gray-700 flex-shrink-0">{label}</label>
                    <input
                      type="number"
                      min={-1}
                      defaultValue={(license as any)[key] ?? ''}
                      placeholder="Plan default"
                      className="input text-xs py-1 w-24 text-right"
                      onBlur={(e) => {
                        const val = e.target.value === '' ? null : parseInt(e.target.value)
                        if (val !== null) updateMutation.mutate({ [key]: val })
                      }}
                    />
                  </div>
                ))}
                <p className="text-xs text-gray-400">-1 = unlimited, blank = use plan default</p>
              </div>
            </div>
          )}

          {/* PIN reset */}
          <div className="card p-5">
            <h2 className="text-sm font-semibold text-gray-900 mb-1">PIN reset</h2>
            <p className="text-xs text-gray-400 mb-3">
              Generate a one-time reset code to send to the user via WhatsApp.
            </p>
            <button
              className="btn-secondary w-full justify-center text-sm"
              onClick={() => setShowPinReset(true)}
            >
              <KeyRound className="w-4 h-4" />
              Generate reset code
            </button>
          </div>
        </div>

        {/* ── Right column — devices ── */}
        <div className="card p-5">
          <div className="flex items-center gap-2 mb-4">
            <Smartphone className="w-4 h-4 text-gray-400" />
            <h2 className="text-sm font-semibold text-gray-900">
              Devices ({devices?.length ?? 0})
            </h2>
          </div>
          {!devices || devices.length === 0 ? (
            <p className="text-sm text-gray-400 text-center py-6">No devices registered</p>
          ) : (
            <div className="space-y-3">
              {devices.map((d) => (
                <div
                  key={d.id}
                  className="p-3 rounded-lg border border-gray-100 hover:border-brand-200 cursor-pointer transition-colors"
                  onClick={() => navigate(`/devices/${d.id}`)}
                >
                  <div className="flex items-center justify-between mb-1">
                    <p className="text-sm font-medium text-gray-900">
                      {d.label ?? d.publicId}
                    </p>
                    <Badge variant={syncHealthBadge(d.syncHealth)}>
                      {d.syncHealth}
                    </Badge>
                  </div>
                  <p className="text-xs text-gray-400">
                    {d.platform} · v{d.appVersion ?? 'unknown'}
                  </p>
                  {d.lastSeenAt && (
                    <p className="text-xs text-gray-400 mt-0.5">
                      Last seen {formatDistanceToNow(new Date(d.lastSeenAt), { addSuffix: true })}
                    </p>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>
      </div>

      {/* Revoke confirm */}
      <ConfirmDialog
        open={showRevoke}
        onClose={() => setShowRevoke(false)}
        onConfirm={() => revokeMutation.mutate()}
        isLoading={revokeMutation.isPending}
        title="Revoke license"
        description="This will prevent the device from processing sales after the next sync. The business owner will need to contact you to restore access."
        confirmLabel="Revoke license"
      />

      {/* PIN reset modal */}
      <PinResetModal
        open={showPinReset}
        onClose={() => { setShowPinReset(false); setPinResetResult(null) }}
        onSubmit={(payload) => pinResetMutation.mutate(payload)}
        isLoading={pinResetMutation.isPending}
        result={pinResetResult}
        onCopy={copyCode}
        copied={copied}
      />
    </PageShell>
  )
}

// ─── PIN reset modal ──────────────────────────────────────────────────────────

function PinResetModal({
  open, onClose, onSubmit, isLoading, result, onCopy, copied,
}: {
  open: boolean
  onClose: () => void
  onSubmit: (d: { userId: string; deviceId: string }) => void
  isLoading: boolean
  result: { resetCode: string; expiresAt: string } | null
  onCopy: () => void
  copied: boolean
}) {
  const [userId, setUserId]     = useState('')
  const [deviceId, setDeviceId] = useState('')

  return (
    <Modal open={open} onClose={onClose} title="Generate PIN reset code" width="sm">
      {result ? (
        <div className="text-center space-y-4">
          <div className="bg-green-50 border border-green-200 rounded-xl p-6">
            <p className="text-xs text-green-600 font-medium mb-2">One-time reset code</p>
            <p className="text-3xl font-mono font-bold tracking-widest text-green-900">
              {result.resetCode}
            </p>
            <p className="text-xs text-green-600 mt-2">
              Expires {formatDistanceToNow(new Date(result.expiresAt), { addSuffix: true })}
            </p>
          </div>
          <button className="btn-secondary w-full justify-center" onClick={onCopy}>
            {copied ? <Check className="w-4 h-4 text-green-600" /> : <Copy className="w-4 h-4" />}
            {copied ? 'Copied!' : 'Copy code'}
          </button>
          <p className="text-xs text-gray-400">
            Send this code to the user via WhatsApp. It can only be used once.
          </p>
          <button className="btn-primary w-full justify-center" onClick={onClose}>
            Done
          </button>
        </div>
      ) : (
        <form
          onSubmit={(e) => { e.preventDefault(); onSubmit({ userId, deviceId }) }}
          className="space-y-4"
        >
          <div>
            <label className="label">User ID (UUID)</label>
            <input
              className="input font-mono text-xs"
              placeholder="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
              value={userId}
              onChange={(e) => setUserId(e.target.value)}
              required
            />
            <p className="text-xs text-gray-400 mt-1">Find in the database or device detail page</p>
          </div>
          <div>
            <label className="label">Device ID (UUID)</label>
            <input
              className="input font-mono text-xs"
              placeholder="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
              value={deviceId}
              onChange={(e) => setDeviceId(e.target.value)}
              required
            />
          </div>
          <div className="flex gap-3 justify-end pt-2">
            <button type="button" className="btn-secondary" onClick={onClose}>Cancel</button>
            <button type="submit" className="btn-primary" disabled={isLoading}>
              {isLoading ? <Spinner size="sm" /> : 'Generate code'}
            </button>
          </div>
        </form>
      )}
    </Modal>
  )
}
