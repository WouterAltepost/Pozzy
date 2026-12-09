import { api } from '../lib/api'

// Project Locked In (plan 0d). Every number, status, warning and hint comes from the API.
export const getOverview = () => api('/api/training')
export const getWeek = (weekStart) => api(`/api/training/week${weekStart ? '?week_start=' + weekStart : ''}`)

export const getSession = (id) => api(`/api/training/sessions/${id}`)
// A new `date` moves the session; answers { session, warnings }.
export const updateSession = (id, body) => api(`/api/training/sessions/${id}`, { method: 'PATCH', body })
// The move sheet: each day of a week with what is there, events, warnings and swaps.
export const sessionOptions = (id, weekStart) => api(`/api/training/sessions/${id}/options${weekStart ? '?week_start=' + weekStart : ''}`)
export const swapSessions = (id, otherId) => api(`/api/training/sessions/${id}/swap`, { method: 'POST', body: { other_id: otherId } })
// done, skipped or open; writes the linked habit's entry on the session's date.
export const setSessionStatus = (id, status, note) => api(`/api/training/sessions/${id}/status`, { method: 'PUT', body: note ? { status, note } : { status } })
// Apply the knee_hold hint: the long run keeps the last long run's distance.
export const holdSession = (id) => api(`/api/training/sessions/${id}/hold`, { method: 'POST' })

export const listRuns = (limit = 50) => api(`/api/training/runs?limit=${limit}`)
export const createRun = (body) => api('/api/training/runs', { method: 'POST', body })
export const deleteRun = (id) => api(`/api/training/runs/${id}`, { method: 'DELETE' })
