"""The Sunday check-in (plan 0c): what the form shows, saving drafts and submitting.

A week's check-in opens Sunday 20:00 local and stays open until its report is sent:
Monday 08:00 when submitted, right after a later submit, or at the Wednesday 20:00
cutoff without the check-in. Answers can be saved any time before the report is sent.
Only habits with `ask_in_review` get a card.
"""
from datetime import date, datetime, time, timedelta

from sqlalchemy import select

from ...extensions import db
from ...models import ReviewHabitAnswer, Tracker, WeeklyReview
from ...services import week_patterns
from ...utils import dates
from ...utils.validation import (
    ValidationError,
    parse_bool,
    parse_enum,
    parse_int,
    parse_str,
    parse_tags,
    parse_uuid,
)
from ..trackers import service as trackers
from .report import range_label

BLOCKERS = (
    ("busy_study", "Busy with study"),
    ("busy_work", "Busy with work"),
    ("low_energy", "Low energy"),
    ("slept_badly", "Slept badly"),
    ("sick", "Sick or injured"),
    ("travel", "Travel"),
    ("social", "Social plans"),
    ("weather", "Weather"),
    ("forgot", "Forgot"),
    ("no_set_time", "No set time"),
    ("chose_rest", "Chose to rest"),
    ("other", "Other"),
)
HELPERS = (
    ("fixed_slot", "Fixed time slot"),
    ("planned_ahead", "Planned ahead"),
    ("good_energy", "Good energy"),
    ("slept_well", "Slept well"),
    ("with_someone", "Did it with someone"),
    ("goal", "Working towards something"),
    ("routine", "Routine now"),
    ("quiet_week", "Quiet week"),
    ("other", "Other"),
)
DEFAULT_TAGS = ("exams", "deadlines", "busy at work", "travel", "holiday", "sick", "social week", "family", "going out", "quiet week")
INTENT_KEPT = ("yes", "partly", "no")
SCORE_FIELDS = ("rating", "energy", "sleep", "stress", "mood")
TEXT_FIELDS = {"week_note": 1000, "weekend_note": 1000, "intent_next": 300, "other_note": 2000}
MAX_TAGS, MAX_TAG_LEN = 12, 30
OPEN_TIME = time(20, 0)  # Sunday 20:00 local
CLOSE_DAYS = 9           # Wednesday after the week, also 20:00


class CheckinLocked(Exception):
    """The week's report has been sent; the check-in is read-only."""


def opens_at(week_start: date) -> datetime:
    return datetime.combine(week_start + timedelta(days=6), OPEN_TIME, tzinfo=dates.app_tz())


def closes_at(week_start: date) -> datetime:
    return datetime.combine(week_start + timedelta(days=CLOSE_DAYS), OPEN_TIME, tzinfo=dates.app_tz())


def get_review(week_start: date) -> WeeklyReview | None:
    return db.session.scalar(select(WeeklyReview).where(WeeklyReview.week_start == week_start))


def status(week_start: date, row: WeeklyReview | None, now: datetime) -> str:
    """upcoming, open, submitted, closed (cutoff passed, report not out yet) or sent."""
    if row is not None and row.report_sent_at is not None:
        return "sent"
    if row is not None and row.checkin_submitted_at is not None:
        return "submitted"
    if now >= closes_at(week_start):
        return "closed"
    return "open" if now >= opens_at(week_start) else "upcoming"


def active_week(now: datetime | None = None) -> date | None:
    """The week a check-in card should show for now: this week from Sunday 20:00, else last
    week until its report is sent or the Wednesday cutoff passes. None in between."""
    now = now or dates.now_utc()
    this_week = dates.week_start_of(now.astimezone(dates.app_tz()).date())
    if now >= opens_at(this_week):
        return this_week
    last_week = this_week - timedelta(days=7)
    row = get_review(last_week)
    if now < closes_at(last_week) and not (row is not None and row.report_sent_at is not None):
        return last_week
    return None


def asked_trackers() -> list[Tracker]:
    return [t for t in trackers.list_trackers() if t.ask_in_review]


def _analyses(week_start: date, tracker_list: list[Tracker], today: date) -> dict:
    if not tracker_list:
        return {}
    history = trackers.entries_between([t.id for t in tracker_list], date(1970, 1, 1), week_start + timedelta(days=6))
    return {t.id: week_patterns.analyse(t, history.get(t.id, {}), week_start, today) for t in tracker_list}


def _tag_suggestions() -> list[str]:
    """Default tags first, then every other tag used before, most used first."""
    counts: dict[str, int] = {}
    for tags in db.session.scalars(select(WeeklyReview.tags).where(WeeklyReview.tags.is_not(None))).all():
        for tag in tags or []:
            counts[tag] = counts.get(tag, 0) + 1
    used = sorted((t for t in counts if t not in DEFAULT_TAGS), key=lambda t: (-counts[t], t))
    return list(DEFAULT_TAGS) + used


def _started(week_start: date, row: WeeklyReview | None) -> bool:
    """Anything filled in yet, so the Today card can say Continue instead of Start."""
    if row is not None:
        filled = [getattr(row, k) for k in (*SCORE_FIELDS, *TEXT_FIELDS, "intent_kept")]
        if any(v is not None for v in filled) or row.tags:
            return True
    return db.session.scalar(select(ReviewHabitAnswer.id).where(ReviewHabitAnswer.week_start == week_start).limit(1)) is not None


def summary(week_start: date, now: datetime | None = None) -> dict:
    """Small payload for the Today card."""
    now = now or dates.now_utc()
    row = get_review(week_start)
    return {
        "week_start": week_start.isoformat(),
        "week_number": week_start.isocalendar().week,
        "range_label": range_label(week_start),
        "status": status(week_start, row, now),
        "opens_at": opens_at(week_start).isoformat(),
        "closes_at": closes_at(week_start).isoformat(),
        "submitted_at": dates.iso(row.checkin_submitted_at) if row else None,
        "started": _started(week_start, row),
        "habit_count": len(asked_trackers()),
    }


def payload(week_start: date, now: datetime | None = None) -> dict:
    """Everything the check-in form shows for one week."""
    now = now or dates.now_utc()
    today = dates.today_local(now)
    row = get_review(week_start)
    previous = get_review(week_start - timedelta(days=7))
    active = trackers.list_trackers()
    analyses = _analyses(week_start, active, today)
    answers = {a.tracker_id: a for a in db.session.scalars(select(ReviewHabitAnswer).where(ReviewHabitAnswer.week_start == week_start)).all()}
    habits = []
    for t in active:
        if not t.ask_in_review:
            continue
        answer = answers.get(t.id)
        habits.append({"tracker": t.to_dict(), **analyses[t.id], "answer": answer.to_dict() if answer else None})
    empty = WeeklyReview(week_start=week_start).checkin_dict()
    return {
        **summary(week_start, now),
        "week_end": (week_start + timedelta(days=6)).isoformat(),
        "checkin": row.checkin_dict() if row else empty,
        "last_intent": previous.intent_next if previous else None,
        "overview": {"completion": week_patterns.overall_rate(list(analyses.values())), "habits": len(active), "asked": len(habits)},
        "habits": habits,
        "reasons": {
            "blockers": [{"code": c, "label": label} for c, label in BLOCKERS],
            "helpers": [{"code": c, "label": label} for c, label in HELPERS],
        },
        "tag_suggestions": _tag_suggestions(),
    }


def _clean_tags(body: dict) -> list[str]:
    tags = []
    for tag in parse_tags(body, "tags", default=[]):
        tag = " ".join(tag.lower().split())
        if len(tag) > MAX_TAG_LEN:
            raise ValidationError(f"A tag must be at most {MAX_TAG_LEN} characters")
        if tag and tag not in tags:
            tags.append(tag)
    if len(tags) > MAX_TAGS:
        raise ValidationError(f"At most {MAX_TAGS} tags")
    return tags


def _codes(item: dict, key: str, allowed: tuple) -> list[str]:
    value = item.get(key)
    if value is None:
        return []
    if not isinstance(value, list) or any(not isinstance(v, str) for v in value):
        raise ValidationError(f"'{key}' must be a list of reason codes")
    known = {c for c, _ in allowed}
    unknown = [v for v in value if v not in known]
    if unknown:
        raise ValidationError(f"Unknown {key} code: {', '.join(unknown)}")
    return list(dict.fromkeys(value))


def save(week_start: date, body: dict, now: datetime | None = None) -> dict:
    """Save whatever keys the body carries (a draft can be one field), optionally submit.

    Body keys: rating, energy, sleep, stress, mood (1 to 5 or null), tags, week_note,
    weekend_note, intent_kept (yes, partly, no or null), intent_next, other_note,
    habits ([{tracker_id, blockers, helpers, note}]), submit (bool)."""
    now = now or dates.now_utc()
    row = get_review(week_start)
    if row is not None and row.report_sent_at is not None:
        raise CheckinLocked("This week's report has been sent; the check-in can no longer change")

    updates: dict = {}
    for key in SCORE_FIELDS:
        if key in body:
            updates[key] = parse_int(body, key, min_value=1, max_value=5)
    if "tags" in body:
        updates["tags"] = _clean_tags(body)
    for key, max_len in TEXT_FIELDS.items():
        if key in body:
            updates[key] = parse_str(body, key, max_len=max_len) or None
    if "intent_kept" in body:
        updates["intent_kept"] = parse_enum(body, "intent_kept", INTENT_KEPT)

    habit_items = body.get("habits")
    if habit_items is not None and not isinstance(habit_items, list):
        raise ValidationError("'habits' must be a list")
    parsed_habits = []
    for item in habit_items or []:
        if not isinstance(item, dict):
            raise ValidationError("Each habit answer must be an object")
        tracker_id = parse_uuid(item, "tracker_id", required=True)
        tracker = db.session.get(Tracker, tracker_id)
        if tracker is None:
            raise ValidationError("'tracker_id' does not match a habit")
        fields = {}
        if "blockers" in item:
            fields["blockers"] = _codes(item, "blockers", BLOCKERS)
        if "helpers" in item:
            fields["helpers"] = _codes(item, "helpers", HELPERS)
        if "note" in item:
            fields["note"] = parse_str(item, "note", max_len=1000) or None
        parsed_habits.append((tracker, fields))
    submit = parse_bool(body, "submit", default=False)

    if row is None:
        row = WeeklyReview(week_start=week_start)
        db.session.add(row)
    for key, value in updates.items():
        setattr(row, key, value)

    if parsed_habits:
        analyses = _analyses(week_start, [t for t, _ in parsed_habits], dates.today_local(now))
        existing = {a.tracker_id: a for a in db.session.scalars(select(ReviewHabitAnswer).where(ReviewHabitAnswer.week_start == week_start)).all()}
        for tracker, fields in parsed_habits:
            answer = existing.get(tracker.id)
            if answer is None:
                answer = ReviewHabitAnswer(week_start=week_start, tracker_id=tracker.id, blockers=[], helpers=[])
                db.session.add(answer)
                existing[tracker.id] = answer
            # Keep what the card showed when he answered, so the answer reads right later.
            answer.flags = analyses[tracker.id]["flags"]
            for key, value in fields.items():
                setattr(answer, key, value)
    if submit:
        row.checkin_submitted_at = now
    db.session.commit()
    return payload(week_start, now)
