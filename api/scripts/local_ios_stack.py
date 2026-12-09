"""Throwaway local stack for iOS Simulator checks: a SQLite file with eight habits and three
weeks of entries, plus a dev token signed with a local secret. Refuses to run unless
DATABASE_URL is a SQLite URL, because it drops every table first.

    cd api
    export DATABASE_URL=sqlite:////tmp/pozzy-ios.db RUN_SCHEDULER=0 \
           SUPABASE_JWT_SECRET=local-dev-secret-not-production-000000000
    PYTHONPATH=. .venv/bin/python scripts/local_ios_stack.py > /tmp/pozzy-dev-token
    .venv/bin/flask --app app run --port 5055

Then run the app or the UI tests against it (see ios/PozzyUITests/TodayFlowUITests.swift):
    TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5055 TEST_RUNNER_POZZY_DEV_TOKEN=$(cat /tmp/pozzy-dev-token) \
      xcodebuild -project ios/Pozzy.xcodeproj -scheme Pozzy -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
The token is printed on stdout; everything else goes to stderr. SEED_LOCKED_IN=1 adds a
Project Locked In plan (plan 0d) that started last Monday, with Running and Physio habits.
"""
import os
import random
import sys
import time
from datetime import timedelta

if not os.environ.get("DATABASE_URL", "").startswith("sqlite"):
    sys.exit("Refusing: DATABASE_URL must be a sqlite URL. This script drops every table.")

import jwt  # noqa: E402

from app import create_app  # noqa: E402
from app.extensions import db  # noqa: E402
from app.models import Area, WeeklyReview  # noqa: E402
from app.modules.reviews import checkin, report  # noqa: E402
from app.modules.trackers import service  # noqa: E402
from app.utils import dates  # noqa: E402
from app.utils.dates import today_local  # noqa: E402
from seeds import seed  # noqa: E402

app = create_app()
if not str(app.config["SQLALCHEMY_DATABASE_URI"]).startswith("sqlite"):
    sys.exit("Refusing: the app resolved a non-sqlite database.")

with app.app_context():
    db.drop_all()
    db.create_all()
    seed()
    areas = {a.name: a.id for a in db.session.query(Area).all()}
    habits = [
        dict(name="Gym", type="daily_bool", schedule="weekdays", schedule_days=0b0010101, icon="barbell", area_id=areas["Health"]),
        dict(name="Read 20 pages", type="daily_bool", icon="book", area_id=areas["Personal"]),
        dict(name="Meditate", type="daily_bool", icon="brain", area_id=areas["Health"], reminder_time="07:30"),
        dict(name="Water", type="numeric", target_value=2, target_period="day", unit="L", icon="drop", area_id=areas["Health"]),
        dict(name="Deep work", type="duration", target_value=90, target_period="day", icon="timer", area_id=areas["Work"]),
        dict(name="Run", type="weekly_count", target_value=3, target_period="week", icon="run", area_id=areas["Health"]),
        dict(name="Sauna", type="daily_bool", schedule="every_n_days", schedule_n=3, icon="sauna", area_id=areas["Health"]),
        dict(name="Duolingo", type="daily_bool", icon="language", area_id=areas["Study"]),
    ]
    rnd = random.Random(7)
    today = today_local()
    for i, fields in enumerate(habits):
        tracker = service.create_tracker({**fields, "sort_order": i})
        for k in range(21, 0, -1):
            day = today - timedelta(days=k)
            if rnd.random() < 0.75:
                if tracker.type == "daily_bool":
                    service.upsert_entry(tracker, day, 1)
                elif tracker.type == "weekly_count":
                    if rnd.random() < 0.45:
                        service.upsert_entry(tracker, day, 1)
                else:
                    service.upsert_entry(tracker, day, round((tracker.target_value or 1) * rnd.choice([0.5, 1, 1, 1.2]), 1))
            elif rnd.random() < 0.2:
                service.upsert_entry(tracker, day, 0, "travel", "skipped")
    trackers = service.list_trackers()
    service.upsert_entry(trackers[1], today, 1, "On the train")
    service.upsert_entry(trackers[3], today, 1.5)
    print(f"seeded {len(trackers)} habits, today {today}", file=sys.stderr)

    # Weekly check-in (plan 0c): three habits asked about; three weeks ago a week from the old
    # review (a reflection, no report); two weeks ago submitted with a plain report (AI is off
    # here) marked sent; last week a draft that plans this week; this week's row as the Sunday
    # job makes it, so the archive can open the form any day.
    by_name = {t.name: t for t in trackers}
    for name in ("Gym", "Read 20 pages", "Run"):
        service.update_tracker(by_name[name], {"ask_in_review": True})
    monday = today - timedelta(days=today.weekday())
    two_ago, last = monday - timedelta(days=14), monday - timedelta(days=7)
    db.session.add(WeeklyReview(
        week_start=monday - timedelta(days=21), finalized=True, finalized_at=dates.now_utc(),
        reflection="Three of five weekly goals done and the gym four times.\n\nStudy hours ran under target on Thursday and Friday.",
        reflection_source="deterministic", notes="Tired after the trip.",
    ))
    db.session.commit()
    checkin.save(two_ago, {
        "rating": 4, "energy": 4, "sleep": 3, "stress": 2, "mood": 4, "tags": ["deadlines", "social week"],
        "week_note": "Good rhythm until Friday.", "weekend_note": "Birthday party, slept late.",
        "intent_next": "Gym before class on Tuesday", "other_note": None,
        "habits": [
            {"tracker_id": str(by_name["Gym"].id), "blockers": ["social", "slept_badly"], "note": "Skipped Saturday after the party"},
            {"tracker_id": str(by_name["Read 20 pages"].id), "helpers": ["fixed_slot", "routine"], "note": "Reading on the train works"},
            {"tracker_id": str(by_name["Run"].id), "blockers": ["weather"]},
        ],
        "submit": True,
    })
    reported = report.generate(two_ago)
    reported.report_sent_at = dates.now_utc()
    db.session.commit()
    checkin.save(last, {
        "rating": 3, "tags": ["exams"], "intent_kept": "partly", "intent_next": "Gym before class on Tuesday",
        "habits": [{"tracker_id": str(by_name["Gym"].id), "blockers": ["busy_study"], "note": "Exam week"}],
    })
    if checkin.get_review(monday) is None:
        db.session.add(WeeklyReview(week_start=monday))
        db.session.commit()
    print(f"check-ins: {monday - timedelta(days=21)} old review, {two_ago} reported, {last} draft, {monday} empty", file=sys.stderr)

    # Project Locked In (plan 0d), only with SEED_LOCKED_IN=1 so the other UI tests keep their
    # seed: a plan that started last Monday, last week trained with the Wednesday run moved to
    # Thursday and Saturday's physio skipped, this week done up to yesterday.
    if os.environ.get("SEED_LOCKED_IN") == "1":
        from app.models import TrainingSession  # noqa: E402
        from app.modules.training import service as training  # noqa: E402

        running = service.create_tracker({"name": "Running", "type": "daily_bool", "icon": "run", "area_id": areas["Health"], "ask_in_review": True})
        physio = service.create_tracker({"name": "Physio", "type": "daily_bool", "icon": "stretch", "area_id": areas["Health"]})
        start = dates.week_start_of(today) - timedelta(days=7)
        plan = training.create_plan(start_date=start, goal_time_s=6600, habits={"run": running, "gym": by_name["Gym"], "physio": physio})
        sessions = db.session.query(TrainingSession).filter(TrainingSession.plan_id == plan.id, TrainingSession.date < today).order_by(TrainingSession.date).all()
        for s in sessions:
            if s.kind == "run" and s.date == start + timedelta(days=2):
                training.create_run({"date": s.date + timedelta(days=1), "distance_m": 4100, "duration_s": 1520, "effort": 4, "knee_pain": 1}, s)
            elif s.kind == "run":
                training.create_run({"date": s.date, "distance_m": s.target_distance_m or 5000, "duration_s": round((s.target_distance_m or 5000) * 0.37), "effort": 5, "knee_pain": 2}, s)
            elif s.kind == "physio" and s.date == start + timedelta(days=5):
                training.set_status(s, "skipped", "Hungover")
            else:
                training.set_status(s, "done")
        print(f"locked in: plan from {start}, {len(sessions)} sessions before today filled", file=sys.stderr)

    claims = {"sub": "00000000-0000-0000-0000-000000000001", "email": "dev@local", "aud": "authenticated",
              "role": "authenticated", "exp": int(time.time()) + 7 * 86400}
    print(jwt.encode(claims, app.config["SUPABASE_JWT_SECRET"], algorithm="HS256"))
