import { create } from 'zustand'
import { api } from '../services/api.ts'

interface AdminUser {
  id: string
  name: string
  email: string
}

interface AuthState {
  user: AdminUser | null
  token: string | null
  isLoading: boolean
  login: (email: string, password: string) => Promise<void>
  logout: () => void
  init: () => void
}

export const useAuthStore = create<AuthState>((set) => ({
  user: null,
  token: localStorage.getItem('admin_token'),
  isLoading: false,

  init: () => {
    const token = localStorage.getItem('admin_token')
    const userRaw = localStorage.getItem('admin_user')
    if (token && userRaw) {
      try {
        const user = JSON.parse(userRaw)
        set({ token, user })
      } catch {
        localStorage.removeItem('admin_token')
        localStorage.removeItem('admin_user')
      }
    }
  },

  login: async (email, password) => {
    set({ isLoading: true })
    try {
      const { data } = await api.post('/auth/login', { email, password })
      const { token, admin } = data.data
      localStorage.setItem('admin_token', token)
      localStorage.setItem('admin_user', JSON.stringify(admin))
      set({ token, user: admin, isLoading: false })
    } catch {
      set({ isLoading: false })
      throw new Error('Invalid email or password')
    }
  },

  logout: () => {
    localStorage.removeItem('admin_token')
    localStorage.removeItem('admin_user')
    set({ user: null, token: null })
  },
}))
