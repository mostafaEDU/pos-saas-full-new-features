import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { Plus, Search } from 'lucide-react'
import { formatDistanceToNow } from 'date-fns'
import toast from 'react-hot-toast'
import { Plan } from '@pos-saas/types'
import {
  fetchBusinesses, createBusiness,
} from '../../services/endpoints.ts'
import {
  PageLoader, Badge, Table, Tr, Td,
  Pagination, Modal, Spinner,
} from '../../components/ui/index.tsx'
import { PageHeader, PageShell } from '../../components/shared/PageHeader.tsx'
import { planBadge, statusBadge } from '../../utils/badges.ts'
import { getErrorMessage } from '../../services/api.ts'

export function BusinessesPage() {
  const navigate     = useNavigate()
  const qc           = useQueryClient()
  const [page, setPage]         = useState(1)
  const [search, setSearch]     = useState('')
  const [showCreate, setCreate] = useState(false)
  const [credentials, setCredentials] = useState<{
    licenseKey: string
    managerPin: string
    businessName: string
  } | null>(null)

  const { data, isLoading } = useQuery({
    queryKey: ['businesses', { page, search }],
    queryFn: () => fetchBusinesses({ page, pageSize: 20, search: search || undefined }),
  })

  const createMutation = useMutation({
    mutationFn: createBusiness,
    onSuccess: (result) => {
      qc.invalidateQueries({ queryKey: ['businesses'] })
      setCreate(false)
      const creds = (result as { initialCredentials?: { licenseKey: string; managerPin: string } }).initialCredentials
      if (creds) {
        setCredentials({
          licenseKey: creds.licenseKey,
          managerPin: creds.managerPin,
          businessName: result.name,
        })
      } else {
        toast.success('Business created successfully')
      }
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  if (isLoading) return <PageLoader />

  return (
    <PageShell>
      <PageHeader
        title="Businesses"
        description={`${data?.total ?? 0} registered clients`}
        action={
          <button className="btn-primary" onClick={() => setCreate(true)}>
            <Plus className="w-4 h-4" /> New business
          </button>
        }
      />

      {/* Search */}
      <div className="relative mb-4 max-w-sm">
        <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-gray-400" />
        <input
          className="input pl-9"
          placeholder="Search by name or contact..."
          value={search}
          onChange={(e) => { setSearch(e.target.value); setPage(1) }}
        />
      </div>

      <div className="card p-0 overflow-hidden">
        <div className="px-5 pt-5">
          <Table
            headers={['Business', 'Contact', 'Plan', 'Status', 'Registered']}
            isEmpty={data?.items.length === 0}
            emptyMessage="No businesses found"
          >
            {data?.items.map((b) => (
              <Tr key={b.id} onClick={() => navigate(`/businesses/${b.id}`)}>
                <Td>
                  <p className="font-medium text-gray-900">{b.name}</p>
                  <p className="text-xs text-gray-400">{b.publicId}</p>
                </Td>
                <Td>
                  <p>{b.contactName}</p>
                  <p className="text-xs text-gray-400">{b.contactPhone}</p>
                </Td>
                <Td>
                  {b.license
                    ? <Badge variant={planBadge(b.license.plan)}>{b.license.plan}</Badge>
                    : <Badge variant="gray">No license</Badge>}
                </Td>
                <Td>
                  {b.license
                    ? <Badge variant={statusBadge(b.license.status)}>{b.license.status}</Badge>
                    : '—'}
                </Td>
                <Td className="text-gray-400 text-xs">
                  {formatDistanceToNow(new Date(b.createdAt), { addSuffix: true })}
                </Td>
              </Tr>
            ))}
          </Table>
        </div>
        <div className="px-5 pb-4">
          <Pagination
            page={page}
            pageSize={20}
            total={data?.total ?? 0}
            onChange={setPage}
          />
        </div>
      </div>

      {/* Create modal */}
      <CreateBusinessModal
        open={showCreate}
        onClose={() => setCreate(false)}
        onSubmit={(payload) => createMutation.mutate(payload)}
        isLoading={createMutation.isPending}
      />

      {credentials && (
        <Modal open title="Save these credentials" onClose={() => setCredentials(null)} width="sm">
          <p className="text-sm text-gray-500 mb-4">
            <strong>{credentials.businessName}</strong> was created. Save the license key and manager PIN now —
            the PIN is shown only once.
          </p>
          <div className="space-y-3 bg-gray-50 rounded-lg p-4 text-sm">
            <div>
              <p className="text-gray-500 text-xs uppercase tracking-wide">License key</p>
              <p className="font-mono font-semibold text-gray-900">{credentials.licenseKey}</p>
            </div>
            <div>
              <p className="text-gray-500 text-xs uppercase tracking-wide">Manager PIN</p>
              <p className="font-mono font-semibold text-brand-700 text-xl tracking-widest">{credentials.managerPin}</p>
            </div>
          </div>
          <button className="btn-primary w-full mt-4" onClick={() => setCredentials(null)}>
            I&apos;ve saved these
          </button>
        </Modal>
      )}
    </PageShell>
  )
}

// ─── Create modal ─────────────────────────────────────────────────────────────

function CreateBusinessModal({
  open, onClose, onSubmit, isLoading,
}: {
  open: boolean
  onClose: () => void
  onSubmit: (d: { name: string; contactName: string; contactPhone: string; address?: string; notes?: string; plan: Plan }) => void
  isLoading: boolean
}) {
  const [form, setForm] = useState({
    name: '', contactName: '', contactPhone: '',
    address: '', notes: '', plan: Plan.STARTER,
  })

  function field(key: keyof typeof form) {
    return (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement | HTMLSelectElement>) =>
      setForm((f) => ({ ...f, [key]: e.target.value }))
  }

  function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    onSubmit({ ...form, address: form.address || undefined, notes: form.notes || undefined })
  }

  return (
    <Modal open={open} onClose={onClose} title="Register new business" width="md">
      <form onSubmit={handleSubmit} className="space-y-4">
        <div className="grid grid-cols-2 gap-4">
          <div className="col-span-2">
            <label className="label">Business name *</label>
            <input className="input" value={form.name} onChange={field('name')} required placeholder="Ahmad General Store" />
          </div>
          <div>
            <label className="label">Contact person *</label>
            <input className="input" value={form.contactName} onChange={field('contactName')} required placeholder="Ahmad Karimi" />
          </div>
          <div>
            <label className="label">Phone *</label>
            <input className="input" value={form.contactPhone} onChange={field('contactPhone')} required placeholder="+93-700-000000" />
          </div>
          <div className="col-span-2">
            <label className="label">Address</label>
            <input className="input" value={form.address} onChange={field('address')} placeholder="Kabul, Afghanistan" />
          </div>
          <div className="col-span-2">
            <label className="label">Plan</label>
            <select className="input" value={form.plan} onChange={field('plan')}>
              <option value={Plan.STARTER}>Starter</option>
              <option value={Plan.PRO}>Pro</option>
              <option value={Plan.ENTERPRISE}>Enterprise</option>
            </select>
          </div>
          <div className="col-span-2">
            <label className="label">Notes</label>
            <textarea className="input resize-none" rows={2} value={form.notes} onChange={field('notes')} placeholder="Any internal notes..." />
          </div>
        </div>
        <div className="flex justify-end gap-3 pt-2">
          <button type="button" className="btn-secondary" onClick={onClose}>Cancel</button>
          <button type="submit" className="btn-primary" disabled={isLoading}>
            {isLoading ? <Spinner size="sm" /> : 'Create business'}
          </button>
        </div>
      </form>
    </Modal>
  )
}
