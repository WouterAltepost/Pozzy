<script setup>
// Weekly review (plan 0c): the archive, one row per week, newest first. A week with a report
// opens its PDF in a new tab; a week from the old review unfolds its reflection. The check-in
// form is on the iPhone until R2, so an open week only says so here.
import { computed, ref } from 'vue'
import { PhCaretDown, PhEnvelopeSimple, PhFilePdf } from '@phosphor-icons/vue'
import PageHeader from '../components/ui/PageHeader.vue'
import UiLoadGate from '../components/ui/UiLoadGate.vue'
import UiBadge from '../components/ui/UiBadge.vue'
import UiConfirm from '../components/ui/UiConfirm.vue'
import UiEmpty from '../components/ui/UiEmpty.vue'
import UiSkeleton from '../components/ui/UiSkeleton.vue'
import PullToRefresh from '../components/ios/PullToRefresh.vue'
import { useMediaQuery } from '../composables/useMediaQuery'
import { useReady } from '../composables/useReady'
import { useToast } from '../composables/useToast'
import { addDays } from '../lib/dates'
import { useReviewsStore } from '../stores/reviews'

const store = useReviewsStore()
const toast = useToast()
const phone = useMediaQuery('(max-width: 1023px)')
const ready = useReady(() => store.load())

const opening = ref('')
const expanded = ref('')
const resending = ref(null)
const sending = ref(false)

// The open check-in, when the Sunday job has not made its week's row yet.
const activeWithoutRow = computed(() => {
  const a = store.active
  return a && !store.rows.some((r) => r.week_start === a.week_start) ? a : null
})

const EDITABLE = ['upcoming', 'open', 'submitted']

function stars(n) {
  return n >= 1 && n <= 5 ? '★'.repeat(n) + '☆'.repeat(5 - n) : ''
}

function meta(row) {
  const parts = []
  if (row.rating) parts.push(stars(row.rating))
  if (row.completion != null) parts.push(`${Math.round(row.completion * 100)}% done`)
  if (row.tags?.length) parts.push(row.tags.join(', '))
  return parts.join(' · ')
}

// Where the week stands, when that is not "report sent".
function status(row) {
  switch (row.status) {
    case 'upcoming': return { text: 'Check-in opens Sunday 20:00', tone: 'neutral' }
    case 'open': return { text: 'Check-in open, fill it in on the iPhone', tone: 'brand' }
    case 'submitted': return row.has_report ? null : { text: 'Check-in done, report Monday 08:00', tone: 'ok' }
    case 'closed': return row.has_report || row.has_reflection ? null : { text: 'No check-in', tone: 'neutral' }
    default: return null
  }
}

function activeLine(a) {
  if (a.status === 'submitted') return `Week ${a.week_number} check-in done. The report arrives Monday at 08:00.`
  if (a.status === 'upcoming') return `The week ${a.week_number} check-in opens Sunday at 20:00.`
  return `The week ${a.week_number} check-in is open. Fill it in on the iPhone; the form comes to the web later.`
}

function kind(row) {
  if (row.has_report) return 'report'
  if (row.has_reflection) return 'legacy'
  return null
}

// "Pozzy-weekly-report-2026-W49.pdf", the attachment's name. The ISO year is the Thursday's.
function filename(row) {
  const year = addDays(row.week_start, 3).slice(0, 4)
  return `Pozzy-weekly-report-${year}-W${String(row.week_number).padStart(2, '0')}.pdf`
}

async function openReport(row) {
  if (opening.value) return
  // Open the tab inside the click, before any await, or the browser blocks it as a popup.
  const tab = window.open('', '_blank')
  if (tab) tab.document.title = 'Loading the report'
  opening.value = row.week_start
  try {
    const blob = await store.reportPdf(row.week_start)
    const url = URL.createObjectURL(blob)
    if (tab) {
      tab.location.href = url
    } else {
      // Blocked anyway: download it under the attachment's name.
      const a = document.createElement('a')
      a.href = url
      a.download = filename(row)
      a.click()
    }
    setTimeout(() => URL.revokeObjectURL(url), 60_000)
  } catch (err) {
    tab?.close()
    toast.error(err.message)
  } finally {
    opening.value = ''
  }
}

async function toggleLegacy(row) {
  if (expanded.value === row.week_start) {
    expanded.value = ''
    return
  }
  expanded.value = row.week_start
  try {
    await store.loadLegacy(row.week_start)
  } catch (err) {
    expanded.value = ''
    toast.error(err.message)
  }
}

function open(row) {
  if (row.has_report) openReport(row)
  else if (row.has_reflection) toggleLegacy(row)
}

function paragraphs(week) {
  return (store.legacy[week]?.reflection || '').split(/\n{2,}/).map((p) => p.trim()).filter(Boolean)
}

async function emailAgain() {
  const row = resending.value
  sending.value = true
  try {
    await store.emailAgain(row.week_start)
    toast.success(`Week ${row.week_number} report emailed again`)
  } catch (err) {
    toast.error(err.message)
  } finally {
    sending.value = false
    resending.value = null
  }
}
</script>

<template>
  <component :is="phone ? PullToRefresh : 'div'" :action="phone ? () => store.load() : undefined">
  <div class="review">
    <PageHeader title="Weekly review" />
    <p v-if="store.error" class="error">{{ store.error }}</p>
    <UiLoadGate :ready="ready" label="Loading weeks">

    <div v-if="activeWithoutRow" class="card notice">{{ activeLine(activeWithoutRow) }}</div>

    <section v-if="store.loaded && !store.rows.length" class="card">
      <UiEmpty title="No weeks yet" hint="The check-in opens Sunday at 20:00. The report arrives by email on Monday morning and lands here." />
    </section>

    <template v-else-if="store.rows.length">
      <ul class="card weeks">
        <li v-for="row in store.rows" :key="row.week_start" class="week" :class="{ open: expanded === row.week_start }">
          <div class="line">
            <component
              :is="kind(row) ? 'button' : 'div'"
              :type="kind(row) ? 'button' : undefined"
              class="main"
              :class="{ tappable: kind(row) }"
              :aria-expanded="kind(row) === 'legacy' ? expanded === row.week_start : undefined"
              @click="kind(row) && open(row)"
            >
              <span class="head">
                <span class="title">Week {{ row.week_number }}</span>
                <span class="range">{{ row.range_label }}</span>
              </span>
              <span v-if="meta(row)" class="meta num">{{ meta(row) }}</span>
              <span v-if="row.report_headline || row.week_note" class="headline">{{ row.report_headline || row.week_note }}</span>
              <span v-if="status(row)" class="chip"><UiBadge :tone="status(row).tone">{{ status(row).text }}</UiBadge></span>
              <span v-else-if="kind(row) === 'legacy'" class="old">Old review, reflection only</span>
            </component>
            <div class="side">
              <button v-if="row.has_report" type="button" class="icon-btn" :aria-label="`Email the week ${row.week_number} report again`" title="Email it again" @click="resending = row"><PhEnvelopeSimple /></button>
              <span v-if="opening === row.week_start" class="spinner" aria-label="Opening"></span>
              <button v-else-if="kind(row) === 'report'" type="button" class="icon-btn" :aria-label="`Open the week ${row.week_number} report`" title="Open the PDF" @click="openReport(row)"><PhFilePdf /></button>
              <PhCaretDown v-else-if="kind(row) === 'legacy'" class="caret" aria-hidden="true" />
            </div>
          </div>
          <div v-if="expanded === row.week_start" class="legacy">
            <UiSkeleton v-if="!store.legacy[row.week_start]" :lines="3" />
            <template v-else>
              <p v-for="(p, i) in paragraphs(row.week_start)" :key="i">{{ p }}</p>
              <p v-if="!paragraphs(row.week_start).length" class="muted">No reflection was written that week.</p>
              <template v-if="store.legacy[row.week_start].notes">
                <h3>Notes</h3>
                <p>{{ store.legacy[row.week_start].notes }}</p>
              </template>
            </template>
          </div>
        </li>
      </ul>
      <p class="muted small foot">The check-in opens Sunday at 20:00; the report is emailed Monday at 08:00. Open a week to read its report.</p>
    </template>

    </UiLoadGate>
    <UiConfirm
      :open="!!resending"
      :title="`Email the week ${resending?.week_number ?? ''} report again?`"
      message="The same report goes to the same address. No new text is written."
      confirm-label="Email again"
      :busy="sending"
      @confirm="emailAgain"
      @cancel="resending = null"
    />
  </div>
  </component>
</template>

<style scoped>
.review { max-width: 820px; }
.notice { color: var(--ink-2); font-size: var(--fs-md); }
.weeks { list-style: none; padding: 0; overflow: hidden; }
.week + .week { border-top: 1px solid var(--line); }
.line { display: flex; align-items: center; gap: var(--sp-3); padding-right: var(--sp-4); }
.main { flex: 1; min-width: 0; display: flex; flex-direction: column; align-items: flex-start; gap: 4px; padding: var(--sp-4) var(--sp-5); border: 0; background: none; color: inherit; font: inherit; text-align: left; }
.main.tappable { cursor: pointer; }
/* The whole row lights up, the buttons on the right included. */
.line { transition: background-color var(--dur-hover) ease; }
@media (hover: hover) and (pointer: fine) { .line:has(.main.tappable:hover) { background: var(--surface-2); } }
.line:has(.main.tappable:active) { background: var(--surface-3); }
.head { display: flex; align-items: baseline; gap: var(--sp-2); flex-wrap: wrap; }
.title { font-weight: 600; font-size: var(--fs-base); }
.range { color: var(--ink-3); font-size: var(--fs-md); }
.meta { color: var(--ink-3); font-size: var(--fs-md); }
.headline { color: var(--ink); font-size: var(--fs-md); line-height: 1.45; display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
.chip { margin-top: 2px; }
.old { color: var(--ink-3); font-size: var(--fs-sm); }
.side { flex: none; display: flex; align-items: center; gap: 4px; }
.caret { width: 16px; height: 16px; color: var(--ink-4); transition: transform var(--dur-ui) var(--ease-out); }
.week.open .caret { transform: rotate(180deg); }
.spinner { width: 18px; height: 18px; margin: 7px; border: 2px solid var(--line-2); border-top-color: var(--brand); border-radius: 50%; animation: spin 0.8s linear infinite; }
@keyframes spin { to { transform: rotate(360deg); } }
@media (prefers-reduced-motion: reduce) { .spinner { animation-duration: 2s; } .caret { transition: none; } }
.legacy { padding: 0 var(--sp-5) var(--sp-5); max-width: 68ch; }
.legacy p { line-height: 1.6; margin-bottom: var(--sp-3); }
.legacy p:last-child { margin-bottom: 0; }
.legacy h3 { font-size: var(--fs-xs); letter-spacing: 0.02em; color: var(--ink-3); font-weight: 500; margin: var(--sp-4) 0 var(--sp-1); }
.foot { margin: calc(var(--sp-5) * -1 + var(--sp-2)) var(--sp-2) 0; }
/* iOS: an inset grouped list, rows with hairlines that start at the text. */
@media (max-width: 1023px) {
  .weeks { padding: 0; }
  .week + .week { border-top: 0; position: relative; }
  .week + .week::before { content: ''; position: absolute; top: 0; left: 16px; right: 0; height: 0.5px; background: var(--line); }
  .main { padding: 11px 16px; }
  .line { padding-right: 8px; }
  .title { font-size: 1.0625rem; }
  .range, .meta, .headline { font-size: 0.9375rem; }
  .legacy { padding: 0 16px 16px; max-width: none; }
  .legacy p { font-size: 1.0625rem; line-height: 1.47; }
  .foot { margin: 6px 16px 0; font-size: var(--fs-sm); }
}
</style>
