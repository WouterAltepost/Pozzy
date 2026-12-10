"""Project Locked In (plan 0d): the generated block, habits following the plan, moves and
their warnings, swaps, run logging, paces and the knee hints."""
from datetime import date, datetime, timedelta, timezone

import pytest

from app.extensions import db
from app.models import CalendarAccount, CalendarEvent, TrainingSession
from app.modules.training import service as training
from app.utils import dates

START = date(2026, 12, 14)        # Monday, week 1
RACE = date(2027, 3, 14)          # Sunday, week 13
TODAY = date(2026, 12, 16)        # Wednesday of week 1
MON_WED_FRI = 0b0010101


@pytest.fixture
def frozen(monkeypatch):
    from app.modules.trackers import service as trackers
    from app.modules.training import routes

    day = {"today": TODAY}

    def today(now=None):
        return day["today"]

    for mod in (dates, trackers, training, routes):
        monkeypatch.setattr(mod, "today_local", today)
    return day


def _habit(client, headers, name, **kw):
    body = {"name": name, "type": "daily_bool"}
    body.update(kw)
    res = client.post("/api/trackers", json=body, headers=headers)
    assert res.status_code == 201, res.get_json()
    return res.get_json()["data"]


@pytest.fixture
def plan(client, headers, frozen):
    run = _habit(client, headers, "Run", icon="run")
    gym = _habit(client, headers, "Gym", icon="barbell", schedule="weekdays", schedule_days=MON_WED_FRI)
    physio = _habit(client, headers, "Physio", icon="stretch")
    res = client.post("/api/training/plans", json={
        "start_date": START.isoformat(), "goal_time_s": 6600,
        "habits": {"run": run["id"], "gym": gym["id"], "physio": physio["id"]},
    }, headers=headers)
    assert res.status_code == 201, res.get_json()
    return {"plan": res.get_json()["data"], "run": run, "gym": gym, "physio": physio}


def _week(client, headers, week_start=START):
    res = client.get(f"/api/training/week?week_start={week_start.isoformat()}", headers=headers)
    assert res.status_code == 200, res.get_json()
    return res.get_json()["data"]


def _session(week, day, title):
    d = next(x for x in week["days"] if x["date"] == day.isoformat())
    return next(s for s in d["sessions"] if s["title"] == title)


def _row(client, headers, name, week_start=START):
    grid = client.get(f"/api/trackers/week?week_start={week_start.isoformat()}", headers=headers).get_json()["data"]
    return next(r for r in grid["trackers"] if r["name"] == name)


def test_plan_generates_the_block(client, headers, plan):
    p = plan["plan"]
    assert p["race_date"] == RACE.isoformat() and p["weeks"] == 13
    assert p["goal_pace_s"] == 313  # 1:50 over 21.1 km
    sessions = db.session.query(TrainingSession).all()
    # Weeks 1 to 3 hold 7 sessions, weeks 4 to 13 add the Saturday run to the gym.
    assert len(sessions) == 3 * 7 + 10 * 8
    by_day: dict = {}
    for s in sessions:
        by_day.setdefault(s.date, []).append(s)
    for day, items in by_day.items():
        kinds = {s.kind for s in items}
        assert not ({"run", "gym"} <= kinds), f"run and lift on {day}"
        assert day.weekday() != 4, "Friday is rest"
        if "gym" in kinds:
            assert day.weekday() not in (2, 4), "no gym on work days"
    race = [s for s in sessions if s.category == "race"]
    assert len(race) == 1 and race[0].date == RACE
    week1 = _week(client, headers)
    assert week1["week"] == 1 and week1["km_planned"] == 9
    assert [len(d["sessions"]) for d in week1["days"]] == [2, 1, 1, 1, 0, 1, 1]
    week11 = _week(client, headers, START + timedelta(weeks=10))
    assert week11["km_planned"] == 32


def test_plan_validation(client, headers, plan):
    ids = {k: plan[k]["id"] for k in ("run", "gym", "physio")}
    res = client.post("/api/training/plans", json={"start_date": "2026-12-15", "habits": ids}, headers=headers)
    assert res.status_code == 400  # not a Monday
    res = client.post("/api/training/plans", json={"start_date": "2027-01-04", "habits": ids}, headers=headers)
    assert res.status_code == 409 and res.get_json()["error"]["code"] == "plan_overlap"
    weekly = _habit(client, headers, "Runs a week", type="weekly_count", target_value=3)
    res = client.post("/api/training/plans", json={"start_date": "2027-06-07", "habits": {**ids, "run": weekly["id"]}}, headers=headers)
    assert res.status_code == 400


def test_habit_follows_plan_only_inside_it(client, headers, plan):
    # Before the plan, Gym keeps its own Mon, Wed, Fri schedule: history does not change.
    before = _row(client, headers, "Gym", START - timedelta(weeks=1))
    assert [d["due"] for d in before["days"]] == [True, False, True, False, True, False, False]
    assert "sessions" not in before["days"][0]
    # Inside the plan, Gym is due on the lifting days: Mon, Tue, Thu.
    gym = _row(client, headers, "Gym")
    assert [d["due"] for d in gym["days"]] == [True, True, False, True, False, False, False]
    assert gym["days"][0]["sessions"][0]["title"] == "Push"
    assert gym["training_plan"] == {"name": "Project Locked In", "race_date": RACE.isoformat()}
    run = _row(client, headers, "Run")
    assert [d["due"] for d in run["days"]] == [False, False, True, False, False, False, True]
    physio = _row(client, headers, "Physio")
    assert [d["due"] for d in physio["days"]] == [True, False, False, False, False, True, False]
    # From week 4 the Saturday holds the run to the gym too.
    run4 = _row(client, headers, "Run", START + timedelta(weeks=3))
    assert [d["due"] for d in run4["days"]] == [False, False, True, False, False, True, True]


def test_move_changes_due_day_and_warns(client, headers, plan):
    wed = _session(_week(client, headers), date(2026, 12, 16), "Easy run")
    res = client.patch(f"/api/training/sessions/{wed['id']}", json={"date": "2026-12-17"}, headers=headers)
    assert res.status_code == 200, res.get_json()
    out = res.get_json()["data"]
    assert out["session"]["date"] == "2026-12-17" and out["session"]["moved"] is True
    assert [w["code"] for w in out["warnings"]] == ["lift_same_day"]
    run = _row(client, headers, "Run")
    assert [d["due"] for d in run["days"]] == [False, False, False, True, False, False, True]
    # Friday is the rest day; Pull on Wednesday lands on a work day.
    res = client.patch(f"/api/training/sessions/{wed['id']}", json={"date": "2026-12-18"}, headers=headers)
    assert [w["code"] for w in res.get_json()["data"]["warnings"]] == ["rest_day"]
    pull = _session(_week(client, headers), date(2026, 12, 15), "Pull")
    res = client.patch(f"/api/training/sessions/{pull['id']}", json={"date": "2026-12-16"}, headers=headers)
    assert [w["code"] for w in res.get_json()["data"]["warnings"]] == ["work_day"]
    # Outside the plan is refused.
    res = client.patch(f"/api/training/sessions/{pull['id']}", json={"date": "2026-12-13"}, headers=headers)
    assert res.status_code == 400


def test_options_lists_days_events_and_swaps(client, headers, plan):
    account = CalendarAccount(name="iCloud", caldav_url="https://x", username="u", secret_ref="s")
    db.session.add(account)
    db.session.flush()
    db.session.add(CalendarEvent(
        account_id=account.id, calendar_url="https://x/c", uid="work", title="Work",
        start=datetime(2026, 12, 18, 8, 0, tzinfo=timezone.utc), end=datetime(2026, 12, 18, 16, 0, tzinfo=timezone.utc),
    ))
    db.session.commit()
    full = _session(_week(client, headers), date(2026, 12, 17), "Full body")
    res = client.get(f"/api/training/sessions/{full['id']}/options", headers=headers)
    assert res.status_code == 200
    days = {d["weekday"]: d for d in res.get_json()["data"]["days"]}
    assert days["Thu"]["current"] and days["Thu"]["fits"]
    assert days["Fri"]["events"][0]["title"] == "Work"
    assert {w["code"] for w in days["Fri"]["warnings"]} == {"rest_day", "work_day"}
    # Full body on Saturday: legs the day before the long run.
    assert [w["code"] for w in days["Sat"]["warnings"]] == ["legs_before"]
    # Swapping with Wednesday's run: a lift on a work day, and the run lands after nothing hard.
    swap = days["Wed"]["swaps"][0]
    assert swap["session"]["title"] == "Easy run" and swap["allowed"]
    assert {w["code"] for w in swap["warnings"]} == {"work_day"}


def test_swap_and_done_sessions_stay_put(client, headers, plan):
    week = _week(client, headers)
    full, wed = _session(week, date(2026, 12, 17), "Full body"), _session(week, date(2026, 12, 16), "Easy run")
    res = client.post(f"/api/training/sessions/{full['id']}/swap", json={"other_id": wed["id"]}, headers=headers)
    assert res.status_code == 200
    a, b = res.get_json()["data"]["sessions"]
    assert a["date"] == "2026-12-16" and b["date"] == "2026-12-17"
    push = _session(week, date(2026, 12, 14), "Push")
    res = client.put(f"/api/training/sessions/{push['id']}/status", json={"status": "done"}, headers=headers)
    assert res.get_json()["data"]["status"] == "done"
    assert _row(client, headers, "Gym")["days"][0]["met"] is True
    res = client.patch(f"/api/training/sessions/{push['id']}", json={"date": "2026-12-15"}, headers=headers)
    assert res.status_code == 409 and res.get_json()["error"]["code"] == "session_done"
    res = client.put(f"/api/training/sessions/{push['id']}/status", json={"status": "open"}, headers=headers)
    assert res.get_json()["data"]["status"] == "missed"  # Monday, before today


def test_moving_a_skipped_session_takes_the_skip_along(client, headers, plan):
    physio = _session(_week(client, headers), date(2026, 12, 19), "Physio")
    res = client.put(f"/api/training/sessions/{physio['id']}/status", json={"status": "skipped", "note": "Hungover"}, headers=headers)
    assert res.get_json()["data"]["status"] == "skipped"
    res = client.patch(f"/api/training/sessions/{physio['id']}", json={"date": "2026-12-20"}, headers=headers)
    assert res.get_json()["data"]["session"]["status"] == "planned"
    days = _row(client, headers, "Physio")["days"]
    assert days[5]["status"] is None and days[5]["due"] is False and days[6]["due"] is True


def test_log_run_from_session(client, headers, plan, frozen):
    frozen["today"] = date(2026, 12, 17)
    wed = _session(_week(client, headers), date(2026, 12, 16), "Easy run")
    res = client.post("/api/training/runs", json={
        "date": "2026-12-17", "distance_m": 4200, "duration_s": 1500, "effort": 4, "knee_pain": 1, "session_id": wed["id"],
    }, headers=headers)
    assert res.status_code == 201, res.get_json()
    run = res.get_json()["data"]
    assert run["pace_s_per_km"] == 357 and run["session_title"] == "Easy run"
    week = _week(client, headers)
    s = _session(week, date(2026, 12, 17), "Easy run")
    assert s["status"] == "done" and s["moved"] and s["runs"][0]["distance_m"] == 4200
    assert week["km_done"] == 4.2
    days = _row(client, headers, "Run")["days"]
    assert days[2]["due"] is False and days[3]["met"] is True
    # A run is logged: reopening the session is refused; deleting the run clears the tick.
    res = client.put(f"/api/training/sessions/{s['id']}/status", json={"status": "open"}, headers=headers)
    assert res.status_code == 409
    assert client.delete(f"/api/training/runs/{run['id']}", headers=headers).status_code == 200
    assert _session(_week(client, headers), date(2026, 12, 17), "Easy run")["status"] == "today"
    assert _row(client, headers, "Run")["days"][3]["met"] is False


def test_extra_run_and_idempotent_import(client, headers, plan, frozen):
    frozen["today"] = date(2026, 12, 20)
    future = client.post("/api/training/runs", json={"date": "2026-12-21", "distance_m": 3000, "duration_s": 1100}, headers=headers)
    assert future.status_code == 400
    body = {"date": "2026-12-15", "distance_m": 3000, "duration_s": 1100, "source": "apple_health", "external_id": "hk-1"}
    first = client.post("/api/training/runs", json=body, headers=headers)
    assert first.status_code == 201 and first.get_json()["data"]["session_id"] is None
    again = client.post("/api/training/runs", json=body, headers=headers)
    assert again.status_code == 200 and again.get_json()["data"]["id"] == first.get_json()["data"]["id"]
    assert _row(client, headers, "Run")["days"][1]["met"] is True
    tue = next(d for d in _week(client, headers)["days"] if d["weekday"] == "Tue")
    assert tue["extra_runs"][0]["distance_m"] == 3000
    # On a day with a run session the run links to it without a session_id.
    res = client.post("/api/training/runs", json={"date": "2026-12-20", "distance_m": 5000, "duration_s": 1800}, headers=headers)
    assert res.get_json()["data"]["session_title"] == "Long run"


def _import(client, headers, *runs):
    res = client.post("/api/training/runs/import", json={"runs": list(runs)}, headers=headers)
    assert res.status_code == 200, res.get_json()
    return res.get_json()["data"]


def _hk(ext, started, distance_m, duration_s, **kw):
    return {"external_id": ext, "started_at": started, "distance_m": distance_m, "duration_s": duration_s, **kw}


def test_import_links_merges_and_dedupes(client, headers, plan, frozen):
    frozen["today"] = date(2026, 12, 18)  # Friday of week 1; Wednesday's easy run was missed
    first = _import(client, headers, _hk("hk-a", "2026-12-17T07:00:00Z", 4100, 1500, avg_hr=150))
    a = first["results"][0]["run"]
    # A missed run earlier in the week takes the run and moves to its day, with the rule warnings.
    assert first["created"] == 1
    assert a["session_title"] == "Easy run" and a["moved_from"] == "2026-12-16" and a["date"] == "2026-12-17"
    assert {w["code"] for w in a["warnings"]} == {"lift_same_day"}
    assert _session(_week(client, headers), date(2026, 12, 17), "Easy run")["status"] == "done"
    manual = client.post("/api/training/runs", json={"date": "2026-12-18", "distance_m": 3000, "duration_s": 1100, "effort": 5, "knee_pain": 2}, headers=headers)
    assert manual.status_code == 201 and manual.get_json()["data"]["session_id"] is None
    out = _import(
        client, headers,
        _hk("hk-b", "2026-12-17T07:05:00Z", 4050, 1400),             # the same run from a second app
        _hk("hk-c", "2026-12-18T06:30:00Z", 3150, 1120),             # the run he typed in by hand
        _hk("hk-d", "2026-12-19T08:00:00Z", 5000, 1800),             # tomorrow
        _hk("hk-e", "2026-12-18T12:00:00Z", 300, 120),               # a walk to the shop
        {"external_id": "hk-f", "started_at": "2026-12-16T07:00:00Z", "distance_m": 4000},
    )
    by = {r["external_id"]: r for r in out["results"]}
    assert (out["created"], out["merged"], out["duplicate"], out["skipped"], out["invalid"]) == (0, 1, 1, 2, 1)
    assert by["hk-b"]["status"] == "duplicate" and by["hk-b"]["run"]["id"] == a["id"] and by["hk-b"]["run"]["session_title"] == "Easy run"
    merged = by["hk-c"]["run"]
    assert merged["id"] == manual.get_json()["data"]["id"]
    assert (merged["distance_m"], merged["effort"], merged["knee_pain"], merged["source"]) == (3150, 5, 2, "apple_health")
    assert by["hk-d"]["reason"] == "future" and by["hk-e"]["reason"] == "too_short"
    assert by["hk-f"]["status"] == "invalid"
    again = _import(client, headers, _hk("hk-a", "2026-12-17T07:00:00Z", 4100, 1500))
    assert again["exists"] == 1 and again["results"][0]["run"]["session_title"] == "Easy run"
    assert again["results"][0]["run"]["moved_from"] is None and again["results"][0]["run"]["warnings"] == []
    # Imported runs without effort or knee pain wait on Today; rating one clears it.
    to_rate = client.get("/api/training/runs?to_rate=1", headers=headers).get_json()["data"]
    assert [r["id"] for r in to_rate] == [a["id"]]
    assert client.patch(f"/api/training/runs/{a['id']}", json={"knee_pain": 1}, headers=headers).status_code == 200
    assert client.get("/api/training/runs?to_rate=1", headers=headers).get_json()["data"] == []


def test_attach_extra_run_to_a_later_session(client, headers, plan, frozen):
    frozen["today"] = date(2026, 12, 15)
    out = _import(client, headers, _hk("hk-1", "2026-12-15T17:00:00Z", 4000, 1440))
    run = out["results"][0]["run"]
    assert run["session_id"] is None and run["moved_from"] is None  # Wednesday is still ahead
    wed = _session(_week(client, headers), date(2026, 12, 16), "Easy run")
    res = client.post(f"/api/training/sessions/{wed['id']}/attach", json={"run_id": run["id"]}, headers=headers)
    assert res.status_code == 200, res.get_json()
    data = res.get_json()["data"]
    assert data["session"]["date"] == "2026-12-15" and data["session"]["status"] == "done"
    assert data["run"]["moved_from"] == "2026-12-16" and {w["code"] for w in data["run"]["warnings"]} == {"lift_same_day"}
    days = _row(client, headers, "Run")["days"]
    assert days[1]["met"] is True and days[2]["due"] is False
    long = _session(_week(client, headers), date(2026, 12, 20), "Long run")
    res = client.post(f"/api/training/sessions/{long['id']}/attach", json={"run_id": run["id"]}, headers=headers)
    assert res.status_code == 409 and res.get_json()["error"]["code"] == "run_linked"


def test_run_before_the_plan_ticks_the_run_habit(client, headers, plan, frozen):
    frozen["today"] = date(2026, 12, 9)
    out = _import(client, headers, _hk("hk-0", "2026-12-09T17:30:00Z", 3500, 1300))
    assert out["created"] == 1
    assert _row(client, headers, "Run", START - timedelta(weeks=1))["days"][2]["met"] is True


def test_paces():
    p = training.paces(5000, 25 * 60)
    assert p["half_s"] == round(1500 * (21097.5 / 5000) ** 1.06)
    assert p["race_pace_s"] < p["easy_pace_s"][0] < p["easy_pace_s"][1]
    assert p["ten_k_pace_s"] < p["tempo_pace_s"] < p["race_pace_s"]


def test_overview_prediction_and_next_test(client, headers, plan, frozen):
    data = client.get("/api/training", headers=headers).get_json()["data"]
    assert data["week"] == 1 and data["weeks_total"] == 13 and data["days_to_race"] == (RACE - TODAY).days
    assert data["prediction"] is None and data["next_test"]["date"] == "2027-01-10"
    assert [s["title"] for s in data["today_sessions"]] == ["Easy run"]
    assert data["weeks"][0]["long"]["planned_m"] == 5000 and data["weeks"][12]["long"]["category"] == "race"
    frozen["today"] = date(2027, 1, 10)
    test = _session(_week(client, headers, date(2027, 1, 4)), date(2027, 1, 10), "5 km test")
    client.post("/api/training/runs", json={"date": "2027-01-10", "distance_m": 5000, "duration_s": 1560, "session_id": test["id"]}, headers=headers)
    data = client.get("/api/training", headers=headers).get_json()["data"]
    pred = data["prediction"]
    assert pred["half_s"] == training.paces(5000, 1560)["half_s"]
    assert pred["vs_goal_s"] == pred["half_s"] - 6600
    assert data["next_test"]["title"] == "10 km test" and data["week"] == 4


def test_knee_hints_and_hold(client, headers, plan, frozen):
    frozen["today"] = date(2027, 1, 10)
    test = _session(_week(client, headers, date(2027, 1, 4)), date(2027, 1, 10), "5 km test")
    client.post("/api/training/runs", json={"date": "2027-01-10", "distance_m": 5000, "duration_s": 1600, "knee_pain": 5, "session_id": test["id"]}, headers=headers)
    week5 = _week(client, headers, date(2027, 1, 11))
    tempo = _session(week5, date(2027, 1, 13), "Tempo")
    assert tempo["hints"][0]["code"] == "knee_easy"
    long = _session(week5, date(2027, 1, 17), "Long run")
    assert long["hints"][0]["code"] == "knee_hold" and long["hints"][0]["distance_m"] == 7000
    assert "Repeat 7 km instead of 8 km" in long["hints"][0]["message"]
    res = client.post(f"/api/training/sessions/{long['id']}/hold", headers=headers)
    assert res.status_code == 200 and res.get_json()["data"]["target_distance_m"] == 7000
    assert res.get_json()["data"]["hints"] == []
    # Pain below the limit gives no hint.
    assert _session(_week(client, headers, date(2027, 1, 18)), date(2027, 1, 24), "Long run")["hints"] == []


def test_week_patterns_follow_the_plan(client, headers, plan, frozen):
    """The check-in flags read due days from the plan: a moved run is not a missed one."""
    from app.services import week_patterns
    from app.modules.trackers import service as trackers

    frozen["today"] = date(2026, 12, 21)
    wed = _session(_week(client, headers), date(2026, 12, 16), "Easy run")
    client.patch(f"/api/training/sessions/{wed['id']}", json={"date": "2026-12-17"}, headers=headers)
    t = trackers.get_tracker(plan["run"]["id"])
    client.post(f"/api/trackers/{t.id}/tick", json={"date": "2026-12-17"}, headers=headers)
    client.post(f"/api/trackers/{t.id}/tick", json={"date": "2026-12-20"}, headers=headers)
    by_date = trackers.entries_between([t.id], START, date(2026, 12, 21)).get(t.id, {})
    states = [c["state"] for c in week_patterns.day_states(t, by_date, START, date(2026, 12, 21))]
    assert states == ["off", "off", "off", "done", "off", "off", "done"]


def test_auth_required(client):
    assert client.get("/api/training").status_code == 401
