"""Week flags for the check-in (plan 0c): services/week_patterns.py on hand-built habits."""
from datetime import date, timedelta

from app.models import Tracker, TrackerEntry
from app.services import week_patterns as wp

WEEK = date(2026, 11, 30)  # Monday; the week ends Sunday 6 Dec
SUNDAY = WEEK + timedelta(days=6)
MONDAY_AFTER = WEEK + timedelta(days=7)


def habit(**kw) -> Tracker:
    base = dict(name="Gym", type="daily_bool", target_value=1, target_period="day", schedule="daily", schedule_days=None, schedule_n=None)
    base.update(kw)
    return Tracker(**base)


def done(*days, value=1.0) -> dict:
    return {d: TrackerEntry(date=d, value=value, status="done") for d in days}


def skipped(day, note=None) -> dict:
    return {day: TrackerEntry(date=day, value=0, status="skipped", note=note)}


def span(start: date, n: int) -> list[date]:
    return [start + timedelta(days=i) for i in range(n)]


def codes(result) -> list[str]:
    return [f["code"] for f in result["flags"]]


def text(result, code) -> str:
    return next(f["text"] for f in result["flags"] if f["code"] == code)


def test_weekend_dropoff_after_four_perfect_weeks():
    """Wouter's example: gym Monday to Thursday, nothing Friday to Sunday."""
    gym = habit()
    entries = done(*span(WEEK - timedelta(days=28), 28), *span(WEEK, 4))
    r = wp.analyse(gym, entries, WEEK, MONDAY_AFTER)

    assert [c["state"] for c in r["days"]] == ["done"] * 4 + ["missed"] * 3
    assert r["summary"] == "Done Mon to Thu, missed Fri to Sun"
    assert (r["done"], r["due"], r["rate"], r["avg_4w"]) == (4, 7, 0.571, 1.0)
    assert codes(r) == ["missed_days", "miss_run", "weekend_dropoff", "below_average", "streak_ended", "streak_record"]
    assert text(r, "missed_days") == "Missed 3 of 7 due days (Fri to Sun)"
    assert text(r, "miss_run") == "3 misses in a row (Fri to Sun)"
    assert text(r, "weekend_dropoff") == "Weekend drop-off: 4 of 5 weekdays done, 0 of 2 weekend days"
    assert text(r, "below_average") == "57% this week against 100% over the last 4 weeks"
    assert text(r, "streak_ended") == "Streak of 32 days ended on Fri"
    # The run reached 32 before it broke: a record, and that went well too.
    assert text(r, "streak_record") == "New best streak: 32 days"
    assert (r["streak"], r["best_streak"]) == (0, 32)
    assert all(f["kind"] == "slipped" for f in r["flags"][:5]) and r["flags"][5]["kind"] == "went_well"


def test_sunday_evening_leaves_today_open():
    gym = habit()
    entries = done(*span(WEEK - timedelta(days=28), 28), *span(WEEK, 4))
    r = wp.analyse(gym, entries, WEEK, SUNDAY)

    assert [c["state"] for c in r["days"]][-1] == "open"
    assert r["summary"] == "Done Mon to Thu, missed Fri and Sat, Sun still open"
    assert text(r, "missed_days") == "Missed 2 of 7 due days (Fri and Sat)"
    assert text(r, "miss_run") == "2 misses in a row (Fri and Sat)"
    assert text(r, "weekend_dropoff") == "Weekend drop-off: 4 of 5 weekdays done, 0 of 2 weekend days"
    assert r["rate"] == round(4 / 6, 3)  # the open Sunday is not counted yet


def test_weekly_target_missed_and_streak_of_weeks_ended():
    sauna = habit(name="Sauna", type="weekly_count", target_value=3, target_period="week")
    prior = [WEEK - timedelta(days=7 * k) + timedelta(days=d) for k in (1, 2, 3) for d in (0, 2, 4)]
    entries = done(*prior, WEEK + timedelta(days=1))
    r = wp.analyse(sauna, entries, WEEK, MONDAY_AFTER)

    assert [c["state"] for c in r["days"]] == ["off", "done", "off", "off", "off", "off", "off"]
    assert r["summary"] == "1 of 3 this week (Tue)"
    assert (r["done"], r["due"]) == (1.0, 3)
    assert codes(r) == ["target_missed", "below_average", "streak_ended"]
    assert text(r, "target_missed") == "Week target missed: 1 of 3"
    assert text(r, "streak_ended") == "Streak of 3 weeks ended"


def test_weekly_streak_on_sunday_ends_tonight():
    sauna = habit(name="Sauna", type="weekly_count", target_value=1, target_period="week")
    entries = done(WEEK - timedelta(days=7), WEEK - timedelta(days=14))
    r = wp.analyse(sauna, entries, WEEK, SUNDAY)
    assert text(r, "streak_ended") == "Streak of 2 weeks ends tonight unless you do it"


def test_perfect_week_on_set_weekdays_is_best_in_six_weeks():
    mon_wed_fri = 0b0010101
    run = habit(name="Run", schedule="weekdays", schedule_days=mon_wed_fri)
    prior_mondays = [WEEK - timedelta(days=7 * k) for k in range(1, 6)]
    entries = done(*prior_mondays, WEEK, WEEK + timedelta(days=2), WEEK + timedelta(days=4))
    r = wp.analyse(run, entries, WEEK, MONDAY_AFTER)

    assert [c["state"] for c in r["days"]] == ["done", "off", "done", "off", "done", "off", "off"]
    assert r["summary"] == "Done Mon, Wed and Fri"
    assert codes(r) == ["perfect_week", "above_average", "best_in_8"]
    assert text(r, "perfect_week") == "Every due day done (3 of 3)"
    assert text(r, "above_average") == "100% this week against 33% over the last 4 weeks"
    assert text(r, "best_in_8") == "Best week in 6 weeks"


def test_skips_are_never_misses_and_notes_come_along():
    gym = habit()
    entries = {**done(*span(WEEK, 5), SUNDAY), **skipped(WEEK + timedelta(days=5), note="Ill")}
    r = wp.analyse(gym, entries, WEEK, MONDAY_AFTER)

    assert [c["state"] for c in r["days"]][5] == "skipped"
    assert r["summary"] == "Done Mon to Fri and Sun, skipped Sat"
    assert codes(r) == ["perfect_week"]
    assert text(r, "perfect_week") == "Every due day done (6 of 6)"
    assert r["notes"] == [{"date": "2026-12-05", "weekday": "Sat", "state": "skipped", "note": "Ill"}]
    assert r["avg_4w"] is None  # no earlier weeks, no average flags


def test_new_habit_ignores_days_before_it_started():
    gym = habit()
    entries = done(WEEK + timedelta(days=2), WEEK + timedelta(days=3))
    r = wp.analyse(gym, entries, WEEK, MONDAY_AFTER)
    assert [c["state"] for c in r["days"]][:2] == ["before_start", "before_start"]
    assert (r["done"], r["due"]) == (2, 5)


def test_entries_after_the_week_do_not_change_it():
    gym = habit()
    entries = done(*span(WEEK, 7))
    later = done(*span(WEEK, 7), MONDAY_AFTER + timedelta(days=3))
    a = wp.analyse(gym, entries, WEEK, MONDAY_AFTER + timedelta(days=5))
    b = wp.analyse(gym, later, WEEK, MONDAY_AFTER + timedelta(days=5))
    assert a == b


def test_nothing_due_and_overall_rate():
    gym = habit(schedule="weekdays", schedule_days=0b0000001)  # Mondays only
    r = wp.analyse(gym, {}, WEEK + timedelta(days=7), WEEK + timedelta(days=7))
    assert r["summary"] == "Mon still open"
    assert wp.describe(gym, [{"state": "off", "weekday": n, "value": None} for n in wp.WEEKDAY_NAMES]) == "Not due this week"
    assert wp.overall_rate([{"rate": 1.0}, {"rate": 0.5}, {"rate": None}]) == 0.75
    assert wp.overall_rate([{"rate": None}]) is None
