<script setup>
// One planned session in the week: its kind, title, detail and status, "moved from Wed" when it
// left its planned day, what was run, and a knee mark when a hint waits inside. Two shapes: a
// tile in a desktop day column, an inset grouped row on the phone. A click opens the detail.
import { computed } from 'vue'
import { PhCaretRight, PhWarning } from '@phosphor-icons/vue'
import KindIcon from './KindIcon.vue'
import UiBadge from '../ui/UiBadge.vue'
import { formatDay, mondayOf } from '../../lib/dates'
import { km, statusOf, weekdayOf } from '../../lib/training'

const props = defineProps({
  session: { type: Object, required: true },
  layout: { type: String, default: 'tile' }, // tile | row
})
const emit = defineEmits(['open'])

const s = computed(() => props.session)
const status = computed(() => statusOf(s.value.status))
const done = computed(() => s.value.status === 'done')
const moved = computed(() => {
  if (!s.value.moved) return ''
  const from = s.value.planned_date
  return `Moved from ${mondayOf(from) === mondayOf(s.value.date) ? weekdayOf(from) : formatDay(from)}`
})
const ran = computed(() => {
  const total = (s.value.runs || []).reduce((sum, r) => sum + r.distance_m, 0)
  return total ? `Ran ${km(total)} km` : ''
})
const sub = computed(() => [moved.value, ran.value].filter(Boolean).join(' · '))
const hinted = computed(() => (s.value.hints || []).length > 0)
const label = computed(() => `${s.value.title}, ${status.value.label.toLowerCase()}${moved.value ? ', ' + moved.value.toLowerCase() : ''}`)
</script>

<template>
  <button v-if="layout === 'tile'" type="button" class="s-tile" :class="[`st-${s.status}`]" :aria-label="label" @click="emit('open', s)">
    <span class="top">
      <KindIcon :kind="s.kind" :size="24" :done="done" />
      <span class="title">{{ s.title }}</span>
    </span>
    <span v-if="s.detail" class="detail">{{ s.detail }}</span>
    <span v-if="sub" class="sub">{{ sub }}</span>
    <span class="foot">
      <UiBadge :tone="status.tone">{{ status.label }}</UiBadge>
      <PhWarning v-if="hinted" class="hint-mark" weight="fill" aria-label="Knee hint" />
    </span>
  </button>

  <button v-else type="button" class="s-row pressable" :class="[`st-${s.status}`]" :aria-label="label" @click="emit('open', s)">
    <KindIcon :kind="s.kind" :size="32" :done="done" />
    <span class="text">
      <span class="title">{{ s.title }}</span>
      <span v-if="s.detail" class="detail">{{ s.detail }}</span>
      <span v-if="sub || hinted" class="sub"><PhWarning v-if="hinted" class="hint-mark" weight="fill" />{{ sub || 'Knee hint' }}</span>
    </span>
    <UiBadge :tone="status.tone" class="badge">{{ status.label }}</UiBadge>
    <PhCaretRight class="chev" weight="bold" aria-hidden="true" />
  </button>
</template>

<style scoped>
/* Tile: a small raised plate in a day column. */
.s-tile {
  display: flex;
  flex-direction: column;
  align-items: stretch;
  gap: 6px;
  width: 100%;
  padding: 10px;
  border: 1px solid var(--line);
  border-radius: var(--r-md);
  background: var(--surface);
  box-shadow: inset 0 1px 0 var(--edge), 0 1px 2px rgb(14 17 32 / 0.04);
  color: var(--ink);
  font: inherit;
  text-align: left;
  cursor: pointer;
  transition: border-color var(--dur-hover) ease, box-shadow var(--dur-hover) ease, transform var(--dur-press) var(--ease-out);
}
.s-tile:active { transform: scale(0.98); }
@media (hover: hover) and (pointer: fine) { .s-tile:hover { border-color: var(--line-2); box-shadow: inset 0 1px 0 var(--edge), var(--shadow-1); } }
.top { display: flex; align-items: center; gap: 8px; min-width: 0; }
.s-tile .title { font-size: var(--fs-md); font-weight: 600; line-height: 1.25; letter-spacing: -0.01em; min-width: 0; overflow-wrap: break-word; }
.s-tile .detail { font-size: var(--fs-sm); line-height: 1.4; color: var(--ink-3); display: -webkit-box; -webkit-line-clamp: 3; line-clamp: 3; -webkit-box-orient: vertical; overflow: hidden; }
.s-tile .sub { font-size: var(--fs-xs); font-weight: 500; color: var(--ink-2); }
.foot { display: flex; align-items: center; gap: 6px; margin-top: 2px; }
.hint-mark { width: 14px; height: 14px; color: var(--warn); flex: none; }
.st-done.s-tile { background: color-mix(in srgb, var(--ok) 5%, var(--surface)); }
.st-done .title { color: var(--ink-2); }
.st-missed.s-tile { border-color: color-mix(in srgb, var(--danger) 28%, transparent); }
.st-today.s-tile { border-color: color-mix(in srgb, var(--brand) 45%, transparent); box-shadow: inset 0 1px 0 var(--edge), 0 0 0 3px var(--brand-soft); }
.st-skipped.s-tile { background: repeating-linear-gradient(135deg, var(--surface) 0 6px, var(--surface-2) 6px 8px); }
.st-skipped .title { color: var(--ink-3); text-decoration: line-through; text-decoration-color: var(--ink-4); }

/* Narrow desktop (the sidebar plus seven columns under 1280px): the symbol sits above the title. */
@media (min-width: 1024px) and (max-width: 1279px) {
  .top { flex-direction: column; align-items: flex-start; gap: 6px; }
  .s-tile { padding: 8px; }
}

/* Row: an iOS cell, 16pt insets, chevron. */
.s-row { position: relative; display: flex; align-items: center; gap: 12px; width: 100%; min-height: 60px; padding: 10px 12px 10px 16px; border: 0; background: transparent; color: var(--ink); font: inherit; text-align: left; }
.s-row .text { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
.s-row .title { font-size: 1.0625rem; font-weight: 600; line-height: 1.25; }
.s-row .detail { font-size: 0.9375rem; line-height: 1.35; color: var(--ink-3); display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
.s-row .sub { display: inline-flex; align-items: center; gap: 4px; font-size: 0.8125rem; color: var(--ink-2); }
.s-row .badge { flex: none; }
.chev { width: 13px; height: 13px; color: var(--ink-4); flex: none; }
</style>
