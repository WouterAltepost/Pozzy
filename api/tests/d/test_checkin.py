"""Weekly check-in API (plan 0c): habit switch, form payload, drafts, submit, lock, active window."""
import uuid
from datetime import date, datetime, timedelta, timezone

from sqlalchemy import select

from app.extensions import db
from app.models import WeeklyReview
from app.utils import dates

WEEK = "2026-11-30"  # Monday of ISO week 49; Sunday is 6 Dec
URL = f"/api/reviews/{WEEK}/checkin"
MON = date(2026, 11, 30)


def at(monkeypatch, y, m, d, hh, mm):
    """Freeze the clock at a wall-clock time in Amsterdam (winter, UTC+1)."""
    moment = datetime(y, m, d, hh, mm, tzinfo=timezone.utc) - timedelta(hours=1)
    monkeypatch.setattr(dates, "now_utc", lambda: moment)


def _habit(client, headers, **kw):
    body = {"name": "Gym", "type": "daily_bool"}
    body.update(kw)
    res = client.post("/api/trackers", json=body, headers=headers)
    assert res.status_code == 201, res.get_json()
    return res.get_json()["data"]


def _tick(client, headers, habit, *days):
    for d in days:
        assert client.post(f"/api/trackers/{habit['id']}/tick", json={"date": d.isoformat()}, headers=headers).status_code == 200


def _days(n, start=MON):
    return [start + timedelta(days=i) for i in range(n)]


def _row(week=MON) -> WeeklyReview:
    return db.session.scalar(select(WeeklyReview).where(WeeklyReview.week_start == week))


def test_ask_in_review_switch(client, headers):
    gym = _habit(client, headers, ask_in_review=True)
    assert gym["ask_in_review"] is True
    upd = client.patch(f"/api/trackers/{gym['id']}", json={"ask_in_review": False}, headers=headers).get_json()["data"]
    assert upd["ask_in_review"] is False
    assert _habit(client, headers, name="Read")["ask_in_review"] is False
    assert client.patch(f"/api/trackers/{gym['id']}", json={"ask_in_review": "yes"}, headers=headers).status_code == 400


def test_form_shows_switched_on_habits_with_flags(client, headers, monkeypatch):
    at(monkeypatch, 2026, 12, 6, 20, 30)
    gym = _habit(client, headers, ask_in_review=True)
    read = _habit(client, headers, name="Read")
    _tick(client, headers, gym, *_days(4))
    client.put(f"/api/trackers/{gym['id']}/entries", json={"date": "2026-12-05", "status": "skipped", "note": "Party"}, headers=headers)
    _tick(client, headers, read, *_days(7))

    data = client.get(URL, headers=headers).get_json()["data"]
    assert (data["status"], data["week_number"], data["range_label"]) == ("open", 49, "30 Nov to 6 Dec 2026")
    assert data["opens_at"] == "2026-12-06T20:00:00+01:00" and data["closes_at"] == "2026-12-09T20:00:00+01:00"
    assert [h["tracker"]["name"] for h in data["habits"]] == ["Gym"]
    card = data["habits"][0]
    assert [c["state"] for c in card["days"]] == ["done"] * 4 + ["missed", "skipped", "open"]
    assert card["summary"] == "Done Mon to Thu, missed Fri, skipped Sat, Sun still open"
    assert [f["code"] for f in card["flags"]] == ["missed_days"]
    assert card["notes"] == [{"date": "2026-12-05", "weekday": "Sat", "state": "skipped", "note": "Party"}]
    assert card["answer"] is None
    # Gym 4 of 5 counted days, Read 7 of 7: each habit weighs the same.
    assert data["overview"] == {"completion": 0.9, "habits": 2, "asked": 1}
    assert data["reasons"]["blockers"][0] == {"code": "busy_study", "label": "Busy with study"}
    assert data["reasons"]["helpers"][0] == {"code": "fixed_slot", "label": "Fixed time slot"}
    assert data["tag_suggestions"][:2] == ["exams", "deadlines"]
    assert data["checkin"]["rating"] is None and data["checkin"]["tags"] == [] and data["last_intent"] is None


def test_drafts_merge_clear_and_submit(client, headers, monkeypatch):
    at(monkeypatch, 2026, 12, 6, 20, 30)
    gym = _habit(client, headers, ask_in_review=True)
    _tick(client, headers, gym, MON)

    body = {
        "rating": 4,
        "tags": ["Exams", " exams ", "Late  nights"],
        "week_note": "Busy",
        "habits": [{"tracker_id": gym["id"], "blockers": ["social", "low_energy"], "note": "Party Saturday"}],
    }
    d = client.put(URL, json=body, headers=headers).get_json()["data"]
    assert d["checkin"]["rating"] == 4 and d["checkin"]["tags"] == ["exams", "late nights"]
    answer = d["habits"][0]["answer"]
    assert (answer["blockers"], answer["helpers"], answer["note"]) == (["social", "low_energy"], [], "Party Saturday")
    assert "miss_run" in [f["code"] for f in answer["flags"]]  # what the card showed is kept with the answer

    d = client.put(URL, json={"energy": 2, "habits": [{"tracker_id": gym["id"], "helpers": ["fixed_slot"]}]}, headers=headers).get_json()["data"]
    assert (d["checkin"]["rating"], d["checkin"]["energy"], d["checkin"]["week_note"]) == (4, 2, "Busy")
    assert d["habits"][0]["answer"]["blockers"] == ["social", "low_energy"]
    assert d["habits"][0]["answer"]["helpers"] == ["fixed_slot"]
    assert d["status"] == "open" and d["checkin"]["submitted_at"] is None

    d = client.put(URL, json={"rating": None, "week_note": ""}, headers=headers).get_json()["data"]
    assert d["checkin"]["rating"] is None and d["checkin"]["week_note"] is None

    d = client.put(URL, json={"submit": True}, headers=headers).get_json()["data"]
    assert d["status"] == "submitted"
    assert d["checkin"]["submitted_at"] == "2026-12-06T20:30:00+01:00"


def test_validation_writes_nothing(client, headers, monkeypatch):
    at(monkeypatch, 2026, 12, 6, 20, 30)
    gym = _habit(client, headers, ask_in_review=True)
    bad = [
        {"rating": 6},
        {"energy": 0},
        {"tags": "exams"},
        {"tags": ["x" * 31]},
        {"tags": [f"t{i}" for i in range(13)]},
        {"intent_kept": "maybe"},
        {"week_note": "x" * 1001},
        {"habits": "gym"},
        {"habits": [{"tracker_id": gym["id"], "blockers": ["nope"]}]},
        {"habits": [{"tracker_id": gym["id"], "helpers": "fixed_slot"}]},
        {"habits": [{"tracker_id": str(uuid.uuid4())}]},
        {"rating": 3, "habits": [{"blockers": ["social"]}]},
    ]
    for body in bad:
        res = client.put(URL, json=body, headers=headers)
        assert res.status_code == 400, body
    assert _row() is None


def test_last_intent_and_lock_after_the_report(client, headers, monkeypatch):
    at(monkeypatch, 2026, 12, 6, 20, 30)
    client.put("/api/reviews/2026-11-23/checkin", json={"intent_next": "Gym on Saturday morning"}, headers=headers)
    d = client.get(URL, headers=headers).get_json()["data"]
    assert d["last_intent"] == "Gym on Saturday morning"

    client.put(URL, json={"rating": 3, "intent_kept": "partly"}, headers=headers)
    row = _row()
    row.report_sent_at = datetime(2026, 12, 7, 7, 0, tzinfo=timezone.utc)
    db.session.commit()
    res = client.put(URL, json={"rating": 5}, headers=headers)
    assert res.status_code == 409 and res.get_json()["error"]["code"] == "checkin_locked"
    d = client.get(URL, headers=headers).get_json()["data"]
    assert d["status"] == "sent" and d["checkin"]["rating"] == 3 and d["checkin"]["intent_kept"] == "partly"


def test_active_checkin_runs_from_sunday_evening_to_the_cutoff(client, headers, monkeypatch):
    def card():
        return client.get("/api/reviews/checkin", headers=headers).get_json()["data"]["checkin"]

    _habit(client, headers, ask_in_review=True)

    at(monkeypatch, 2026, 12, 6, 19, 59)
    assert card() is None
    at(monkeypatch, 2026, 12, 6, 20, 0)
    d = card()
    assert (d["week_start"], d["status"], d["habit_count"], d["week_number"], d["started"]) == (WEEK, "open", 1, 49, False)
    at(monkeypatch, 2026, 12, 8, 10, 0)  # Tuesday: last week's check-in is still open
    assert card()["week_start"] == WEEK
    at(monkeypatch, 2026, 12, 9, 20, 1)  # past the Wednesday cutoff
    assert card() is None

    at(monkeypatch, 2026, 12, 7, 7, 30)
    client.put(URL, json={"rating": 4}, headers=headers)
    assert card()["started"] is True and card()["status"] == "open"
    client.put(URL, json={"submit": True}, headers=headers)
    assert card()["status"] == "submitted"
    _row().report_sent_at = datetime(2026, 12, 7, 7, 0, tzinfo=timezone.utc)
    db.session.commit()
    assert card() is None


def test_started_counts_a_habit_answer(client, headers, monkeypatch):
    at(monkeypatch, 2026, 12, 6, 20, 30)
    gym = _habit(client, headers, ask_in_review=True)
    assert client.get(URL, headers=headers).get_json()["data"]["started"] is False
    client.put(URL, json={"habits": [{"tracker_id": gym["id"], "note": "Gym was closed"}]}, headers=headers)
    assert client.get(URL, headers=headers).get_json()["data"]["started"] is True


def test_intention_shows_during_the_week_it_was_planned_for(client, headers, monkeypatch):
    def intention():
        return client.get("/api/reviews/checkin", headers=headers).get_json()["data"]["intention"]

    at(monkeypatch, 2026, 12, 6, 20, 30)
    assert intention() is None
    client.put(URL, json={"intent_next": "Gym before class on Tuesday"}, headers=headers)
    assert intention() is None  # still week 49; the plan is for week 50
    at(monkeypatch, 2026, 12, 7, 9, 0)
    assert intention() == {"week_start": "2026-12-07", "text": "Gym before class on Tuesday"}
    at(monkeypatch, 2026, 12, 14, 9, 0)
    assert intention() is None


def test_tag_suggestions_add_tags_used_before(client, headers, monkeypatch):
    at(monkeypatch, 2026, 12, 6, 20, 30)
    client.put("/api/reviews/2026-11-16/checkin", json={"tags": ["moving house"]}, headers=headers)
    client.put("/api/reviews/2026-11-23/checkin", json={"tags": ["exams", "moving house", "new job"]}, headers=headers)
    tags = client.get(URL, headers=headers).get_json()["data"]["tag_suggestions"]
    assert tags[0] == "exams" and tags[-2:] == ["moving house", "new job"]
    assert tags.count("exams") == 1
