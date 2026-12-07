"""review_stats snapshot (the report still uses it) and reading a week from the old review."""
from datetime import date, timedelta

from app.extensions import db
from app.models import WeeklyReview
from app.services import review_stats
from app.utils.dates import week_start_of

WEEK = week_start_of(date.today())


def _seed(client, headers, areas):
    d0 = WEEK.isoformat()
    done = client.post("/api/tasks", json={"title": "Done task", "area_id": areas["Work"]}, headers=headers).get_json()["data"]
    client.post(f"/api/tasks/{done['id']}/complete", json={}, headers=headers)
    client.post("/api/tasks", json={"title": "Urgent open", "urgent": True, "important": True, "due_date": d0}, headers=headers)
    client.post("/api/tasks", json={"title": "Someday", "important": True}, headers=headers)
    g1 = client.post("/api/goals", json={"title": "Goal hit", "week_start": d0}, headers=headers).get_json()["data"]
    client.patch(f"/api/goals/{g1['id']}", json={"done": True}, headers=headers)
    client.post("/api/goals", json={"title": "Goal missed", "week_start": d0, "area_id": areas["Study"]}, headers=headers)
    do1 = client.post("/api/dos", json={"date": d0, "title": "Do one"}, headers=headers).get_json()["data"]
    client.patch(f"/api/dos/{do1['id']}", json={"done": True}, headers=headers)
    client.post("/api/dos", json={"date": (WEEK + timedelta(days=1)).isoformat(), "title": "Do two"}, headers=headers)
    client.post("/api/hours", json={"date": d0, "minutes": 120, "area_id": areas["Work"]}, headers=headers)
    tr = client.post("/api/trackers", json={"name": "Creatine", "type": "daily_bool"}, headers=headers).get_json()["data"]
    client.post(f"/api/trackers/{tr['id']}/tick", json={"date": d0}, headers=headers)
    course = client.post("/api/study/courses", json={"name": "Ethics", "period": "P1", "ects": 5}, headers=headers).get_json()["data"]
    due = (WEEK + timedelta(days=9)).isoformat() + "T23:59:00+02:00"
    client.post("/api/study/deadlines", json={"course_id": course["id"], "title": "Essay", "due_at": due}, headers=headers)


def test_compute_snapshot(client, headers, areas):
    _seed(client, headers, areas)
    s = review_stats.compute(WEEK)
    assert s["week_start"] == WEEK.isoformat()
    assert s["goals"]["total"] == 2 and s["goals"]["done"] == 1
    assert sorted(s["goals"]["items"], key=lambda g: g["title"]) == [{"title": "Goal hit", "area": None, "done": True, "progress": None}, {"title": "Goal missed", "area": "Study", "done": False, "progress": None}]
    assert s["dos"]["total"] == 2 and s["dos"]["done"] == 1 and s["dos"]["rate"] == 0.5 and s["dos"]["missed"] == ["Do two"]
    assert s["tasks"]["done"] == 1 and s["tasks"]["done_titles"] == ["Done task"] and s["tasks"]["done_by_area"] == {"Work": 1}
    assert s["tasks"]["open"] == 3 and s["tasks"]["overdue"] == 1  # Urgent open + Someday + the Essay deadline task
    assert s["hours"]["total_hours"] == 2.0 and any(a["area"] == "Work" and a["hours"] == 2.0 and a["target_hours"] == 16.0 for a in s["hours"]["areas"])
    assert s["trackers"][0]["name"] == "Creatine" and s["trackers"][0]["week_total"] == 1
    assert s["deadlines"]["upcoming"][0]["title"] == "Essay" and s["deadlines"]["upcoming"][0]["task_id"]
    assert s["emails"] == {"handled": 0, "open_urgent": 0, "received": 0}  # C merged: real stats, empty inbox
    assert [c["title"] for c in s["open_task_candidates"]][:1] == ["Urgent open"]


def test_old_week_reads_its_reflection(client, headers):
    """Weeks from before the check-in keep their reflection and notes; the apps show them read only."""
    db.session.add(WeeklyReview(week_start=date(2026, 11, 23), reflection="Good week.\n\nMore sleep next week.", notes="Tired.", finalized=True))
    db.session.commit()
    data = client.get("/api/reviews/2026-11-25", headers=headers).get_json()["data"]
    assert data["week_start"] == "2026-11-23" and data["reflection"].startswith("Good week.") and data["notes"] == "Tired."
    row = next(r for r in client.get("/api/reviews", headers=headers).get_json()["data"] if r["week_start"] == "2026-11-23")
    assert row["has_reflection"] and not row["has_report"]
    assert client.get("/api/reviews/2020-01-06", headers=headers).get_json()["data"] is None
    assert client.get("/api/reviews/bad", headers=headers).status_code == 400
    assert client.get("/api/reviews/2026-11-23").status_code == 401


def test_old_review_endpoints_are_gone(client, headers):
    week = WEEK.isoformat()
    assert client.post(f"/api/reviews/{week}/generate", headers=headers).status_code in (404, 405)
    assert client.post(f"/api/reviews/{week}/refresh-stats", headers=headers).status_code in (404, 405)
    assert client.post(f"/api/reviews/{week}/finalize", headers=headers).status_code in (404, 405)
    assert client.patch(f"/api/reviews/{week}", json={"notes": "x"}, headers=headers).status_code == 405
