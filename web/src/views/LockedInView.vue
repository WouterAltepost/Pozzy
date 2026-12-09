<script setup>
// Project Locked In (plan 0d): the training block up to the half marathon. Countdown and week
// number, the goal and the prediction from the latest test, this week day by day (seven
// columns on the desktop, day sections on the phone) with each session's status, the long run
// per week across the block, and recent runs with knee pain. A session opens its sheet: log a
// run, tick, skip, move or swap. Python computes every number; this page only lays it out.
import { computed, ref } from 'vue'
import { PhBed, PhBriefcase, PhCaretLeft, PhCaretRight, PhFlagCheckered, PhPersonSimpleRun } from '@phosphor-icons/vue'
import PullToRefresh from '../components/ios/PullToRefresh.vue'
import ProgressRing from '../components/habits/ProgressRing.vue'
import LongRunChart from '../components/training/LongRunChart.vue'
import SessionItem from '../components/training/SessionItem.vue'
import SessionSheet from '../components/training/SessionSheet.vue'
import UiBadge from '../components/ui/UiBadge.vue'
import UiEmpty from '../components/ui/UiEmpty.vue'
import UiLoadGate from '../components/ui/UiLoadGate.vue'
import { useMediaQuery } from '../composables/useMediaQuery'
import { useReady } from '../composables/useReady'
import { useToast } from '../composables/useToast'
import { shortDate } from '../lib/chart'
import { addDays, formatDay, formatTime } from '../lib/dates'
import { duration, km, pace, versusGoal } from '../lib/training'
import { useTrainingStore } from '../stores/training'

const store = useTrainingStore()
const toast = useToast()
const phone = useMediaQuery('(max-width: 1023px)')
const ready = useReady(() => store.load())

const o = computed(() => store.overview)
const plan = computed(() => store.plan)
const week = computed(() => store.week)
const year = (d) => d.slice(0, 4)

const eyebrow = computed(() => {
  if (!plan.value) return ''
  const race = formatDay(plan.value.race_date)
  const withYear = year(plan.value.race_date) !== year(o.value.today) ? `${race} ${year(plan.value.race_date)}` : race
  return `${plan.value.race_name || 'Race'} · ${withYear}`
})
const summary = computed(() => {
  const x = o.value
  if (!x?.plan) return ''
  const days = x.days_to_race
  const toGo = days === 1 ? '1 day to the race' : `${days} days to the race`
  if (x.days_to_start > 0) return `Starts ${formatDay(x.plan.start_date)} · ${toGo}`
  if (days < 0) return `Race day was ${formatDay(x.plan.race_date)}`
  if (days === 0) return `Week ${x.week} of ${x.weeks_total} · Race day`
  return `Week ${x.week} of ${x.weeks_total} · ${toGo}`
})

const prediction = computed(() => o.value?.prediction || null)
const predictionSource = computed(() => {
  const r = prediction.value?.from_run
  if (!r) return ''
  return `From the ${r.session_title ? r.session_title.toLowerCase() : 'test'} on ${formatDay(r.date)}: ${km(r.distance_m)} km in ${duration(r.duration_s)}`
})
const vsTone = computed(() => {
  const v = prediction.value?.vs_goal_s
  if (v === null || v === undefined) return 'neutral'
  return v <= 0 ? 'ok' : 'warn'
})

// The week on screen
const isCurrentWeek = computed(() => week.value && o.value?.week && week.value.week === o.value.week && week.value.week_start <= o.value.today && o.value.today <= week.value.week_end)
const weekTitle = computed(() => {
  if (!week.value) return ''
  if (isCurrentWeek.value) return 'This week'
  return week.value.week ? `Week ${week.value.week}` : `Week of ${shortDate(week.value.week_start)}`
})
// "Week 2 · 7 Dec to 13 Dec" under "This week"; just the dates when the title already says the week.
const weekRange = computed(() => {
  if (!week.value) return ''
  const dates = `${shortDate(week.value.week_start)} to ${shortDate(week.value.week_end)}`
  return isCurrentWeek.value && week.value.week ? `Week ${week.value.week} · ${dates}` : dates
})
const canPrev = computed(() => store.firstWeek && week.value && week.value.week_start > store.firstWeek)
const canNext = computed(() => store.lastWeek && week.value && week.value.week_start < store.lastWeek)
const currentMonday = computed(() => o.value?.weeks?.find((w) => w.week === o.value.week)?.week_start || null)
const kmPct = computed(() => (week.value?.km_planned ? Math.min(100, (week.value.km_done / week.value.km_planned) * 100) : 0))
const sessionPct = computed(() => (week.value?.sessions_total ? (week.value.sessions_done / week.value.sessions_total) * 100 : 0))

const weekLoading = ref(false)
async function goWeek(ws) {
  if (!ws || weekLoading.value) return
  weekLoading.value = true
  try {
    await store.setWeek(ws)
  } catch (err) {
    toast.error(err.message)
  } finally {
    weekLoading.value = false
  }
}
const weekCard = ref(null)
async function pickWeek(ws) {
  await goWeek(ws)
  weekCard.value?.scrollIntoView({ behavior: 'smooth', block: 'start' })
}

function eventLine(ev) {
  return ev.all_day ? `All day · ${ev.title}` : `${formatTime(ev.start)} ${ev.title}`
}
function dayNumber(d) {
  return Number(d.slice(8, 10))
}

// Session sheet
const openId = ref(null)
const openSession = computed(() => (openId.value ? store.sessionById(openId.value) : null))
function openSheet(s) {
  openId.value = s.id
}

const runs = computed(() => o.value?.runs || [])
function kneeTone(k) {
  if (k === null || k === undefined) return ''
  return k >= 4 ? 'warn' : 'neutral'
}
</script>

<template>
  <PullToRefresh :action="() => store.refresh()">
  <div class="locked">
    <header class="hero">
      <div class="titles">
        <span v-if="eyebrow" class="eyebrow">{{ eyebrow }}</span>
        <h1>Locked In</h1>
        <p v-if="summary" class="summary">{{ summary }}</p>
      </div>
      <ProgressRing v-if="o?.week" :value="o.week" :total="o.weeks_total" :size="76" :stroke="7" :aria-label="`Week ${o.week} of ${o.weeks_total}`" />
    </header>

    <p v-if="store.error" class="error">{{ store.error }}</p>

    <UiLoadGate :ready="ready" label="Loading the plan">
      <section v-if="store.loaded && !plan" class="card">
        <UiEmpty title="No training plan yet" hint="Project Locked In shows here once its plan is created.">
          <template #icon><PhPersonSimpleRun /></template>
        </UiEmpty>
      </section>

      <template v-else-if="plan">
        <div class="top">
          <section class="card goal">
            <span class="eyebrow">Goal</span>
            <span class="big num">{{ plan.goal_time_s ? duration(plan.goal_time_s) : 'Finish strong' }}</span>
            <span v-if="plan.goal_pace_s" class="muted small">{{ pace(plan.goal_pace_s) }} per km over {{ km(plan.race_distance_m) }} km</span>
          </section>

          <section v-if="prediction" class="card pred">
            <div class="card-head"><h2>Prediction</h2><span class="meta">{{ predictionSource }}</span></div>
            <div class="pred-grid">
              <div class="stat lead">
                <span class="eyebrow">Predicted half</span>
                <span class="big num">{{ duration(prediction.half_s) }}</span>
                <UiBadge v-if="prediction.vs_goal_s !== undefined" :tone="vsTone">{{ versusGoal(prediction.vs_goal_s) }}</UiBadge>
              </div>
              <div class="stat">
                <span class="eyebrow">Race pace</span>
                <span class="mid num">{{ pace(prediction.race_pace_s) }}</span>
                <span class="muted xs">per km</span>
              </div>
              <div class="stat">
                <span class="eyebrow">Tempo</span>
                <span class="mid num">{{ pace(prediction.tempo_pace_s) }}</span>
                <span class="muted xs">per km</span>
              </div>
              <div class="stat">
                <span class="eyebrow">Easy</span>
                <span class="mid num">{{ pace(prediction.easy_pace_s[0]) }} to {{ pace(prediction.easy_pace_s[1]) }}</span>
                <span class="muted xs">per km</span>
              </div>
            </div>
          </section>

          <section v-else class="card pred empty">
            <div class="card-head"><h2>Prediction</h2></div>
            <p class="next">
              <span class="flag"><PhFlagCheckered /></span>
              <span v-if="o.next_test">Your predicted time and training paces come from the <strong>{{ o.next_test.title.toLowerCase() }}</strong> on <strong>{{ formatDay(o.next_test.date) }}</strong>.</span>
              <span v-else>Log a test run to see a predicted time and training paces.</span>
            </p>
          </section>
        </div>

        <!-- This week -->
        <section ref="weekCard" class="card week" :class="{ busy: weekLoading }">
          <div class="week-head">
            <div class="wk-title">
              <h2>{{ weekTitle }}</h2>
              <span class="range num">{{ weekRange }}</span>
            </div>
            <div class="wk-stats">
              <div class="wk-stat">
                <span class="eyebrow">Distance</span>
                <span class="wk-num num"><b>{{ km(week.km_done * 1000) }}</b> of {{ km(week.km_planned * 1000) }} km</span>
                <div class="bar"><div class="fill" :class="{ full: kmPct >= 100 }" :style="{ width: kmPct + '%' }"></div></div>
              </div>
              <div class="wk-stat">
                <span class="eyebrow">Sessions</span>
                <span class="wk-num num"><b>{{ week.sessions_done }}</b> of {{ week.sessions_total }} done</span>
                <div class="bar"><div class="fill" :class="{ full: sessionPct >= 100 }" :style="{ width: sessionPct + '%' }"></div></div>
              </div>
            </div>
            <div class="wk-nav">
              <button v-if="!isCurrentWeek && currentMonday" type="button" class="link-btn" @click="goWeek(currentMonday)">This week</button>
              <button type="button" class="icon-btn" aria-label="Previous week" :disabled="!canPrev" @click="goWeek(addDays(week.week_start, -7))"><PhCaretLeft /></button>
              <button type="button" class="icon-btn" aria-label="Next week" :disabled="!canNext" @click="goWeek(addDays(week.week_start, 7))"><PhCaretRight /></button>
            </div>
          </div>

          <div v-if="!phone" class="days">
            <div v-for="d in week.days" :key="d.date" class="day" :class="{ today: d.today, rest: d.rest_day }">
              <div class="d-head">
                <span class="wd">{{ d.weekday }}</span>
                <span class="dn num">{{ dayNumber(d.date) }}</span>
                <span class="marks">
                  <span v-if="d.work_day" class="mark" title="Work day"><PhBriefcase />Work</span>
                  <span v-if="d.rest_day" class="mark rest" title="Rest day"><PhBed />Rest</span>
                </span>
              </div>
              <ul v-if="d.events.length" class="events">
                <li v-for="(ev, i) in d.events" :key="i" class="ev" :title="eventLine(ev)"><span class="ev-dot"></span><span class="truncate">{{ eventLine(ev) }}</span></li>
              </ul>
              <div class="d-sessions">
                <SessionItem v-for="s in d.sessions" :key="s.id" :session="s" @open="openSheet" />
                <div v-for="r in d.extra_runs" :key="r.id" class="extra">
                  <PhPersonSimpleRun />
                  <span>Extra run · {{ km(r.distance_m) }} km</span>
                </div>
                <span v-if="!d.sessions.length && !d.extra_runs.length" class="free">{{ d.rest_day ? 'Rest' : 'Nothing planned' }}</span>
              </div>
            </div>
          </div>
        </section>

        <!-- Phone: one inset grouped section per day. -->
        <template v-if="phone">
          <section v-for="d in week.days" :key="d.date" class="pday" :class="{ today: d.today }">
            <h3 class="pday-head">
              <span>{{ formatDay(d.date) }}</span>
              <span v-if="d.today" class="now">Today</span>
              <span class="spacer"></span>
              <span v-if="d.work_day" class="mark"><PhBriefcase />Work</span>
              <span v-if="d.rest_day" class="mark"><PhBed />Rest</span>
            </h3>
            <div class="card plist">
              <div v-if="d.events.length" class="pevents">
                <span v-for="(ev, i) in d.events" :key="i" class="ev truncate"><span class="ev-dot"></span>{{ eventLine(ev) }}</span>
              </div>
              <SessionItem v-for="s in d.sessions" :key="s.id" :session="s" layout="row" @open="openSheet" />
              <div v-for="r in d.extra_runs" :key="r.id" class="pextra"><PhPersonSimpleRun />Extra run · {{ km(r.distance_m) }} km</div>
              <div v-if="!d.sessions.length && !d.extra_runs.length" class="pfree">{{ d.rest_day ? 'Rest day' : 'Nothing planned' }}</div>
            </div>
          </section>
        </template>

        <div class="two">
          <section class="card">
            <div class="card-head"><h2>Long run per week</h2><span class="meta">{{ o.weeks_total }} weeks to race day</span></div>
            <LongRunChart :weeks="o.weeks" :current="o.week" :selected="week?.week_start || ''" @select="pickWeek" />
          </section>

          <section class="card runs-card">
            <div class="card-head"><h2>Recent runs</h2><span class="meta">{{ runs.length ? `Last ${runs.length}` : '' }}</span></div>
            <UiEmpty v-if="!runs.length" compact title="No runs yet" hint="Log one from a run in the week above." />
            <table v-else-if="!phone" class="ui runs">
              <thead>
                <tr><th>Date</th><th>Run</th><th class="num">Km</th><th class="num">Time</th><th class="num">Pace</th><th class="num">Effort</th><th class="num">Knee</th></tr>
              </thead>
              <tbody>
                <tr v-for="r in runs" :key="r.id">
                  <td class="date">{{ formatDay(r.date) }}</td>
                  <td class="what"><span class="truncate">{{ r.session_title || 'Extra run' }}</span></td>
                  <td class="num">{{ km(r.distance_m) }}</td>
                  <td class="num">{{ duration(r.duration_s) }}</td>
                  <td class="num">{{ pace(r.pace_s_per_km) }}</td>
                  <td class="num">{{ r.effort ?? '-' }}</td>
                  <td class="num"><span v-if="r.knee_pain !== null" class="knee" :class="kneeTone(r.knee_pain)">{{ r.knee_pain }}/10</span><span v-else class="muted">-</span></td>
                </tr>
              </tbody>
            </table>
            <ul v-else class="prun-list">
              <li v-for="r in runs" :key="r.id" class="prun">
                <span class="prun-text">
                  <span class="prun-title">{{ r.session_title || 'Extra run' }}<span class="muted"> · {{ formatDay(r.date) }}</span></span>
                  <span class="prun-meta num">{{ km(r.distance_m) }} km · {{ duration(r.duration_s) }} · {{ pace(r.pace_s_per_km) }} /km<template v-if="r.effort"> · effort {{ r.effort }}</template></span>
                </span>
                <UiBadge v-if="r.knee_pain !== null" :tone="kneeTone(r.knee_pain)" class="knee-badge">Knee {{ r.knee_pain }}</UiBadge>
              </li>
            </ul>
          </section>
        </div>
      </template>
    </UiLoadGate>

    <SessionSheet :open="Boolean(openSession)" :session="openSession" @close="openId = null" />
  </div>
  </PullToRefresh>
</template>

<style scoped>
.locked { max-width: var(--content-w); margin: 0 auto; }
.hero { display: flex; align-items: center; justify-content: space-between; gap: var(--sp-4); margin-bottom: var(--sp-8); }
.titles { display: flex; flex-direction: column; gap: 6px; min-width: 0; }
.summary { margin: 0; color: var(--ink-3); font-size: var(--fs-base); }

.top { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 2.6fr); gap: var(--sp-5); }
.top .card { margin-bottom: var(--sp-5); }
.goal { display: flex; flex-direction: column; gap: 4px; }
.big { font-size: var(--fs-3xl); font-weight: 650; letter-spacing: -0.03em; line-height: 1.1; color: var(--ink); }
.goal .big { margin-top: 6px; }
.mid { font-size: var(--fs-xl); font-weight: 600; letter-spacing: -0.02em; line-height: 1.2; color: var(--ink); white-space: nowrap; }
.pred-grid { display: grid; grid-template-columns: minmax(0, 1.4fr) repeat(3, minmax(0, 1fr)); gap: var(--sp-5); align-items: start; }
.stat { display: flex; flex-direction: column; align-items: flex-start; gap: 4px; min-width: 0; }
.stat + .stat { padding-left: var(--sp-5); border-left: 1px solid var(--line); }
.stat.lead .big { margin-bottom: 2px; }
.pred .card-head .meta { white-space: normal; }
.next { display: flex; align-items: center; gap: var(--sp-3); margin: 0; color: var(--ink-2); font-size: var(--fs-base); line-height: 1.5; }
.next strong { color: var(--ink); font-weight: 600; white-space: nowrap; }
.flag { flex: none; display: inline-grid; place-items: center; width: 40px; height: 40px; border-radius: 30%; background: var(--surface-2); color: var(--ink-2); }
.flag :deep(svg) { width: 20px; height: 20px; }

/* The week */
.week { transition: opacity var(--dur-hover) ease; scroll-margin-top: var(--sp-6); }
.week.busy { opacity: 0.6; }
.week-head { display: flex; align-items: center; gap: var(--sp-6); margin-bottom: var(--sp-5); flex-wrap: wrap; }
.wk-title { display: flex; flex-direction: column; gap: 2px; min-width: 150px; }
.wk-title .range { font-size: var(--fs-sm); color: var(--ink-3); }
.wk-stats { display: flex; gap: var(--sp-6); flex: 1; min-width: 0; }
.wk-stat { display: flex; flex-direction: column; gap: 5px; width: 170px; }
.wk-num { font-size: var(--fs-md); color: var(--ink-3); }
.wk-num b { color: var(--ink); font-weight: 650; font-size: var(--fs-base); }
.wk-nav { display: flex; align-items: center; gap: 4px; margin-left: auto; }
.wk-nav .link-btn { margin-right: var(--sp-2); }
.icon-btn:disabled { opacity: 0.3; }

.days { display: grid; grid-template-columns: repeat(7, minmax(0, 1fr)); gap: 8px; }
.day { display: flex; flex-direction: column; gap: 8px; min-width: 0; padding: 10px 8px 12px; border-radius: var(--r-md); background: var(--surface-2); box-shadow: var(--inset); }
.day.today { background: color-mix(in srgb, var(--brand) 8%, var(--surface-2)); box-shadow: var(--inset), 0 0 0 1px color-mix(in srgb, var(--brand) 30%, transparent); }
.d-head { display: flex; align-items: baseline; flex-wrap: wrap; gap: 2px 6px; padding: 0 2px; }
.wd { font-size: var(--fs-xs); font-weight: 600; letter-spacing: var(--track-eyebrow); text-transform: uppercase; color: var(--ink-3); }
.dn { font-size: var(--fs-xl); font-weight: 650; letter-spacing: -0.02em; color: var(--ink); }
.today .wd, .today .dn { color: var(--brand); }
.marks { display: flex; flex-wrap: wrap; gap: 4px; flex-basis: 100%; min-height: 20px; }
.mark { display: inline-flex; align-items: center; gap: 3px; height: 20px; padding: 0 7px; border-radius: var(--r-pill); background: var(--surface); color: var(--ink-2); font-size: var(--fs-xs); font-weight: 600; box-shadow: 0 0 0 1px var(--line); }
.mark :deep(svg) { width: 12px; height: 12px; }
.events { display: flex; flex-direction: column; gap: 2px; padding: 0 2px; }
.ev { display: flex; align-items: center; gap: 5px; min-width: 0; font-size: var(--fs-xs); color: var(--ink-3); }
.ev-dot { flex: none; width: 5px; height: 5px; border-radius: 50%; background: var(--info); opacity: 0.7; }
.d-sessions { display: flex; flex-direction: column; gap: 6px; }
.extra { display: flex; align-items: center; gap: 6px; padding: 6px 8px; border-radius: var(--r-sm); border: 1px dashed var(--line-2); font-size: var(--fs-sm); color: var(--ink-2); }
.extra :deep(svg) { width: 14px; height: 14px; flex: none; color: var(--ink-3); }
.free { padding: 6px 2px; font-size: var(--fs-sm); color: var(--ink-4); }

.two { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1.25fr); gap: var(--sp-5); align-items: start; }
.runs { table-layout: fixed; }
.runs th:nth-child(1) { width: 92px; }
.runs th:nth-child(n + 3) { width: 58px; }
.runs th:last-child { width: 62px; }
.runs td.what { max-width: 0; }
.runs td.what .truncate { display: block; }
.runs td.date { white-space: nowrap; color: var(--ink-2); font-variant-numeric: tabular-nums; }
.knee { font-weight: 600; }
.knee.warn { color: var(--warn); }

@media (max-width: 1279px) {
  .top { grid-template-columns: minmax(0, 1fr); gap: 0; }
  .two { grid-template-columns: minmax(0, 1fr); gap: 0; }
}

/* iOS: large title, flat plates, the week as day sections. */
@media (max-width: 1023px) {
  .hero { margin: 4px 0 var(--sp-5); }
  .summary { font-size: 0.9375rem; }
  .top .card { margin-bottom: var(--sp-4); }
  .big { font-size: 1.75rem; font-weight: 700; }
  .mid { font-size: 1.25rem; }
  .pred .card-head .meta { flex-basis: 100%; margin-left: 0; text-align: left; }
  .pred-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); gap: var(--sp-4) var(--sp-3); }
  .stat.lead { grid-column: 1 / -1; padding-bottom: var(--sp-4); border-bottom: 0.5px solid var(--line); }
  .stat + .stat { padding-left: 0; border-left: 0; }
  .next { font-size: 0.9375rem; }
  .week { margin-bottom: var(--sp-2); }
  .week-head { gap: var(--sp-4); margin-bottom: 0; align-items: flex-start; }
  .wk-title { min-width: 0; flex: 1; }
  .wk-nav { order: 2; margin-left: 0; }
  .wk-stats { order: 3; flex-basis: 100%; gap: var(--sp-5); }
  .wk-stat { flex: 1; width: auto; }
  .pday { margin-top: var(--sp-5); }
  .pday-head { display: flex; align-items: center; gap: 8px; padding: 0 16px 6px; font-size: var(--fs-sm); font-weight: 400; text-transform: uppercase; color: var(--ink-3); }
  .pday.today .pday-head { color: var(--brand); }
  .pday-head .now { font-weight: 600; }
  .pday-head .mark { background: transparent; box-shadow: none; padding: 0; text-transform: none; color: var(--ink-3); font-weight: 400; font-size: var(--fs-sm); gap: 4px; }
  .pday-head .mark :deep(svg) { width: 14px; height: 14px; }
  .plist { padding: 0; overflow: hidden; margin-bottom: 0; }
  .plist > * + *::before { content: ''; position: absolute; top: 0; left: 60px; right: 0; height: 0.5px; background: var(--line); }
  .plist > * { position: relative; }
  .plist > .pevents + *::before { left: 16px; }
  .pevents { display: flex; flex-direction: column; gap: 2px; padding: 10px 16px; }
  .pevents .ev { font-size: 0.9375rem; gap: 8px; }
  .pevents .ev-dot { width: 6px; height: 6px; }
  .pfree, .pextra { display: flex; align-items: center; gap: 8px; min-height: 44px; padding: 0 16px; font-size: 1.0625rem; color: var(--ink-3); }
  .pextra :deep(svg) { width: 18px; height: 18px; }
  .two { margin-top: var(--sp-6); }
  .prun-list { display: flex; flex-direction: column; margin: 0 calc(var(--sp-4) * -1) calc(var(--sp-4) * -1); }
  .prun { position: relative; display: flex; align-items: center; gap: 12px; padding: 10px 16px; }
  .prun + .prun::before { content: ''; position: absolute; top: 0; left: 16px; right: 0; height: 0.5px; background: var(--line); }
  .prun-text { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
  .prun-title { font-size: 1.0625rem; font-weight: 600; }
  .prun-title .muted { font-weight: 400; }
  .prun-meta { font-size: 0.9375rem; color: var(--ink-3); }
  .knee-badge { flex: none; }
}
@media (min-width: 1024px) and (max-width: 1279px) {
  .days { gap: 6px; }
  .day { padding: 8px 6px 10px; }
}
</style>
