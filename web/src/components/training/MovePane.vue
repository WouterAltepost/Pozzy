<script setup>
// Move a session: the days of a week from GET .../options, each with what is already there,
// its calendar events and the API's warnings for that day (amber), or a fits mark. A click on
// a day moves the session there; a day with sessions offers a swap with each, its warnings
// shown first. Warnings inform, they never block. Week arrows look at another week.
import { computed, ref, watch } from 'vue'
import { PhArrowsLeftRight, PhBed, PhBriefcase, PhCaretLeft, PhCaretRight, PhCheck, PhWarning } from '@phosphor-icons/vue'
import UiButton from '../ui/UiButton.vue'
import UiSkeleton from '../ui/UiSkeleton.vue'
import { useToast } from '../../composables/useToast'
import { shortDate } from '../../lib/chart'
import { addDays, formatDay, formatTime } from '../../lib/dates'
import { tick } from '../../lib/haptics'
import { statusOf } from '../../lib/training'
import { useTrainingStore } from '../../stores/training'

const props = defineProps({ session: { type: Object, required: true } })
const emit = defineEmits(['back', 'done'])
const store = useTrainingStore()
const toast = useToast()

const data = ref(null)
const weekStart = ref('')
const loading = ref(false)
const busy = ref('')

async function load(ws) {
  loading.value = true
  try {
    data.value = await store.options(props.session.id, ws || undefined)
    weekStart.value = data.value.week_start
  } catch (err) {
    toast.error(err.message)
  } finally {
    loading.value = false
  }
}
watch(() => props.session.id, () => load(null), { immediate: true })

const weekNo = computed(() => {
  const start = store.plan?.start_date
  if (!start || !weekStart.value) return null
  const [a, b] = [start, weekStart.value].map((d) => new Date(d + 'T12:00:00'))
  return Math.round((b - a) / (7 * 86400000)) + 1
})
const range = computed(() => (weekStart.value ? `${shortDate(weekStart.value)} to ${shortDate(addDays(weekStart.value, 6))}` : ''))
const canPrev = computed(() => store.firstWeek && weekStart.value > store.firstWeek)
const canNext = computed(() => store.lastWeek && weekStart.value < store.lastWeek)

function eventLine(ev) {
  return ev.all_day ? `All day · ${ev.title}` : `${formatTime(ev.start)} ${ev.title}`
}

function blockedReason(sw) {
  if (sw.session.status === 'done') return `${sw.session.title} is done`
  return 'Outside the plan'
}

async function moveTo(day) {
  if (day.current || !day.in_plan || busy.value) return
  busy.value = day.date
  try {
    const out = await store.move(props.session.id, day.date)
    tick()
    const warnings = (out.warnings || []).map((w) => w.message)
    const text = `${props.session.title} moved to ${formatDay(out.session.date)}.${warnings.length ? ' ' + warnings.join(' ') : ''}`
    toast.show(text, 'neutral', warnings.length ? 8000 : 4000)
    emit('done')
  } catch (err) {
    toast.error(err.message)
  } finally {
    busy.value = ''
  }
}

async function swapWith(day, sw) {
  if (!sw.allowed || busy.value) return
  busy.value = `${day.date}:${sw.session.id}`
  try {
    await store.swap(props.session.id, sw.session.id)
    tick()
    const warnings = sw.warnings.map((w) => w.message)
    const text = `${props.session.title} and ${sw.session.title} swapped days.${warnings.length ? ' ' + warnings.join(' ') : ''}`
    toast.show(text, 'neutral', warnings.length ? 8000 : 4000)
    emit('done')
  } catch (err) {
    toast.error(err.message)
  } finally {
    busy.value = ''
  }
}
</script>

<template>
  <div class="move">
    <div class="move-bar">
      <button type="button" class="link-btn back" @click="emit('back')"><PhCaretLeft weight="bold" />{{ session.title }}</button>
      <div class="wk">
        <button type="button" class="icon-btn" aria-label="Previous week" :disabled="!canPrev || loading" @click="load(addDays(weekStart, -7))"><PhCaretLeft /></button>
        <span class="wk-label num">{{ weekNo ? `Week ${weekNo}` : '' }}<span class="muted"> · {{ range }}</span></span>
        <button type="button" class="icon-btn" aria-label="Next week" :disabled="!canNext || loading" @click="load(addDays(weekStart, 7))"><PhCaretRight /></button>
      </div>
    </div>
    <p class="intro muted small">Pick a day to move it there, or swap it with a session on that day. Warnings follow your rules; they never block.</p>

    <UiSkeleton v-if="loading && !data" :lines="6" />
    <ul v-else-if="data" class="days" :class="{ dim: loading }">
      <li v-for="d in data.days" :key="d.date" class="day" :class="{ current: d.current, out: !d.in_plan, past: d.past, fits: d.fits }">
        <button type="button" class="pick" :disabled="d.current || !d.in_plan || Boolean(busy)" :aria-label="d.current ? `${formatDay(d.date)}, where it is now` : `Move to ${formatDay(d.date)}`" @click="moveTo(d)">
          <span class="d-head">
            <span class="d-name">{{ formatDay(d.date) }}</span>
            <span v-if="d.work_day" class="mark"><PhBriefcase />Work</span>
            <span v-if="d.rest_day" class="mark"><PhBed />Rest</span>
            <span class="spacer"></span>
            <span v-if="busy === d.date" class="spin" aria-label="Moving"></span>
            <span v-else-if="d.current" class="state here">Here now</span>
            <span v-else-if="!d.in_plan" class="state muted">Outside the plan</span>
            <span v-else-if="d.fits" class="state fit"><PhCheck weight="bold" />Fits</span>
            <span v-else class="state warn"><PhWarning weight="fill" />{{ d.warnings.length }}</span>
          </span>
          <span v-if="d.sessions.length" class="d-sessions">
            <span v-for="o in d.sessions" :key="o.id" class="chip">{{ o.title }}<span class="chip-state">· {{ statusOf(o.status).label.toLowerCase() }}</span></span>
          </span>
          <span v-if="d.events.length" class="d-events">
            <span v-for="(ev, i) in d.events" :key="i" class="ev truncate">{{ eventLine(ev) }}</span>
          </span>
          <span v-for="w in d.current ? [] : d.warnings" :key="w.code" class="warning"><PhWarning weight="fill" />{{ w.message }}</span>
        </button>
        <div v-if="!d.current && d.swaps.length" class="swaps">
          <div v-for="sw in d.swaps" :key="sw.session.id" class="swap">
            <span v-for="w in sw.allowed ? sw.warnings : []" :key="w.code + w.message" class="warning"><PhWarning weight="fill" />{{ w.message }}</span>
            <div class="swap-line">
              <UiButton size="sm" :disabled="!sw.allowed || Boolean(busy)" :loading="busy === `${d.date}:${sw.session.id}`" @click="swapWith(d, sw)"><PhArrowsLeftRight />Swap with {{ sw.session.title }}</UiButton>
              <span v-if="!sw.allowed" class="muted xs">{{ blockedReason(sw) }}</span>
              <span v-else-if="!sw.warnings.length" class="state fit xs"><PhCheck weight="bold" />Fits</span>
            </div>
          </div>
        </div>
      </li>
    </ul>
  </div>
</template>

<style scoped>
.move { display: flex; flex-direction: column; gap: var(--sp-3); }
.move-bar { display: flex; align-items: center; justify-content: space-between; gap: var(--sp-3); flex-wrap: wrap; }
.back { display: inline-flex; align-items: center; gap: 4px; color: var(--brand); font-size: var(--fs-md); }
.back :deep(svg) { width: 13px; height: 13px; }
.wk { display: inline-flex; align-items: center; gap: 2px; }
.wk-label { font-size: var(--fs-md); font-weight: 600; min-width: 150px; text-align: center; }
.wk-label .muted { font-weight: 400; }
.icon-btn:disabled { opacity: 0.35; }
.intro { margin: 0; }
.days { display: flex; flex-direction: column; gap: 8px; transition: opacity var(--dur-hover) ease; }
.days.dim { opacity: 0.5; }
.day { border: 1px solid var(--line); border-radius: var(--r-md); background: var(--surface); overflow: hidden; }
.day.current { border-color: color-mix(in srgb, var(--brand) 40%, transparent); background: color-mix(in srgb, var(--brand) 4%, var(--surface)); }
.day.out { opacity: 0.55; }
.pick { display: flex; flex-direction: column; align-items: stretch; gap: 6px; width: 100%; padding: 10px 12px; border: 0; background: none; color: inherit; font: inherit; text-align: left; cursor: pointer; transition: background-color var(--dur-hover) ease; }
.pick:disabled { cursor: default; }
@media (hover: hover) and (pointer: fine) { .pick:not(:disabled):hover { background: var(--surface-2); } }
.pick:not(:disabled):active { background: var(--surface-3); }
.d-head { display: flex; align-items: center; gap: 8px; min-width: 0; }
.d-name { font-weight: 600; font-size: var(--fs-base); }
.past .d-name { color: var(--ink-3); }
.mark { display: inline-flex; align-items: center; gap: 3px; height: 20px; padding: 0 7px; border-radius: var(--r-pill); background: var(--surface-2); color: var(--ink-2); font-size: var(--fs-xs); font-weight: 600; }
.mark :deep(svg) { width: 12px; height: 12px; }
.state { display: inline-flex; align-items: center; gap: 4px; font-size: var(--fs-sm); font-weight: 600; white-space: nowrap; }
.state :deep(svg) { width: 13px; height: 13px; }
.state.here { color: var(--brand); }
.state.fit { color: var(--ok); }
.state.warn { color: var(--warn); }
.d-sessions { display: flex; flex-wrap: wrap; gap: 4px; }
.chip { display: inline-flex; align-items: center; gap: 4px; height: 22px; padding: 0 8px; border-radius: var(--r-pill); background: var(--surface-2); font-size: var(--fs-sm); font-weight: 500; color: var(--ink); }
.chip-state { color: var(--ink-3); font-weight: 400; }
.d-events { display: flex; flex-direction: column; gap: 1px; }
.ev { font-size: var(--fs-sm); color: var(--ink-3); }
.warning { display: flex; align-items: flex-start; gap: 6px; font-size: var(--fs-sm); line-height: 1.4; color: color-mix(in srgb, var(--warn) 82%, var(--ink)); }
.warning :deep(svg) { width: 13px; height: 13px; flex: none; margin-top: 2px; color: var(--warn); }
.swaps { display: flex; flex-direction: column; gap: 8px; padding: 8px 12px 10px; border-top: 1px dashed var(--line-2); background: color-mix(in srgb, var(--surface-2) 40%, var(--surface)); }
.swap { display: flex; flex-direction: column; gap: 6px; }
.swap-line { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; }
.spin { width: 14px; height: 14px; border: 2px solid var(--line-2); border-top-color: var(--brand); border-radius: 50%; animation: spin 0.8s linear infinite; }
@keyframes spin { to { transform: rotate(360deg); } }
@media (max-width: 1023px) {
  .day { border: 0; background: var(--surface-2); }
  .day.current { background: color-mix(in srgb, var(--brand) 10%, var(--surface)); }
  .pick { padding: 12px 14px; }
  .d-name { font-size: 1.0625rem; }
  .chip { background: var(--surface); }
  .swaps { background: transparent; border-top-color: var(--line); padding: 10px 14px 12px; }
  .wk-label { min-width: 0; }
}
</style>
