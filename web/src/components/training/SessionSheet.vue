<script setup>
// One session in detail: when and what, its status, knee hints, and what can be done with it.
// Gym and physio: Done, Skip (with an optional note), Undo. Runs: the Log run form first, then
// Done without a run, Skip, and the runs logged against it with delete. Move swaps the sheet's
// content for the move pane. Every write goes through the training store; API errors (409, 400)
// show the API's own message in the toast.
import { computed, ref, watch } from 'vue'
import { PhArrowCounterClockwise, PhArrowsLeftRight, PhCheck, PhSkipForward, PhTrash, PhWarning } from '@phosphor-icons/vue'
import KindIcon from './KindIcon.vue'
import MovePane from './MovePane.vue'
import RunForm from './RunForm.vue'
import UiBadge from '../ui/UiBadge.vue'
import UiButton from '../ui/UiButton.vue'
import UiConfirm from '../ui/UiConfirm.vue'
import UiField from '../ui/UiField.vue'
import UiModal from '../ui/UiModal.vue'
import { useToast } from '../../composables/useToast'
import { formatDay } from '../../lib/dates'
import { success, tick } from '../../lib/haptics'
import { duration, km, kindOf, pace, statusOf } from '../../lib/training'
import { useTrainingStore } from '../../stores/training'

const props = defineProps({
  open: { type: Boolean, default: false },
  session: { type: Object, default: null },
})
const emit = defineEmits(['close'])
const store = useTrainingStore()
const toast = useToast()

const mode = ref('detail') // detail | move
const skipping = ref(false)
const skipNote = ref('')
const busy = ref('')
const showForm = ref(true)
const deleting = ref(null)

const s = computed(() => props.session)
const isRun = computed(() => s.value?.kind === 'run')
const status = computed(() => statusOf(s.value?.status))
const runs = computed(() => s.value?.runs || [])
const actionable = computed(() => ['planned', 'today', 'missed'].includes(s.value?.status))
const done = computed(() => s.value?.status === 'done')
const skipped = computed(() => s.value?.status === 'skipped')

// A fresh session opens on its detail with the form ready when nothing is logged yet.
watch(
  [() => props.open, () => s.value?.id],
  () => {
    if (!props.open) return
    mode.value = 'detail'
    skipping.value = false
    skipNote.value = ''
    showForm.value = !runs.value.length && !done.value && !skipped.value
  },
  { immediate: true },
)

const title = computed(() => (mode.value === 'move' ? `Move ${s.value?.title || ''}` : s.value?.title || ''))
const sub = computed(() => {
  if (!s.value) return ''
  const parts = [kindOf(s.value.kind).label]
  if (s.value.target_distance_m) parts.push(`${km(s.value.target_distance_m)} km`)
  if (s.value.moved) parts.push(`moved from ${formatDay(s.value.planned_date)}`)
  return parts.join(' · ')
})

async function run(key, fn) {
  if (busy.value) return
  busy.value = key
  try {
    return await fn()
  } catch (err) {
    toast.error(err.message)
    return undefined
  } finally {
    busy.value = ''
  }
}

function undoToast(text, id) {
  toast.undo(text, async () => {
    try {
      await store.setStatus(id, 'open')
    } catch (err) {
      toast.error(err.message)
    }
  })
}

async function markDone() {
  const id = s.value.id
  const name = s.value.title
  const out = await run('done', () => store.setStatus(id, 'done'))
  if (!out) return
  success()
  emit('close')
  undoToast(`${name} done`, id)
}

async function confirmSkip() {
  const id = s.value.id
  const name = s.value.title
  const out = await run('skip', () => store.setStatus(id, 'skipped', skipNote.value.trim() || undefined))
  if (!out) return
  tick()
  emit('close')
  undoToast(`${name} skipped`, id)
}

async function reopen() {
  const out = await run('undo', () => store.setStatus(s.value.id, 'open'))
  if (!out) return
  tick()
  toast.success(`${out.title} reopened`)
  showForm.value = isRun.value && !out.runs.length
}

async function logRun(body) {
  const out = await run('log', () => store.logRun(body))
  if (!out) return
  success()
  emit('close')
  const logged = `Run logged: ${km(out.distance_m)} km in ${duration(out.duration_s)}, ${pace(out.pace_s_per_km)} /km`
  // A run on another day moves its session there; say so, with any rule it now breaks.
  const warnings = (out.warnings || []).map((w) => w.message)
  if (!out.moved_from) {
    toast.success(logged)
    return
  }
  const moved = `${out.session_title || 'The session'} moved from ${formatDay(out.moved_from)} to ${formatDay(out.date)}.`
  toast.show(`${logged}. ${moved}${warnings.length ? ' ' + warnings.join(' ') : ''}`, 'neutral', warnings.length ? 8000 : 5000)
}

async function hold(hint) {
  const out = await run('hold', () => store.hold(s.value.id))
  if (!out) return
  tick()
  toast.success(`${out.title} held at ${km(hint.distance_m)} km`)
}

async function removeRun() {
  const r = deleting.value
  const out = await run('delete', async () => {
    await store.deleteRun(r.id)
    return true
  })
  deleting.value = null
  if (out) toast.success(`Run of ${km(r.distance_m)} km deleted`)
}

function runLine(r) {
  const parts = [`${km(r.distance_m)} km`, duration(r.duration_s), `${pace(r.pace_s_per_km)} /km`]
  if (r.effort) parts.push(`effort ${r.effort}`)
  if (r.knee_pain !== null && r.knee_pain !== undefined) parts.push(`knee ${r.knee_pain}/10`)
  return parts.join(' · ')
}
</script>

<template>
  <UiModal :open="open && Boolean(s)" :title="title" size="md" @close="emit('close')">
    <MovePane v-if="s && mode === 'move'" :session="s" @back="mode = 'detail'" @done="emit('close')" />

    <div v-else-if="s" class="sheet">
      <div class="head">
        <KindIcon :kind="s.kind" :size="44" :done="done" />
        <div class="head-text">
          <span class="eyebrow">{{ formatDay(s.date) }} · Week {{ s.week }}</span>
          <span class="muted small">{{ sub }}</span>
        </div>
        <UiBadge :tone="status.tone">{{ status.label }}</UiBadge>
      </div>

      <p v-if="s.detail" class="detail">{{ s.detail }}</p>
      <p v-if="s.note" class="note muted small">{{ s.note }}</p>

      <div v-for="h in s.hints" :key="h.code" class="hint" role="note">
        <PhWarning weight="fill" class="hint-icon" />
        <span class="hint-text">{{ h.message }}</span>
        <UiButton v-if="h.code === 'knee_hold'" size="sm" :loading="busy === 'hold'" @click="hold(h)">Hold at {{ km(h.distance_m) }} km</UiButton>
      </div>

      <p v-if="s.entry_note" class="entry-note"><span class="eyebrow">{{ skipped ? 'Skipped' : 'Note' }}</span> {{ s.entry_note }}</p>

      <section v-if="runs.length" class="runs">
        <span class="eyebrow">Logged {{ runs.length === 1 ? 'run' : 'runs' }}</span>
        <ul>
          <li v-for="r in runs" :key="r.id" class="run">
            <span class="run-text">
              <span class="run-main num">{{ runLine(r) }}</span>
              <span class="muted small">{{ formatDay(r.date) }}<template v-if="r.note"> · {{ r.note }}</template></span>
            </span>
            <button type="button" class="icon-btn danger" :aria-label="`Delete the ${km(r.distance_m)} km run`" title="Delete run" @click="deleting = r"><PhTrash /></button>
          </li>
        </ul>
        <p v-if="done" class="muted small">Delete the run to reopen the session.</p>
      </section>

      <template v-if="isRun">
        <div v-if="showForm" class="form-wrap">
          <span class="eyebrow">Log run</span>
          <RunForm :session="s" :busy="busy === 'log'" @submit="logRun" />
        </div>
        <UiButton v-else-if="!skipped" variant="secondary" class="again" @click="showForm = true">{{ runs.length ? 'Log another run' : 'Log a run' }}</UiButton>
      </template>

      <div v-if="skipping" class="skip-box">
        <UiField label="Why skip? Optional">
          <textarea v-model="skipNote" rows="2" maxlength="2000" placeholder="Sick, travel, the knee"></textarea>
        </UiField>
        <div class="row-end">
          <UiButton variant="ghost" @click="skipping = false">Cancel</UiButton>
          <UiButton variant="primary" :loading="busy === 'skip'" @click="confirmSkip"><PhSkipForward />Skip session</UiButton>
        </div>
      </div>

      <div v-else-if="!(done && runs.length)" class="actions">
        <UiButton v-if="!done" variant="ghost" @click="mode = 'move'"><PhArrowsLeftRight />Move</UiButton>
        <span class="spacer"></span>
        <template v-if="actionable">
          <UiButton :variant="isRun ? 'ghost' : 'secondary'" @click="skipping = true"><PhSkipForward />Skip</UiButton>
          <UiButton :variant="isRun ? 'secondary' : 'primary'" :loading="busy === 'done'" @click="markDone"><PhCheck />{{ isRun ? 'Done without a run' : 'Done' }}</UiButton>
        </template>
        <template v-else-if="skipped">
          <UiButton variant="secondary" :loading="busy === 'undo'" @click="reopen"><PhArrowCounterClockwise />Undo skip</UiButton>
          <UiButton v-if="!isRun" variant="primary" :loading="busy === 'done'" @click="markDone"><PhCheck />Done</UiButton>
        </template>
        <UiButton v-else-if="done && !runs.length" variant="secondary" :loading="busy === 'undo'" @click="reopen"><PhArrowCounterClockwise />Undo</UiButton>
      </div>
    </div>

    <UiConfirm
      :open="Boolean(deleting)"
      title="Delete this run?"
      :message="deleting ? `${km(deleting.distance_m)} km on ${formatDay(deleting.date)}. The session opens again when no other run is left that day.` : ''"
      confirm-label="Delete"
      danger
      :busy="busy === 'delete'"
      @confirm="removeRun"
      @cancel="deleting = null"
    />
  </UiModal>
</template>

<style scoped>
.sheet { display: flex; flex-direction: column; gap: var(--sp-4); }
.head { display: flex; align-items: center; gap: var(--sp-3); }
.head-text { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
.detail { margin: 0; font-size: var(--fs-base); line-height: 1.55; color: var(--ink); }
.note { margin: 0; }
.hint { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; padding: 10px 12px; border-radius: var(--r-md); background: var(--warn-soft); color: color-mix(in srgb, var(--warn) 70%, var(--ink)); font-size: var(--fs-md); line-height: 1.45; }
.hint-icon { width: 16px; height: 16px; color: var(--warn); flex: none; }
.hint-text { flex: 1; min-width: 180px; }
.entry-note { display: flex; align-items: baseline; gap: 8px; margin: 0; padding: 8px 12px; border-radius: var(--r-md); background: var(--surface-2); font-size: var(--fs-md); color: var(--ink-2); }
.runs { display: flex; flex-direction: column; gap: 6px; }
.runs ul { display: flex; flex-direction: column; border: 1px solid var(--line); border-radius: var(--r-md); }
.run { display: flex; align-items: center; gap: 8px; padding: 8px 8px 8px 12px; }
.run + .run { border-top: 1px solid var(--line); }
.run-text { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 1px; }
.run-main { font-size: var(--fs-md); font-weight: 500; }
.icon-btn.danger { color: var(--ink-3); }
@media (hover: hover) and (pointer: fine) { .icon-btn.danger:hover { color: var(--danger); background: var(--danger-soft); } }
.form-wrap { display: flex; flex-direction: column; gap: var(--sp-3); padding-top: var(--sp-4); border-top: 1px solid var(--line); }
.again { align-self: flex-start; }
.skip-box { display: flex; flex-direction: column; gap: var(--sp-3); padding: var(--sp-3); border-radius: var(--r-md); background: var(--surface-2); }
.row-end { display: flex; justify-content: flex-end; gap: var(--sp-2); }
.actions { display: flex; align-items: center; gap: var(--sp-2); flex-wrap: wrap; padding-top: var(--sp-4); border-top: 1px solid var(--line); }
@media (max-width: 720px) {
  .runs ul { border: 0; background: var(--surface-2); }
  .run + .run { border-top-color: var(--line); }
  .icon-btn.danger { color: var(--danger); }
  .again { align-self: stretch; }
  .actions { flex-direction: column-reverse; align-items: stretch; }
  .actions .spacer { display: none; }
  .row-end { flex-direction: column-reverse; }
}
</style>
