import { api, apiBlob } from '../lib/api'

// The weekly review archive (plan 0c). The check-in form itself comes to the web in R2.
export const listReviews = (limit = 104) => api(`/api/reviews?limit=${limit}`)
export const getActiveCheckin = () => api('/api/reviews/checkin')
// A week from the old review (before 6 Dec 2026): its reflection and notes.
export const getReview = (week) => api(`/api/reviews/${week}`)
export const getReportPdf = (week) => apiBlob(`/api/reviews/${week}/report.pdf`)
// The stored report again, no new Claude call.
export const emailReportAgain = (week) => api(`/api/reviews/${week}/report`, { method: 'POST', body: { send: true, rewrite: false } })
