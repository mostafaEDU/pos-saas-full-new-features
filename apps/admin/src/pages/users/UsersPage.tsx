import { useState } from 'react'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { Plus, KeyRound, UserX } from 'lucide-react'
import toast from 'react-hot-toast'
import {
  fetchBusinesses, fetchUsers, fetchBranches, fetchDevices,
  createUser, setUserPin, deactivateUser, generatePinReset,
} from '../../services/endpoints.ts'
import {
  PageLoader, Badge, Table, Tr, Td, Modal, Spinner, ConfirmDialog,
} from '../../components/ui/index.tsx'
import { PageHeader, PageShell } from '../../components/shared/PageHeader.tsx'
import { getErrorMessage } from '../../services/api.ts'

export function UsersPage() {
  const qc = useQueryClient()
  const [businessId, setBusinessId] = useState('')
  const [showCreate, setShowCreate]   = useState(false)
  const [pinUserId, setPinUserId]     = useState<string | null>(null)
  const [newPin, setNewPin]           = useState('')
  const [deactivateId, setDeactivateId] = useState<string | null>(null)
  const [resetUserId, setResetUserId] = useState<string | null>(null)
  const [resetCode, setResetCode]     = useState<string | null>(null)

  const { data: businesses } = useQuery({
    queryKey: ['businesses', { page: 1 }],
    queryFn: () => fetchBusinesses({ page: 1, pageSize: 100 }),
  })

  const { data: users, isLoading } = useQuery({
    queryKey: ['users', businessId],
    queryFn: () => fetchUsers(businessId),
    enabled: !!businessId,
  })

  const { data: branches } = useQuery({
    queryKey: ['branches', businessId],
    queryFn: () => fetchBranches(businessId),
    enabled: !!businessId,
  })

  const { data: devices } = useQuery({
    queryKey: ['devices', { businessId }],
    queryFn: () => fetchDevices({ businessId }),
    enabled: !!businessId,
  })

  const createMutation = useMutation({
    mutationFn: createUser,
    onSuccess: () => {
      toast.success('User created')
      qc.invalidateQueries({ queryKey: ['users', businessId] })
      setShowCreate(false)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  const setPinMutation = useMutation({
    mutationFn: ({ userId, pin }: { userId: string; pin: string }) => setUserPin(userId, pin),
    onSuccess: () => {
      toast.success('PIN updated — device will receive it on next sync')
      setPinUserId(null)
      setNewPin('')
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  const deactivateMutation = useMutation({
    mutationFn: deactivateUser,
    onSuccess: () => {
      toast.success('User deactivated')
      qc.invalidateQueries({ queryKey: ['users', businessId] })
      setDeactivateId(null)
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  const resetMutation = useMutation({
    mutationFn: generatePinReset,
    onSuccess: (data) => {
      setResetCode(data.resetCode)
      toast.success('Reset code generated')
    },
    onError: (err) => toast.error(getErrorMessage(err)),
  })

  return (
    <PageShell>
      <PageHeader
        title="Users"
        description="Manage cashiers and managers across businesses"
        action={
          <button className="btn-primary" disabled={!businessId} onClick={() => setShowCreate(true)}>
            <Plus className="w-4 h-4" /> New user
          </button>
        }
      />

      <div className="mb-4 max-w-sm">
        <label className="label">Business</label>
        <select
          className="input"
          value={businessId}
          onChange={(e) => setBusinessId(e.target.value)}
        >
          <option value="">Select a business…</option>
          {businesses?.items.map((b) => (
            <option key={b.id} value={b.id}>{b.name} ({b.publicId})</option>
          ))}
        </select>
      </div>

      {!businessId ? (
        <p className="text-gray-500 text-sm">Select a business to view its staff.</p>
      ) : isLoading ? (
        <PageLoader />
      ) : (
        <div className="card p-0 overflow-hidden">
          <div className="px-5 pt-5">
            <Table
              headers={['Name', 'Role', 'Branch', 'Status', 'Actions']}
              isEmpty={users?.length === 0}
              emptyMessage="No users yet"
            >
              {users?.map((u) => (
                <Tr key={u.id}>
                  <Td><p className="font-medium text-gray-900">{u.name}</p></Td>
                  <Td><Badge variant={u.role === 'MANAGER' ? 'blue' : 'gray'}>{u.role}</Badge></Td>
                  <Td>{u.branch?.name ?? '—'}</Td>
                  <Td><Badge variant={u.isActive ? 'green' : 'red'}>{u.isActive ? 'Active' : 'Inactive'}</Badge></Td>
                  <Td>
                    <div className="flex gap-2">
                      <button
                        className="btn-secondary text-xs py-1 px-2"
                        onClick={() => { setPinUserId(u.id); setNewPin('') }}
                      >
                        <KeyRound className="w-3 h-3 inline mr-1" />Set PIN
                      </button>
                      <button
                        className="btn-secondary text-xs py-1 px-2"
                        disabled={!devices?.length}
                        onClick={() => {
                          setResetUserId(u.id)
                          setResetCode(null)
                          const device = devices?.[0]
                          if (device) {
                            resetMutation.mutate({ userId: u.id, deviceId: device.id })
                          }
                        }}
                      >
                        Reset code
                      </button>
                      {u.isActive && (
                        <button
                          className="btn-danger text-xs py-1 px-2"
                          onClick={() => setDeactivateId(u.id)}
                        >
                          <UserX className="w-3 h-3 inline" />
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
        <CreateUserModal
          businessId={businessId}
          branches={branches ?? []}
          loading={createMutation.isPending}
          onClose={() => setShowCreate(false)}
          onSubmit={(payload) => createMutation.mutate({ ...payload, businessId })}
        />
      )}

      {pinUserId && (
        <Modal open title="Set PIN" onClose={() => setPinUserId(null)}>
          <p className="text-sm text-gray-500 mb-4">
            Set a new 4–6 digit PIN. Devices receive the update on their next sync.
          </p>
          <input
            className="input mb-4"
            placeholder="New PIN (4–6 digits)"
            value={newPin}
            maxLength={6}
            onChange={(e) => setNewPin(e.target.value.replace(/\D/g, ''))}
          />
          <button
            className="btn-primary w-full"
            disabled={newPin.length < 4 || setPinMutation.isPending}
            onClick={() => setPinMutation.mutate({ userId: pinUserId, pin: newPin })}
          >
            {setPinMutation.isPending ? <Spinner /> : 'Save PIN'}
          </button>
        </Modal>
      )}

      {resetCode && resetUserId && (
        <Modal open title="PIN reset code" onClose={() => { setResetCode(null); setResetUserId(null) }}>
          <p className="text-sm text-gray-500 mb-3">
            Share this one-time code with the staff member. They enter it on the device under
            &quot;Forgot PIN?&quot; on the login screen.
          </p>
          <div className="bg-gray-50 border rounded-lg p-4 text-center">
            <p className="text-3xl font-mono font-bold tracking-widest text-brand-700">{resetCode}</p>
          </div>
        </Modal>
      )}

      <ConfirmDialog
        open={!!deactivateId}
        title="Deactivate user?"
        description="This user will no longer be able to log in on any device."
        confirmLabel="Deactivate"
        onConfirm={() => deactivateId && deactivateMutation.mutate(deactivateId)}
        onClose={() => setDeactivateId(null)}
        isLoading={deactivateMutation.isPending}
      />
    </PageShell>
  )
}

function CreateUserModal({
  businessId: _businessId,
  branches,
  loading,
  onClose,
  onSubmit,
}: {
  businessId: string
  branches: { id: string; name: string }[]
  loading: boolean
  onClose: () => void
  onSubmit: (p: { name: string; role: 'CASHIER' | 'MANAGER'; pin: string; branchId?: string }) => void
}) {
  const [name, setName]       = useState('')
  const [role, setRole]       = useState<'CASHIER' | 'MANAGER'>('CASHIER')
  const [pin, setPin]         = useState('')
  const [branchId, setBranchId] = useState('')

  return (
    <Modal open title="New user" onClose={onClose}>
      <div className="space-y-3">
        <div>
          <label className="label">Name</label>
          <input className="input" value={name} onChange={(e) => setName(e.target.value)} />
        </div>
        <div>
          <label className="label">Role</label>
          <select className="input" value={role} onChange={(e) => setRole(e.target.value as 'CASHIER' | 'MANAGER')}>
            <option value="CASHIER">Cashier</option>
            <option value="MANAGER">Manager</option>
          </select>
        </div>
        <div>
          <label className="label">Branch</label>
          <select className="input" value={branchId} onChange={(e) => setBranchId(e.target.value)}>
            <option value="">Default</option>
            {branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
          </select>
        </div>
        <div>
          <label className="label">PIN (4–6 digits)</label>
          <input
            className="input"
            value={pin}
            maxLength={6}
            onChange={(e) => setPin(e.target.value.replace(/\D/g, ''))}
          />
        </div>
        <button
          className="btn-primary w-full"
          disabled={loading || name.length < 2 || pin.length < 4}
          onClick={() => onSubmit({
            name,
            role,
            pin,
            branchId: branchId || undefined,
          })}
        >
          {loading ? <Spinner /> : 'Create user'}
        </button>
      </div>
    </Modal>
  )
}
