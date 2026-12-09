// Project Locked In vocabulary for the web: how a session kind looks, how its status reads,
// and the formatting of distances, times and paces. Parsing the run form lives here too; the
// API recomputes everything it stores (pace, status, warnings).
import { PhBarbell, PhPersonSimpleRun, PhPersonSimpleTaiChi } from '@phosphor-icons/vue'

// Kind colours are data, like area colours: a tint on the symbol tile, never on chrome.
export const KINDS = {
  run: { label: 'Run', icon: PhPersonSimpleRun, color: '#30B0C7' },
  gym: { label: 'Gym', icon: PhBarbell, color: '#5856D6' },
  physio: { label: 'Physio', icon: PhPersonSimpleTaiChi, color: '#FF2D55' },
}

export function kindOf(kind) {
  return KINDS[kind] || KINDS.run
}

const STATUS = {
  done: { label: 'Done', tone: 'ok' },
  skipped: { label: 'Skipped', tone: 'neutral' },
  missed: { label: 'Missed', tone: 'danger' },
  today: { label: 'Today', tone: 'brand' },
  planned: { label: 'Planned', tone: 'neutral' },
}

export function statusOf(status) {
  return STATUS[status] || STATUS.planned
}

const WEEKDAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']

export function weekdayOf(day) {
  const [y, m, d] = day.split('-').map(Number)
  return WEEKDAYS[(new Date(y, m - 1, d).getDay() + 6) % 7]
}

// "4.1" for 4100 m, "21.1" for the half, "2.3" for the run to the gym.
export function km(m) {
  if (m === null || m === undefined) return ''
  return String(Math.round(m / 100) / 10)
}

// 1:52:31 from an hour up, else 26:05.
export function duration(s) {
  if (s === null || s === undefined) return ''
  const t = Math.round(s)
  const h = Math.floor(t / 3600)
  const m = Math.floor((t % 3600) / 60)
  const sec = String(t % 60).padStart(2, '0')
  return h ? `${h}:${String(m).padStart(2, '0')}:${sec}` : `${m}:${sec}`
}

// Seconds per km as 5:13.
export function pace(s) {
  if (!s) return ''
  const t = Math.round(s)
  return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}`
}

// Predicted against goal: "2:31 slower than the goal", "1:10 faster than the goal".
export function versusGoal(s) {
  if (s === null || s === undefined) return ''
  if (Math.abs(s) < 1) return 'Right on the goal'
  return `${duration(Math.abs(s))} ${s > 0 ? 'slower' : 'faster'} than the goal`
}

// "25:30", "1:05:12", or a bare number of minutes ("25"). Seconds, or null when it does not read.
export function parseDuration(text) {
  const raw = String(text || '').trim()
  if (!raw) return null
  if (/^\d+([.,]\d+)?$/.test(raw)) return Math.round(Number(raw.replace(',', '.')) * 60)
  const parts = raw.split(':')
  if (parts.length < 2 || parts.length > 3 || parts.some((p) => !/^\d+$/.test(p))) return null
  const nums = parts.map(Number)
  if (nums[nums.length - 1] >= 60) return null
  if (nums.length === 3 && nums[1] >= 60) return null
  return nums.length === 3 ? nums[0] * 3600 + nums[1] * 60 + nums[2] : nums[0] * 60 + nums[1]
}

// "4.2" or "4,2" km as metres, or null.
export function parseKm(text) {
  const raw = String(text ?? '').trim().replace(',', '.')
  if (!/^\d+(\.\d+)?$/.test(raw)) return null
  return Math.round(Number(raw) * 1000)
}

// The first sentence of a session's detail, for one line: "4 km easy. Walk breaks..." reads
// "4 km easy"; "5 km easy, then 4 x 20 s strides: quick and relaxed" stops at the colon.
export function shortDetail(detail) {
  if (!detail) return ''
  const first = detail.split(/\.\s/)[0].split(/[:;]\s/)[0]
  return first.replace(/\.$/, '').trim()
}

// The subtitle Today shows under a habit's name on a plan day: "Long run · 6 km easy".
export function sessionLine(sessions) {
  if (!sessions?.length) return ''
  if (sessions.length > 1) return sessions.map((s) => s.title).join(' + ')
  const s = sessions[0]
  const detail = shortDetail(s.detail)
  return detail ? `${s.title} · ${detail}` : s.title
}
