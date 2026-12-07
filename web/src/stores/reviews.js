import { defineStore } from 'pinia'
import * as reviewsApi from '../api/reviews'

// The weekly review archive: one row per week, newest first, plus the check-in open right now.
export const useReviewsStore = defineStore('reviews', {
  state: () => ({ rows: [], active: null, loaded: false, error: '', legacy: {} }),
  actions: {
    async load() {
      this.error = ''
      try {
        const [rows, today] = await Promise.all([reviewsApi.listReviews(), reviewsApi.getActiveCheckin().catch(() => null)])
        this.rows = rows || []
        this.active = today?.checkin || null
        this.loaded = true
      } catch (err) {
        this.error = err.message
      }
    },
    async loadLegacy(week) {
      if (!this.legacy[week]) this.legacy[week] = await reviewsApi.getReview(week)
      return this.legacy[week]
    },
    async reportPdf(week) {
      return reviewsApi.getReportPdf(week)
    },
    async emailAgain(week) {
      const row = await reviewsApi.emailReportAgain(week)
      const i = this.rows.findIndex((r) => r.week_start === week)
      if (i >= 0 && row) this.rows[i] = { ...this.rows[i], report_sent_at: row.report_sent_at }
    },
  },
})
