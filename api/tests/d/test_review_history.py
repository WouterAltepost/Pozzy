"""Reading weeks back (plan 0c, History): the archive rows and a habit's Why section."""
from datetime import date, datetime, timedelta, timezone

from app.extensions import db
from app.models import WeeklyReview
from app.utils import dates

W47, W48, W49 = date(2026, 11, 16), date(2026, 11, 23), date(2026, 11, 30)


def at(monkeypatch, y, m, d, hh, mm):
    """Freeze the clock at a wall-clock time in Amsterdam (winter, UTC+1)."""
    moment = datetime(y, m, d, hh, mm, tzinfo=timezone.utc) - timedelta(hours=1)
    monkeypatch.setattr(dates, "now_utc", lambda: moment)


def _habit(client, headers, **kw):
    body = {"name": "Gym", "type": "daily_bool", "ask_in_review": True}
    body.update(kw)
    res = client.post("/api/trackers", json=body, headers=headers)
    assert res.status_code == 201, res.get_json()
    return res.get_json()["data"]


def _tick(client, headers, habit, start, n):
    for i in range(n):
        d = (start + timedelta(days=i)).isoformat()
        assert client.post(f"/api/trackers/{habit['id']}/tick", json={"date": d}, headers=headers).status_code == 200


def _checkin(client, headers, week, **body):
    res = client.put(f"/api/reviews/{week.isoformat()}/checkin", json=body, headers=headers)
    assert res.status_code == 200, res.get_json()


def _seed(client, headers, monkeypatch):
    """Gym: week 47 perfect, week 48 two of seven (exams), week 49 Mon to Thu, Fri missed,
    Sat skipped, Sunday 20:30 still open. Answers for all three weeks plus an empty one."""
    at(monkeypatch, 2026, 12, 6, 20, 30)
    gym = _habit(client, headers)
    _tick(client, headers, gym, W47, 7)
    _tick(client, headers, gym, W48, 2)
    _tick(client, headers, gym, W49, 4)
    client.put(f"/api/trackers/{gym['id']}/entries", json={"date": "2026-12-05", "status": "skipped"}, headers=headers)
    _checkin(client, headers, W47, habits=[{"tracker_id": gym["id"], "helpers": ["fixed_slot", "routine"]}])
    _checkin(client, headers, W48, rating=2, tags=["exams"],
             habits=[{"tracker_id": gym["id"], "blockers": ["busy_study", "slept_badly"], "note": "Exam week"}])
    _checkin(client, headers, W49, rating=4, tags=["quiet week"], submit=True,
             habits=[{"tracker_id": gym["id"], "blockers": ["social"], "helpers": ["fixed_slot"]}])
    _checkin(client, headers, date(2026, 11, 9), habits=[{"tracker_id": gym["id"], "blockers": []}])
    return gym


def test_reasons_count_answers_and_explain_each_week(client, headers, monkeypatch):
    gym = _seed(client, headers, monkeypatch)
    d = client.get(f"/api/trackers/{gym['id']}/reasons", headers=headers).get_json()["data"]

    assert d["asked"] is True
    everything = d["counts"]["all"]
    assert everything["weeks_answered"] == 3  # the empty week 46 answer does not count
    assert everything["since"] == W47.isoformat()
    # Ties keep the order of the buttons.
    assert [(b["code"], b["count"]) for b in everything["blockers"]] == [("busy_study", 1), ("slept_badly", 1), ("social", 1)]
    assert [(h["label"], h["count"]) for h in everything["helpers"]] == [("Fixed time slot", 2), ("Routine now", 1)]
    assert d["counts"]["recent"]["since"] == "2026-08-31" and d["counts"]["recent"]["weeks_answered"] == 3

    # The chart starts the week the habit started.
    weeks = d["weeks"]
    assert [w["week_number"] for w in weeks] == [47, 48, 49]
    assert [(w["done"], w["due"], w["rate"]) for w in weeks] == [(7, 7, 1.0), (2, 7, 0.286), (4, 6, 0.8)]
    assert [w["current"] for w in weeks] == [False, False, True]
    w48 = weeks[1]
    assert (w48["rating"], w48["tags"], w48["note"], w48["checked_in"]) == (2, ["exams"], "Exam week", False)
    assert [b["label"] for b in w48["blockers"]] == ["Busy with study", "Slept badly"]
    assert "miss_run" in [f["code"] for f in w48["flags"]]
    assert weeks[2]["checked_in"] is True and weeks[2]["range_label"] == "30 Nov to 6 Dec 2026"

    assert [a["week_number"] for a in d["answers"]] == [49, 48, 47]


def test_reasons_for_a_week_habit_and_a_habit_without_answers(client, headers, monkeypatch):
    at(monkeypatch, 2026, 12, 6, 12, 0)
    run = _habit(client, headers, name="Run", type="weekly_count", target_value=3, target_period="week", ask_in_review=False)
    _tick(client, headers, run, W49, 2)
    d = client.get(f"/api/trackers/{run['id']}/reasons", headers=headers).get_json()["data"]
    assert d["asked"] is False and d["answers"] == []
    assert d["counts"]["all"] == {"since": None, "weeks_answered": 0, "blockers": [], "helpers": []}
    last = d["weeks"][-1]
    assert (last["done"], last["due"], last["rate"], last["rating"], last["blockers"]) == (2.0, 3.0, 0.667, None, [])


def test_reasons_need_auth_and_a_real_habit(client, headers):
    assert client.get("/api/trackers/00000000-0000-0000-0000-000000000000/reasons", headers=headers).status_code == 404
    assert client.get("/api/trackers/00000000-0000-0000-0000-000000000000/reasons").status_code == 401


def test_archive_rows_carry_what_the_list_shows(client, headers, monkeypatch):
    _seed(client, headers, monkeypatch)
    db.session.add(WeeklyReview(week_start=date(2026, 11, 2), reflection="Old style week.", finalized=True))
    db.session.commit()

    rows = client.get("/api/reviews", headers=headers).get_json()["data"]
    assert [r["week_number"] for r in rows] == [49, 48, 47, 46, 45]
    w49, w48 = rows[0], rows[1]
    assert (w49["status"], w49["rating"], w49["tags"], w49["submitted_at"]) == ("submitted", 4, ["quiet week"], "2026-12-06T20:30:00+01:00")
    assert (w49["has_report"], w49["report_headline"], w49["completion"]) == (False, None, None)
    assert w49["range_label"] == "30 Nov to 6 Dec 2026"
    assert w48["status"] == "closed"  # past the Wednesday cutoff, nothing sent
    old = rows[-1]
    assert (old["has_reflection"], old["finalized"], old["has_report"]) == (True, True, False)
    assert "stats" not in old  # the list stays small; the full row is GET /api/reviews/<week>
    assert len(client.get("/api/reviews?limit=2", headers=headers).get_json()["data"]) == 2
