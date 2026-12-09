<script setup>
// The long run of every week across the block, drawn like the habit page's bars (RateBars): an
// inset track per week, the planned distance as a pale bar, what was run filled over it. The
// running week is lit; a click shows that week above.
import { computed } from 'vue'
import { formatDay } from '../../lib/dates'
import { km } from '../../lib/training'

const props = defineProps({
  weeks: { type: Array, default: () => [] },
  current: { type: Number, default: null },
  selected: { type: String, default: '' },
})
const emit = defineEmits(['select'])

const max = computed(() => Math.max(1, ...props.weeks.map((w) => Math.max(w.long?.planned_m || 0, w.long?.done_m || 0))))
const items = computed(() =>
  props.weeks.map((w) => {
    const l = w.long
    const planned = l?.planned_m || 0
    const done = l?.done_m || 0
    const what = l ? `${l.title}${l.date ? ', ' + formatDay(l.date) : ''}` : 'No long run'
    const ran = done ? `, ran ${km(done)} km` : l?.status === 'missed' ? ', missed' : ''
    return {
      key: w.week,
      weekStart: w.week_start,
      label: String(w.week),
      planned: (planned / max.value) * 100,
      done: (Math.min(done, max.value) / max.value) * 100,
      value: done ? km(done) : planned ? km(planned) : '',
      ran: Boolean(done),
      category: l?.category,
      title: `Week ${w.week}: ${what}, planned ${km(planned)} km${ran}`,
    }
  }),
)
</script>

<template>
  <div class="chart">
    <div class="bars" role="list">
      <button
        v-for="it in items"
        :key="it.key"
        type="button"
        role="listitem"
        class="b"
        :class="{ now: current === it.key, sel: selected === it.weekStart, race: it.category === 'race', test: it.category === 'test' }"
        :title="it.title"
        :aria-label="it.title"
        @click="emit('select', it.weekStart)"
      >
        <span class="val num" :class="{ ran: it.ran }">{{ it.value }}</span>
        <span class="track">
          <span class="plan" :style="{ height: it.planned + '%' }"></span>
          <span class="fill" :style="{ height: it.done + '%' }"></span>
        </span>
        <span class="lbl num">{{ it.label }}</span>
      </button>
    </div>
    <div class="legend muted xs">
      <span><i class="sw sw-plan"></i>Planned</span>
      <span><i class="sw sw-fill"></i>Run</span>
      <span>km, week 1 to {{ weeks.length }}</span>
    </div>
  </div>
</template>

<style scoped>
.bars { display: grid; grid-auto-flow: column; grid-auto-columns: minmax(0, 1fr); gap: 6px; align-items: end; }
.b { display: flex; flex-direction: column; align-items: center; gap: 4px; min-width: 0; padding: 4px 0; border: 0; border-radius: var(--r-sm); background: none; color: inherit; font: inherit; cursor: pointer; transition: background-color var(--dur-hover) ease; }
@media (hover: hover) and (pointer: fine) { .b:hover { background: var(--surface-2); } }
.val { font-size: 10px; color: var(--ink-4); height: 13px; white-space: nowrap; }
.val.ran { color: var(--ink-2); font-weight: 600; }
.track { position: relative; width: 100%; max-width: 28px; height: 120px; border-radius: 6px; background: var(--surface-2); box-shadow: var(--inset); overflow: hidden; outline: 1.5px solid transparent; outline-offset: 2px; }
.plan, .fill { position: absolute; left: 0; right: 0; bottom: 0; border-radius: 6px 6px 0 0; transition: height 600ms var(--ease-spring); }
.plan { background: color-mix(in srgb, var(--brand) 22%, var(--surface-2)); }
.fill { background: var(--brand); }
.race .plan { background: color-mix(in srgb, var(--ok) 30%, var(--surface-2)); }
.lbl { font-size: var(--fs-xs); color: var(--ink-3); white-space: nowrap; }
.now .lbl { color: var(--brand); font-weight: 700; }
.sel .track { outline: 1.5px solid var(--brand); outline-offset: 2px; }
.legend { display: flex; flex-wrap: wrap; align-items: center; gap: 6px 16px; margin-top: var(--sp-3); }
.legend span { display: inline-flex; align-items: center; gap: 6px; }
.legend span:last-child { margin-left: auto; }
.sw { display: inline-block; width: 11px; height: 11px; border-radius: 3px; }
.sw-plan { background: color-mix(in srgb, var(--brand) 22%, var(--surface-2)); }
.sw-fill { background: var(--brand); }
@media (prefers-reduced-motion: reduce) { .plan, .fill { transition: none; } }
@media (max-width: 1023px) {
  .bars { gap: 3px; }
  .track { height: 110px; border-radius: 5px; }
  .val { font-size: 9px; }
}
</style>
