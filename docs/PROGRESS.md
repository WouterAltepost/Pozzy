# Pozzy progress

## L1 step 4: Apple Health import and the report block, 2026-12-09 to 12-10 (deployed ab11abd; TestFlight build 202612101107)

Design in plan 0d "Step 4". The server decides everything about an imported run; the iPhone only reads Health and sends.
- API: `POST /api/training/runs/import` (created, merged, exists, duplicate, skipped, invalid per item), `POST /sessions/<id>/attach`, `GET /runs?to_rate=1`. A run without a session counts for that day's run session, else the run session missed earlier that week (it moves to the run's day); runs before or after the block tick Run. Logged and imported runs return `moved_from` and the rule warnings.
- Report: a Locked In block on page 2 (sessions, km, long run, knee max in red from 4, runs table, moved, skipped, missed, prediction or next test, next week), a preview block the week before a plan starts (so the week 50 report on Mon 14 Dec gets one), a `training` paragraph from Claude (prompt and AI_CONTRACTS updated), one line in the email. Checked as a rendered PDF.
- iPhone (agent, checked by the lead: diff, HealthKit code, own unit test and UI test runs, screenshots): HealthKit read only (entitlement, usage strings), anchored query for running workouts from all sources, anchor saved after the server took the batch; import on foreground (once a minute), pull to refresh on Today and Locked In, Settings Apple Health section with Import now, a connect card on Locked In; toasts for imports, attach and manual logs with the move and warnings (closes the open issue); Rate your runs card on Today with a rate sheet; Count for this session on the session sheet for extra runs; a heart on imported runs. 147 unit tests, `TrainingHealthUITests` (2) pass against the local stack with a fake Health source; zero compiler warnings.
- Web: logging a run that moves its session shows the move and warnings. `npm run build` clean.
- Tests: 295 API tests pass.

Deployed 2026-12-10: api and web at ab11abd, health ok, the new routes answer 401 without a token, `/locked-in` serves. Automatic signing added HealthKit to the App ID; build 202612101107 uploaded. A read of the week 50 preview on production was blocked by the permission check (tests cover it).

Not verified: real HealthKit data from Strava on a device (the Simulator cannot hold workouts; the real permission sheet and query were checked there). Web has no attach and no rate card yet.

Next (Wouter): install build 202612101107, connect Apple Health from the Locked In card, check the first Strava run comes in and rate it. The week 50 report on Mon 14 Dec should carry the Locked In preview. L1 is done after his first full week (14 to 20 Dec).

## L1 Project Locked In, steps 1 to 3, 2026-12-09 (migration applied, plan created, deployed b554193; TestFlight build 202612091940)

Wouter wants a locked-in weekly plan for gym, running and knee physio up to his half marathon on Sun 14 Mar 2027 (plan section 0d, milestone L1 in 9b). He chose to build now, alongside R1's wait for its first real cycle, instead of after it.

Decisions from the session: week Mon Push + Physio, Tue Pull, Wed run after work, Thu Full body, Fri rest, Sat Physio (from week 4 the run to the gym first), Sun long run; never a run and a lift on one day, no gym on work days (Wed, Fri). Starts from under 5 km; goal under 1:50 is a stretch, tests in week 4 and 8 decide. Bulk 85 to 88 kg is guidance only (about 0.5 kg a month, 88 by end of May), nothing logged. Only runs are logged in detail; gym and physio are ticks, a gym module maybe later. Runs come from Strava for now, through Apple Health in step 4. Old week habit Physio archived (5 entries kept); new day habits Run and Physio; all three habits get a check-in card.

- API: models `training_plans`, `training_sessions`, `runs` (migration `l1000000lockedin`, applied to Supabase with Wouter's go, RLS on, no anon/authenticated grants); `modules/training` (template, generator, week view, statuses from the habit's entries, move with warnings, swap, run logging that moves and ticks, Riegel paces and prediction, knee hints and hold); `trackers.is_due` asks `training/plan_days` first, so a linked habit is due on its plan days only between plan start and race day; day cells carry `sessions`, rows carry `training_plan`. Script `scripts/locked_in_setup.py` (list, create with dry run); `local_ios_stack.py` seeds a plan with `SEED_LOCKED_IN=1`.
- Production: plan created from Mon 14 Dec, goal 1:50, 101 sessions; Gym Workout (existing, daily before the plan), Run and Physio (new; own schedule Wed+Sun and Mon+Sat outside the plan, so this week already shows Run today and Sunday, Physio Saturday: a free week 0, skip if not wanted).
- Tests: 290 pass (14 new in `tests/a/test_training.py`). Migration up, down, up on SQLite and `flask db check` clean.

Steps 2 (iPhone) and 3 (web), built the same day by two agents against their own local stacks, checked by the lead (screenshots, diffs, own build and tests):
- iPhone `Features/Training`: Locked In in More (page with countdown, goal, prediction or next test, week by week with events, km and sessions, long run chart, recent runs), session sheet (Log run, Done, Skip with note, Undo, knee hint with Hold, runs with delete, Move with day options, warnings and Swap), shared run log sheet (date capped at today, decimal comma, read-back footer). Today shows the session under the habit's name; the check-in sheet offers Log run on a run day. 130 unit tests pass, zero compiler warnings; UI tests `TrainingFlowUITests` (two flows) and `AppSmokeUITests` pass on fresh `SEED_LOCKED_IN=1` seeds.
- Web: `/locked-in` (Habits group, phone More), `api/training.js`, `stores/training.js`, `lib/training.js`, `components/training/*`; Today's HabitRow shows the session line. `npm run build` clean; flows checked in headless Chrome at 1440 and 390, light and dark.
- API: `POST /api/training/runs` refuses a date after today (found by the web agent). 290 tests pass.

Deployed: the Railway trial had expired, so the first pushes did not deploy; Wouter took a plan the same day. b554193 is live on api and web: `/api/training` answers 401 without a token, health ok, scheduler running, `/locked-in` serves; the production plan reads through the live code (week 1 at 9 km, iCloud events per day). iPhone build 202612091940 uploaded to TestFlight (export succeeded, Apple processing).

Open: logging a run on another day moves its session without the move warnings (only PATCH and options give them). Not verified: real device, large Dynamic Type, the page before the block starts on the iPhone.

Next (Wouter): install build 202612091940 and use Locked In; week 1 starts Mon 14 Dec. Then step 4: Apple Health import of runs (Strava already writes to Apple Health) and training lines in the weekly report.

## Weekly check-in and report scoped, 2026-12-06 (nothing built)

Wouter wants a Sunday 20:00 check-in about his week and habits, a Claude-written report as a PDF by email on Monday 08:00, and a history to read back why some periods went better. Scoped in plan section 0c; milestone R1 sits ahead of I3 in 9b at his request (as soon as possible), R2 brings the check-in to the web. CLAUDE.md hard rule 8 now names the report as the one email Pozzy sends.

Decisions: replaces the old weekly review (goal drafting goes); reason buttons plus notes; every flag Python can find, on good weeks too; only habits switched on get a card; energy, sleep, stress and mood per week; Claude writes a 1 to 2 page report from Python's numbers; history is the archive of PDFs, a Why section per habit and tappable weeks on the habit chart. Email through Resend, because Railway blocks SMTP below the Pro plan.

Answered the same day: the report goes to his personal Gmail (address only in Railway env, not in the repo); subject format in plan 0c; I1 and I2 committed and pushed (deploys the mail top fix).

## R1 step 1: PDF and email spike, 2026-12-07 (deployed)

Wouter made the Resend account with the report Gmail and set the three variables in Railway and the root `.env` (the app reads the repo root `.env`; the "api/.env" in that file's header is stale).

- `integrations/email_send.py` (Resend over HTTPS, recipient fixed to `REPORT_EMAIL_TO`), `services/report_pdf.py` (WeasyPrint imported lazily, inline SVG sparklines), `modules/reviews/report.py` (subject, attachment name, sample), `templates/reports/sample.html` with Geist copied into the API, `api/railpack.json` (Pango, HarfBuzz subset, DejaVu), `scripts/report_email_smoke.py`. Locally `brew install pango` was needed.
- Verified: 244 pytest pass (8 new); the sample renders locally (checked as an image: Geist in every weight, SVG stars and sparklines, page footer); Railway built with the apt packages; `railway ssh` ran the script in the live container, rendered the same 26 KB PDF and Resend accepted the email. Delivery to the inbox is for Wouter to confirm.

Wouter confirmed: the test mail arrived and the PDF opens.

## R1 step 2: migration, week flags, check-in API, 2026-12-07 (migration applied, deployed)

- Migration `k1000000checkin` (applied to Supabase with Wouter's go; RLS on `review_habit_answers`, no anon/authenticated grants, all 9 habits start with the switch off): `trackers.ask_in_review`, the check-in and report columns on `weekly_reviews`, table `review_habit_answers`. Ran up, down, up on SQLite and `flask db check` saw no drift first.
- `services/week_patterns.py`: day states (done, missed, skipped, off, open, future, before_start), the week rate, a one-line summary ("Done Mon to Thu, missed Fri to Sun") and the flags with thresholds as written in plan 0c.
- `modules/reviews/checkin.py` and routes: `GET /api/reviews/checkin` (active check-in for the Today card), `GET` and `PUT /api/reviews/<week>/checkin` (drafts merge, submit, 409 once the report is sent), reason codes and tag suggestions. `ask_in_review` is settable on `/api/trackers`.
- Tests: 260 pass (16 new: 9 on the flags, Wouter's gym example first; 7 on the API).
- The old review endpoints (`generate`, `refresh-stats`, `finalize`) and the Sunday 18:00 job stay until the apps move to the new review (the iOS 1.1 and web review screens still call them).

Next: R1 step 3, the report: Claude prompt `weekly_report.md`, the real PDF template, `weekly_checkin_open` and `weekly_report` jobs, retire the old job. Then step 4, the iPhone screens.

## R1 step 3: the report, 2026-12-07 (deployed)

- Claude: `claude_client.write_weekly_report` on its own model setting `CLAUDE_MODEL_REPORT` (default `claude-opus-5-5`, effort high, server-side refusal fallback `fallbacks="default"`, 300 s timeout for that call only). `_call` gained optional `effort`, `fallbacks`, `timeout`; other features are unchanged. Opus 5.5 price row added. Prompt `app/prompts/weekly_report.md` (linked from `docs/prompts`). Kill switch `ai_enabled.weekly_report`, setting `weekly_report_email`.
- `modules/reviews/report.py`: `build_data` (every number, 12 week trends, 8 earlier check-ins for patterns, tasks and goals), `prompt_payload`, `fallback_text` (no AI: numbers plus his words, nothing the page already shows), `generate`, `render`, `deliver`, `run_due`. Template `templates/reports/weekly_report.html`: two pages with nine habits and a full text, checked as images.
- Jobs: `weekly_checkin_open` (Sunday 20:00), `weekly_report` (every 15 min). `weekly_review_draft` removed. Found while doing it: APScheduler 3 reads day-of-week 0 as Monday, so the old "Sunday 18:00" job ran on Mondays and drafted the week that had just started; the new job names the day and a test checks it fires on Sunday.
- Endpoints: `GET /api/reviews/<week>/report.pdf`, `POST /api/reviews/<week>/report` (`send` to email). Review rows carry `completion`, `has_report`, `report_headline` for the archive.
- Mail sync files Pozzy's own report email as a notification without a Claude call.
- Tests: 271 pass (12 new for the report; the old job's test removed).
- Verified live on Railway (`report_email_smoke.py --live --send`, nothing stored): week 49 from real data, written by `claude-opus-5-5` (no fallback needed) in about 55 s, 4471 tokens in, 5340 out, $0.12; PDF 39 KB; test email accepted by Resend. Numbers checked by hand: 29% overall (8 habits), 36% the week before, trend 44, 42, 36, 29, as the headline said. The scheduler shows `weekly_checkin_open` next on Sunday 13 Dec 20:00.
- First real report: week 49 has no check-in (the form comes in step 4), so the job sends it at the Wednesday 9 Dec 20:00 cutoff, marked "(no check-in)".

Next: R1 step 4, the iPhone: check-in screens, Today card, the switch in the habit editor, the archive with the PDF, the habit page Why section and tappable chart weeks. Then the web minimum (archive with the PDF replaces the old review page) and removing the old review endpoints.

## R1 step 4: the iPhone check-in, archive and Why section, 2026-12-07 (deployed; TestFlight 1.2 build 202612071239)

- API: `GET /api/reviews` is now the archive (one small row per week with week number, dates, status, stars, tags, completion, report headline; no stats). `GET /api/reviews/checkin` answers `{checkin, intention}`: the card plus the one thing planned for the running week; the card carries `started`. `GET /api/trackers/<id>/reasons` feeds the Why section and the week bars in one call (`modules/reviews/history.py`). `POST /api/reviews/<week>/report` takes `rewrite: false` with `send: true` to email the stored report again without a Claude call. The old iOS 1.1 keeps working (the list still has `id`, `week_start`, `finalized`).
- iPhone: Today shows a check-in card from Sunday 20:00 (Start, Continue, or Check-in done with Edit) and the week's one thing as a line in the day header (kept compact so four habits stay on screen under the card). The check-in is a sheet in steps: the week (stars, energy, sleep, stress, mood), context (tags, custom tags, two lines), one page per habit asked about (Monday to Sunday grid with today tickable on yes/no habits, the flags, the week's day notes, Got in the way and Helped buttons, a note), next week (last intention kept, next one, anything else). It saves a second after each change and on every step, close or swipe down; 409 turns it read-only. With no habits switched on the habit step offers Choose habits. Weekly review in More is the archive: a week with a report opens its PDF in QuickLook (swipe or hold to email it again), an open week opens the form, an old-style week shows its reflection. The habit editor has Ask in weekly check-in. The habit page has Week by week (a bar per week, tap to read that week's stars, tags, reasons, note and flags), Why (reason counts, last 3 months or all time) and In your words.
- `MailWrapLayout` moved to `Components/WrapLayout`. The old review screen and its tests are gone; the old `generate`, `refresh-stats` and `finalize` endpoints stay until the web minimum.
- Local stack (`local_ios_stack.py`) now seeds a reported week, last week's draft and this week's row, with Gym, Read 20 pages and Run asked about.

Next (Wouter): install 1.2 from TestFlight. Week 49 is still open until Wednesday 20:00: open the card on Today, pick your habits (all start switched off), fill it in and submit; the report then goes out within 15 minutes. Sunday 13 Dec 20:00 opens week 50, and Monday 14 Dec 08:00 brings the first full cycle, which R1 needs before it is done. Then the web minimum (archive with the PDF instead of the old review page, the editor switch) and removing the old review endpoints.
- Tests: 277 API tests pass (new: archive rows, reasons, intention, started, resend). iOS: zero warnings, 121 unit tests pass (review fixtures from the local stack). UI tests on a fresh seed of the base stack: smoke, Today, Habits and the four new review flows pass (check-in from the archive to Submit, the PDF in QuickLook, the Today card, Why section and editor switch); the other module flows need their own seeds, as in I2. Today's test had a hard-coded "Mon 30 Nov" and went stale with the calendar; it now steps a week back. Today and Habits tests scroll to rows the card pushes down; run them on separate seeds (both tick Meditate). Screens checked from the UI test screenshots; fixed from that: archive text tinted blue, the Add tag button, "so far" for a running week, the card and intention taking half of Today.

## R1 web minimum: the archive on the web, 2026-12-07 (deployed; TestFlight 1.2 build 202612071650 with the Settings fix)

- Web: Weekly review is now the archive, the same rows as the iPhone (week, dates, stars, completion, tags, the report headline or week line, a status chip). A week with a report opens its PDF in a new tab (fetched with the token through `apiBlob`; if the browser still blocks the tab, it downloads under the attachment's name). The envelope icon emails the stored report again after a confirm, no Claude call. Old-review weeks unfold their reflection and notes. An open week says to fill it in on the iPhone. The habit editor has Ask in weekly check-in.
- Settings: the `weekly_report` kill switch was missing from both Settings screens since step 3 (hard rule 6); it replaces the dead Weekly reflection switch on the web and the iPhone. The iPhone hides the retired `weekly_review` key that production's stored settings still hold. The iPhone part is in TestFlight build 202612071650.
- API: removed `POST /api/reviews/<week>/generate`, `/refresh-stats`, `/finalize`, `PATCH /api/reviews/<week>`, the `review_week` Claude call, its prompt and the `weekly_review` switch default. `GET /api/reviews/<week>` stays for old weeks. The review screen of the old iOS 1.1 stops working; 1.2 is the build to use.
- Local stack also seeds an old-review week three weeks back.
- Tests: 276 API tests pass (the three old review tests replaced by two: reading an old week, the removed endpoints answer 404 or 405). iOS: zero warnings, unit tests pass, all five review UI flows pass on a fresh seed (new: the old-review sheet). Web checked in headless Chrome against the local stack at desktop and phone widths, screenshots looked at: archive, old week unfolding, the PDF opening in a tab (two pages), email again (confirm, then the expected error toast, since Resend is blank locally), the editor switch saving.
- The web still lags on the check-in form, Why section, week bars, the Today card and the intention (R2). Not checked: the blob tab from the web app installed on the iPhone home screen; the native app replaces that.

Next: the real cycle, check-in Sunday 13 Dec 20:00 and report Monday 14 Dec 08:00. Then R1 is done and I3 is next.

## iOS I2: everything native, 2026-12-02 to 12-03 (on TestFlight as 1.1 build 202612031228; not committed)

Wouter chose one big second build (plan 9b): tab bar plus every module native. The lead built the shell, the shared layer and Habits; five agents built the other modules in private copies against their own local APIs (integrations blanked) and copied their folders back.

- Shell: `MainTabView` (Today, Habits, Overview, More), `MoreView` with `AppModule` (Agenda, Tasks, Goals, Weekly review, Mail, Hours, Capture, Study, Notes, Settings). Notes is hidden on the web since 2026-09-23 but kept here until Wouter says otherwise. Sign out moved to More. The lightning button on Today opens `CaptureComposerSheet`; a confirmed habit capture reloads Today and Habits.
- Shared: `APIDate` (every datetime shape the API sends), `API` is `@Observable` with `getOptional`/`sendOptional`/`Ignored` and a 90 s timeout for Claude calls, `StoreHost`, `AreasStore`, `LoadErrorView`, `SymbolTile`. Toast fix: a cancelled timer no longer clears the toast. Conventions in `ios/CONVENTIONS.md`.
- Habits: Habits tab (week grid with tappable days, consistency card with Swift Charts), habit page (tiles, heatmap, month and weekday bars, history, notes, archive, delete), editor sheet (create from Today and Habits), reorder.
- Modules by agents, each with decoding tests and a UI flow test: Agenda and Hours; Mail and Notes; Study and Weekly review; Tasks, Goals and Capture; Overview and Settings. Left out of the first pass, for I4: Agenda week grid and AI plan, task drag board, do reordering and task linking, Hours "Skip all", Notes tables and images, Settings mail tag editing and the habit reminders switch, opening a specific linked task (links open the module).
- Backend: `GET /api/mail/top` without `limit` returned 1 email instead of `mail_top_count` (the web widget too); fixed with a test. `tests/d/test_captures.py` hardcoded the summer offset and failed in winter; fixed. 236 pytest pass. Not deployed.
- Verified: merged build has zero warnings; 114 unit tests pass; `AppSmokeUITests` opens every tab and module without a crash (screenshots looked at); Today and Habits UI flows pass; each agent's module flow passed in its own run (they need their own seeds, kept in the session scratchpad only). Not verified: real iCloud and Gmail data in the app, Claude-backed actions with AI on, everything on a physical phone.

Next: Wouter installs 1.1 from TestFlight and uses it. Commit and push when he says so (the push deploys the mail top fix). Then I3 (APNs reminders and widget) or I4 (depth pass), his pick.

Open API oddities found by the agents (I4): undoing a task completion keeps its hours log; captures `processed_at` stays null after process; the rule parser leaves "15 min urgent" in titles; do suggestions repeat do's already on that day; `POST /api/study/applications` with status interview or offer leaves `applied_at` empty; `GET /api/mail/accounts` writes to the database; the web Log time sheet says empty means no hours but the API logs the estimate; habit ticks on Overview and Today only meet on reload.

## iOS I1: native app foundation and Today, 2026-12-01 (on TestFlight as build 202612022148 on 2026-12-02, not committed)

Wouter has an Apple Developer account: Pozzy becomes a native SwiftUI iPhone app, every module native, no web views (plan section 0b, iOS build order 9b). The web app stays for the desktop.

- `ios/`: Xcode project with folder-synchronised groups (new Swift files need no project edit), iOS 26, Swift 6 with main actor default isolation, no packages. Bundle id `com.wouteraltepost.pozzy`, team `9752MHU3V4`. Config from gitignored `ios/Config/Secrets.xcconfig` (made from `web/.env.local` plus the Railway api URL). Accent `#4F6BFF`.
- App icon: Icon Composer file `ios/Pozzy/AppIcon.icon` (iOS 26 Liquid Glass; the system derives dark, tinted and clear). The mark from `Branding/pozzy-new2.png` split by colour into three glass layers (white linework, gold diamond in its own front group, teal accents) on a navy automatic gradient. Checked on the Simulator home screen in light and dark.
- Core: Supabase password sign in and token refresh over REST, session in the Keychain; `API` client unwraps the envelope and retries once with a fresh token on a 401; `Day` type on Europe/Amsterdam with Monday weeks. Debug builds take `POZZY_API_BASE` and `POZZY_DEV_TOKEN` from the launch environment.
- Today (`Features/Habits`): ring, week strip with a ring per day and week arrows, due list, This week targets with progress bars, Not due as a disclosure row, one tap check (optimistic for yes/no habits), +1 for counts, Log for values; check-in sheet (done, not done, skip, value stepper, note, clear); swipe Done, Skip, Note; long press menu; Undo toast; pull to refresh; refresh on foreground and on a new day; haptics. Login screen; sign out in the account menu. No habit editor yet (I2).
- Tests: 15 Swift Testing unit tests (`ios/PozzyTests`: Day, envelope decoding, formatting, the Today split). UI test `ios/PozzyUITests` taps through check off, undo, check-in sheet, swipe skip, Not due and catching up on Monday against the local stack; it skips itself without the `TEST_RUNNER_` variables. All green in light and dark on the iPhone 17 Pro Simulator. Bugs found that way and fixed: a section header button that never fired (now a disclosure row), "Skipped" wrapping, the first letter of the eyebrow clipped on a day change, decimals printed with a dot while the keypad used a comma.
- Local stack: `api/scripts/local_ios_stack.py` seeds a SQLite file and prints a dev token signed with a local secret; it refuses any non-SQLite `DATABASE_URL`.
- TestFlight: `ios/scripts/testflight.sh` (DEPLOY.md section 4). Wouter signed in to Xcode, created the App Store Connect app and the internal group on 2026-12-02; Xcode registered `com.wouteraltepost.pozzy` and the App Store profile (valid to 2027-11). Build 202612022148 uploaded, internal testing only.

Next (Wouter): install build 202612022148 from TestFlight, sign in with the Pozzy account, use Today for a few days and note what feels off. After that, I2 (tab bar, Habits list, habit page with stats, editor).

Not verified: haptics, gestures and sign in against the real Supabase account (the Simulator ran on the dev token only).

## iOS layer for the iPhone app, 2026-10-20 (not committed)

Wouter: make the PWA look and feel like a native iOS app (no Apple Developer account, so no native build). Choices: iOS tab bar, San Francisco on the phone, every module. Applies only under 1024px; the desktop is unchanged (verified at 1440 on every route). Spec: docs/briefs/DESIGN.md "iOS layer".

- Tokens and base (`style.css`): San Francisco and Apple's text styles, systemGroupedBackground and flat inset grouped plates, true black dark mode, iOS system colours, 17px fields (no zoom), Reminders circles and `role="switch"` switches, launch screens for 11 iPhone sizes in light and dark (`public/splash`, links in `index.html`), theme colours.
- Shell: `components/ios/IosNavBar.vue` (large title that condenses into the bar, Back with the previous page's name, `#nav-trailing` for page buttons), `IosTabBar.vue` (Today, Habits, Overview, More), `views/MoreView.vue` (the other modules, Settings, dark mode, log out), `lib/nav.js` and `composables/usePageStack.js` (push and pop transitions, interactive swipe back from the left edge in the installed app using a static copy of the previous page). Menu drawer removed.
- Sheets (`UiModal` on the phone) are iOS sheets and push the page behind into the card stack (`lib/sheetStack.js`). `UiConfirm` is an iOS action sheet. New `IosContextMenu` plus `useContextMenu` (long press), `SwipeRow` (swipe actions), `PullToRefresh`. `lib/haptics.js` plays the iOS 18 switch haptic. Segmented control, buttons and toast restyled.
- Screens: Today and Habits (swipe Done, Skip, Note; long press menu; pull to refresh; + in the bar), habit page (Edit in the bar). Every other module had its own pass: Tasks (Reminders rows, swipe Done, Edit, Delete, filter menu), Agenda (Calendar day list, grouped event form), Mail (Mail cells, swipe Handled and Task, filters sheet), Goals, Review, Capture, Notes, Hours (stopwatch, swipe delete), Study (status filter instead of the kanban on the phone), Settings (iOS Settings layout, Save in the bar), Overview (summary plates), Login.
- Every `window.confirm` and `window.prompt` left is gone (Tasks, Study, Notes, Review now use `UiConfirm` or a small sheet on the desktop too).

Verified on the local SQLite stack with Playwright at 390 (light and dark) and 1440: every route, no console errors, no failed API calls, no horizontal overflow; push mid-transition, swipe back, swipe actions, context menu, card stack and action sheet captured. Not verifiable here: haptics and the feel of gestures on a real iPhone. One test run sent two rejected sign-in attempts with a fake address to Supabase Auth while checking the login error state.

Next: Wouter tries it on the iPhone (remove and re-add the home screen icon once so the new launch screens and theme colour are picked up), then commit and deploy.

## Habit-first update, 2026-10-19 (migration applied, code not deployed)

Wouter: habits are practically the only module he uses; make the app about them, keep the rest reachable through a menu. Plan section 0 records the new scope.

1. Backend. Migration `j1000000habits` (applied to Supabase on 2026-10-19 with Wouter's go-ahead; 8 trackers now `daily`, 95 entries `done`, RLS on the new table, no anon/authenticated grants): `trackers.schedule` / `schedule_days` / `schedule_n` / `icon` / `reminder_time` / `last_reminded_on`, `tracker_entries.status` (done, skipped), table `push_subscriptions`. Service: `is_due` (every day, weekday bitmask, flexible every N days), streaks walk forward over due days only (skips and off days pass, today never breaks), best streak, completion over elapsed due days (today counts once met, None when nothing was due), skips never add to week totals. New endpoints `GET /api/trackers/<id>/stats` (streaks, 30 day and all time rate, 53 week heatmap, months, weekdays, notes), `POST /api/trackers/reorder`, `PUT .../entries` takes `status` and clears a note on "". Series weeks carry `due_days` so the chart divides by due days. Briefing `trackers_open` and the review's slipped list follow schedules.
2. Navigation and Today. `/` is `TodayView` (ring, week strip to check in for past days, due list, This week targets, Not due collapsed, reloads when the PWA returns on a new day); the widget grid moved to `/overview`. Tab bar and More sheet removed; `NavDrawer` restored from git (spring drag) with groups from `NAV_GROUPS`, opened by a menu button in the phone toolbar; the desktop sidebar uses the same groups. Shared `components/habits/*`: `HabitRow`, `CheckInSheet` (done, not done, skip, value stepper, note), `HabitEditor` (icon, kind, schedule, goal, area, reminder), `WeekStrip`, `ProgressRing`, `HabitIcon`; `ui/UiConfirm`. Every `window.prompt` and `window.confirm` in the habit screens is gone.
3. Stats page `/trackers/:id` (`HabitView`): tiles, heatmap, per month and per weekday bars, history chart (running week left out), notes, check in today, edit, archive, delete.
4. Reminders. `integrations/webpush.py` (pywebpush, gone subscriptions deleted), `/api/push/config|subscriptions|test`, job `habit_reminders` every 5 min (due and open, once per day, dropped when over an hour late, off switch Settings `habit_reminders`). Web: `public/push-sw.js` loaded by the generated worker via `importScripts`, `lib/push.js`, Settings card "Habit reminders". VAPID pair generated into the local `.env`; `api/scripts/vapid_keys.py` makes a new one.
5. Docs: plan section 0 and 6.6, ROUTES, WIDGETS, JOBS, PRODUCT, CLAUDE.md.

Tests: 235 pass (new `tests/a/test_habits.py`, `tests/a/test_habit_reminders.py`). The two planner tests that failed since the DST change now build Amsterdam wall-clock times. Verified on the local SQLite stack with Playwright at 390 and 1440, light and dark: no console errors, no failed API calls, no horizontal overflow; a click-through ticked, undid, skipped with a note, logged a value, created a habit on set days and checked in on a past day, and the rows landed as expected. Not verified: a real push delivery (headless Chrome cannot subscribe).

Next (Wouter): add `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` (from `.env`) and `VAPID_SUBJECT=mailto:<your address>` to the Railway api service, commit and push, then on the iPhone open the installed app, Settings, Turn on for this device, Send a test. Give habits a reminder time and icon in their editor.

## Phone tab bar, 2026-09-23 (later)

Wouter: replace the hamburger drawer on the phone PWA with a bottom nav bar in the iOS 26 glass style (from `~/Desktop/inspo-nav-bar.png`), icons only, Home, Tasks, Tracking and More.
- `web/src/components/TabBar.vue`: floating glass pill above the home indicator, four icon slots, one tinted disc slides to the current one, More is lit on every route not on the bar, the bar hides while a text field has focus. Hidden from 1024px up (the sidebar carries navigation there).
- `web/src/components/MoreSheet.vue`: `UiSheet` with the remaining routes (Agenda, Goals, Mail, Hours, Capture, Study, Review), Settings, a Dark mode switch and Log out.
- `App.vue`: phone toolbar is now the mark plus the capture pill; `NavDrawer.vue` deleted. `style.css`: `--bar-h` and `--tab-h` set under 1024px (the toolbar had 0 height between 721 and 1023px before), page bottom padding clears the bar.
- Checked with Playwright at 390px (Vite only, fake session): light and dark, the disc on Home and Tracking, the More sheet. Not yet deployed.

## Premium pass, review round, 2026-09-23 (deployed)

Wouter: overall good; the big blue button is too much, bring the hamburger drawer back on the phone, and fix the mobile responsiveness issues.
- Primary button is a flat ink pill (no gradient, no glow). The accent stays on links, selection, checkboxes and progress.
- Phone navigation: `NavDrawer.vue` restored from the motion pass (spring in, drag to close) and restyled; `TabBar.vue` and `MoreSheet.vue` removed; the menu button is back in the phone toolbar.
- Responsive audit (`scratchpad/mobile_audit.py`, Playwright at 360, 390 and 430, every view plus every dialog): no page overflow at any width. Fixed: agenda status row wrapping its count (shorter count, "iCloud" hidden under 400px, arrows fixed width), phone tracker rows (name above seven 34px cells instead of 22px cells squeezing the name), task form grid two columns on the phone, event dialog showed its title twice (form head removed), and touch targets on coarse pointers (text links 36px, icon buttons 40px, checkboxes 22px). Remaining findings are 18px checkboxes and 20px text links measured on a fine pointer, which grow on a real touch device.

## Premium visual pass, 2026-09-23 evening (deployed)

Wouter rejected the HIG look on both desktop and phone and asked for "something new, modern, slick and premium", pointing at Erik Kennedy's 7 rules and the 58 rules article. Direction and tokens in docs/briefs/DESIGN.md section 0.
- `style.css`: one cool hue for every neutral, indigo accent for actions only, light from above (top edge highlight, hairlines, downward diffuse shadows, inset wells), doubled whitespace, eyebrow and figure utilities, Geist kept, Phosphor light weight app-wide.
- Shell: the desktop top bar is gone; one sidebar with the capture command, grouped navigation with eyebrows and the account row. Phone: material toolbar with capture, dark floating pill for navigation, More sheet with well-list tiles.
- Components: pill buttons (accent gradient primary, raised secondary), inset fields with eyebrow labels, accent-filled checkboxes, pill segmented control with raised thumb, double-bezel dialog and sheet, dark pill toast, eyebrow table heads, PageHeader `eyebrow` prop, Home eyebrow with week number and staggered widget rise.

Verification: Playwright, every view at 1440 and 390, light and dark (50 captures), zero console errors, zero failed API calls, no overflow. Reference captures in docs/design-screens/premium-*.png.

## Apple HIG visual pass, 2026-09-23 (deployed)

Wouter: "fully update the UI to make it feel and look like a legit Apple product" after the motion pass changed nothing visible. Read the Human Interface Guidelines (colour, typography, layout, materials, tab bars, toolbars, sidebars, lists, buttons, toggles, sheets, fields, icons, dark mode) and rewrote the design system on them; spec in docs/briefs/DESIGN.md section 0.
- `style.css`: San Francisco via the system stack, Apple's semantic label and fill colours, grouped backgrounds, one tint (system blue), system state colours, iOS text styles on the phone and the macOS scale on the desktop, 44px touch geometry, Reminders-style circular checkboxes, fill-style fields, gray bare buttons, capsule tags, section-header table heads, no glass on content cards (chrome only), no ambient layer.
- Shell (`App.vue`): macOS toolbar and sidebar source list with tinted symbols on the desktop; on the phone a floating tab bar (`components/TabBar.vue`: Home, Agenda, Tasks, Mail, More) and a More sheet (`components/MoreSheet.vue`) with the other routes, appearance and sign out. `NavDrawer.vue` removed.
- Components: UiButton (filled, gray, plain, tinted red, link), UiModal (solid surface, 28px sheet corners, 14px desktop dialog), UiSegmented (iOS track and thumb), UiBadge capsules, UiToast capsule on material, UiField footnote labels, PageHeader and the phone `.phead` titles as large titles, Home date line split on the phone. Manifest and theme colours updated; Geist preload dropped.

Verification: Playwright screenshots of every view at 1440 and 390, light and dark (54 captures), zero console errors, zero failed API calls, no horizontal overflow. Fixed from the review: segmented thumb selector, wrapping card heads and titles.

## Apple design pass: springs and gestures, 2026-09-23 (deployed)

Applied the apple-design skill (Designing Fluid Interfaces) to desktop and the phone PWA. The rule: anything a finger can hold runs on a spring that starts from the current value and velocity, so it can be grabbed and reversed mid-flight; feedback happens on the press; things leave the way they came.
- New `web/src/lib/spring.js` (damping ratio and response, retargetable, velocity handoff, `project` and `rubberband` helpers, honours reduced motion) and `composables/useDrag.js` (pointer capture, 8px axis lock, velocity history, stale velocity after a held finger is zero). `lib/haptics.js` for a later use.
- NavDrawer: springs in from the left, drag to close 1:1 with rubber-band past open, flick or projected rest closes at the finger's speed, scrim opacity is the drawer's progress. Native link drag disabled so a mouse drag works too.
- UiModal on the phone is a bottom sheet with a grabber: springs up, grabber and head drag 1:1, flick dismisses; desktop panel materialises in place with scale, same path out.
- AgendaMobile day swipe: the list tracks the finger, fades with distance, a flick throws it out and the next day arrives from the other side with the same velocity; a small drag springs home. A tap after a swipe no longer opens an event.
- UiSegmented: one thumb springs between segments.
- Calendar store: a dropped event lands at once (optimistic), server row replaces it. EventPopover scales from the corner facing its slot. Top bar hairline appears only once content scrolls under it. Theme toggle cross-fades colours. Tap feel: `touch-action: manipulation`, no tap highlight. Type tracking per size.
- Spec: docs/briefs/DESIGN.md Motion tokens and section 9.

Verification: Playwright on the local SQLite stack, 390 by 844 with touch and 1440 desktop. Drawer at -126px 90 ms after opening and at 0 after; tracks a held finger at -80; a 60px drag springs back; a flick closes. Sheet rises from the bottom (236px up at 80 ms), anchored to the bottom edge, tracks a held finger at +90, small pull returns, flick dismisses. Day list tracks at -70 and springs home; a flick moves one day and settles at 0. Segmented thumb sampled mid-travel. Top bar hairline transparent at top, visible after scroll. Desktop dialog sampled mid-materialise, no grabber. Zero console errors, zero failed API calls.

## Week-one feedback round, 2026-09-23

Seven points from a week of use, all in this pass:
- Minutes fields (task estimate, hours log) stepped 1, 6, 11, 16 because `min="1"` was the step base of a 5 minute step. Now `min="5" step="5"`.
- Loaders: the pressed control spins and the card shows a skeleton while Claude writes. Briefing Regenerate (skeleton over the text), Goals Suggest (skeleton list) and rollover link, Review Regenerate (skeleton over the reflection) and Refresh, Mail Reclassify, Mark handled and Create task (each its own spinner via a `pending` name), Capture Propose and Confirm per item (`busyId`), `ProposalEditor` and `TrackerForm` take a `busy` prop, Agenda accept buttons on the grid and the phone list disable and pulse while their item is placed (`deciding` prop), Accept all spins, phone Plan icon spins, Hours Add and Stop and log spin.
- Speed: the `api` service runs in Railway US East while the database is Supabase eu-west-1, so every query crosses the Atlantic and the home page's ten requests each pay it twice. Moving the service to an EU region is a Railway dashboard setting (Settings > Region), not code. In code: gunicorn `--threads 8` (was 4; ten widget requests plus a Claude call queued), tracker taps update the cell at once and the entry endpoints return the tracker's grid row (`week_row`) so nothing reloads the week, hours writes patch the list and refetch only the totals, the home tracker widget patches rows too.
- Trackers can be taken back and edited: `POST /api/trackers/<id>/untick` (bool toggles back, count and value subtract one step, the entry is removed at zero). Every tap shows a toast with Undo (`useToast().undo`, `UiToast` renders the button) that restores the previous value (`store.revert`); a long press or right-click on any cell or Today chip asks for the exact value, empty clears (`composables/useLongPress.js`); count and value cells show a small minus on hover on desktop. Same on the home "Trackers today" chips.
- Hours from the agenda: `GET /api/hours/suggestions` lists timed events of the last 7 days that have ended (not all-day, not Pozzy task blocks, 15 minutes to 12 hours) plus tasks completed without an estimate (complete_task already logs the ones with one), minus what is logged or dismissed. `POST /api/hours/suggestions/accept` creates the logs (idempotent per ref), `POST .../dismiss` remembers a skip. `hours_logs.source_ref` ("event:<uid>|<recurrence_id>" or "task:<id>") and table `hours_dismissals` (migration `h1000000hours`). Settings key `calendar_areas` (calendar url to area id) is edited under Settings > iCloud calendar, one area select per synced calendar, and prefills the area. UI: "From your agenda" card on the Hours page (per row editable minutes and area, Log and Skip, Log all and Skip all), a line on the home Hours widget with the pending count. Deterministic, no Claude. Test `api/tests/a/test_hours_suggestions.py`.
- Notes archived: hidden from the rail and the drawer (`hidden: true` in `router/index.js` NAV), the route and API stay so capture proposals of type note and old links still work.
- Supabase security advisor: RLS was off on all 22 public tables and `anon` and `authenticated` held full grants (PostgREST is not used, Vue only talks to Flask). Migration `i1000000rls` enables RLS on every public table, revokes all privileges from those roles and alters the default privileges so later tables get none. The API connects as the `postgres` owner role, which bypasses RLS. CLAUDE.md rule 11: new tables enable RLS in their migration.
- Also: the tracker series test and the calendar sync route test had hard-coded dates that drifted out of their windows; pinned.

Deployed: migrations applied to Supabase from the laptop (Alembic head `i1000000rls`, RLS on 23 of 23 tables, advisor clean), commit 91f712d pushed, Railway api and web deploys SUCCESS 2026-09-23 13:00 CEST, health db true.
Next: Railway region move for `api` (dashboard), then re-time the home page. Study and Notes stores still reload everything after a write (small lists, left as is).

## Planner: rules can now be applied, 2026-09-16 (deployed)

Wouter's test: with the rules saved, the planner still put a task at 09:00 before a 09:30 class on campus. Cause: Claude only received the candidate slots, never what sat around them, so a commute rule had nothing to bite on. Changes:
- Every option sent to Claude now carries `before` and `after`: the appointment ending before it and the one starting after it on that day, with title, location, time and the gap in minutes (`calendar_read.get_event_rows_between`, planner `_neighbours`). The prompt tells Claude to check those gaps against the standing rules and skip (option -1) when none fits.
- New Settings key `plan_buffer_minutes` ("Buffer around events (min)" in Tasks and planning): the deterministic engine pads every calendar event and scheduled task by that many minutes on both sides, for the week planner and for single-task slot suggestions. This is the hard guarantee; the free-text rules cover the rest.
- Tests in `api/tests/d/test_plan.py`: a 45 minute buffer keeps a slot out of 08:45 to 12:45 around a 09:30 class, and the payload shows the class as `after` with its location and gap.
- Second round: with the context present Claude still reasoned past the rules ("at 09:00 before your class at 09:30"). The standing rules now open every system prompt as hard constraints above the feature text, the planner payload repeats them as `rules`, and the model must write a `rule_check` line per item (gap against each rule) before choosing; only options that pass may be picked, otherwise -1. Third round: the model wrote the failed check but still returned option 0, so each pick now carries an explicit `place` boolean and `place: false` drops the item regardless of the index. Fourth round: the model's gap arithmetic was still wrong (19 minutes called "sufficient" against a 45 minute rule), so Claude now only states the minutes each rule requires per option (`checks`) and Python compares them with the real gaps, falls back to a passing option or drops the item. Fifth round (2026-09-17): an audit of the week-view plan still showed a task at 10:30 right after a workout and one wedged between two campus classes; the model had returned empty checks for those options and the three deterministic options were all next to appointments, so nothing compliant was left to fall back to. The rules now enter the slot search itself: a first call (`plan_constraints`) turns them into minutes per appointment, an earliest and latest hour and blocked days; Python pads the calendar with those numbers before computing free slots, so every option Claude ranks already complies. The `checks` mechanism is gone. Tests: buffers around a campus class and a workout, blocked day plus earliest hour.

## Rules for Pozzy, 2026-09-16 (deployed)

Settings keys `ai_rules` (list of sentences) and `ai_context` (text), edited in a new "Rules for Pozzy" card in Settings. `claude_client._call` appends both to every system prompt as "Standing rules from the user" and "About the user", so planning, the briefing and its reply, do suggestions, capture parsing, mail classification and the weekly review all see them; the block says the rules outrank the feature instructions and that an impossible item is left out with a reason. The planner accepts option -1 from Claude to skip an item the rules exclude (for example a slot before 09:00, or too close to a class given the commute). Deterministic fallbacks do not read free text; the working window start is the hard limit for planning. Contract in docs/AI_CONTRACTS.md, test in `api/tests/d/test_plan.py` (rules present in the briefing system prompt, planner skip).

## Phone PWA layout from the Claude Design handoff, 2026-09-16 (deployed)

Implemented `pozzy-mobile-app-design/project/Pozzy Mobile.dc.html` (with `Pozzy Phone.dc.html`, `ios-frame.jsx`, `support.js` and the design system tokens read in full). The design carried two shell variants; the drawer one (Turn 2, the design's default) is implemented. Everything under 700px:
- Shell: `components/NavDrawer.vue` (272px drawer, all twelve routes, theme, log out, email; pz-slide motion), top bar with menu at the left, a full-width capture pill and the theme toggle; safe-area padding for standalone iOS. `UiModal` is a centred popup at every width now (the design's editor is a popup on the phone); the nav sheet is gone.
- Home: design order, briefing third after Today, then the remaining widgets.
- Agenda: `components/agenda/AgendaMobile.vue` with the compact week grid (tap a day) and the day list (strip, now line, swipe to change day); planner suggestions as dashed blocks and rows with accept and deny; Plan and New event as icons in the status row.
- Tasks: groups as cards, hairline rows, due label at the right. Tracking: Today chips and This week rows with day cells, chart kept. Hours: By life area, Entries per day, Log time dialog.
- Desktop is unchanged (verified: rail visible, menu hidden, seven-column grid).
- Second pass for the seven routes the handoff skipped (Goals, Mail, Capture, Study, Notes, Review, Settings): same title, meta and single-action pattern, add forms in dialogs (Study, Notes), collapsible filters and a paged list on Mail (40 rows plus Show more, the page went from 18110px to 3079px tall), stacked stage lists for applications, compact week navs, two-up Settings fields and a shorter job runs table. All seven verified at 390px: no overflow, zero console errors, dialogs open.

Verification: Playwright at 390 by 844 with touch, light and dark. Home order matches the design, the drawer lists 12 routes plus theme and log out, capture and the task editor open as centred dialogs, week grid renders and a tap opens the day, a 200px swipe moves to the next day, an event row opens its dialog, tracker chips and rows render, no horizontal overflow on any screen, zero console errors, zero failed API calls. Screenshots: docs/design-screens/m-*.png. Design spec section "Mobile" in docs/briefs/DESIGN.md rewritten.

## New logo everywhere, 2026-09-16 (deployed)

Wouter delivered a new mark in Branding (pozzy-new.svg and pozzy-new2.png; navy, gold, teal and white on transparent; the old files are in Branding/Archive). Applied:
- `web/public/favicon.svg` is the new SVG verbatim: browser tab icon, top bar mark, loading figure and the login page (88px with a text "Pozzy" wordmark beneath, since the new mark has no wordmark).
- PWA icons `pwa-192`, `pwa-512`, `pwa-512-maskable` (mark at 56% for the safe zone) and `apple-touch-icon` rendered from the PNG on the bone field; `logo.png` is the mark alone at 512px.
- `mark-dark.svg`: the same SVG with navy swapped for #8AA6D9 so the mark keeps contrast on dark surfaces; the top bar, loading figure and login switch source with the theme.
- Brand tokens follow the mark's navy: `--brand` #082247 light, #8AA6D9 dark, with matching soft tints. Today marker, now line, timer lamp, focus ring and the capture bolt use it.
- Docs: DESIGN.md tokens and logo assets row, PRODUCT.md, the impeccable surface brief.

## Plan the week on the Agenda, 2026-09-16 (deployed)

- `POST /api/ai/plan {start, days}` (`modules/ai/planner.py`) proposes placements for open unscheduled tasks, prep blocks for upcoming study deadlines and work blocks for this week's unmet goals. Free slots come from the existing deterministic engine and the working window; items are placed greedily, at most three a day, never overlapping. With `ai_enabled.scheduling` on, Claude (`plan_week`, prompt in api/app/prompts) picks one of up to three offered options per item and phrases the reason; anything outside the options is dropped. Nothing is written by the planner.
- Agenda: a Plan button in the header. Suggestions appear as dashed ghost blocks in the grid with accept and deny buttons, and in a tray card above the grid with reasons, Accept all and Deny all. Accepting a task calls the existing schedule endpoint (creates the linked calendar event); accepting an event calls the existing create endpoint. Denying removes the ghost. Ids are stable per item so re-planning does not duplicate.
- Tests: `api/tests/d/test_plan.py` (working window, no overlap, nothing written with AI off, Claude picks only offered options). Contract in docs/AI_CONTRACTS.md.

## Account names on mail, steadier loader, galaxy blue mark, event drag on the agenda, 2026-09-15 (deployed)

- Mail: email cards, the detail dialog, the account filter, the top emails widget and Settings show the account name derived from the address (wout.altepost, altepostwout, wjaltepost, wout@alpacaai) with the MAIL_ACCOUNTS_JSON label (Mail 1, Personal, Important, Work) as a tag. Presentation only (`web/src/lib/mail.js`), so env syncs, which reset labels, cannot undo it.
- Loader: the hidden content is absolutely positioned while loading so the gate keeps one height and the figure no longer drifts down as widgets arrive; the mark spins instead of breathing.
- Brand colour: galaxy blue #2A4B7C (dark #7C9CD9). favicon.svg recoloured at source; logo.png, pwa-192, pwa-512, pwa-512-maskable and apple-touch-icon recoloured by mapping the red hue to the blue one with shading kept (scratch PIL script). Tokens `--brand` and `--brand-soft` in both schemes. Olive green would be a one-line token change plus the same recolour.
- Agenda: drag an event to move it (keeps its duration, across days, 15 minute steps) or drag its bottom edge to resize; ghost preview while dragging; release sends `PUT /api/calendar/events/<id>` with the new start and end and a toast confirms. Recurring occurrences stay read-only. No API change.

Verification: Playwright on the local stack. With the API throttled the figure's position was sampled six times over 1.5 seconds and did not move; the mark carries the spin animation. Mail rows show the derived names and tags. The event drag was tested with the PUT intercepted in the browser so nothing reached iCloud: moving a block 88px down produced a ghost two hours later and a request body with start and end shifted by two hours and the same duration; the resize grip produced a body with the original start and a later end. Zero console errors.

## Capture dialog, tasks list, dialogs everywhere, loading gate, live habits chart, 2026-09-15 (deployed)

Five notes from Wouter.

- Capture is a button in the top bar (and Cmd or Ctrl plus K) that opens a dialog with the whole flow: write, proposal, adjust, confirm. The Capture page keeps the inbox. `components/CaptureBar.vue` rewritten, uses `ProposalEditor` inside `UiModal`.
- Tasks is one list grouped by due date (Overdue, Today, Tomorrow, Next seven days, Later, No date, Done) with an All / Urgent / Important switch and urgent and important chips on each row. Board, quadrant drag and drop and the side panel are gone (docs/V2.md records how to get the board back). Editor in a dialog.
- New `UiModal` (centred dialog from 700px, sheet below) replaces the side panels on Tasks, Agenda, Mail and Study. Softer motion: dialogs settle on a spring curve, route changes fade and rise, new tokens `--dur-modal`, `--dur-route`, `--ease-spring`. Motion spec updated in docs/briefs/DESIGN.md.
- `UiLoadGate` plus `useReady` / `useLoadGateHost` / `useLoadTask` in `composables/useReady.js`: the homepage waits for all ten widgets and reveals them together behind a breathing mark; Agenda, Tasks, Goals, Mail, Tracking, Hours, Capture, Study, Notes, Review and Settings gate on their first loads. Skeletons on those pages are replaced. An 8 second guard opens the gate regardless.
- Tracking: `GET /api/trackers/series?weeks=N|all` returns every tracker's daily points and weekly rows (with `met_days` for daily habits) on one range. `TrackerSeriesChart.vue` sits at the top of the page: percent of target per week, one colour per habit, legend toggles persisted in localStorage, range 4w / 12w / 26w / All, hover tooltip with real values. It refetches whenever the week grid reloads (ticks, entries). Test in `api/tests/a/test_trackers.py` (215 green).

Verification: Playwright on the local stack against Supabase. Home shows the figure with content hidden, then reveals nine rendered widgets together (the tenth has nothing to show). Capture dialog opens from the button and from Cmd plus K, focuses the textarea, closes on Escape. Task, event and mail dialogs open; tasks group into sections. Live chart renders in both themes, a legend chip hides its series, the tooltip follows the pointer. Phone: capture opens as a sheet, no overflow. Zero console errors, zero failed API calls. Screenshots: docs/design-screens/home-loading-*, capture-dialog-*, capture-sheet-*, tasks-*, tasks-dialog-*, agenda-dialog-*, mail-dialog-*, trackers-desktop-*.

## Tracker charts, agenda drag-to-create, spend rounding, 2026-09-15 (deployed)

- Tracking: clicking a habit name opens its chart for the whole run. `GET /api/trackers/<id>/history?all=1` starts at the week of the tracker's creation or its earliest entry, whichever is older, and returns `weeks` alongside `points` and `weekly`. Value trackers plot daily values, bool and count trackers plot weekly totals against the weekly target (7 for daily habits). LineChart now sizes its viewBox to the container instead of stretching. Test in `api/tests/a/test_trackers.py`.
- Agenda: press and drag on empty grid selects a range in 15 minute steps and opens a quick popover (`components/agenda/EventPopover.vue`) beside the column with title, day, start, end, calendar and Create; "More options" opens the full side panel with the same values. A plain click gives a one hour slot from the nearest half hour as before. Touch keeps the tap-to-sheet flow. Existing events still open in the side panel. Store, API and the calendar write path are unchanged.
- AI spend: every amount shows two decimals.

Verification: Playwright against the local API and Supabase data. Drag from 18:00 to 19:30 on a free column produced a ghost "18:00 to 19:30" and a popover with those times; a click at 14:10 gave 14:00 to 15:00; the popover flips left on the last column, clamps inside the grid at the bottom, closes on Escape, and "More options" carries the title into the side panel. A tap at 390px opens the sheet, not the popover. Tracker chart row opens on the habit name in light and dark. Spend widget reads "$0.58 this month of $10.00, $0.06 today". No console errors, no failed API calls, backend 214 green. Screenshots: docs/design-screens/agenda-drag-popover-*, agenda-more-panel-*, agenda-popover-bottom-*, trackers-chart-*.

## Briefing replies, glass cards, widget links, 2026-09-15 (deployed)

Three notes from Wouter after the design pass.

- Briefing reply (functional). Migration `g1000000notes` adds `daily_briefings.notes_json` (applied to Supabase). `POST /api/ai/briefing/notes` stores a note; with AI on, `claude_client.reply_briefing` (prompt `briefing_reply`, switch `ai_enabled.briefing`, smart model) returns an acknowledgement, the rewritten briefing and proposed actions. `briefing.validate_actions` keeps only allowlisted types (`mark_email_handled`, `complete_task`, `drop_task`, `add_do`, `add_note`, `set_hour_target`) whose ids and area names come from the candidates it was given, at most six. Nothing is applied until `POST /api/ai/briefing/notes/<i>/apply` runs the ticked ones through the owning services; each action is idempotent and reports ok or an error. With AI off the note is kept, the deterministic text quotes it, and no actions are proposed. Notes are passed to every later regeneration of the same day. Contract in docs/AI_CONTRACTS.md, tests in `api/tests/e/test_briefing_notes.py` (214 green in total).
- BriefingWidget: reply column on the right from 900px, a Reply button and sheet below that. Thread bubbles, proposed changes as pre-ticked checkboxes with the model's reason, Apply, textarea with Cmd/Ctrl plus Enter.
- Glass cards: translucent surface with backdrop blur over a fixed ambient layer, inner top highlight, reduced-transparency fallback; sheets share the material. Decisions and tokens in docs/briefs/DESIGN.md.
- Widget click-through: every homepage widget card except the briefing links to its route; controls inside the card keep working without navigating. Composable `web/src/composables/useWidgetLink.js`.

Verified locally against Supabase with a real Claude call: note "The Railway deploy issues have been fixed. The Ace and Tate email is not my concern." produced a rewritten briefing without the deploy paragraph and four "mark handled" proposals (the Ace & Tate email and three Railway build failures), nothing applied. Widget clicks land on /tasks and /agenda at 1440 and 390; no overflow at 390, no console errors, no failed API calls. Screenshots: docs/design-screens/home-*.png and home-briefing-reply-*.png.

## Design pass, 2026-09-15 (deployed)

Presentation only: no API, store, router, logic or data changes. Spec in docs/briefs/DESIGN.md, product record in PRODUCT.md, direction contract in the impeccable surface brief for web/src/App.vue. Backend suite 209 green, `npm run build` green, `impeccable detect` reports only the deliberate Geist choice.

What changed:
- Tokens in `web/src/style.css` (colour light and dark, type scale, spacing, radii, shadows, motion, layers), Geist self-hosted from `web/public/fonts`, Phosphor icons (`@phosphor-icons/vue`, the one new dependency).
- Shared components under `web/src/components/ui/`: UiButton, UiField, UiCard, UiBadge, UiEmpty, UiSkeleton, UiSegmented, UiSheet (bottom sheet with drag to dismiss), UiToast plus `useToast`, PageHeader, and `useMediaQuery`. Every view uses them; the 47 hard-coded colours and the six competing toolbar and header patterns are gone.
- App shell: 56px top bar with the mark, the capture field and the user; a 232px rail from 1024px; a nav sheet below that. Editors (task, event, mail detail, application) are a sticky side panel on desktop and a sheet on the phone.
- All twelve views and the login screen rewritten onto the vocabulary; ten homepage widgets share one card frame with a title row and a compact empty state.
- Motion: press feedback, hover on fine pointers only, popover from the capture field, side panel slide, sheet on the drawer curve, drag lift on the Eisenhower board and application kanban, toast. All transform and opacity, all under 300ms except the sheet, reduced motion honoured everywhere.
- PWA: icons rendered from Group.png on the bone field, favicon from favicon-svg.svg, manifest and theme colours from the tokens.

Decisions taken at the (skipped) image gate, option 3:
- Both colour schemes, following the system by default, plus a sun or moon toggle in the top bar and nav sheet (added on request after the deploy; stored per device).
- Comfortable density, closer to compact than the inspo.
- Plain CSS tokens and shared components; one dependency for icons, no UI library.
- Desktop first with a 390px pass on every view.
- Brand red reserved for the logo, the today marker, the current time line, the running timer lamp and the focus ring; interactive accent is ink. Reason: the seeded Work area is red.
- Geist as the single self-hosted family. The impeccable detector flags it as overused; kept because this is an Operate surface where a workhorse sans with tabular figures is the right tool and the character comes from the logo and layout.
- Asset discrepancy: `Branding/pozzy-svg.svg` is green (#2E7338) while the other three assets are red. The UI uses favicon-svg.svg and pozzy.png; the SVG wordmark is unused until confirmed.

Verification: 52 screenshots in docs/design-screens (12 routes plus login, 1440 and 390, light and dark) captured with Playwright against the local API and real Supabase data. No horizontal scroll at 390 on any route, zero console errors, zero failed API calls, keyboard focus visible on the first eight tab stops of the shell. Animation review against the review-animations standard: one finding (a keyframe on the tracker tick toggle) fixed; verdict approve.

Deferred to docs/V2.md: replacing window.prompt and window.confirm with inline confirms (logic change), the Work area colour, the wordmark SVG.

Deployment: approved by Wouter on 2026-09-15 after the screenshot review, pushed to main, Railway web and api deploys 10:14 CEST both SUCCESS. Production verified: Geist served and loaded, manifest and icons live, login renders with no page errors, api health db true and scheduler running.

## v1 released, 2026-09-14

Live:
- web: https://web-production-e418d.up.railway.app (PWA, installable; service worker network-first for `/api`, cache-first for assets)
- api: https://api-production-c9d96.up.railway.app (`/api/health` reports db and scheduler status)
- Database: Supabase Postgres at Alembic head `e1000000merge` (merge of `b1000000calendar`, `c1000000mail`, `d1000000ai`; all 22 tables from plan section 5 verified by query). Migrations run from a laptop over the pooler URL; Railway has no release step.
- Code: `main` on GitHub WouterAltepost/Pozzy. PRs #1 (A), #2 (B), #3 (C), #4 (D) merged with merge commits; stream E committed directly to main. 207 pytest tests green, `npm run build` green.

Background jobs (APScheduler in the api process, `RUN_SCHEDULER=1` on the Railway api service only, gunicorn `--workers 1`, Europe/Amsterdam):

| Job | Schedule |
|---|---|
| calendar_sync | every 10 min |
| mail_sync_and_classify | every 15 min |
| three_do_rollover | daily 00:05 |
| deadline_urgency | daily 00:10 |
| daily_briefing | daily at Settings `briefing_time` (07:00), read at process start |
| weekly_review_draft | Sunday 18:00 |
| ai_cost_rollup | daily 23:55 |

Verified against real services on 2026-09-14 (local API against Supabase):
- `scripts/claude_smoke.py`: Haiku call ok, 65 in / 37 out, $0.00025 logged to `ai_calls`.
- `scripts/caldav_smoke.py`: 10 iCloud calendars, 31 objects, next 5 events listed with etags.
- `scripts/imap_smoke.py`: 4/4 Gmail accounts log in and list newest subjects.
- Jobs run as functions, each with a `job_runs` row `ok=true`: `calendar_sync` (10/10 calendars, 61 events inserted, 12 s), `mail_sync_and_classify` (355 emails backfilled over 4 accounts, 354 classified by Claude, 1 by rules, 488 s), `daily_briefing` (Claude text written), `three_do_rollover` (0 of 0, nothing pending).
- Every route in ROUTES.md clicked through in Chrome against the local API: no console errors, no failed `/api` calls. Mobile pass at 390px on every view.
- Production job_runs evidence: see the "Production evidence" list below.

Decisions made in integration (BUILD.md task 5):
- Route names and nav order exactly as ROUTES.md after merging A, B, C, D: home, agenda, tasks, goals, mail, trackers, hours, capture, study, notes, review, settings. Unknown paths redirect to home.
- Nav lives in `App.vue` as a second row under the top bar, collapsible behind a menu button under 720px. `CaptureBar` sits between the brand and the user block, authenticated only.
- `HomeView.vue` renders the ten widgets in WIDGETS.md order in a two-column grid from 900px.
- `SettingsView.vue` mounts `CalendarAccounts` (B) and `MailAccounts` (C) inside the Integrations card, replacing A's placeholder divs.
- `settings_defaults.py` keeps every stream's keys; `ai_enabled` gained `three_dos` (D's kill switch) in the defaults, so the Settings page shows six switches without a reseed.
- C's migration chained onto A's (`c1000000mail` revises `a1000000local`), D's too; B's revises M1. The merge migration joins the three heads and changes no schema.
- Job runner: every job keeps its own `run(app)`; `scheduler.py` wraps each in a thread-safe runner with `max_instances=1`, `coalesce=True`, 5 minute misfire grace. Registration is idempotent by job id.

Fixed during integration:
- CalDAV sync failed in production shape with "caldav.icloud.com can't be joined with p55-caldav": `caldav.DAVClient` only moves its base URL during the calendar-home lookup. The client now resolves the home once before any per-calendar request.
- `iso()` looked up the timezone Setting per datetime (400 queries for a 200 row list, 22 s). Cached on `flask.g`; mail list now 1.1 s.
- D's review snapshot test assumed C's Email model was absent.
- Railway web builds failed since the B merge with `EBUSY rmdir node_modules/.vite`: `npm ci` in the build command deleted Railpack's cache mount. Build command is now `npm run build` only.
- Mobile: mail list grid `minmax(0, 1fr)`, goal-add form wraps.
- Production only: every scheduled job failed with psycopg `DuplicatePreparedStatement` / `InvalidSqlStatementName` because the Supabase transaction pooler (pgbouncer) does not support server-side prepared statements once connections are multiplexed. `config.py` now passes `prepare_threshold=None` to psycopg for Postgres URLs.
- Production only: the Railway `MAIL_ACCOUNTS_JSON` variable was 342 characters of invalid JSON (the M1 `set -a; source .env` export mangled the quoted JSON), so every mail sync reported "No password for this account". Re-set from `.env` through a subprocess call with no shell, verified by hash. DEPLOY.md now says to set that variable that way.

Known gaps: see docs/V2.md. Short version: recurring iCloud occurrences are read-only, the hours timer is browser-local, no thread grouping in Mail, Haiku prompt caching not yet effective, prices hardcoded, no automated browser tests.

Open issues:
- Local login for automated checks was done with an HS256 token minted from `SUPABASE_JWT_SECRET` (the API accepts it as the documented fallback); there is no Supabase user password in `.env`, so a Playwright login flow is not possible without one.
- Calendar selection in Settings currently includes Reminders and Holidays; untick them once so all-day noise stays out of the Agenda.

Production evidence, `job_runs` on Supabase after the api restart with `RUN_SCHEDULER=1` at 21:43 CEST (scheduler confirmed running via `/api/health`):
- calendar_sync 21:50 ok: 10/10 calendars, 2 inserted, 5 updated, 61 unchanged, 6 deleted.
- calendar_sync 22:00 ok: 10/10 calendars, 68 unchanged.
- mail_sync_and_classify 22:00 ok: 4 accounts, nothing new (backfill done earlier the same day: 355 emails, 354 classified by Claude).
- Before the pooler fix every run since 17:15 had failed with the prepared-statement errors listed above; the first mail run after re-setting `MAIL_ACCOUNTS_JSON` (21:45) synced 14 new emails.
- A stale `mail_accounts` row for the truncated address `wout@alpacaai` (from the M1 open issue) was disabled through `PATCH /api/mail/accounts/<id>`; the upsert now disables any row whose address leaves `MAIL_ACCOUNTS_JSON`.

## Stream history

The four stream sections below are the per-stream handover notes from the parallel build (BUILD.md). They are kept for reference; anything they list as "needs from E" is done.

## Stream A (local modules), 2026-09-14

Branch `stream/A-local`, migration `a1000000local` (down_revision M1 `722da3773e5d`, not applied to Supabase; E applies it). 66 pytest tests green (`api/tests/a/`).

Built:
- API: `tasks` (CRUD, quadrant move, complete with hours log, suggest-slot, schedule, unschedule), `dos` (CRUD, suggest, manual rollover), `goals`, `trackers` (CRUD, week grid with completion and streaks, tick, entries, 8 week history), `hours` (CRUD, week summary vs targets), `notes`, `study` (courses, deadlines with auto-created linked task, applications, upcoming feed). Settings GET now merges `settings_defaults.py`; `GET /api/settings/job-runs` and `/defaults` added.
- `scheduling/free_slots.py`: pure free-slot engine, 11 unit tests incl. DST and weekend. Deterministic ranking in `modules/tasks/scheduling.py`; Claude answers are validated against the candidate list.
- Jobs: `three_do_rollover` (00:05), `deadline_urgency` (00:10), both via `jobs/_runner.py` which writes `job_runs`. Listed in `docs/JOBS.md`, not registered in `scheduler.py`.
- Vue: views Tasks (Eisenhower board with native drag and drop, list, edit panel, slot panel), Goals (today and tomorrow do's, suggestions, weekly goals), Trackers (weekly grid, inline SVG line chart), Hours (timer in localStorage, week table), Notes (markdown preview), Study (deadlines, courses, application kanban with drag), Settings (window, targets, kill switches, job runs). Six homepage widgets. Stores and api files per module. `docs/ROUTES.md` and `docs/WIDGETS.md` written.

Stubbed for other streams:
- `services/calendar_read.get_events_between` returns `[]`, `services/calendar_write.{create,update,delete}_event` are no-ops (B replaces, same signatures).
- `integrations/claude_client.rank_slots` and `suggest_dos` return `None` (D implements per `docs/AI_CONTRACTS.md`). Kill switches `ai_enabled.scheduling` and `ai_enabled.three_dos` are honoured by A's callers.
- Settings view has empty mount points for B's `CalendarAccounts` and C's `MailAccounts` (see ROUTES.md).

Decisions: `tags` columns are JSONB arrays, not `text[]`, so SQLite tests work. Deadline tasks use `source="manual"` with `source_ref="deadline:<id>"` because the plan's source enum has no deadline value. Hours logging on task completion is idempotent per task (one log row, updated on re-complete). Trackers store one entry per tracker per day; weekly_count ticks increment that day's value.

Known gaps and how to test:
- Vue views are compile-checked (all SFCs build) but not clicked through, because routes are wired by E. To test manually before merge: add the ROUTES.md entries to the router, run `flask --app app run --debug` and `npm run dev`, apply the migration with `flask db upgrade a1000000local` on the direct DB host.
- The hours timer lives in the browser (localStorage), not the API. A server-side timer can come later if the Telegram bot needs it.
- Task quick-add does not yet offer Claude parsing (that is D's capture flow).

## Stream B (calendar), 2026-09-14

Branch `stream/B-calendar`, migration `b1000000calendar` (down_revision M1 `722da3773e5d`, not applied to Supabase; E applies it). 42 pytest tests green under `api/tests/b/`, 108 in total after the rebase on A.

Built:
- `integrations/caldav_client.py`: pure `parse_occurrences` (local recurrence expansion with `recurring-ical-events`, RRULE/RDATE/EXDATE/RECURRENCE-ID overrides, all-day, DST, DURATION) and `build_ics` (single VEVENT with `X-POZZY-TASK-ID`), plus `CalDAVClient` (list, fetch with etags, create/update/delete by UID, 3 attempts with backoff on 5xx). Smoke script `api/scripts/caldav_smoke.py` ran against the real account: 10 calendars, 31 objects parsed, etags present. `--write` does a create/read/delete round trip, not yet run.
- Models `CalendarAccount` (bootstrapped from `ICLOUD_*` env on first use, calendar selection, write calendar, cached discovery, last sync status) and `CalendarEvent` (one row per occurrence, unique on calendar_url+uid+recurrence_id, UTC).
- `modules/calendar/service.py` + `jobs/calendar_sync.py` (every 10 min, `docs/JOBS.md`): window from Settings `calendar_sync_days_back/forward` (7/30), per-calendar commit, etag skip, stale occurrence deletion, one failing calendar marks the run failed but the others still land. Moved Pozzy events (`X-POZZY-TASK-ID`) push their new times back onto the task.
- `services/calendar_read.get_events_between` and `calendar_write.{create,update,delete}_event` replace A's stubs with the same signatures. A's tests still pass unchanged; `POST /api/tasks/{id}/schedule` now creates the iCloud event end to end (tested with the fake client).
- API `/api/calendar/*`: events in range (plus scheduled tasks), create/update/delete single events (iCloud first, then local mirror), sync now, account get/put/discover.
- Vue: `AgendaView` (week and day grid, click empty space to create, click event to edit/delete, side panel form, sync bar), `TodayEventsWidget`, `settings/CalendarAccounts` (select calendars, choose write calendar, discover, sync now). `docs/ROUTES.md` and `docs/WIDGETS.md` updated.

Decisions:
- Recurrence is expanded locally, not by the server. iCloud server-side expansion drops overrides. The expander stamps RECURRENCE-ID on single events too, so "recurring" is decided from the source VEVENTs.
- `get_events_between` excludes all-day events (deadlines and birthdays must not block a whole working day) and task-linked events (A already passes scheduled tasks, counting them twice would block a task's own slot on reschedule).
- Occurrences of recurring events are read-only in Pozzy (409 `recurring_not_editable`). Writing overrides into a master VEVENT is v2.
- The account row stores `secret_ref` (env var name), never the password.

Needs from other streams: nothing. E must register `calendar_sync` in the scheduler, wire `/agenda`, mount `CalendarAccounts`, and apply the migration.

Known gaps and how to test:
- Vue views are compile-checked, not clicked through (routes are wired by E). To test manually: add the ROUTES.md row to the router, apply the migration, run the API and `npm run dev`, open Settings, click Discover calendars, untick Reminders and Holidays, save, then Sync now. The Agenda should show the synced week.
- Wouter verifies the iPhone round trip: create an event in the Agenda, check it on the phone, move it on the phone, Sync now, check the Agenda. Then delete it from the Agenda. Or run `python scripts/caldav_smoke.py --write --calendar Taken` for a scripted version.
- Manual `POST /api/calendar/sync` runs synchronously and does not write a `job_runs` row; only the scheduled job does.
- Events created in the Agenda get `etag` null until the next sync fills it. Harmless: the next sync treats them as changed once.

## Stream C (mail), 2026-09-14

Branch `stream/C-mail`, migration `c1000000mail` (down_revision `a1000000local`, not applied to Supabase; E applies it). 103 pytest tests green, 37 of them in `api/tests/c/`. New dependency `imap-tools`.

Built:
- `integrations/imap_client.py`: read-only IMAP (imap-tools, `imap.gmail.com`, INBOX only, BODY.PEEK, no STORE/COPY/MOVE/EXPUNGE anywhere). UID incremental fetch, 7 day backfill on first run, per-run cap (`mail_max_per_sync`, 500) that drains a backlog over several runs, 2 KB snippet from text/plain with stripped-html fallback, attachments flagged but never downloaded, best effort `X-GM-LABELS`.
- Models `MailAccount`, `Email`. Accounts are upserted by email from `MAIL_ACCOUNTS_JSON` on every sync and on `GET /api/mail/accounts`; passwords stay in the env (`secret_ref = env:<email>`). Emails are unique on `(account_id, uid)`; manual overrides live in `priority_override`, `category_override`, `area_override_id` and classification never writes them.
- `jobs/mail_sync.py` (`mail_sync_and_classify`, `*/15`, listed in JOBS.md): sync every enabled account, one failing account is recorded on `mail_accounts.last_error` and does not stop the others; then classify. Job fails only when every account fails.
- `services/mail_classify.py`: batches of 15, calls `claude_client.classify_emails` via `getattr` (D adds the function; `claude_client.py` was not edited to avoid a merge conflict), validates each item against the contract in `docs/AI_CONTRACTS.md` (Stream C), rule fallback for everything else. Rules: notification and newsletter get priority 4, finance/school/client/personal by sender and subject heuristics, area from category, `needs_reply` false.
- API `/api/mail`: `emails` (filters account, category, area, needs_reply, handled, priority, q; sorted effective priority then date), `emails/<id>` (with snippet and linked task id), `PATCH` overrides and handled, `emails/<id>/task` (A's `tasks.service.create_task`, `source=email`, `source_ref=<email id>`, idempotent), `emails/<id>/reclassify`, `top`, `counts`, `accounts` (+ `PATCH`, `test`), `sync`.
- Vue: `MailView.vue` (filters, rows with account colour and priority badge, detail panel with snippet, Gmail link from `message_id`, mark handled, overrides, create task), `components/mail/*`, `stores/mail.js`, `api/mail.js`, `home/TopEmailsWidget.vue`, `settings/MailAccounts.vue`. All SFCs compile; not clicked through because routes are wired by E. ROUTES.md (order 5) and WIDGETS.md (order 3) updated.

Verified against the real accounts: `scripts/imap_smoke.py` logs in to all four and lists the newest subjects. A full job run into a scratch SQLite DB synced 94 emails from the four accounts, a second run added only the new ones, all classified by rules. The Work address in `.env` is complete (`wout@alpacaai.nl`); the M1 open issue about it was a display artefact.

Needs from other streams: D implements `classify_emails` (contract written). E wires the route, widget, `MailAccounts` mount, and registers the job.

Known gaps and how to test:
- Sync speed is roughly 1 s per message on Gmail plus a few seconds login per account; the first 7 day backfill on a busy inbox runs over a few job cycles because of the 500 cap. Fine for a 15 min job.
- Gmail labels are only present on messages that have one beyond INBOX (`\Important`, user labels). `\Inbox` itself is omitted by Gmail.
- Manual test before merge: add the ROUTES.md row to the router, mount `MailAccounts`, `flask db upgrade c1000000mail`, then `POST /api/mail/sync` or the Settings "Sync now" button.

## Stream D (AI), 2026-09-14

Branch `stream/D-ai`, migration `d1000000ai` (down_revision `a1000000local`; tables `captures`, `daily_briefings`, `weekly_reviews`). 122 pytest tests green (`api/tests/d/` has 56). Smoke script `api/scripts/claude_smoke.py` ran against the real key: Haiku, 65 in / 32 out, $0.000225. Every prompt was also exercised once against the live models (11 calls, about 5 cents) and returned valid JSON.

Built:
- `integrations/claude_client.py`: one `_call` helper (kill switch from Settings `ai_enabled.<switch>` merged over defaults, model per tier from `CLAUDE_MODEL_FAST/SMART`, prompt file, JSON parse tolerant of fences, pydantic validation, `ai_calls` row with tokens and cost from a hardcoded `PRICES` table, never raises). Contracts: `rank_slots`, `suggest_dos` (A), `classify_emails` (C), plus D's `parse_capture`, `write_briefing`, `review_week`, `ping`. Under `TESTING` no real client is ever built.
- Prompts in `api/app/prompts/*.md` (only `api/` deploys to Railway); `docs/prompts/` holds symlinks to them. Each file documents feature, switch, model and the JSON schema above `## System` and `## User`.
- Capture: `POST /api/captures` stores at once, `/process` proposes (Claude or `parse_deterministic`: prefixes note:/goal:/event:, tracker names, relative dates, hashtags, area words), `/confirm` creates via A's services (`type` and `fields` may override the proposal; pydantic-validated), `/discard`. Event captures become scheduled tasks through A's `schedule_task` (reaches iCloud once B is merged). `CaptureView.vue`, `CaptureBar.vue`, `ProposalEditor.vue`, store, api.
- Briefing: `modules/ai/briefing.py` builds context from A's tables (B's events and C's emails via guarded imports), Claude text or deterministic text, one `daily_briefings` row per day. `GET/POST /api/ai/briefing`, `GET /api/ai/briefing/context`, job `daily_briefing`, `BriefingWidget.vue`.
- Weekly review: `services/review_stats.py::compute(week)` snapshot; `modules/reviews/` draft (Claude reflection and next-week focus, deterministic fallback), notes and focus edits, `finalize` creates next week's `weekly_goals` via A's goals service (idempotent on title). Job `weekly_review_draft`. `WeeklyReviewView.vue`.
- Spend: `GET /api/ai/spend` (month vs Settings `ai_monthly_budget_usd`, today, 7 days, per feature and model, recent calls), job `ai_cost_rollup` into Settings `ai_spend_daily`, `AiSpendWidget.vue`.
- Docs: `AI_CONTRACTS.md` (Stream D section), `JOBS.md` (3 jobs), `ROUTES.md` (orders 8 and 11, CaptureBar mount note), `WIDGETS.md` (rows 9 and 10).

Needs from other streams / E:
- C's contract was read from the local `pozzy-C` worktree (unpushed). E merges C's AI_CONTRACTS section; the implementation matches it exactly.
- Blueprints `captures`, `ai`, `reviews` are registered in `app/__init__.py` and models in `models/__init__.py` (merge conflicts with B and C expected there, trivial).
- Register the three jobs from JOBS.md; `daily_briefing` should read `briefing_time` from Settings.
- `anthropic` and `pydantic` added to `api/requirements.txt`; Railway installs them on the next api deploy.

Known gaps and how to test:
- Views are compile-checked (Vite) but not clicked through, routes are wired by E. Manual test after E wires routes: type "call dentist tomorrow" in the top bar, confirm, check Tasks; open `/review`, Generate, edit focus, Finalize, check next week's Goals; Home shows Briefing and AI spend.
- `_call` commits the SQLAlchemy session when it logs; callers must not hold uncommitted work they want rolled back (A's and D's callers do not).
- Haiku 4.5 prompt caching needs a 4096-token prefix; the classify system prompt is well under that, so cache reads stay 0 until it grows. Harmless.
- Prices are the September 2026 list rates; update `PRICES` in `claude_client.py` when Anthropic changes them or when `.env` switches to `claude-sonnet-5`.

## Tracking chart zero weeks, 2026-10-09

- "All habits" chart: a week without hits now plots as 0% instead of a gap, so the line drops and comes back. `GET /api/trackers/series` adds `started` per weekly row (week on or after the tracker's creation week or first entry); only weeks before that stay blank. Numeric trackers without a target keep gaps for unmeasured weeks (missing is not zero there).
- Test `test_series_marks_weeks_before_a_habit_started`; 225 pytest green, web build clean. Not deployed.
