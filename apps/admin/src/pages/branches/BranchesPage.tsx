import { useState } from 'react'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { Plus, MapPin } from 'lucide-react'
import toast from 'react-hot-toast'
import {
  fetchBusinesses, fetchBranches, createBranch, updateBranch, deactivateBranch,
} from '../../services/endpoints.ts'
import {
  PageLoader, Badge, Table, Tr, Td, Modal, Spinner, ConfirmDialog,
} from '../../components/ui/index.tsx'
import { PageHeader, PageShell } from '../../components/shared/PageHeader.tsx'
import { getErrorMessage } from '../../services/api.ts'

export function BranchesPage() {
  const qc = useQueryClient()
  const [businessId, setBusinessId]   = useState('')
  const [showCreate, setShowCreate]   = useState(false)
  const [editBranch, setEditBranch]   = useState<{ id: string; name: string; address: string; phone: string } | null>(null)
  const [deactivateId, setDeactivateId] = useState<string | null>(null)

  const { data: businesses } = useQuery({
    queryKey: ['businesses', { page: 1 }],
    queryFn: () => fetchBusinesses({ page: 1, pageSize: 100 }),
  })

  const { data: branches, isLoading } = useQuery({
    queryKey: ['branches', businessId],
    queryFn: () => fetchBranches(businessId),
    enabled: !!businessId,
  })

  const createMutation = useMutation({
    mutationFn: createBranch,
    onSuccess: () => {
      toast.success('Branch created')
      qc.invalidateQueries({ queryKey: ['branches', businessId] })
      setShowCreate(false)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  const updateMutation = useMutation({
    mutationFn: ({ id, ...payload }: { id: string; name: string; address?: string; phone?: string }) =>
      updateBranch(id, payload),
    onSuccess: () => {
      toast.success('Branch updated')
      qc.invalidateQueries({ queryKey: ['branches', businessId] })
      setEditBranch(null)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  const deactivateMutation = useMutation({
    mutationFn: deactivateBranch,
    onSuccess: () => {
      toast.success('Branch deactivated')
      qc.invalidateQueries({ queryKey: ['branches', businessId] })
      setDeactivateId(null)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  return (
    <PageShell>
      <PageHeader
        title="Branches"
        description="Manage store locations per business"
        action={
          <button className="btn-primary" disabled={!businessId} onClick={() => setShowCreate(true)}>
            <Plus className="w-4 h-4" /> New branch
          </button>
        }
      />

      <div className="mb-4 max-w-sm">
        <label className="label">Business</label>
        <select className="input" value={businessId} onChange={(e) => setBusinessId(e.target.value)}>
          <option value="">Select a business…</option>
          {businesses?.items.map((b) => (
            <option key={b.id} value={b.id}>{b.name} ({b.publicId})</option>
          ))}
        </select>
      </div>

      {!businessId ? (
        <p className="text-gray-500 text-sm">Select a business to view its branches.</p>
      ) : isLoading ? (
        <PageLoader />
      ) : (
        <div className="card p-0 overflow-hidden">
          <div className="px-5 pt-5">
            <Table
              headers={['Branch', 'Address', 'Phone', 'Staff', 'Sales', 'Status', '']}
              isEmpty={branches?.length === 0}
              emptyMessage="No branches yet"
            >
              {branches?.map((b) => (
                <Tr key={b.id}>
                  <Td>
                    <div className="flex items-center gap-2">
                      <MapPin className="w-4 h-4 text-gray-400" />
                      <span className="font-medium text-gray-900">{b.name}</span>
                    </div>
                  </Td>
                  <Td>{b.address ?? '—'}</Td>
                  <Td>{b.phone ?? '—'}</Td>
                  <Td>{b._count?.users ?? 0}</Td>
                  <Td>{b._count?.sales ?? 0}</Td>
                  <Td><Badge variant={b.isActive ? 'green' : 'red'}>{b.isActive ? 'Active' : 'Inactive'}</Badge></Td>
                  <Td>
                    <div className="flex gap-2">
                      <button
                        className="btn-secondary text-xs py-1 px-2"
                        onClick={() => setEditBranch({
                          id: b.id,
                          name: b.name,
                          address: b.address ?? '',
                          phone: b.phone ?? '',
                        })}
                      >
                        Edit
                      </button>
                      {b.isActive && (
                        <button
                          className="btn-danger text-xs py-1 px-2"
                          onClick={() => setDeactivateId(b.id)}
                        >
                          Deactivate
                        </button>
                      )}
                    </div>
                  </Td>
                </Tr>
              ))}
            </Table>
          </div>
        </div>
      )}

      {showCreate && businessId && (
        <BranchFormModal
          title="New branch"
          loading={createMutation.isPending}
          onClose={() => setShowCreate(false)}
          onSubmit={(payload) => createMutation.mutate({ ...payload, businessId })}
        />
      )}

      {editBranch && (
        <BranchFormModal
          title="Edit branch"
          initial={editBranch}
          loading={updateMutation.isPending}
          onClose={() => setEditBranch(null)}
          onSubmit={(payload) => updateMutation.mutate({ id: editBranch.id, ...payload })}
        />
      )}

      <ConfirmDialog
        open={!!deactivateId}
        title="Deactivate branch?"
        description="Staff assigned to this branch may need to be reassigned."
        confirmLabel="Deactivate"
        onConfirm={() => deactivateId && deactivateMutation.mutate(deactivateId)}
        onClose={() => setDeactivateId(null)}
        isLoading={deactivateMutation.isPending}
      />
    </PageShell>
  )
}

function BranchFormModal({
  title,
  initial,
  loading,
  onClose,
  onSubmit,
}: {
  title: string
  initial?: { name: string; address: string; phone: string }
  loading: boolean
  onClose: () => void
  onSubmit: (p: { name: string; address?: string; phone?: string }) => void
}) {
  const [name, setName]       = useState(initial?.name ?? '')
  const [address, setAddress] = useState(initial?.address ?? '')
  const [phone, setPhone]     = useState(initial?.phone ?? '')

  return (
    <Modal open title={title} onClose={onClose}>
      <div className="space-y-3">
        <div>
          <label className="label">Branch name</label>
          <input className="input" value={name} onChange={(e) => setName(e.target.value)} />
        </div>
        <div>
          <label className="label">Address</label>
          <input className="input" value={address} onChange={(e) => setAddress(e.target.value)} />
        </div>
        <div>
          <label className="label">Phone</label>
          <input className="input" value={phone} onChange={(e) => setPhone(e.target.value)} />
        </div>
        <button
          className="btn-primary w-full"
          disabled={loading || name.length < 2}
          onClick={() => onSubmit({
            name,
            address: address || undefined,
            phone: phone || undefined,
          })}
        >
          {loading ? <Spinner /> : 'Save'}
        </button>
      </div>
    </Modal>
  )
}
