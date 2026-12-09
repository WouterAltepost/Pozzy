<script setup>
// Log a run against a session: date (the session's by default; another date moves the session
// there), distance in km, time as mm:ss or h:mm:ss, effort, knee pain and a note. Emits the
// API body with distance_m and duration_s; the API computes the pace it stores.
import { computed, reactive, watch } from 'vue'
import ScalePicker from './ScalePicker.vue'
import UiButton from '../ui/UiButton.vue'
import UiField from '../ui/UiField.vue'
import { km, pace, parseDuration, parseKm } from '../../lib/training'

const props = defineProps({
  session: { type: Object, required: true },
  busy: { type: Boolean, default: false },
  submitLabel: { type: String, default: 'Log run' },
})
const emit = defineEmits(['submit', 'cancel'])

const form = reactive({ date: '', distance: '', time: '', effort: null, knee: null, note: '' })
const touched = reactive({ distance: false, time: false })

watch(
  () => props.session?.id,
  () => {
    form.date = props.session.date
    form.distance = props.session.target_distance_m ? km(props.session.target_distance_m) : ''
    form.time = ''
    form.effort = null
    form.knee = null
    form.note = ''
    touched.distance = false
    touched.time = false
  },
  { immediate: true },
)

const metres = computed(() => parseKm(form.distance))
const seconds = computed(() => parseDuration(form.time))
const distanceError = computed(() => {
  if (!touched.distance) return ''
  if (metres.value === null) return 'Distance in km, like 5 or 4.2'
  if (metres.value < 100 || metres.value > 100000) return 'Between 0.1 and 100 km'
  return ''
})
const timeError = computed(() => {
  if (!touched.time) return ''
  if (seconds.value === null) return 'Time as mm:ss or h:mm:ss'
  if (seconds.value < 30 || seconds.value > 24 * 3600) return 'Between 0:30 and 24 hours'
  return ''
})
const livePace = computed(() => (metres.value && seconds.value ? pace(seconds.value / (metres.value / 1000)) : ''))
const moves = computed(() => form.date && form.date !== props.session.date)

function submit() {
  touched.distance = true
  touched.time = true
  if (distanceError.value || timeError.value) return
  const body = { session_id: props.session.id, date: form.date || props.session.date, distance_m: metres.value, duration_s: seconds.value }
  if (form.effort !== null) body.effort = form.effort
  if (form.knee !== null) body.knee_pain = form.knee
  if (form.note.trim()) body.note = form.note.trim()
  emit('submit', body)
}
</script>

<template>
  <form class="run-form" novalidate @submit.prevent="submit">
    <div class="grid">
      <UiField label="Distance" :error="distanceError">
        <span class="unit-wrap">
          <input v-model="form.distance" type="text" inputmode="decimal" autocomplete="off" placeholder="5" aria-label="Distance in km" @blur="touched.distance = true" />
          <span class="unit">km</span>
        </span>
      </UiField>
      <UiField label="Time" :error="timeError" :hint="livePace ? `${livePace} per km` : 'mm:ss or h:mm:ss'">
        <input v-model="form.time" type="text" inputmode="numeric" autocomplete="off" placeholder="30:00" aria-label="Time, mm:ss or h:mm:ss" @blur="touched.time = true" />
      </UiField>
      <UiField label="Date" class="date" :hint="moves ? 'The session moves to this day.' : ''">
        <input v-model="form.date" type="date" required />
      </UiField>
    </div>
    <div class="scale-field">
      <span class="field-label">Effort <span class="muted">1 to 10</span></span>
      <ScalePicker v-model="form.effort" :min="1" :max="10" label="Effort, 1 to 10" />
    </div>
    <div class="scale-field">
      <span class="field-label">Knee pain <span class="muted">0 to 10</span></span>
      <ScalePicker v-model="form.knee" :min="0" :max="10" :warn-from="4" label="Knee pain, 0 to 10" />
      <span class="muted small">Up to 3 is fine. From 4, Pozzy suggests holding the next long run.</span>
    </div>
    <UiField label="Note">
      <textarea v-model="form.note" rows="2" maxlength="2000" placeholder="How did it feel?"></textarea>
    </UiField>
    <div class="actions">
      <slot name="extra" />
      <span class="spacer"></span>
      <UiButton type="submit" variant="primary" :loading="busy">{{ submitLabel }}</UiButton>
    </div>
  </form>
</template>

<style scoped>
.run-form { display: flex; flex-direction: column; gap: var(--sp-4); }
.grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: var(--sp-3); }
.unit-wrap { position: relative; display: flex; width: 100%; }
.unit-wrap input { padding-right: 36px; }
.unit { position: absolute; right: 12px; top: 50%; transform: translateY(-50%); font-size: var(--fs-sm); color: var(--ink-3); pointer-events: none; }
.scale-field { display: flex; flex-direction: column; gap: 6px; }
.field-label { font-size: var(--fs-xs); font-weight: 600; letter-spacing: 0.08em; text-transform: uppercase; color: var(--ink-3); }
.field-label .muted { font-weight: 500; letter-spacing: 0.02em; text-transform: none; color: var(--ink-4); margin-left: 4px; }
.actions { display: flex; align-items: center; gap: var(--sp-2); flex-wrap: wrap; }
@media (max-width: 720px) {
  .grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .grid .date { grid-column: 1 / -1; }
  .actions { flex-direction: column-reverse; align-items: stretch; }
  .actions .spacer { display: none; }
}
</style>
