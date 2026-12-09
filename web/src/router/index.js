import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '../stores/auth'

// Order and names from docs/ROUTES.md. Widgets and views link by route name.
export const NAV = [
  // Habit-first (2026-10-19): Home is today's habits; the old widget dashboard lives at /overview.
  { path: '/', name: 'home', label: 'Today', view: () => import('../views/TodayView.vue') },
  { path: '/trackers', name: 'trackers', label: 'Habits', view: () => import('../views/TrackersView.vue') },
  { path: '/trackers/:id', name: 'habit', label: 'Habit', view: () => import('../views/HabitView.vue'), hidden: true },
  // Project Locked In (plan 0d): the training block up to the half marathon.
  { path: '/locked-in', name: 'lockedin', label: 'Locked In', view: () => import('../views/LockedInView.vue') },
  { path: '/overview', name: 'overview', label: 'Overview', view: () => import('../views/HomeView.vue') },
  { path: '/agenda', name: 'agenda', label: 'Agenda', view: () => import('../views/AgendaView.vue') },
  { path: '/tasks', name: 'tasks', label: 'Tasks', view: () => import('../views/TasksView.vue') },
  { path: '/goals', name: 'goals', label: 'Goals', view: () => import('../views/GoalsView.vue') },
  { path: '/mail', name: 'mail', label: 'Mail', view: () => import('../views/MailView.vue') },
  { path: '/hours', name: 'hours', label: 'Hours', view: () => import('../views/HoursView.vue') },
  { path: '/capture', name: 'capture', label: 'Capture', view: () => import('../views/CaptureView.vue') },
  { path: '/study', name: 'study', label: 'Study', view: () => import('../views/StudyView.vue') },
  // Archived 2026-09-23: reachable at /notes for capture proposals and old links, hidden from the nav.
  { path: '/notes', name: 'notes', label: 'Notes', view: () => import('../views/NotesView.vue'), hidden: true },
  { path: '/review', name: 'review', label: 'Review', view: () => import('../views/WeeklyReviewView.vue') },
  // The More tab on the phone: every module that is not a tab, Settings, appearance, log out.
  { path: '/more', name: 'more', label: 'More', view: () => import('../views/MoreView.vue'), hidden: true },
  { path: '/settings', name: 'settings', label: 'Settings', view: () => import('../views/SettingsView.vue') },
]

// Navigation groups, shared by the desktop sidebar and the phone drawer.
export const NAV_GROUPS = [
  { label: 'Habits', names: ['home', 'trackers', 'lockedin'] },
  { label: 'Plan', names: ['overview', 'agenda', 'tasks', 'goals', 'review'] },
  { label: 'More', names: ['mail', 'hours', 'capture', 'study'] },
]

const routes = [
  {
    path: '/login',
    name: 'login',
    component: () => import('../views/LoginView.vue'),
    meta: { public: true },
  },
  ...NAV.map((r) => ({ path: r.path, name: r.name, component: r.view })),
  { path: '/:pathMatch(.*)*', redirect: { name: 'home' } },
]

const router = createRouter({
  history: createWebHistory(),
  routes,
  scrollBehavior: (to, from, saved) => saved || (to.name === from.name ? undefined : { top: 0 }),
})

router.beforeEach(async (to) => {
  const auth = useAuthStore()
  await auth.init()

  if (!to.meta.public && !auth.isAuthenticated) {
    return { name: 'login', query: to.fullPath !== '/' ? { redirect: to.fullPath } : {} }
  }
  if (to.name === 'login' && auth.isAuthenticated) {
    return { name: 'home' }
  }
  return true
})

export default router
