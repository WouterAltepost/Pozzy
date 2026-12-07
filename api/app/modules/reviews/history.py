"""Reading weeks back (plan 0c, History): the archive list and a habit's "Why" section.

The archive is one row per week with what the list shows; the PDF itself comes from
`GET /api/reviews/<week>/report.pdf`. A habit's reasons are the counts of his "got in the
way" and "helped" answers, the weeks he wrote something, and a run of recent weeks with
their completion, stars, tags and answers, so a dip in the chart explains itself.
"""
from datetime import date, datetime, timedelta

from sqlalchemy import select

from ...extensions import db
from ...models import ReviewHabitAnswer, Tracker, WeeklyReview
from ...services import week_patterns
from ...utils import dates
from ..trackers import service as trackers
from .checkin import BLOCKERS, HELPERS, status
from .report import range_label

RECENT_WEEKS = 13  # "last 3 months" in the Why section
BLOCKER_LABELS = dict(BLOCKERS)
HELPER_LABELS = dict(HELPERS)


def archive_row(row: WeeklyReview, now: datetime) -> dict:
    """What the archive list shows for one week. `finalized` and `has_reflection` describe
    rows from the v1 review (plan 6.11), which have a reflection instead of a report."""
    stats = row.stats_json or {}
    return {
        "id": str(row.id),
        "week_start": row.week_start.isoformat(),
        "week_number": row.week_start.isocalendar().week,
        "range_label": range_label(row.week_start),
        "status": status(row.week_start, row, now),
        "rating": row.rating,
        "tags": list(row.tags or []),
        "week_note": row.week_note,
        "intent_next": row.intent_next,
        "completion": (stats.get("overall") or {}).get("rate") if stats.get("version") == 2 else None,
        "submitted_at": dates.iso(row.checkin_submitted_at),
        "has_report": bool(row.report_json),
        "report_headline": (row.report_json or {}).get("headline"),
        "report_source": row.report_source,
        "report_sent_at": dates.iso(row.report_sent_at),
        "finalized": row.finalized,
        "has_reflection": bool(row.reflection),
    }


def archive(now: datetime | None = None, limit: int = 104) -> list[dict]:
    now = now or dates.now_utc()
    rows = db.session.scalars(select(WeeklyReview).order_by(WeeklyReview.week_start.desc()).limit(limit)).all()
    return [archive_row(r, now) for r in rows]


def intention(now: datetime | None = None) -> dict | None:
    """The one thing he planned for the running week (last week's `intent_next`)."""
    now = now or dates.now_utc()
    this_week = dates.week_start_of(dates.today_local(now))
    row = db.session.scalar(select(WeeklyReview).where(WeeklyReview.week_start == this_week - timedelta(days=7)))
    if row is None or not row.intent_next:
        return None
    return {"week_start": this_week.isoformat(), "text": row.intent_next}


def _labelled(codes, labels: dict) -> list[dict]:
    return [{"code": c, "label": labels.get(c, c)} for c in codes or []]


def _counts(answers: list[ReviewHabitAnswer]) -> dict:
    def tally(key: str, order: tuple) -> list[dict]:
        counts: dict[str, int] = {}
        for a in answers:
            for code in getattr(a, key) or []:
                counts[code] = counts.get(code, 0) + 1
        rank = {c: i for i, (c, _) in enumerate(order)}
        labels = dict(order)
        ranked = sorted(counts, key=lambda c: (-counts[c], rank.get(c, len(rank))))
        return [{"code": c, "label": labels.get(c, c), "count": counts[c]} for c in ranked]

    return {
        "weeks_answered": len(answers),
        "blockers": tally("blockers", BLOCKERS),
        "helpers": tally("helpers", HELPERS),
    }


def _tally(tracker: Tracker, by_date: dict, week_start: date, today: date, origin: date) -> dict:
    """Completion of one week as the check-in card counts it: done of due days (open days
    count as due), or the week total against the target for a week habit."""
    rate = week_patterns.week_rate(tracker, by_date, week_start, today, origin)
    if trackers.is_weekly(tracker):
        done = trackers._week_sum(by_date, week_start)
        due = tracker.target_value or 1
    else:
        states = [c["state"] for c in week_patterns.day_states(tracker, by_date, week_start, today, origin)]
        done = states.count("done")
        due = done + states.count("missed") + states.count("open")
    return {"rate": round(rate, 3) if rate is not None else None, "done": done, "due": due}


def _has_words(a: ReviewHabitAnswer) -> bool:
    return bool(a.blockers or a.helpers or (a.note or "").strip())


def habit_reasons(tracker: Tracker, weeks: int = 12, now: datetime | None = None) -> dict:
    """`GET /api/trackers/<id>/reasons`: everything the habit page's Why section shows."""
    now = now or dates.now_utc()
    today = dates.today_local(now)
    this_week = dates.week_start_of(today)
    by_date = trackers.entries_between([tracker.id], date(1970, 1, 1), today).get(tracker.id, {})
    origin = trackers._first_day(tracker, by_date, today)

    answers = [
        a for a in db.session.scalars(
            select(ReviewHabitAnswer).where(ReviewHabitAnswer.tracker_id == tracker.id).order_by(ReviewHabitAnswer.week_start.desc())
        ).all()
        if _has_words(a)
    ]
    by_week = {a.week_start: a for a in answers}

    # The chart: the last `weeks` weeks up to the running one, from the week the habit started.
    chart_weeks = [this_week - timedelta(days=7 * k) for k in range(weeks - 1, -1, -1)]
    chart_weeks = [w for w in chart_weeks if w + timedelta(days=6) >= origin] or [this_week]

    wanted = set(chart_weeks) | set(by_week)
    reviews = {
        r.week_start: r
        for r in db.session.scalars(select(WeeklyReview).where(WeeklyReview.week_start.in_(wanted))).all()
    } if wanted else {}

    def week_item(week: date) -> dict:
        review = reviews.get(week)
        answer = by_week.get(week)
        return {
            "week_start": week.isoformat(),
            "week_number": week.isocalendar().week,
            "range_label": range_label(week),
            "current": week == this_week,
            **_tally(tracker, {d: e for d, e in by_date.items() if d <= week + timedelta(days=6)}, week, today, origin),
            "rating": review.rating if review else None,
            "tags": list(review.tags or []) if review else [],
            "checked_in": bool(review and review.checkin_submitted_at),
            "has_report": bool(review and review.report_json),
            "flags": list(answer.flags or []) if answer else [],
            "blockers": _labelled(answer.blockers, BLOCKER_LABELS) if answer else [],
            "helpers": _labelled(answer.helpers, HELPER_LABELS) if answer else [],
            "note": answer.note if answer else None,
        }

    recent_from = this_week - timedelta(days=7 * RECENT_WEEKS)
    return {
        "tracker_id": str(tracker.id),
        "asked": bool(tracker.ask_in_review),
        "counts": {
            "recent": {"since": recent_from.isoformat(), **_counts([a for a in answers if a.week_start >= recent_from])},
            "all": {"since": answers[-1].week_start.isoformat() if answers else None, **_counts(answers)},
        },
        "weeks": [week_item(w) for w in chart_weeks],
        "answers": [week_item(a.week_start) for a in answers],
    }
