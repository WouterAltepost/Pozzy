<script setup>
// A row of numbered stops for a 0 to 10 or 1 to 10 score (effort, knee pain). A second click on
// the chosen stop clears it, so the score stays optional. `warnFrom` tints the high end.
import { computed } from 'vue'

const props = defineProps({
  modelValue: { type: Number, default: null },
  min: { type: Number, default: 0 },
  max: { type: Number, default: 10 },
  warnFrom: { type: Number, default: null },
  label: { type: String, required: true },
})
const emit = defineEmits(['update:modelValue'])
const stops = computed(() => Array.from({ length: props.max - props.min + 1 }, (_, i) => props.min + i))

function pick(n) {
  emit('update:modelValue', props.modelValue === n ? null : n)
}
</script>

<template>
  <div class="scale" role="radiogroup" :aria-label="label">
    <button
      v-for="n in stops"
      :key="n"
      type="button"
      role="radio"
      class="stop num"
      :class="{ on: modelValue === n, warn: warnFrom !== null && n >= warnFrom }"
      :aria-checked="modelValue === n"
      @click="pick(n)"
    >{{ n }}</button>
  </div>
</template>

<style scoped>
.scale { display: grid; grid-auto-flow: column; grid-auto-columns: minmax(0, 1fr); gap: 4px; width: 100%; }
.stop { height: 32px; min-width: 0; padding: 0; border: 1px solid var(--line-2); border-radius: var(--r-sm); background: var(--surface); color: var(--ink-2); font: inherit; font-size: var(--fs-sm); font-weight: 600; cursor: pointer; transition: background-color var(--dur-hover) ease, border-color var(--dur-hover) ease, color var(--dur-hover) ease, transform var(--dur-press) var(--ease-out); }
.stop:active { transform: scale(0.94); }
@media (hover: hover) and (pointer: fine) { .stop:hover:not(.on) { border-color: var(--ink-4); } }
.stop.on { background: var(--ink); border-color: var(--ink); color: var(--on-ink); }
.stop.warn.on { background: var(--warn); border-color: var(--warn); color: #fff; }
.stop.warn:not(.on) { color: var(--warn); }
@media (max-width: 1023px) {
  .scale { gap: 3px; }
  .stop { height: 36px; border: 0; background: var(--surface-2); font-size: 0.9375rem; }
}
</style>
