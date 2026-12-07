from app import scheduler as sched
from app.extensions import scheduler


def test_scheduler_not_started_in_tests(app):
    assert scheduler.running is False
    assert sched.scheduler_enabled(app) is False


def test_register_jobs_lists_every_job_from_jobs_md(app):
    ids = sched.register_jobs(app)
    expected = {"calendar_sync", "mail_sync_and_classify", "three_do_rollover", "deadline_urgency", "daily_briefing", "weekly_checkin_open", "weekly_report", "ai_cost_rollup", "habit_reminders"}
    assert set(ids) == expected
    assert {j.id for j in scheduler.get_jobs()} == expected
    briefing = scheduler.get_job("daily_briefing")
    assert str(briefing.trigger).startswith("cron[")
    # APScheduler counts day-of-week 0 as Monday; the check-in job must fire on Sunday 20:00.
    from datetime import datetime
    from zoneinfo import ZoneInfo

    monday = datetime(2026, 12, 7, 9, 0, tzinfo=ZoneInfo("Europe/Amsterdam"))
    fire = scheduler.get_job("weekly_checkin_open").trigger.get_next_fire_time(None, monday)
    assert (fire.strftime("%A"), fire.hour, fire.minute) == ("Sunday", 20, 0)
    # Registering twice replaces instead of duplicating.
    sched.register_jobs(app)
    assert len(scheduler.get_jobs()) == len(expected)
    for j in scheduler.get_jobs():
        scheduler.remove_job(j.id)
    assert scheduler.running is False


def test_briefing_cron_follows_settings(app, client, token_factory):
    from conftest import bearer

    client.put("/api/settings", json={"briefing_time": "06:30"}, headers=bearer(token_factory()))
    assert sched._briefing_cron(app) == "30 6 * * *"


def test_start_guard(app, monkeypatch):
    monkeypatch.setattr(sched, "_started", True)
    assert sched.start_scheduler(app) is False


def test_health_reports_scheduler(client):
    data = client.get("/api/health").get_json()["data"]
    assert data["scheduler"]["running"] is False
    assert isinstance(data["scheduler"]["jobs"], list)


def test_postgres_engine_disables_prepared_statements():
    from app.config import build_config

    cfg = build_config({"DATABASE_URL": "postgresql://u:p@h:6543/db", "SUPABASE_URL": "x", "SUPABASE_JWT_SECRET": "x", "SECRET_KEY": "x", "TZ": "UTC"})
    assert cfg["SQLALCHEMY_ENGINE_OPTIONS"]["connect_args"] == {"prepare_threshold": None}
    cfg = build_config({"DATABASE_URL": "sqlite:///:memory:", "SUPABASE_URL": "x", "SUPABASE_JWT_SECRET": "x", "SECRET_KEY": "x", "TZ": "UTC"})
    assert "connect_args" not in cfg["SQLALCHEMY_ENGINE_OPTIONS"]
