"""Weekly review rows (plan 0c). The check-in lives in `checkin.py`, the report in `report.py`,
the archive and the habit Why section in `history.py`. The old review's generate, edit and
finalize code went with the web minimum of R1 (2026-12-07); its rows keep their reflection.
"""
from datetime import date

from sqlalchemy import select

from ...extensions import db
from ...models import WeeklyReview
from ...utils.dates import week_start_of


def get_review(week_start: date) -> WeeklyReview | None:
    return db.session.scalar(select(WeeklyReview).where(WeeklyReview.week_start == week_start_of(week_start)))
