import axios from 'axios'
import toast from 'react-hot-toast'

export const api = axios.create({
  baseURL: '/admin',
  headers: { 'Content-Type': 'application/json' },
})

// Inject JWT token from localStorage on every request
api.interceptors.request.use((config) => {
  const token = localStorage.getItem('admin_token')
  if (token) config.headers.Authorization = `Bearer ${token}`
  return config
})

// Handle 401 globally — redirect to login
api.interceptors.response.use(
  (res) => res,
  (err) => {
    if (err.response?.status === 401) {
      localStorage.removeItem('admin_token')
      window.location.href = '/login'
    } else if (err.response?.status === 429) {
      toast.error('Too many requests. Please slow down.')
    } else if (err.response?.status >= 500) {
      toast.error('Server error. Please try again.')
    }
    return Promise.reject(err)
  }
)

// Helper to extract error message from API response
export function getErrorMessage(err: unknown): string {
  if (axios.isAxiosError(err)) {
    return err.response?.data?.error?.message ?? err.message
  }
  return 'Something went wrong'
}
