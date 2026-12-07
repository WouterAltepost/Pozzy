"""weekly_checkin_open: Sunday 20:00. Opens the week's check-in (plan 0c).

Creates the week's weekly_reviews row so the archive shows the week. The iPhone shows the
check-in as a card on Today from 20:00 by itself (GET /api/reviews/checkin); from I3 this
job also sends the push. Idempotent: an existing row is left as it is.
"""
from ..utils.dates import app_tz, now_utc, week_start_of
from ._runner import run_job

now_fn = now_utc


def run(app) -> str:
    def work():
        from ..extensions import db
        from ..models import WeeklyReview
        from ..modules.reviews import checkin

        week = week_start_of(now_fn().astimezone(app_tz()).date())
        number = week.isocalendar().week
        habits = len(checkin.asked_trackers())
        if checkin.get_review(week) is not None:
            return f"check-in for week {number} was already open ({habits} habits to ask about)"
        db.session.add(WeeklyReview(week_start=week))
        db.session.commit()
        return f"check-in open for week {number} ({habits} habits to ask about)"

    return run_job(app, "weekly_checkin_open", work)
