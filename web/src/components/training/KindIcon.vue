<script setup>
// A session's kind (run, gym, physio) on a small tinted tile, the same tile as HabitIcon.
// Filled in its colour once the session is done.
import { computed } from 'vue'
import { kindOf } from '../../lib/training'

const props = defineProps({ kind: { type: String, required: true }, size: { type: Number, default: 32 }, done: { type: Boolean, default: false } })
const k = computed(() => kindOf(props.kind))
</script>

<template>
  <span class="tile" :class="{ done }" :style="{ '--c': k.color, width: size + 'px', height: size + 'px' }" aria-hidden="true">
    <component :is="k.icon" :size="Math.round(size * 0.55)" weight="regular" />
  </span>
</template>

<style scoped>
.tile {
  flex: none;
  display: inline-grid;
  place-items: center;
  border-radius: 30%;
  color: var(--c);
  background: color-mix(in srgb, var(--c) 13%, var(--surface));
  box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--c) 16%, transparent);
  transition: background-color var(--dur-ui) ease, color var(--dur-ui) ease;
}
.tile.done { background: var(--c); color: #fff; box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25); }
</style>
