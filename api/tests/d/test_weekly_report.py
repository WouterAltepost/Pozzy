"""Weekly report (plan 0c): numbers, Claude text and the plain fallback, PDF, endpoints, send timing, jobs."""
import json
from datetime import date, datetime, timedelta, timezone
from types import SimpleNamespace

import pytest
from sqlalchemy import func, select

from app.extensions import db
from app.integrations import email_send
from app.jobs import weekly_checkin_open
from app.jobs import weekly_report as report_job
from app.models import JobRun, WeeklyReview
from app.modules.reviews import report
from app.services import mail_classify, report_pdf
from app.utils import dates

WEEK = date(2026, 11, 30)  # ISO week 49, Sunday 6 Dec
REVIEW = f"/api/reviews/{WEEK.isoformat()}"
SUBJECT = "Pozzy weekly report · Week 49 · 30 Nov to 6 Dec 2026"


def local(y, m, d, hh, mm):
    """A wall-clock time in Amsterdam (winter, UTC+1) as an aware UTC datetime."""
    return datetime(y, m, d, hh, mm, tzinfo=timezone.utc) - timedelta(hours=1)


def freeze(monkeypatch, moment):
    monkeypatch.setattr(dates, "now_utc", lambda: moment)


def needs_pango():
    try:
        report_pdf.html_to_pdf("<p>x</p>")
    except report_pdf.PdfUnavailable as exc:
        pytest.skip(f"Pango not installed here: {exc}")


def _habit(client, headers, **kw):
    body = {"name": "Gym", "type": "daily_bool"}
    body.update(kw)
    res = client.post("/api/trackers", json=body, headers=headers)
    assert res.status_code == 201, res.get_json()
    return res.get_json()["data"]


def _tick(client, headers, habit, days):
    for d in days:
        assert client.post(f"/api/trackers/{habit['id']}/tick", json={"date": d.isoformat()}, headers=headers).status_code == 200


def _seed(client, headers, monkeypatch, checkin="submit"):
    """Gym: four perfect weeks, then Monday to Thursday only. Read: every day this week.
    checkin is 'submit', 'draft' or None."""
    freeze(monkeypatch, local(2026, 12, 6, 20, 30))
    gym = _habit(client, headers, ask_in_review=True)
    read = _habit(client, headers, name="Read")
    _tick(client, headers, gym, [WEEK - timedelta(days=28 - i) for i in range(28)] + [WEEK + timedelta(days=i) for i in range(4)])
    _tick(client, headers, read, [WEEK + timedelta(days=i) for i in range(7)])
    if checkin:
        body = {
            "rating": 3, "energy": 2, "sleep": 2, "stress": 4, "mood": 3,
            "tags": ["exams"], "week_note": "Busy with exams", "weekend_note": "Party Saturday",
            "intent_next": "Gym Saturday morning",
            "habits": [{"tracker_id": gym["id"], "blockers": ["social", "slept_badly"], "helpers": ["fixed_slot"], "note": "Mornings worked"}],
            "submit": checkin == "submit",
        }
        assert client.put(f"{REVIEW}/checkin", json=body, headers=headers).status_code == 200
    return gym, read


def _row() -> WeeklyReview:
    db.session.expire_all()
    return db.session.scalar(select(WeeklyReview).where(WeeklyReview.week_start == WEEK))


@pytest.fixture
def outbox(monkeypatch):
    mails = []

    def fake_send(subject, text, html=None, attachments=None):
        mails.append({"subject": subject, "text": text, "attachments": attachments or []})
        return f"msg_{len(mails)}"

    monkeypatch.setattr(email_send, "send_to_owner", fake_send)
    return mails


CLAUDE_REPLY = {
    "headline": "Strong weekdays, the weekend slipped — again",
    "summary": "Paragraph one.\n\nParagraph two.",
    "habits": [{"habit_id": "GYM", "text": "Gym Mon–Thu, then nothing."}, {"habit_id": "not-a-habit", "text": "Dropped."}],
    "what_worked": "Fixed morning slots.",
    "what_got_in_the_way": "A late Friday and a party.",
    "patterns": "",
    "body_and_mind": "Sleep was low.",
    "tasks_and_goals": "",
    "next_week": "Book Saturday 09:00.",
}


def test_numbers_answers_and_the_payload_for_claude(client, headers, monkeypatch):
    _seed(client, headers, monkeypatch)
    data = report.build_data(WEEK, local(2026, 12, 7, 8, 0))

    assert (data["version"], data["week_number"], data["range_label"], data["checkin_done"]) == (2, 49, "30 Nov to 6 Dec 2026", True)
    o = data["overall"]
    assert (o["rate"], o["last_week"], o["avg_4w"]) == (0.786, 1.0, 1.0)  # (4/7 + 7/7) / 2 this week
    assert o["trend"] == [None] * 7 + [1.0] * 4 + [0.786]
    gym = next(h for h in data["habits"] if h["name"] == "Gym")
    assert gym["asked"] and gym["schedule"] == "every day"
    assert gym["summary"] == "Done Mon to Thu, missed Fri to Sun"
    assert gym["answer"] == {"blockers": ["Social plans", "Slept badly"], "helpers": ["Fixed time slot"], "note": "Mornings worked"}
    read = next(h for h in data["habits"] if h["name"] == "Read")
    assert read["asked"] is False and read["rate"] == 1.0
    assert data["checkin"]["tags"] == ["exams"] and data["last_intent"] is None and data["earlier_weeks"] == []

    payload = report.prompt_payload(data)
    assert payload["overall"]["completion_pct"] == 79 and payload["overall"]["last_week_pct"] == 100
    gp = next(h for h in payload["habits"] if h["name"] == "Gym")
    assert gp["days"].startswith("Mon done, Tue done") and gp["days"].endswith("Sun missed")
    assert gp["completion_pct"] == 57
    assert "Slipped: Weekend drop-off: 4 of 5 weekdays done, 0 of 2 weekend days" in gp["flags"]
    assert payload["checkin"]["week_line"] == "Busy with exams" and "anything_else" not in payload["checkin"]


def test_earlier_check_ins_reach_claude_for_patterns(client, headers, monkeypatch):
    _seed(client, headers, monkeypatch)
    client.put("/api/reviews/2026-11-23/checkin", json={"rating": 4, "tags": ["quiet week"], "week_note": "Calm"}, headers=headers)
    data = report.build_data(WEEK, local(2026, 12, 7, 8, 0))
    assert data["last_intent"] is None
    [earlier] = data["earlier_weeks"]
    assert (earlier["week_number"], earlier["stars"], earlier["tags"], earlier["completion_pct"]) == (48, 4, ["quiet week"], 100)


def test_claude_writes_it_with_opus_high_effort_and_a_fallback(client, headers, monkeypatch, fake_claude):
    gym, _ = _seed(client, headers, monkeypatch)
    reply = json.loads(json.dumps(CLAUDE_REPLY))
    reply["habits"][0]["habit_id"] = gym["id"]
    fake_claude.reply = json.dumps(reply)

    row = report.generate(WEEK, local(2026, 12, 7, 8, 0))
    assert row.report_source == "claude"
    text = row.report_json
    assert text["headline"] == "Strong weekdays, the weekend slipped, again"  # no long dashes in the report
    assert text["habits"] == [{"habit_id": gym["id"], "text": "Gym Mon to Thu, then nothing."}]
    call = fake_claude.last
    assert call["model"] == "claude-opus-5-5"
    assert call["output_config"] == {"effort": "high"}
    assert call["betas"] == ["server-side-fallback-2026-07-01"] and call["fallbacks"] == "default"
    assert call["max_tokens"] == 16000 and fake_claude.options[-1] == {"timeout": 300.0}
    assert "Busy with exams" in fake_claude.last_user_text()


def test_without_ai_the_report_is_numbers_and_his_words(client, headers, monkeypatch, fake_claude):
    _seed(client, headers, monkeypatch)
    client.put("/api/settings", json={"ai_enabled": {"weekly_report": False}}, headers=headers)

    row = report.generate(WEEK, local(2026, 12, 7, 8, 0))
    assert row.report_source == "deterministic" and fake_claude.calls == []
    t = row.report_json
    assert t["headline"] == "79% of your habits done, down 21 points on last week"
    assert t["summary"].endswith("You gave the week 3 of 5 stars and tagged it exams.")
    assert "Busy with exams" not in t["summary"]  # his lines are printed right under the summary already
    # Flags, answers, scores and intentions are on the page already; the plain text adds only the rest.
    assert t["habits"] == [] and t["body_and_mind"] == "" and t["next_week"] == "" and t["patterns"] == ""
    assert t["what_got_in_the_way"] == "Gym: social plans, slept badly."
    assert t["what_worked"] == "Gym: fixed time slot."


def test_pdf_and_endpoints_then_sending_locks_the_check_in(client, headers, monkeypatch, outbox):
    needs_pango()
    _seed(client, headers, monkeypatch)
    freeze(monkeypatch, local(2026, 12, 7, 9, 0))

    assert client.get(f"{REVIEW}/report.pdf", headers=headers).status_code == 404
    d = client.post(f"{REVIEW}/report", json={}, headers=headers).get_json()["data"]
    assert d["has_report"] and d["report_sent_at"] is None and d["completion"] == 0.786 and d["report_headline"]
    pdf = client.get(f"{REVIEW}/report.pdf", headers=headers)
    assert pdf.status_code == 200 and pdf.mimetype == "application/pdf" and pdf.data.startswith(b"%PDF")
    assert 'filename="Pozzy-weekly-report-2026-W49.pdf"' in pdf.headers["Content-Disposition"]
    assert client.get(f"{REVIEW}/report.pdf").status_code == 401

    d = client.post(f"{REVIEW}/report", json={"send": True}, headers=headers).get_json()["data"]
    assert d["report_sent_at"] is not None
    assert [m["subject"] for m in outbox] == [SUBJECT]
    assert outbox[0]["attachments"][0][0] == "Pozzy-weekly-report-2026-W49.pdf"
    assert client.put(f"{REVIEW}/checkin", json={"rating": 5}, headers=headers).status_code == 409
    # Email it again: the stored text, not a new one.
    def no_rewrite(*args, **kwargs):
        raise AssertionError("rewrite: false must not write the report again")

    monkeypatch.setattr(report, "generate", no_rewrite)
    again = client.post(f"{REVIEW}/report", json={"send": True, "rewrite": False}, headers=headers)
    assert again.status_code == 200 and len(outbox) == 2
    archive = client.get("/api/reviews", headers=headers).get_json()["data"]
    assert archive[0]["week_start"] == WEEK.isoformat() and archive[0]["has_report"]


def test_submitted_report_goes_out_monday_8_once(app, client, headers, monkeypatch, outbox):
    needs_pango()
    _seed(client, headers, monkeypatch)

    assert report.run_due(local(2026, 12, 7, 7, 59)) == "nothing due"
    assert report.run_due(local(2026, 12, 7, 8, 0)) == "week 49: report emailed (deterministic)"
    assert [m["subject"] for m in outbox] == [SUBJECT]
    assert outbox[0]["text"].startswith("79% of your habits done, down 21 points on last week")
    assert "The full report is attached as a PDF." in outbox[0]["text"]
    assert report.run_due(local(2026, 12, 7, 8, 15)) == "nothing due"
    assert len(outbox) == 1 and _row().report_email_id == "msg_1"

    monkeypatch.setattr(report_job, "now_fn", lambda: local(2026, 12, 7, 8, 30))
    assert report_job.run(app) == "nothing due"
    assert db.session.scalar(select(JobRun).where(JobRun.name == "weekly_report")).ok


def test_late_submit_goes_out_on_the_next_run(client, headers, monkeypatch, outbox):
    needs_pango()
    _seed(client, headers, monkeypatch, checkin="draft")
    assert report.run_due(local(2026, 12, 8, 10, 0)) == "nothing due"
    freeze(monkeypatch, local(2026, 12, 8, 10, 5))
    client.put(f"{REVIEW}/checkin", json={"submit": True}, headers=headers)
    assert report.run_due(local(2026, 12, 8, 10, 15)) == "week 49: report emailed (deterministic)"
    assert outbox[0]["subject"] == SUBJECT


def test_no_check_in_waits_for_the_wednesday_cutoff(client, headers, monkeypatch, outbox):
    needs_pango()
    _seed(client, headers, monkeypatch, checkin=None)
    assert report.run_due(local(2026, 12, 7, 8, 0)) == "nothing due"
    assert report.run_due(local(2026, 12, 9, 19, 59)) == "nothing due"
    assert report.run_due(local(2026, 12, 9, 20, 0)) == "week 49: report emailed (deterministic, no check-in)"
    assert outbox[0]["subject"] == SUBJECT + " (no check-in)"
    assert "There was no check-in this week" in _row().report_json["summary"]


def test_failed_email_is_retried_without_a_second_claude_call(client, headers, monkeypatch, fake_claude):
    needs_pango()
    gym, _ = _seed(client, headers, monkeypatch)
    reply = json.loads(json.dumps(CLAUDE_REPLY))
    reply["habits"][0]["habit_id"] = gym["id"]
    fake_claude.reply = json.dumps(reply)
    attempts = []

    def flaky(subject, text, html=None, attachments=None):
        attempts.append(subject)
        if len(attempts) == 1:
            raise email_send.EmailSendError("Resend answered 500")
        return "msg_ok"

    monkeypatch.setattr(email_send, "send_to_owner", flaky)
    with pytest.raises(email_send.EmailSendError):
        report.run_due(local(2026, 12, 7, 8, 0))
    assert _row().report_sent_at is None and _row().report_generated_at is not None
    assert report.run_due(local(2026, 12, 7, 8, 15)) == "week 49: report emailed (claude)"
    assert len(fake_claude.calls) == 1 and len(attempts) == 2


def test_email_off_keeps_the_report_and_still_locks(client, headers, monkeypatch, outbox):
    _seed(client, headers, monkeypatch)
    client.put("/api/settings", json={"weekly_report_email": False}, headers=headers)
    assert report.run_due(local(2026, 12, 7, 8, 0)) == "week 49: report kept, email is off (deterministic)"
    row = _row()
    assert outbox == [] and row.report_sent_at is not None and row.report_email_id is None


def test_checkin_open_job_creates_the_week_once(app, client, headers, monkeypatch):
    _habit(client, headers, ask_in_review=True)
    monkeypatch.setattr(weekly_checkin_open, "now_fn", lambda: local(2026, 12, 6, 20, 0))
    assert weekly_checkin_open.run(app) == "check-in open for week 49 (1 habits to ask about)"
    assert weekly_checkin_open.run(app) == "check-in for week 49 was already open (1 habits to ask about)"
    assert db.session.scalar(select(func.count()).select_from(WeeklyReview)) == 1


def test_own_report_email_is_filed_without_claude(app, monkeypatch):
    app.config["REPORT_EMAIL_FROM"] = "Pozzy <onboarding@resend.dev>"
    item = {"from_email": "onboarding@resend.dev", "subject": SUBJECT}
    assert mail_classify.is_own_report(item)
    assert not mail_classify.is_own_report({**item, "from_email": "someone@resend.dev"})
    assert not mail_classify.is_own_report({**item, "subject": "Re: dinner"})

    emails = [SimpleNamespace(id="a"), SimpleNamespace(id="b")]
    batch = [
        {"id": "a", "account_label": "Personal", "from_name": "Pozzy", "snippet": "", **item},
        {"id": "b", "account_label": "Personal", "from_name": "Friend", "from_email": "friend@gmail.com", "subject": "Dinner?", "snippet": ""},
    ]
    monkeypatch.setattr(mail_classify, "build_batch", lambda es: batch)
    sent_to_claude = []
    monkeypatch.setattr(mail_classify, "call_claude", lambda b: sent_to_claude.append([i["id"] for i in b]) or {})
    applied = {}
    monkeypatch.setattr(mail_classify, "apply_result", lambda email, it, classifier, area_ids, when: applied.__setitem__(email.id, (it["category"], it["priority"], classifier)))
    mail_classify.classify_batch(emails)
    assert sent_to_claude == [["b"]]
    assert applied["a"] == ("notification", 4, "rules")


def _locked_in(client, headers, start):
    run = _habit(client, headers, name="Run", icon="run")
    gym = _habit(client, headers, name="Gym workout", icon="barbell")
    physio = _habit(client, headers, name="Physio", icon="stretch")
    res = client.post("/api/training/plans", json={
        "start_date": start.isoformat(), "goal_time_s": 6600,
        "habits": {"run": run["id"], "gym": gym["id"], "physio": physio["id"]},
    }, headers=headers)
    assert res.status_code == 201, res.get_json()
    week = client.get(f"/api/training/week?week_start={start.isoformat()}", headers=headers).get_json()["data"]
    return [s for d in week["days"] for s in d["sessions"]]


def test_locked_in_block_numbers_prompt_pdf_and_email(client, headers, monkeypatch, outbox):
    freeze(monkeypatch, local(2026, 12, 6, 20, 0))
    sessions = _locked_in(client, headers, WEEK)
    by_title = {s["title"]: s for s in sessions}
    # Wednesday's easy run done on Thursday; the long run with a sore knee; Saturday's physio skipped.
    assert client.post("/api/training/runs", json={"date": "2026-12-03", "distance_m": 4100, "duration_s": 1500, "effort": 4, "knee_pain": 1}, headers=headers).status_code == 201
    assert client.post("/api/training/runs", json={"date": "2026-12-06", "distance_m": 5000, "duration_s": 1900, "effort": 6, "knee_pain": 5}, headers=headers).status_code == 201
    for title in ("Push", "Pull", "Full body"):
        assert client.put(f"/api/training/sessions/{by_title[title]['id']}/status", json={"status": "done"}, headers=headers).status_code == 200
    physio = [s for s in sessions if s["kind"] == "physio"]
    assert client.put(f"/api/training/sessions/{physio[0]['id']}/status", json={"status": "done"}, headers=headers).status_code == 200
    assert client.put(f"/api/training/sessions/{physio[1]['id']}/status", json={"status": "skipped", "note": "Hungover"}, headers=headers).status_code == 200

    data = report.build_data(WEEK, local(2026, 12, 7, 8, 0))
    t = data["training"]
    assert (t["week"], t["weeks_total"], t["km_planned"], t["km_done"], t["knee_max"]) == (1, 13, 9, 9.1, 5)
    assert t["kinds"]["run"] == {"done": 2, "total": 2, "skipped": 0, "missed": 0}
    assert t["kinds"]["physio"] == {"done": 1, "total": 2, "skipped": 1, "missed": 0}
    assert t["long"]["done_m"] == 5000 and t["long"]["status"] == "done"
    assert t["moved"] == [{"title": "Easy run", "from": "Wed 2 Dec", "to": "Thu 3 Dec"}]
    assert t["skipped"][0]["note"] == "Hungover"
    assert t["next_test"]["title"] == "5 km test" and t["next_week"]["week"] == 2

    p = report.prompt_payload(data)["training"]
    assert p["plan_week"] == "1 of 13" and p["highest_knee_pain"] == 5 and p["goal"] == "1:50:00"
    assert p["runs"][1] == {"day": "Sun", "counted_for": "Long run", "km": "5", "time": "31:40", "pace_per_km": "6:20", "effort_1_to_10": 6, "knee_pain_0_to_10": 5}
    assert p["skipped"] == ['Physio on Sat ("Hungover")']
    view = report.training_view(t)
    assert view["title"] == "Project Locked In · week 1 of 13"
    assert view["tiles"][0] == ("Sessions", "6/7", "Runs 2/2 · Gym 3/3 · Physio 1/2")
    assert view["runs"][1]["knee_high"] and not view["runs"][0]["knee_high"]
    assert view["pred_line"] == "The 5 km test on Sun 27 Dec sets the prediction and the paces."
    assert report.fallback_text(data)["training"] == ""

    row = report.generate(WEEK, local(2026, 12, 7, 8, 0))
    assert "Project Locked In week 1 of 13: 9.1 of 9 km run, 6 of 7 sessions done." in report.email_body(row)
    try:
        report_pdf.html_to_pdf("<p>x</p>")
    except report_pdf.PdfUnavailable:
        return
    assert report.render(row).startswith(b"%PDF")


def test_locked_in_preview_the_week_before_it_starts(client, headers, monkeypatch):
    freeze(monkeypatch, local(2026, 12, 6, 20, 0))
    _locked_in(client, headers, WEEK + timedelta(days=7))
    t = report.build_data(WEEK, local(2026, 12, 7, 8, 0))["training"]
    assert t["starts"] == "2026-12-07" and t["next_week"]["km_planned"] == 9
    view = report.training_view(t)
    assert view["upcoming"] and view["title"] == "Project Locked In starts Mon 7 Dec"
    assert view["next_line"] == "Week 1: 9 km, long run 5 km on Sun."
    assert report.prompt_payload({**report.build_data(WEEK, local(2026, 12, 7, 8, 0))})["training"]["first_week"]["km_planned"] == 9
    # Two weeks ahead of the plan there is no block.
    assert report.build_data(WEEK - timedelta(days=7), local(2026, 12, 7, 8, 0))["training"] is None
