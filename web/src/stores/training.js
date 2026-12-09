import { defineStore } from 'pinia'
import * as trainingApi from '../api/training'
import { addDays } from '../lib/dates'

// Project Locked In: the overview (countdown, prediction, the block week by week, recent runs)
// and the week on screen. Every write reloads both, so the page always shows what the API says.
export const useTrainingStore = defineStore('training', {
  state: () => ({
    overview: null,
    week: null,
    // The Monday of the week on screen; null until the first load picks one.
    weekStart: null,
    loaded: false,
    error: '',
  }),
  getters: {
    plan: (s) => s.overview?.plan ?? null,
    sessions: (s) => s.week?.days.flatMap((d) => d.sessions) ?? [],
    sessionById() {
      return (id) => this.sessions.find((x) => x.id === id) ?? null
    },
    // The first and last Monday of the plan, so the week arrows stay inside it.
    firstWeek: (s) => s.overview?.plan?.start_date ?? null,
    lastWeek: (s) => (s.overview?.plan ? addDays(s.overview.plan.race_date, -6) : null),
  },
  actions: {
    async load() {
      this.error = ''
      try {
        const [overview, week] = await Promise.all([trainingApi.getOverview(), trainingApi.getWeek(this.weekStart)])
        this.overview = overview
        this.week = week
        // Before the block starts, or after race day, open on its first or last week.
        if (!this.weekStart && overview?.plan && !overview.week) {
          const start = overview.days_to_start > 0 ? this.firstWeek : this.lastWeek
          if (start !== week.week_start) this.week = await trainingApi.getWeek(start)
        }
        this.weekStart = this.week.week_start
        this.loaded = true
      } catch (err) {
        this.error = err.message
      }
    },
    async setWeek(weekStart) {
      const week = await trainingApi.getWeek(weekStart)
      this.week = week
      this.weekStart = week.week_start
    },
    async refresh() {
      const [overview, week] = await Promise.all([trainingApi.getOverview(), trainingApi.getWeek(this.weekStart)])
      this.overview = overview
      this.week = week
    },
    // Writes: each returns what the API answered, then reloads the page data.
    async setStatus(id, status, note) {
      const out = await trainingApi.setSessionStatus(id, status, note)
      await this.refresh()
      return out
    },
    async logRun(body) {
      const out = await trainingApi.createRun(body)
      await this.refresh()
      return out
    },
    async deleteRun(id) {
      await trainingApi.deleteRun(id)
      await this.refresh()
    },
    async hold(id) {
      const out = await trainingApi.holdSession(id)
      await this.refresh()
      return out
    },
    async move(id, date) {
      const out = await trainingApi.updateSession(id, { date })
      await this.refresh()
      return out
    },
    async swap(id, otherId) {
      const out = await trainingApi.swapSessions(id, otherId)
      await this.refresh()
      return out
    },
    options(id, weekStart) {
      return trainingApi.sessionOptions(id, weekStart)
    },
  },
})
