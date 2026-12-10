# Pozzy (Personal Operating System) — v1 Plan

Status: v1 built and deployed. Habit-first update 2026-10-19 (section 0). Native iOS app started 2026-12-01 (section 0b, build order in 9b). Weekly check-in and report scoped 2026-12-06 (section 0c, milestone R1 in 9b). Project Locked In scoped 2026-12-09 (section 0d, milestone L1 in 9b). Last updated 2026-12-09.

Owner: Wouter Altepost. Built with Claude Code. Deployed on Railway.

## 0. Habit-first (2026-10-19)

Wouter uses Pozzy almost only for habit tracking, so the app turned around that module. The other modules stay fully working and reachable from the menu; nothing was removed.

- Home (`/`, route `home`) is Today: the habits due today with a progress ring, a week strip to check in for earlier days, week targets, and the habits not due today (collapsed). The old widget dashboard moved to `/overview` (route `overview`).
- Navigation: the phone tab bar is gone; a menu button in the phone toolbar opens a drawer. Desktop keeps the sidebar, grouped Habits, Plan, More.
- Schedules (`trackers.schedule`): every day, set weekdays (`schedule_days` bitmask, Monday bit 0), or every N days (`schedule_n`, flexible: due again N days after it was last done). Week habits (weekly_count, or a target per week) are judged on the week total. Days a habit is not due never break its streak.
- Skips (`tracker_entries.status = skipped`): an excused day, value 0, no streak break, left out of completion. Every check-in can carry a note.
- Stats per habit (`/trackers/:id`, `GET /api/trackers/<id>/stats`): current and best streak, last 30 days and all time rate, a 53 week heatmap, completion per month and weekday, history chart, notes.
- Reminders: per habit `reminder_time`; job `habit_reminders` (every 5 min) sends a Web Push when the habit is due and still open, once per day. Devices subscribe in Settings (`push_subscriptions`). Needs `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`. On iPhone only from the installed home screen app.
- Migration `j1000000habits`.

## 0b. Native iOS app (2026-12-01)

Wouter has an Apple Developer account and wants Pozzy as a real iPhone app on TestFlight. Decision: a native SwiftUI app with every module native, no web views. The web app stays for the desktop; the PWA keeps working but is no longer the phone target.

- Location `ios/` in this monorepo: `Pozzy.xcodeproj` (folder-synchronised groups, so new Swift files need no project edit), sources in `ios/Pozzy/`, tests in `ios/PozzyTests/`, build settings in `ios/Config/*.xcconfig`.
- Stack: SwiftUI, iOS 26 minimum, Swift 6 language mode with main actor default isolation, Swift Charts, no third party packages.
- Same backend: the app only calls `/api/*` (Bearer JWT) and Supabase Auth (password grant and refresh over REST). Tokens live in the Keychain. No backend auth change; CORS does not apply to a native client.
- Business logic stays in Flask. Due days, streaks, completion, rollover, scheduling and classification come from the API; Swift only formats and lays out. Hard rules 1 to 8 apply to the app as they do to Vue.
- Config: `ios/Config/Secrets.xcconfig` (gitignored) holds `POZZY_API_BASE`, `POZZY_SUPABASE_URL`, `POZZY_SUPABASE_ANON_KEY`; `Secrets.example.xcconfig` is committed. Debug builds also read `POZZY_API_BASE` and `POZZY_DEV_TOKEN` from the launch environment so the Simulator can run against the local SQLite stack without touching production.
- Identity: bundle id `com.wouteraltepost.pozzy`, team `9752MHU3V4`, automatic signing.
- Distribution: TestFlight, internal testing only (no App Review). `ios/scripts/testflight.sh` archives with a fresh build number and uploads with an App Store Connect API key from the environment (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_PATH`). A TestFlight build expires after 90 days, so upload at least that often.
- Reminders move to APNs (milestone I3): the existing `habit_reminders` job also sends to registered iOS devices, so a habit ticked anywhere stops reminding. Web Push stays for the PWA.
- Two clients from now on: a change to an API shape or a screen lands in both, or `docs/PROGRESS.md` says which client lags.

## 0c. Weekly check-in and report (2026-12-06)

Wouter wants a habit-centred weekly reflection: a short check-in on Sunday evening that asks why each habit went the way it did, a proper written report by email on Monday morning, and a history he can read back to see why some periods were more consistent than others. It replaces the old weekly review (6.11): the goal-centred snapshot, the Claude reflection and the next week goal draft go; `weekly_reviews` stays as the one row per week. Build order: milestone R1 in 9b.

Flow
- Sunday 20:00 the check-in opens for the week that ends that day. Until I3 the iPhone shows it as a card at the top of Today; from I3 an APNs push opens it. It stays open until the report is sent.
- Check-in, iPhone first (web in R2), target under three minutes, saved as a draft on every change:
  1. The week: stars 1 to 5; energy, sleep, stress and mood 1 to 5.
  2. Context: tags (a default set plus every tag used before, custom allowed), one line on the week, one line on the weekend.
  3. Habits: one card per habit with `ask_in_review` on. The card shows Monday to Sunday (done, missed, skipped, not due; Sunday still open can be ticked right there) and the flags Python found. Two rows of reason buttons, "Got in the way" and "Helped", plus a note. Skip notes from the week are prefilled.
  4. Next week: was last week's intention kept (yes, partly, no), one thing for next week, anything else.
  Submit marks it done; answers stay editable until the report is sent.
- Monday 08:00 the report is generated, rendered as a PDF and emailed. Submitted later than that: it goes out right after Submit. Not submitted by Wednesday 20:00: it goes out without the check-in. One email per week.
- Next week's intention shows on Today during the week.

Flags (Python, `services/week_patterns.py`, deterministic and tested)
- Slipped: any missed due day, two or more misses in a row, weekend drop-off (weekday due days done, weekend due days missed), week target missed, completion 20 or more points under the 4 week average, streak ended.
- Went well: perfect week, 20 or more points over the 4 week average, best week in 8 weeks, streak record.
- Thresholds as built: weekend drop-off when no weekend due day was done, at least one was missed, and 60% or more of the counted weekdays were done; averages need 2 earlier weeks, "best in 8" needs 4; a streak ending counts from 5 days or 2 weeks, a new best streak from 7 days or 3 weeks. Days before a habit started never count. Sunday stays "open" until the day is over.
- One card per habit listing all its flags, never one question per flag. Every switched-on habit gets a card, a plain week too, since context is the point.
- Reason codes, fixed in code for v1. Got in the way: busy with study, busy with work, low energy, slept badly, sick or injured, travel, social plans, weather, forgot, no set time, chose to rest, other. Helped: fixed time slot, planned ahead, good energy, slept well, did it with someone, working towards something, routine now, quiet week, other. Default tags: exams, deadlines, busy at work, travel, holiday, sick, social week, family, going out, quiet week.

Report
- Python computes every number, grid and chart; Claude writes the text around them and never produces a number the tables show. Claude gets this week's stats and check-in plus the last 8 weeks of check-ins (stars, scores, tags, reasons, notes, completion), so it can name patterns across weeks and turn short answers into readable prose.
- One to two A4 pages: headline and summary; the week at a glance (overall completion against last week and the 4 week average, stars, energy, sleep, stress, mood, tags); habit by habit (Monday to Sunday grid, done of due, streak, 12 week sparkline, a paragraph tying the pattern to his reasons); what worked and what got in the way; patterns over recent weeks; tasks and goals, short (done, overdue, weekly goals hit); last week's intention and next week's, with one concrete suggestion.
- Prompt `docs/prompts/weekly_report.md` (replaces `weekly_review.md`), feature `weekly_report`, kill switch `ai_enabled.weekly_report`, one call a week on its own model setting `CLAUDE_MODEL_REPORT` (default `claude-opus-5-5`, effort high, server-side refusal fallback), because the text is the product here. AI off or the call fails: the same layout with the numbers and his answers word for word; the plain text adds nothing the page already shows.
- Layout as built: page 1 has the headline, tiles (completion with the 12 week line, stars and the four scores, tags), the summary, his own words and the habit grid; page 2 has a paragraph per habit with its flags and answers (habits without a paragraph get one line, only for flags the grid cannot show), what worked and what got in the way, patterns, body and mind, tasks and goals, and the Next week box. Two pages with nine habits and a full text; a long week can run to a third.
- PDF: a Jinja HTML template rendered by WeasyPrint in `services/report_pdf.py`, charts as inline SVG built in Python. WeasyPrint needs Pango in the Railway image (Railpack apt packages): spike this first; ReportLab is the fallback. The apps show the PDF itself (QuickLook on iOS, a new tab on the web) instead of a second layout.
- Email: Railway blocks outbound SMTP below the Pro plan, so the report goes through an HTTPS email API (Resend) from `integrations/email_send.py`: a short summary in the body, the PDF attached, to `REPORT_EMAIL_TO` (Wouter's personal Gmail, set in Railway only). Sender `Pozzy <onboarding@resend.dev>` until Wouter owns a domain; without one, Resend only delivers to the address the Resend account was made with, so that account uses the same Gmail. Subject, always the same fixed prefix so a Gmail filter can catch it: `Pozzy weekly report · Week 49 · 30 Nov to 6 Dec 2026` (ISO week number, Monday to Sunday), with ` (no check-in)` appended when it went out at the Wednesday cutoff. Attachment `Pozzy-weekly-report-2026-W49.pdf`. This is the only email Pozzy sends; the IMAP client stays read-only (hard rule 8). The mail sync skips classifying the report email.

History
- Weekly review becomes the archive: one row per week (stars, completion, tags, the week line); tapping a week opens its PDF.
- Habit page, "Why" section: counts of the "got in the way" and "helped" reasons for that habit (last 3 months and all time) and the notes per week.
- Habit page, week by week: a bar per week (completion) at the top of the Why section; tapping a week shows that week's tags, stars and reasons for this habit, so a dip explains itself. (Built as its own chart instead of on the history chart, which plots values for number habits.)
- Later if wanted: completion per tag across all weeks, search through answers.

Data (migration `k1000000checkin`)
- `trackers.ask_in_review` boolean, default false; a switch in the habit editor.
- `weekly_reviews` gains `rating`, `energy`, `sleep`, `stress`, `mood` (smallint 1 to 5), `tags` (JSON list), `week_note`, `weekend_note`, `intent_next`, `intent_kept` (yes, partly, no), `other_note`, `checkin_submitted_at`, `report_json`, `report_source` (claude, deterministic), `report_generated_at`, `report_sent_at`, `report_email_id` (Resend id). `stats_json` holds the snapshot the report used. `reflection`, `notes`, `next_week_focus` and `finalized` stay for earlier rows and are no longer written.
- New table `review_habit_answers`: `week_start`, `tracker_id`, `flags` (JSON, as shown when answered), `blockers` and `helpers` (JSON lists of reason codes), `note`, timestamps; unique (`week_start`, `tracker_id`); RLS on.

API (`reviews` blueprint)
- `GET /api/reviews` archive rows (one small row per week, no stats; `?limit=`, default 104). `GET /api/reviews/checkin`: `{checkin, intention}`, the check-in a Today card should show right now (this week from Sunday 20:00, else last week until its report is sent or the cutoff passes) and the one thing planned for the running week (last week's `intent_next`); either can be null. `GET /api/reviews/<week>/checkin`: habit cards with flags, prefilled notes, saved answers, last week's intention, reason codes, tag suggestions. `PUT /api/reviews/<week>/checkin` saves a draft (any subset of fields); `submit: true` submits; 409 `checkin_locked` once the report is sent. `GET /api/reviews/<week>/report.pdf`. `POST /api/reviews/<week>/report` regenerates, with `send` to email it; `send` with `rewrite: false` emails the stored report again without a Claude call.
- `GET /api/trackers/<id>/reasons` for the Why section and the tappable weeks in one call: reason counts (last 13 weeks and all time), every answered week newest first, and the last 12 weeks from the habit's start with completion (done of due), stars, tags, flags and the answer.
- Removed in R1 step 3: the `weekly_review_draft` job. Removed with the web minimum (2026-12-07): `POST /<week>/generate`, `/refresh-stats`, `/finalize`, `PATCH /<week>`, the `review_week` Claude call, its prompt and the `ai_enabled.weekly_review` switch. `GET /api/reviews/<week>` stays: the apps read old weeks' reflection and notes through it.

Jobs
- `weekly_checkin_open`, Sunday 20:00: creates the week row; from I3 sends the push. Idempotent.
- `weekly_report`, every 15 minutes, acts only between Monday 08:00 and Wednesday 20:00 on the week before: sends when submitted and not sent yet, and at the Wednesday cutoff sends without the check-in. `report_sent_at` keeps it to one email; it is also set when Settings `weekly_report_email` is off (the report is then kept, not mailed). A failed email is retried on the next run with the same text.
- Weekly jobs name the day (`0 20 * * sun`): APScheduler 3 reads day-of-week 0 as Monday.

Settings: kill switch `ai_enabled.weekly_report` and `weekly_report_email` (on by default). Env: `RESEND_API_KEY`, `REPORT_EMAIL_FROM`, `REPORT_EMAIL_TO`, optional `CLAUDE_MODEL_REPORT`.

## 0d. Project Locked In (2026-12-09)

Wouter's training block up to the half marathon on Sunday 14 March 2027: gym, running and knee physio on a fixed weekly plan he can see, follow and move around when something comes up. Its own page plus Today. Build order: milestone L1 in 9b, started on 2026-12-09 at his request while R1 waits for its first real cycle.

Goals
- Half marathon, Sun 14 Mar 2027. He starts from under 5 km comfortable; the physio cleared running with a gradual build up. Target under 1:50 (5:13 per km), a stretch from this base; finishing strong is the floor. A 5 km test in week 4 (Sun 10 Jan) and a 10 km test in week 8 (Sun 7 Feb) give a predicted time and training paces, and the goal is kept or adjusted then.
- Bodyweight 85 to 88 kg as a lean bulk. With 3+ years of lifting that is about 0.5 kg a month: about 86.5 kg by race day, 88 kg by the end of May. Not logged in L1.
- Stronger: three lifts a week. Lifts are a done/skip tick in L1; a gym module with sets and lift goals may come later.

Week (Monday to Sunday)
- Mon Push + Physio. Tue Pull. Wed run (quality), after work. Thu Full body. Fri rest. Sat Physio; from week 4 (Sat 9 Jan) he runs the 2.3 km to the gym, does physio there and jogs or walks back. Sun long run.
- His rules: never a run and a lift on one day; lifting only on non-work days (Wed and Fri are work days and the gym is packed after 17:00); Friday rest; Saturday light. Tue and Thu lifting times move with the uni timetable.
- Knee rule: pain at most 3/10 during a run and no worse the next morning, else walk and hold the distance the next week. Pozzy turns a logged knee pain of 4 or more into a hint on the next run that would go longer.

Running block, 13 weeks from Mon 14 Dec 2026 (W51) to race day (W10). Two runs a week for weeks 1 to 3, three from week 4. Peak about 32 km a week, long run peak 17 km three weeks out, then a two week taper.

| Wk | Week of | Wed, quality | Sat, to the gym | Sun, long | km |
|---|---|---|---|---|---|
| 1 | 14 Dec | 4 km easy, walk breaks fine | physio only | 5 km easy, walk breaks fine | 9 |
| 2 | 21 Dec | 5 km easy + 4 x 20 s strides | physio only | 6 km easy | 11 |
| 3 | 28 Dec | 5 km easy + 6 x 20 s strides | physio only | 7 km easy | 12 |
| 4 | 4 Jan | 4 km easy | 2.3 km, walk back | 5 km test (+ warm-up, cool-down) | 14 |
| 5 | 11 Jan | 6 km: 3 x 1 km tempo | 2.3 km, walk back | 8 km easy | 16 |
| 6 | 18 Jan | 7 km: 2 x 2 km tempo | 4.6 km there and back | 9 km easy | 21 |
| 7 | 25 Jan | 7 km: 5 x 800 m at 10 km effort | 4.6 km | 11 km easy | 23 |
| 8 | 1 Feb | 5 km easy + strides | 2.3 km, walk back | 10 km test (+ warm-up, cool-down) | 19 |
| 9 | 8 Feb | 8 km: 3 x 2 km at race pace | 6 km, longer way there | 13 km easy | 27 |
| 10 | 15 Feb | 9 km: 5 km at race pace | 6 km | 15 km easy | 30 |
| 11 | 22 Feb | 9 km: 6 km at race pace | 6 km | 17 km, last 2 at race pace | 32 |
| 12 | 1 Mar | 8 km: 4 x 1 km at race pace | 4.6 km | 12 km easy | 25 |
| 13 | 8 Mar | 5 km easy + 4 x 1 min race pace | 2.3 km easy, light physio | race, 21.1 km | 28 |

Race week: Thursday's Full body is light, no heavy legs. The plan ends on race day; the next block is a new plan.

How it fits Pozzy
- The plan is rows: one session per planned thing (run, gym, physio) on a date, generated in Python from the week and the table above. Moving a session changes its date; nothing is regenerated.
- Habits stay the scorecard. Each session links to a habit (Run, Gym, Physio). Between a plan's start and its race day a linked habit is due exactly on the days that hold one of its sessions; before and after, the habit's own schedule applies, so its history does not change. Streaks, completion, Today, reminders, the check-in flags and the report then follow the plan without their own code. Done and skipped live only in `tracker_entries`; a session reads its status from the habit's entry on its date.
- Moving: per session Pozzy lists the days of its week with what is already there, the calendar events that day (from the synced iCloud calendar) and warnings from his rules: a run and a lift on one day, runs on back to back days, a quality, test or long run the day after Full body, gym on a work day, the rest day. Warnings inform, they never block. Swap exchanges two sessions' days. No Claude involved.
- Runs: distance, time, pace (computed), effort 1 to 10, knee pain 0 to 10, a note. Logging a run from a session links them, moves the session to the run's date when it differs, and ticks the habit. Manual entry first; the iPhone imports runs from Apple Health in step 4 (Strava, and a watch later, write to Apple Health).
- Paces: from the latest test run, Riegel (exponent 1.06) predicts the half marathon and 10 km; race pace, tempo and an easy range follow from those. Before the first test the page says when the test is.
- Page "Locked In": countdown and week number, goal and predicted time, this week day by day with each session's detail and status (tap to log a run, tick, skip, move), weekly km planned and done, long run per week across the block, recent runs with knee pain. Today shows the session's detail under the habit's name.

Data (migration `l1000000lockedin`)
- `training_plans`: name, start_date, race_date, race_name, race_distance_m, goal_time_s, work_days and rest_days (weekday bitmasks, Monday bit 0; Wed and Fri, and Fri), habits (JSON: run, gym, physio tracker ids), notes.
- `training_sessions`: plan_id, tracker_id (set null on delete), date, planned_date (the template's date, so a moved session shows it), week (1 to 13), kind (run, gym, physio), category (easy, quality, long, test, race, gym_run for the Saturday run; push, pull, full; physio), title, detail, target_distance_m, position, note.
- `runs`: date, started_at, distance_m, duration_s, avg_hr, effort, knee_pain, note, source (manual, apple_health), external_id (unique), session_id (set null on delete).
- RLS on all three.

API (`training` blueprint)
- `GET /api/training`: the plan (or null), week number, countdown, goal, prediction and paces, per week long run and km planned and done, recent runs, knee pain per run.
- `GET /api/training/week?week_start=`: seven days with sessions, status, linked run, calendar events, work and rest day, hints; km planned and done.
- `PATCH /api/training/sessions/<id>` (date, title, detail, target_distance_m, note), `GET .../options` (the move sheet), `POST .../swap` (`other_id`), `PUT .../status` (done, skipped, open, with a note; writes the habit entry), `POST /api/training/sessions` and `DELETE` for an extra or dropped session.
- `GET`, `POST /api/training/runs`, `PATCH`, `DELETE /api/training/runs/<id>`. `POST /api/training/plans` creates a plan from the built-in template (used once from a script for this block).
- `GET /api/trackers/week` day cells of a linked habit carry `sessions` (id, kind, category, title, detail) for Today, and its row carries `training_plan` (name, race date). A run cannot be dated after today.
- Step 4: `POST /api/training/runs/import` (`runs`: external_id, started_at, distance_m, duration_s, avg_hr; at most 100) answers per item `created`, `merged`, `exists`, `duplicate`, `skipped` (future, too_short under 500 m) or `invalid`. `POST /api/training/sessions/<id>/attach` (`run_id`) counts an extra run for a session. `GET /api/training/runs?to_rate=1`: imported runs of the last 3 days without effort and knee pain. A logged or imported run's payload adds `moved_from` and the rule `warnings` when its session moved.

Step 4: Apple Health and the report (2026-12-09)
- The iPhone reads running workouts from Apple Health (read only; Strava writes there now, a watch later) and sends them to the import. When: the app coming to the front (at most once a minute), pull to refresh on Today and Locked In, and Import now in Settings. Switched on in Settings or from a card on Locked In; the first import looks back 14 days, after that an anchor brings only new workouts and is saved once the server took them, so a run deleted in Pozzy does not come back. No background delivery yet.
- Which session a run counts for, logged by hand or imported without one: that day's run session, else the run session missed earlier that same week (the latest), which moves to the run's day; else it is an extra run that still ticks Run. A run ahead of its session stays extra until he counts it for that session from the session sheet (attach), which moves the session to the run's day. Moves made this way return the rule warnings and the apps show them. A run before or after the block ticks the Run habit of the nearest plan.
- Duplicates: the same workout is ignored; a workout overlapping a run already there in time (two apps writing one run) is a duplicate; a manual run that day within 15% of the distance becomes the imported run and keeps its effort, knee pain and note.
- Health has no effort or knee pain, so an imported run shows a Rate your run card on Today for 3 days (effort, knee pain, note). Knee pain drives the knee hints.
- Report: a Locked In block in the weekly report for every week a plan touches, and the week before one starts: plan week, sessions done per kind, km run of planned, the long run, each run (day, session, km, pace, effort, knee), highest knee pain, moved and skipped sessions, the prediction against the goal and next week's plan. Python computes it; Claude gets the same numbers and writes a `training` paragraph (empty without a plan); without AI the block shows the numbers alone. The email body gets one training line.

## 1. What Pozzy is

A single private web app that holds everything Wouter needs to run his week: calendar, mail triage, tasks, daily and weekly goals, habit tracking, hours per life area, study deadlines, quick capture, and a weekly review. Claude is used where judgement is needed (email priority, scheduling suggestions, daily briefing, natural-language input, weekly reflection), not for plain CRUD.

Design principle for v1: every module must be usable with zero AI and zero integrations. AI and integrations enrich the data; they are never required to open a page. If Gmail is down, Tasks still work.

## 2. Decisions locked

| Topic | Decision |
|---|---|
| Backend | Flask (REST API) + APScheduler for background jobs, one Railway service |
| Frontend | Vue 3 + Vite + vite-plugin-pwa (PWA is a later config step, not a rewrite), one Railway service |
| Database | Supabase Postgres, accessed from Flask via SQLAlchemy (not via Supabase client) |
| Auth | Supabase Auth, single account, email + password. Vue gets a JWT, Flask validates it on every request |
| Calendar | iCloud via CalDAV, read + write, Apple app-specific password |
| Mail | 3 Gmail + 1 Google Workspace, read only, via IMAP with app passwords (see 4.2 for why not the Gmail API) |
| AI | Anthropic SDK. Haiku for high-volume classification, Sonnet for briefing, scheduling, weekly reflection, NL input |
| Task priority | Eisenhower matrix (urgent x important) + due date |
| Scheduling window | 08:00–18:00 Mon–Fri default, editable in Settings, minus calendar events |
| Three do's | Set evening before or morning; unfinished ones roll over automatically |
| Life areas | Study, Work (alpaca AI, UDefine, others), Personal (Trading, Investing, Learning), Health |
| Locale | Europe/Amsterdam, week starts Monday, UI in English |
| Mail sync | Backfill 7 days once, then poll every 15 min, classify new mail with Haiku |
| Build | Everything in one v1, in the milestone order in section 9 |
| Later | Mobile PWA polish, Telegram bot for input and notifications |

## 3. Architecture

```
Browser (Vue 3 SPA, PWA-ready)
   |  HTTPS, Bearer JWT (Supabase Auth)
   v
Flask API (Railway service "pozzy-api")
   |-- /api/* REST endpoints, one blueprint per module
   |-- APScheduler (in-process):
   |     calendar sync, mail sync + classify, three-do rollover,
   |     tracker week reset, daily briefing, weekly review draft
   |-- integrations/
   |     caldav_client.py   (iCloud)
   |     imap_client.py     (Gmail / Workspace)
   |     claude_client.py   (Anthropic SDK, prompt templates)
   v
Supabase Postgres (+ Supabase Auth)
```

Repo layout (monorepo):

```
pozzy/
  api/          Flask app, SQLAlchemy models, Alembic migrations, jobs, integrations
  web/          Vue 3 app
  docs/         this plan, ADRs, prompt templates
  CLAUDE.md     conventions for Claude Code sessions
```

Railway: two services from one repo using root directory settings. Env vars listed in section 10.

Why SQLAlchemy over the Supabase client from Vue: all logic (rollover, scheduling, classification) lives in one place, and the frontend never needs the service key. Supabase is used as managed Postgres + Auth, nothing more, so it can be swapped for Railway Postgres later if wanted.

## 4. Integrations

### 4.1 iCloud calendar (CalDAV)

Library: `caldav` (Python). Auth: Apple ID + app-specific password from appleid.apple.com. Discovery via `https://caldav.icloud.com` principal URL; the library resolves the calendar home. Store the chosen calendar URLs in Settings.

Sync job (every 10 min): fetch events in window [today − 7d, today + 30d], upsert into `calendar_events` keyed on the CalDAV UID. Delete rows whose UID no longer appears in the window. Keep `etag` to skip unchanged events.

Write: when a scheduling suggestion is accepted, create a VEVENT on the chosen calendar with the task title, store the UID on the task, and mark the task `scheduled`. Editing or deleting the event from Pozzy updates the VEVENT. Editing it from the iPhone is picked up by the next sync.

Known limits: iCloud CalDAV occasionally returns 5xx; the job must retry with backoff and never fail the whole sync on one calendar.

### 4.2 Mail (IMAP, not Gmail API)

Why IMAP: Google OAuth apps in "Testing" status issue refresh tokens that expire every 7 days, and `gmail.readonly` is a restricted scope that formally requires app verification for external production apps. For a one-person tool that is repeated re-authorisation or a verification process for nothing. IMAP with a per-account app password (requires 2-step verification on each Google account) gives read access with no OAuth at all, works the same for the Workspace account, and the read-only scope is enforced by simply never issuing write commands. If richer features (labels, threads, actions) are wanted in v2, the Gmail API can be added then.

Library: `imap-tools`. Per account: host `imap.gmail.com`, SSL, app password from env or encrypted Settings row.

Sync job (every 15 min): for each account, fetch messages with UID greater than the last seen UID (INBOX only for v1; All Mail is too noisy). Store headers, snippet (first ~2 KB of text body), and Gmail labels if exposed via `X-GM-LABELS`. Never download attachments.

Classification (Haiku, batched 10–20 emails per call): output JSON with `priority` (1 urgent, 2 important, 3 normal, 4 low/noise), `category` (client, school, finance, personal, newsletter, notification, other), `area` (one of the four life areas or null), `needs_reply` (bool), `one_line_summary`. Store on the email row. Manual overrides are stored in separate columns so re-classification never clobbers them.

Unified inbox view: all accounts merged, sorted by priority then date, filter by account, category, area, needs_reply. Marking as "handled" in Pozzy is local only (no IMAP flag changes in v1).

### 4.3 Claude

One `claude_client.py` with named prompt templates under `docs/prompts/`. Every call logs model, input tokens, output tokens and cost estimate to `ai_calls` so spending is visible on the homepage. Each feature has a kill switch in Settings.

| Feature | Model | Trigger | Rough cost |
|---|---|---|---|
| Email classify | Haiku | every 15 min, only new mail | cents per day |
| Daily briefing | Sonnet | 07:00 daily job | 1 call/day |
| Scheduling suggestion | Sonnet | on demand per task | 1 call/request |
| NL quick capture | Sonnet | on submit | 1 call/entry |
| Weekly reflection | Sonnet | Sunday 18:00 job | 1 call/week |

Scheduling note: the free-slot computation is deterministic Python (working window minus events minus already scheduled tasks, honouring estimated duration). Claude only picks among the candidate slots and explains why, so a bad model answer can never produce an impossible slot.

## 5. Data model (Postgres)

All tables have `id` (uuid), `created_at`, `updated_at`. Single user, so no `user_id` in v1, but Supabase Auth's user id is stored in Settings for future RLS.

**areas**: name, color, sort_order. Seeded with Study, Work, Personal, Health. Sub-tags (UDefine, Trading) live in a `tags` text[] on tasks/hours rather than a nested area table.

**tasks**: title, description, area_id, tags[], urgent (bool), important (bool), status (inbox, todo, scheduled, done, dropped), due_date, estimated_minutes, scheduled_start, scheduled_end, calendar_uid, completed_at, source (manual, capture, email, three_do), source_ref.

**daily_dos**: date, task_id (nullable, a do can be free text), title, done (bool), rolled_from_date (nullable), position 1–3+.

**weekly_goals**: week_start (Monday date), title, area_id, target_value (nullable), current_value, done, notes.

**trackers**: name, area_id, type (daily_bool, weekly_count, numeric, duration), target_value, target_period (day, week), unit, active, sort_order. Examples: creatine (daily_bool), vitamins (weekly_count, target 2–3), sauna (weekly_count, target 1), weight (numeric), sleep (numeric).

**tracker_entries**: tracker_id, date, value (numeric; 1/0 for bool), note.

**hours_logs**: date, area_id, tags[], minutes, note, task_id (nullable). Weekly view sums per area; a target per area (e.g. Work 16h) lives in Settings.

**calendar_accounts**: name, caldav_url, username, secret_ref, calendar_urls[], enabled.

**calendar_events**: account_id, uid, etag, title, start, end, all_day, location, description, calendar_url, last_synced_at.

**mail_accounts**: label, email, imap_host, secret_ref, last_uid, enabled, color.

**emails**: account_id, uid, message_id, thread_hint, from_name, from_email, to, subject, date, snippet, labels[], priority, category, area_id, needs_reply, summary, priority_override, category_override, handled (bool), handled_at.

**captures**: raw_text, status (new, processed, discarded), parsed_type (task, event, goal, note, tracker), parsed_json, result_ref, processed_at.

**notes**: title, body (markdown), area_id, tags[], pinned.

**courses**: name, code, period, ects, status. **deadlines**: course_id, title, due_at, type (assignment, exam, presentation), done, task_id (nullable, auto-created task). **applications**: company, role, status (found, applied, interview, offer, rejected), applied_at, next_step, next_step_date, notes, link.

**weekly_reviews**: week_start, stats_json (computed snapshot), reflection (Claude), notes (Wouter), next_week_focus, finalized.

**settings**: key/value (working window, timezone, hour targets per area, AI kill switches, briefing time).

**ai_calls**: feature, model, input_tokens, output_tokens, cost_estimate, ok, error, created_at.

## 6. Modules

### 6.1 Homepage
Today's date and three do's (tick inline). Today's calendar events. Top 5 emails by priority not yet handled. Tasks due today or overdue. Tracker quick-tick row (all daily_bool and weekly_count trackers). Hours this week vs targets per area. Weekly goals progress. Daily briefing text (Claude, generated 07:00, regenerate button). AI spend this month.

### 6.2 Agenda
Week view and day view of `calendar_events` plus scheduled tasks overlaid in a different colour. Create, edit, delete events (writes to iCloud). Sync-now button and last-synced timestamp. Multiple iCloud calendars selectable.

### 6.3 Mail
Unified inbox, sorted by priority. Filters: account, category, area, needs_reply, unhandled. Row shows account colour, from, subject, one-line summary, priority badge. Actions: mark handled, override priority/category, "create task from email" (pre-fills task with subject and link to the email). Opening a row shows the stored snippet and a "open in Gmail" link built from the message id. No sending.

### 6.4 Tasks
List and Eisenhower board (four quadrants, drag between them). Fields per section 5. Quick-add bar accepts plain text and, if it contains dates or areas in natural language, offers to parse it via Claude. "Suggest a slot" opens a panel: Pozzy computes free slots for the next 7 working days, Claude ranks the top 3 with a reason, accept writes the event to iCloud and sets status scheduled. Done tasks are logged to hours if `estimated_minutes` is set (optional prompt to confirm actual minutes).

### 6.5 Goals
Weekly goals for the current week with progress, plus the three do's for today and tomorrow. Setting tomorrow's do's in the evening is the intended flow. Rollover job at 00:05: any undone do from yesterday is copied to today with `rolled_from_date` set; a do rolled twice shows a warning badge. Optional "suggest three do's" (Claude picks from urgent/important tasks and deadlines).

### 6.6 Habits (was Tracking)
The main module since 2026-10-19 (section 0). Today screen at `/`, the week grid per area with reorder at `/trackers`, a stats page per habit at `/trackers/:id`. Check-in sheet for value, note and skip; schedules, skips, streaks over due days only, push reminders. Create, edit, archive, delete habits.

### 6.7 Hours
Log minutes per area/tag, optionally linked to a task. Week table with per-area totals against targets. Simple timer (start/stop) that creates a log on stop.

### 6.8 Capture (quick inbox)
One text box, always reachable from the top bar. Submit stores raw text immediately, then Claude proposes what it is (task, event, weekly goal, note, tracker entry) with parsed fields. Wouter confirms or edits before anything is created. Unprocessed captures listed on the Capture page. This is also the endpoint the Telegram bot will hit in v2.

### 6.9 Study
Courses with period and ECTS. Deadlines per course; creating a deadline auto-creates a linked task with `important = true` and `urgent` flipping on automatically 3 days before due. Internship application tracker as a kanban (found, applied, interview, offer, rejected) with next-step dates that surface on the homepage.

### 6.10 Notes
Markdown notes with area and tags, pinned notes on top. Deliberately minimal; not a second brain.

### 6.11 Weekly review
Replaced by the weekly check-in and report on 2026-12-06 (section 0c); the text below describes v1 until R1 ships.

Sunday 18:00 job computes the stats snapshot: goals hit/missed, three-do completion rate, tracker completion per tracker, hours per area vs target, tasks done, tasks rolled, emails handled. Claude writes a short reflection from the snapshot and drafts next week's goals from open tasks and deadlines. Wouter edits, adds his own notes, and finalises. Finalising creates next week's `weekly_goals`.

### 6.12 Settings
Working window, timezone, hour targets per area, calendar and mail accounts (add/remove, test connection), AI kill switches, briefing time, model selection.

## 7. Background jobs (APScheduler)

| Job | Schedule |
|---|---|
| calendar_sync | every 10 min |
| mail_sync_and_classify | every 15 min |
| three_do_rollover | daily 00:05 |
| deadline_urgency | daily 00:10 (flip urgent on tasks with due_date within 3 days) |
| daily_briefing | daily 07:00 |
| weekly_checkin_open | Sunday 20:00 (section 0c) |
| weekly_report | every 15 min, acts Monday 08:00 to Wednesday 20:00 (section 0c) |
| ai_cost_rollup | daily 23:55 |
| habit_reminders | every 5 min (Web Push for due, open habits at their reminder time) |

Jobs must be idempotent and must log to an `job_runs` table (name, started, finished, ok, message) shown in Settings so failures are visible.

## 8. API surface (summary)

REST, JSON, all under `/api`. One blueprint per module: `auth` (verify), `tasks`, `dos`, `goals`, `trackers`, `hours`, `calendar`, `mail`, `captures`, `notes`, `study`, `reviews`, `settings`, `ai`. Standard CRUD per resource plus action endpoints: `POST /tasks/{id}/suggest-slot`, `POST /tasks/{id}/schedule`, `POST /captures/{id}/process`, `POST /calendar/sync`, `POST /mail/sync`, `POST /ai/briefing`, `POST /reviews/{week}/report`.

## 9. Build order (single v1, but in this sequence so each step is testable)

1. Repo scaffold, Flask + SQLAlchemy + Alembic, Vue + router + auth guard, Supabase Auth wired end to end, deployed to Railway with a hello endpoint. Nothing else until this deploys.
2. Areas, Settings, Tasks (CRUD, Eisenhower board), Goals (weekly goals, three do's, rollover job).
3. Trackers, Hours, Notes, Study. Homepage v1 from local data.
4. Calendar: CalDAV read sync, Agenda views, then write.
5. Scheduling: free-slot engine, Claude ranking, accept → iCloud.
6. Mail: IMAP sync, Haiku classification, unified inbox, task-from-email.
7. Capture with Claude parsing. Daily briefing. AI cost tracking.
8. Weekly review job and page.
9. PWA manifest + service worker, mobile layout pass. Telegram bot (v2 start).

## 9b. iOS build order (2026-12-01, reordered 2026-12-02)

Each milestone ends with a TestFlight build Wouter uses on his phone. Finish and upload one before starting the next. On 2026-12-02 Wouter chose one big second build with every module reachable instead of one module group per build.

1. I1 Foundation and Today (done, TestFlight 2026-12-02): Xcode project, config, sign in, API client, Today, app icon, TestFlight script.
2. I2 Everything native: tab bar (Today, Habits, Overview, More); Habits complete (list, habit page with stats and Swift Charts, editor); a first native pass of every other module behind More (Agenda, Tasks, Goals, Weekly review, Mail, Hours, Capture, Study, Notes, Settings) and Overview: lists, details, create, edit, delete and the main actions. What a first pass leaves out is listed per module in `docs/PROGRESS.md`.
3. R1 Weekly check-in and report (added 2026-12-06, section 0c; ahead of I3 because Wouter wants it soon and nothing live depends on I3). In this order: spike WeasyPrint on Railway and a Resend test email; migration, flags and check-in API with tests; report (prompt, PDF, email) and both jobs; iPhone check-in, Today card, archive with the PDF, habit page Why section and tappable chart weeks, editor switch; web minimum (archive with the PDF replaces the old review page, editor switch). Deploy, TestFlight, then one real Sunday to Monday cycle before calling it done. The web lags on the check-in form, Why section and chart weeks until R2.
4. L1 Project Locked In (added 2026-12-09, section 0d). Started the same day at Wouter's request while R1 waits for its real cycle, so it runs alongside R1 instead of after it. In this order: API (migration, plan generator, habits follow the plan, sessions, moves, runs, paces, tests) and the plan created for the block; iPhone (Locked In page, session sheet with run log, move and swap, Today detail), TestFlight; web (the same page, Today detail); Apple Health import of runs on the iPhone and training lines in the weekly report. Done when he has trained a full week with it.
5. I3 Reminders and widget: APNs device registration (migration), `habit_reminders` sends to iOS, `weekly_checkin_open` sends the Sunday 20:00 push, home screen widget with check off through App Intents, shared Keychain through an App Group.
6. I4 Depth pass: the items each module's first pass left out, in the order Wouter picks.
7. R2 Web check-in: the check-in form, Why section and tappable chart weeks on the web, so the week can be done from the desktop. May ride along with I4.

## 10. Things Wouter must provide before building

Supabase project (URL, anon key, service key, Postgres connection string). Anthropic API key. Apple app-specific password and Apple ID email. App passwords for the three Gmail accounts and the Workspace account (each needs 2-step verification enabled). Railway project with two services. Decide the domain (e.g. pozzy.up.railway.app is fine for v1).

Env vars: `DATABASE_URL`, `SUPABASE_URL`, `SUPABASE_JWT_SECRET`, `ANTHROPIC_API_KEY`, `ICLOUD_USERNAME`, `ICLOUD_APP_PASSWORD`, `MAIL_ACCOUNTS_JSON` (or per-account vars), `SECRET_KEY`, `TZ=Europe/Amsterdam`. Habit reminders: `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` (generate with `api/scripts/vapid_keys.py`). Weekly report (R1): `RESEND_API_KEY`, `REPORT_EMAIL_FROM`, `REPORT_EMAIL_TO`.

## 11. Explicitly out of v1

Sending or replying to email (one exception since 2026-12-06: the weekly report PDF to Wouter's own address, section 0c). Gmail API and labels. Telegram bot (input and notifications). Shared use or multi-user. Trading 212 or finance widgets. Offline-first PWA sync. (Native iOS app: moved into scope on 2026-12-01, section 0b.) Recurring tasks (use trackers for recurring habits; recurring tasks are v2).

## 12. Open risks

CalDAV write reliability on iCloud is decent but not perfect; keep the task's `calendar_uid` so a failed write can be retried. IMAP app passwords stop working if 2-step verification is turned off. APScheduler in-process means a Railway redeploy restarts jobs; all jobs are idempotent so this is acceptable. Scope is large for a solo build; the build order exists so a half-finished v1 is still a working app.
