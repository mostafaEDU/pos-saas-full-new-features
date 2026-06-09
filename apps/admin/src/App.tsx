import { useEffect } from 'react'
import { Routes, Route, Navigate } from 'react-router-dom'
import { useAuthStore } from './stores/auth.ts'

import { LoginPage } from './pages/auth/LoginPage.tsx'
import { AdminLayout } from './layouts/AdminLayout.tsx'
import { DashboardPage } from './pages/dashboard/DashboardPage.tsx'
import { BusinessesPage } from './pages/businesses/BusinessesPage.tsx'
import { BusinessDetailPage } from './pages/businesses/BusinessDetailPage.tsx'
import { DevicesPage } from './pages/devices/DevicesPage.tsx'
import { DeviceDetailPage } from './pages/devices/DeviceDetailPage.tsx'
import { LogsPage } from './pages/logs/LogsPage.tsx'
import { UsersPage } from './pages/users/UsersPage.tsx'
import { BranchesPage } from './pages/branches/BranchesPage.tsx'

function RequireAuth({ children }: { children: React.ReactNode }) {
  const token = useAuthStore((s) => s.token)
  if (!token) return <Navigate to="/login" replace />
  return <>{children}</>
}

export default function App() {
  const init = useAuthStore((s) => s.init)
  useEffect(() => { init() }, [init])

  return (
    <Routes>
      <Route path="/login" element={<LoginPage />} />
      <Route
        path="/"
        element={
          <RequireAuth>
            <AdminLayout />
          </RequireAuth>
        }
      >
        <Route index element={<Navigate to="/dashboard" replace />} />
        <Route path="dashboard" element={<DashboardPage />} />
        <Route path="businesses" element={<BusinessesPage />} />
        <Route path="businesses/:id" element={<BusinessDetailPage />} />
        <Route path="users" element={<UsersPage />} />
        <Route path="branches" element={<BranchesPage />} />
        <Route path="devices" element={<DevicesPage />} />
        <Route path="devices/:id" element={<DeviceDetailPage />} />
        <Route path="logs" element={<LogsPage />} />
      </Route>
      <Route path="*" element={<Navigate to="/dashboard" replace />} />
    </Routes>
  )
}
