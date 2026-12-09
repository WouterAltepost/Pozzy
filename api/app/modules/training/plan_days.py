"""Which days a habit is due while a training plan drives it (plan 0d).

Between a plan's start and its race day a habit linked to the plan is due exactly on the
days that hold one of its sessions; outside that range the habit's own schedule applies, so
its history before the plan never changes. trackers.service.is_due asks `for_tracker` first.

is_due runs inside loops over every day of a habit's life, so the sessions are read once per
app context (one request, one job run) and kept on flask.g. Every write to sessions calls
`invalidate`. Only imports models, so the trackers service can import it without a cycle.
"""
from datetime import date

from flask import g, has_app_context
from sqlalchemy import select

from ...extensions import db
from ...models import TrainingPlan, TrainingSession

_KEY = "_pozzy_plan_days"


class PlanDays:
    __slots__ = ("ranges", "by_date", "plan_name", "race_date")

    def __init__(self):
        self.ranges: set[tuple[date, date]] = set()
        self.by_date: dict[date, list[dict]] = {}
        self.plan_name: str | None = None
        self.race_date: date | None = None

    def covers(self, day: date) -> bool:
        return any(lo <= day <= hi for lo, hi in self.ranges)


def _load() -> dict:
    stmt = (
        select(
            TrainingSession.tracker_id, TrainingSession.date, TrainingSession.id, TrainingSession.kind,
            TrainingSession.category, TrainingSession.title, TrainingSession.detail,
            TrainingPlan.name, TrainingPlan.start_date, TrainingPlan.race_date,
        )
        .join(TrainingPlan, TrainingPlan.id == TrainingSession.plan_id)
        .where(TrainingSession.tracker_id.is_not(None))
        .order_by(TrainingSession.date, TrainingSession.position)
    )
    out: dict = {}
    for tid, day, sid, kind, category, title, detail, name, start, race in db.session.execute(stmt).all():
        pd = out.setdefault(tid, PlanDays())
        pd.ranges.add((start, race))
        if pd.race_date is None or race > pd.race_date:
            pd.race_date, pd.plan_name = race, name
        pd.by_date.setdefault(day, []).append({"id": str(sid), "kind": kind, "category": category, "title": title, "detail": detail})
    return out


def for_tracker(tracker_id) -> PlanDays | None:
    """The plan days of one habit, or None when no plan has ever linked it."""
    if not has_app_context():
        return None  # no database without an app: pure callers (week_patterns tests) see no plan
    cache = getattr(g, _KEY, None)
    if cache is None:
        cache = _load()
        setattr(g, _KEY, cache)
    return cache.get(tracker_id)


def invalidate() -> None:
    if has_app_context():
        g.pop(_KEY, None)
