"""Project Locked In (plan 0d): the plan, the week, moving sessions, runs and paces.

Python decides everything here; there is no Claude call. A session's done or skipped state
is its habit's entry on its date (tracker_entries), never a column of its own. Moving a
session changes its date and with it the habit's due day (plan_days). Warnings carry
Wouter's rules (no run and lift on one day, no gym on work days, rest on Friday, no hard run
the day after legs, no back to back runs except the short run to the gym) and never block.
"""
from datetime import date, datetime, time, timedelta

from sqlalchemy import select

from ...extensions import db
from ...models import CalendarEvent, Run, Tracker, TrainingPlan, TrainingSession
from ...models.training import SESSION_KINDS
from ...utils.dates import app_tz, as_utc, iso, today_local, week_start_of
from ...utils.validation import ValidationError, to_uuid
from ..trackers import service as trackers
from . import plan_days, template

WEEKDAYS = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
HARD_RUNS = ("quality", "test", "long", "race")
LONG_RUNS = ("long", "test", "race")
KNEE_LIMIT = 4         # knee pain from this level on turns into a hint on the next harder run
KNEE_WINDOW_DAYS = 8   # how far back a painful run still counts
RIEGEL = 1.06
HALF_M = 21097.5
EASY_OFFSET = (60, 90)  # easy pace range: race pace plus this many seconds per km
MIN_IMPORT_M = 500      # shorter Apple Health workouts are not runs worth importing
MERGE_TOLERANCE = 0.15  # a manual run that day within this share of the distance is the same run
RATE_DAYS = 3           # how long an imported run asks for effort and knee pain


class Conflict(Exception):
    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code
        self.message = message


def _bit(mask: int, day: date) -> bool:
    return bool((mask or 0) >> day.weekday() & 1)


def _fmt_day(d: date) -> str:
    return f"{WEEKDAYS[d.weekday()]} {d.day} {d.strftime('%b')}"


def _km(m: int | float | None) -> str:
    return f"{(m or 0) / 1000:g}"


# ---------------------------------------------------------------- plans

def plan_dict(plan: TrainingPlan) -> dict:
    goal_pace = round(plan.goal_time_s / (plan.race_distance_m / 1000)) if plan.goal_time_s else None
    return {
        "id": str(plan.id),
        "name": plan.name,
        "start_date": plan.start_date.isoformat(),
        "race_date": plan.race_date.isoformat(),
        "race_name": plan.race_name,
        "race_distance_m": plan.race_distance_m,
        "goal_time_s": plan.goal_time_s,
        "goal_pace_s": goal_pace,
        "work_days": plan.work_days,
        "rest_days": plan.rest_days,
        "habits": plan.habits or {},
        "weeks": (plan.race_date - plan.start_date).days // 7 + 1,
        "notes": plan.notes,
    }


def list_plans() -> list[TrainingPlan]:
    return db.session.scalars(select(TrainingPlan).order_by(TrainingPlan.start_date)).all()


def plan_on(day: date) -> TrainingPlan | None:
    return db.session.scalar(select(TrainingPlan).where(TrainingPlan.start_date <= day, TrainingPlan.race_date >= day))


def current_plan(today: date) -> TrainingPlan | None:
    """The plan running today, else the next one, else the last one."""
    plans = list_plans()
    for p in plans:
        if p.start_date <= today <= p.race_date:
            return p
    upcoming = [p for p in plans if p.start_date > today]
    if upcoming:
        return upcoming[0]
    return plans[-1] if plans else None


def create_plan(*, start_date: date, goal_time_s: int | None, habits: dict, name: str = "Project Locked In",
                race_name: str | None = "Half marathon", notes: str | None = None) -> TrainingPlan:
    """The 13 week block from the template, starting on a Monday, race on the last Sunday.
    `habits` maps run, gym and physio to day-period habits (Tracker rows)."""
    if start_date.weekday() != 0:
        raise ValidationError("'start_date' must be a Monday")
    race_date = start_date + timedelta(days=7 * template.WEEKS - 1)
    for p in list_plans():
        if p.start_date <= race_date and start_date <= p.race_date:
            raise Conflict("plan_overlap", f"'{p.name}' already runs from {p.start_date} to {p.race_date}")
    for kind in template.HABITS:
        t = habits.get(kind)
        if t is None:
            raise ValidationError(f"A '{kind}' habit is required")
        if trackers.is_weekly(t):
            raise ValidationError(f"'{t.name}' is a week habit; link a day habit instead")
    plan = TrainingPlan(
        name=name, start_date=start_date, race_date=race_date, race_name=race_name, race_distance_m=round(HALF_M),
        goal_time_s=goal_time_s, work_days=template.WORK_DAYS, rest_days=template.REST_DAYS,
        habits={k: str(habits[k].id) for k in template.HABITS}, notes=notes,
    )
    db.session.add(plan)
    db.session.flush()
    for week in range(1, template.WEEKS + 1):
        monday = start_date + timedelta(days=7 * (week - 1))
        for weekday, items in template.week_sessions(week).items():
            day = monday + timedelta(days=weekday)
            for pos, item in enumerate(items):
                db.session.add(TrainingSession(
                    plan_id=plan.id, tracker_id=habits[item["kind"]].id, date=day, planned_date=day, week=week,
                    kind=item["kind"], category=item["category"], title=item["title"], detail=item.get("detail"),
                    target_distance_m=item.get("target_distance_m"), position=pos,
                ))
    db.session.commit()
    plan_days.invalidate()
    return plan


def update_plan(plan: TrainingPlan, fields: dict) -> TrainingPlan:
    for key, value in fields.items():
        setattr(plan, key, value)
    db.session.commit()
    return plan


# ---------------------------------------------------------------- sessions

def get_session(session_id) -> TrainingSession | None:
    key = to_uuid(session_id)
    return db.session.get(TrainingSession, key) if key else None


def get_run(run_id) -> Run | None:
    key = to_uuid(run_id)
    return db.session.get(Run, key) if key else None


def _sessions_between(start: date, end: date) -> list[TrainingSession]:
    stmt = select(TrainingSession).where(TrainingSession.date >= start, TrainingSession.date <= end)
    return db.session.scalars(stmt.order_by(TrainingSession.date, TrainingSession.position, TrainingSession.created_at)).all()


def _runs_between(start: date, end: date) -> list[Run]:
    stmt = select(Run).where(Run.date >= start, Run.date <= end).order_by(Run.date, Run.started_at, Run.created_at)
    return db.session.scalars(stmt).all()


def _runs_by_session(runs: list[Run]) -> dict:
    out: dict = {}
    for r in runs:
        if r.session_id:
            out.setdefault(r.session_id, []).append(r)
    return out


def _trackers_by_id(ids) -> dict:
    ids = [i for i in set(ids) if i]
    if not ids:
        return {}
    return {t.id: t for t in db.session.scalars(select(Tracker).where(Tracker.id.in_(ids))).all()}


def _entries(sessions: list[TrainingSession]) -> dict:
    if not sessions:
        return {}
    ids = {s.tracker_id for s in sessions if s.tracker_id}
    if not ids:
        return {}
    return trackers.entries_between(ids, min(s.date for s in sessions), max(s.date for s in sessions))


class _Ctx:
    """Everything status and dicts need for a set of sessions, read in a few queries."""

    def __init__(self, sessions: list[TrainingSession], today: date):
        self.today = today
        self.entries = _entries(sessions)
        self.trackers = _trackers_by_id(s.tracker_id for s in sessions)
        if sessions:
            ids = [s.id for s in sessions]
            runs = db.session.scalars(select(Run).where(Run.session_id.in_(ids)).order_by(Run.date, Run.created_at)).all()
        else:
            runs = []
        self.runs = _runs_by_session(runs)

    def entry(self, s: TrainingSession):
        return self.entries.get(s.tracker_id, {}).get(s.date) if s.tracker_id else None

    def status(self, s: TrainingSession) -> str:
        tracker = self.trackers.get(s.tracker_id)
        e = self.entry(s)
        if tracker is not None and e is not None:
            if trackers._day_met(tracker, e):
                return "done"
            if e.skipped:
                return "skipped"
        if self.runs.get(s.id):
            return "done"
        if s.date > self.today:
            return "planned"
        if s.date == self.today:
            return "today"
        return "missed"


def run_dict(r: Run, session: TrainingSession | None = None) -> dict:
    pace = round(r.duration_s / (r.distance_m / 1000)) if r.distance_m else None
    return {
        "id": str(r.id),
        "date": r.date.isoformat(),
        "started_at": iso(r.started_at),
        "distance_m": r.distance_m,
        "duration_s": r.duration_s,
        "pace_s_per_km": pace,
        "avg_hr": r.avg_hr,
        "effort": r.effort,
        "knee_pain": r.knee_pain,
        "note": r.note,
        "source": r.source,
        "external_id": r.external_id,
        "session_id": str(r.session_id) if r.session_id else None,
        "session_title": session.title if session is not None else None,
    }


def session_dict(s: TrainingSession, ctx: _Ctx, hints: list | None = None) -> dict:
    e = ctx.entry(s)
    runs = ctx.runs.get(s.id, [])
    return {
        "id": str(s.id),
        "plan_id": str(s.plan_id),
        "tracker_id": str(s.tracker_id) if s.tracker_id else None,
        "date": s.date.isoformat(),
        "planned_date": s.planned_date.isoformat(),
        "moved": s.date != s.planned_date,
        "week": s.week,
        "kind": s.kind,
        "category": s.category,
        "title": s.title,
        "detail": s.detail,
        "target_distance_m": s.target_distance_m,
        "position": s.position,
        "note": s.note,
        "status": ctx.status(s),
        "entry_note": e.note if e is not None else None,
        "runs": [run_dict(r, s) for r in runs],
        "hints": hints or [],
    }


def session_payload(s: TrainingSession) -> dict:
    ctx = _Ctx([s], today_local())
    return session_dict(s, ctx, _knee_hints([s]).get(s.id))


# ---------------------------------------------------------------- calendar

def _events_by_day(start: date, end: date) -> dict:
    """Calendar events (from the synced iCloud mirror) overlapping each local day."""
    tz = app_tz()
    lo = datetime.combine(start, time.min, tzinfo=tz)
    hi = datetime.combine(end + timedelta(days=1), time.min, tzinfo=tz)
    stmt = (
        select(CalendarEvent)
        .where(CalendarEvent.start < hi, CalendarEvent.end > lo)
        .order_by(CalendarEvent.all_day.desc(), CalendarEvent.start)
    )
    out: dict = {}
    for ev in db.session.scalars(stmt).all():
        s, e = as_utc(ev.start).astimezone(tz), as_utc(ev.end).astimezone(tz)
        d = max(start, s.date())
        while d <= end:
            day_lo = datetime.combine(d, time.min, tzinfo=tz)
            day_hi = day_lo + timedelta(days=1)
            if s >= day_hi:
                break
            if e > day_lo:
                out.setdefault(d, []).append({
                    "title": ev.title, "start": iso(ev.start), "end": iso(ev.end), "all_day": bool(ev.all_day), "location": ev.location,
                })
            d += timedelta(days=1)
    return out


# ---------------------------------------------------------------- warnings and hints

def _warning(code: str, message: str) -> dict:
    return {"code": code, "message": message}


def warnings_for(s: TrainingSession, day: date, by_date: dict, plan: TrainingPlan | None, exclude: set) -> list[dict]:
    """What breaks Wouter's rules if `s` sits on `day`. `by_date` maps dates to sessions;
    sessions in `exclude` (s itself, and the other side of a swap) are left out."""
    def on(d):
        return [o for o in by_date.get(d, []) if o.id not in exclude]

    wd = WEEKDAYS[day.weekday()]
    same, before, after = on(day), on(day - timedelta(days=1)), on(day + timedelta(days=1))
    out = []
    if plan is not None and _bit(plan.rest_days, day):
        out.append(_warning("rest_day", f"{wd} is your rest day."))
    if s.kind == "run":
        for o in same:
            if o.kind == "gym":
                out.append(_warning("lift_same_day", f"{o.title} is on {wd} too: a run and a lift on one day."))
        if s.category != "gym_run":
            for o in before + after:
                if o.kind == "run" and o.category != "gym_run":
                    side = WEEKDAYS[o.date.weekday()]
                    out.append(_warning("back_to_back", f"Runs on back to back days ({o.title} on {side})."))
                    break
        if s.category in HARD_RUNS and any(o.category == "full" for o in before):
            out.append(_warning("after_legs", f"Full body the day before: tired legs for the {s.title.lower()}."))
    elif s.kind == "gym":
        for o in same:
            if o.kind == "run":
                out.append(_warning("lift_same_day", f"{o.title} is on {wd} too: a run and a lift on one day."))
            elif o.kind == "gym":
                out.append(_warning("two_lifts", f"{o.title} is on {wd} too: two lifts on one day."))
        if plan is not None and _bit(plan.work_days, day):
            out.append(_warning("work_day", f"{wd} is a work day: the gym is packed after 17:00."))
        if s.category == "full":
            hard = next((o for o in after if o.kind == "run" and o.category in HARD_RUNS), None)
            if hard is not None:
                out.append(_warning("legs_before", f"Legs the day before the {hard.title.lower()}."))
    if s.tracker_id and s.kind != "gym":
        twin = next((o for o in same if o.tracker_id == s.tracker_id), None)
        if twin is not None:
            out.append(_warning("shared_tick", f"{twin.title} is on {wd} too: one tick counts for both."))
    return out


def _knee_hints(sessions: list[TrainingSession]) -> dict:
    """Hints for runs still to come after a painful run: hold the long run's distance, or keep
    a quality run easy. Pozzy suggests; Wouter decides (and the physio has the last word)."""
    todo = [s for s in sessions if s.kind == "run" and s.category in ("long", "quality", "test")]
    if not todo:
        return {}
    lo = min(s.date for s in todo) - timedelta(days=KNEE_WINDOW_DAYS + 14)
    hi = max(s.date for s in todo)
    painful = [r for r in _runs_between(lo, hi) if r.knee_pain is not None and r.knee_pain >= KNEE_LIMIT]
    if not painful:
        return {}
    earlier = _sessions_between(lo, hi)
    out = {}
    for s in todo:
        recent = [r for r in painful if s.date - timedelta(days=KNEE_WINDOW_DAYS) <= r.date < s.date]
        if not recent or not s.target_distance_m:
            continue
        r = recent[-1]
        said = f"Knee pain {r.knee_pain}/10 on {_fmt_day(r.date)}."
        if s.category == "long":
            prev = [o.target_distance_m for o in earlier
                    if o.category in ("long", "test") and o.target_distance_m and s.week - 2 <= o.week < s.week and o.plan_id == s.plan_id]
            hold = max(prev, default=None)
            if hold and hold < s.target_distance_m:
                out[s.id] = [{"code": "knee_hold", "message": f"{said} Repeat {_km(hold)} km instead of {_km(s.target_distance_m)} km?", "distance_m": hold}]
        else:
            out[s.id] = [{"code": "knee_easy", "message": f"{said} Run this one easy, or check with the physio first."}]
    return out


# ---------------------------------------------------------------- the week

def week_view(week_start: date | None = None) -> dict:
    today = today_local()
    start = week_start or week_start_of(today)
    end = start + timedelta(days=6)
    plan = plan_on(start) or plan_on(end)
    sessions = _sessions_between(start, end)
    ctx = _Ctx(sessions, today)
    hints = _knee_hints([s for s in sessions if s.date >= today])
    week_runs = _runs_between(start, end)
    events = _events_by_day(start, end)
    by_id = {s.id: s for s in sessions}
    days = []
    for i in range(7):
        d = start + timedelta(days=i)
        day_sessions = [session_dict(s, ctx, hints.get(s.id)) for s in sessions if s.date == d]
        extra = [run_dict(r, by_id.get(r.session_id)) for r in week_runs if r.date == d and (r.session_id is None or r.session_id not in by_id)]
        days.append({
            "date": d.isoformat(),
            "weekday": WEEKDAYS[i],
            "today": d == today,
            "work_day": bool(plan) and _bit(plan.work_days, d),
            "rest_day": bool(plan) and _bit(plan.rest_days, d),
            "sessions": day_sessions,
            "extra_runs": extra,
            "events": events.get(d, []),
        })
    flat = [x for day in days for x in day["sessions"]]
    week_no = (start - plan.start_date).days // 7 + 1 if plan else None
    return {
        "plan": plan_dict(plan) if plan else None,
        "week": week_no,
        "week_start": start.isoformat(),
        "week_end": end.isoformat(),
        "today": today.isoformat(),
        "days": days,
        "km_planned": round(sum((s.target_distance_m or 0) for s in sessions if s.kind == "run") / 1000, 2),
        "km_done": round(sum(r.distance_m for r in week_runs) / 1000, 2),
        "sessions_done": sum(1 for x in flat if x["status"] == "done"),
        "sessions_total": len(flat),
    }


# ---------------------------------------------------------------- moving

def _plan_of(s: TrainingSession) -> TrainingPlan:
    return db.session.get(TrainingPlan, s.plan_id)


def _neighbourhood(start: date, end: date) -> dict:
    by_date: dict = {}
    for o in _sessions_between(start - timedelta(days=1), end + timedelta(days=1)):
        by_date.setdefault(o.date, []).append(o)
    return by_date


def _brief(s: TrainingSession, status: str | None = None) -> dict:
    return {"id": str(s.id), "kind": s.kind, "category": s.category, "title": s.title, "date": s.date.isoformat(), "status": status}


def options(s: TrainingSession, week_start: date | None = None) -> dict:
    """The move sheet: each day of a week with what is there, the calendar, and the warnings
    for moving `s` there or swapping it with a session already there."""
    plan = _plan_of(s)
    today = today_local()
    start = week_start or week_start_of(s.date)
    end = start + timedelta(days=6)
    by_date = _neighbourhood(min(start, s.date), max(end, s.date))
    ctx = _Ctx([o for v in by_date.values() for o in v], today)
    events = _events_by_day(start, end)
    days = []
    for i in range(7):
        d = start + timedelta(days=i)
        in_plan = plan.start_date <= d <= plan.race_date
        others = [o for o in by_date.get(d, []) if o.id != s.id]
        swaps = []
        for o in others:
            status = ctx.status(o)
            swaps.append({
                "session": _brief(o, status),
                "allowed": status != "done" and in_plan,
                "warnings": warnings_for(s, d, by_date, plan, {s.id, o.id}) + warnings_for(o, s.date, by_date, plan, {s.id, o.id}),
            })
        warns = warnings_for(s, d, by_date, plan, {s.id}) if in_plan else []
        days.append({
            "date": d.isoformat(),
            "weekday": WEEKDAYS[i],
            "current": d == s.date,
            "in_plan": in_plan,
            "past": d < today,
            "work_day": _bit(plan.work_days, d),
            "rest_day": _bit(plan.rest_days, d),
            "sessions": [_brief(o, ctx.status(o)) for o in others],
            "events": events.get(d, []),
            "warnings": warns,
            "fits": in_plan and not warns,
            "swaps": swaps,
        })
    return {"session": session_payload(s), "week_start": start.isoformat(), "days": days}


def _check_movable(s: TrainingSession, ctx: _Ctx) -> None:
    if ctx.status(s) == "done":
        raise Conflict("session_done", f"{s.title} is done; undo it before moving it.")


def _clear_skip(s: TrainingSession, ctx: _Ctx, remaining_same_day: list) -> None:
    """A skipped session that moves takes its skip along: the entry on the old day goes
    unless another session of the same habit is still there."""
    e = ctx.entry(s)
    if e is None or not e.skipped or s.tracker_id is None:
        return
    if any(o.tracker_id == s.tracker_id for o in remaining_same_day):
        return
    tracker = ctx.trackers.get(s.tracker_id)
    if tracker is not None:
        trackers.delete_entry(tracker, s.date)


def move(s: TrainingSession, day: date) -> dict:
    plan = _plan_of(s)
    if not plan.start_date <= day <= plan.race_date:
        raise ValidationError(f"'date' must fall inside the plan ({plan.start_date} to {plan.race_date})")
    if day == s.date:
        return {"session": session_payload(s), "warnings": []}
    ctx = _Ctx([s], today_local())
    _check_movable(s, ctx)
    old_day_others = [o for o in _sessions_between(s.date, s.date) if o.id != s.id]
    _clear_skip(s, ctx, old_day_others)
    s.date = day
    db.session.commit()
    plan_days.invalidate()
    by_date = _neighbourhood(day, day)
    return {"session": session_payload(s), "warnings": warnings_for(s, day, by_date, plan, {s.id})}


def swap(a: TrainingSession, b: TrainingSession) -> dict:
    if a.id == b.id:
        raise ValidationError("A session cannot swap with itself")
    if a.plan_id != b.plan_id:
        raise ValidationError("Both sessions must belong to the same plan")
    ctx = _Ctx([a, b], today_local())
    _check_movable(a, ctx)
    _check_movable(b, ctx)
    da, db_ = a.date, b.date
    _clear_skip(a, ctx, [o for o in _sessions_between(da, da) if o.id not in (a.id, b.id)])
    _clear_skip(b, ctx, [o for o in _sessions_between(db_, db_) if o.id not in (a.id, b.id)])
    a.date, b.date = db_, da
    db.session.commit()
    plan_days.invalidate()
    return {"sessions": [session_payload(a), session_payload(b)]}


def update_session(s: TrainingSession, fields: dict) -> dict:
    day = fields.pop("date", None)
    for key, value in fields.items():
        setattr(s, key, value)
    if fields:
        db.session.commit()
        plan_days.invalidate()
    if day is not None:
        return move(s, day)
    return {"session": session_payload(s), "warnings": []}


def hold_distance(s: TrainingSession) -> dict:
    """Apply a knee_hold hint: keep last long run's distance this week."""
    hint = next((h for h in _knee_hints([s]).get(s.id, []) if h["code"] == "knee_hold"), None)
    if hint is None:
        raise Conflict("no_hint", "No knee hint on this session")
    s.target_distance_m = hint["distance_m"]
    s.detail = f"{_km(hint['distance_m'])} km easy: held at the last long run's distance for the knee."
    db.session.commit()
    plan_days.invalidate()
    return session_payload(s)


def create_session(plan: TrainingPlan, fields: dict) -> TrainingSession:
    day = fields["date"]
    if not plan.start_date <= day <= plan.race_date:
        raise ValidationError(f"'date' must fall inside the plan ({plan.start_date} to {plan.race_date})")
    kind = fields["kind"]
    habit = (plan.habits or {}).get(kind)
    position = max((o.position for o in _sessions_between(day, day)), default=-1) + 1
    s = TrainingSession(
        plan_id=plan.id, tracker_id=to_uuid(habit) if habit else None, date=day, planned_date=day,
        week=(day - plan.start_date).days // 7 + 1, kind=kind, category=fields["category"], title=fields["title"],
        detail=fields.get("detail"), target_distance_m=fields.get("target_distance_m"), position=position, note=fields.get("note"),
    )
    db.session.add(s)
    db.session.commit()
    plan_days.invalidate()
    return s


def delete_session(s: TrainingSession) -> None:
    db.session.delete(s)
    db.session.commit()
    plan_days.invalidate()


def set_status(s: TrainingSession, status: str, note: str | None = None) -> dict:
    """done, skipped or open, written as the linked habit's entry on the session's date."""
    tracker = db.session.get(Tracker, s.tracker_id) if s.tracker_id else None
    if tracker is None:
        raise Conflict("not_linked", f"{s.title} has no habit to tick")
    if status == "done":
        value = 1 if tracker.type == "daily_bool" else (tracker.target_value or 1)
        trackers.upsert_entry(tracker, s.date, value, note, "done")
    elif status == "skipped":
        trackers.upsert_entry(tracker, s.date, 0, note, "skipped")
    else:
        has_run = db.session.scalar(select(Run.id).where(Run.session_id == s.id).limit(1))
        if has_run is not None:
            raise Conflict("run_logged", "A run is logged for this session; delete the run to reopen it.")
        trackers.delete_entry(tracker, s.date)
    return session_payload(s)


# ---------------------------------------------------------------- runs

def list_runs(limit: int = 50) -> list[dict]:
    rows = db.session.scalars(select(Run).order_by(Run.date.desc(), Run.created_at.desc()).limit(limit)).all()
    sessions = {s.id: s for s in db.session.scalars(select(TrainingSession).where(TrainingSession.id.in_([r.session_id for r in rows if r.session_id]))).all()} if rows else {}
    return [run_dict(r, sessions.get(r.session_id)) for r in rows]


def _run_habit(day: date, session: TrainingSession | None) -> Tracker | None:
    """The habit a run ticks: its session's, else the run habit of the plan on that day, else of
    the plan nearest to it (a run the week before the block still counts for Run)."""
    if session is not None and session.tracker_id:
        return db.session.get(Tracker, session.tracker_id)
    plan = plan_on(day) or current_plan(day)
    habit = (plan.habits or {}).get("run") if plan else None
    if not habit:
        return None
    return db.session.get(Tracker, to_uuid(habit))


def _tick_run(day: date, session: TrainingSession | None) -> None:
    habit = _run_habit(day, session)
    if habit is not None:
        trackers.upsert_entry(habit, day, 1 if habit.type == "daily_bool" else (habit.target_value or 1), None, "done")


def _session_for_run(day: date) -> TrainingSession | None:
    """The run session a run on `day` counts for when it is logged without one: that day's run
    session (one without a run first), else the latest run session missed earlier that same
    week, which then moves to the run's day. A run ahead of its session counts as an extra run;
    attach_run links it on purpose."""
    same = [s for s in _sessions_between(day, day) if s.kind == "run"]
    if same:
        ctx = _Ctx(same, today_local())
        free = [s for s in same if not ctx.runs.get(s.id)]
        return (free or same)[0]
    plan = plan_on(day)
    if plan is None:
        return None
    earlier = [s for s in _sessions_between(week_start_of(day), day - timedelta(days=1)) if s.kind == "run" and s.plan_id == plan.id]
    if not earlier:
        return None
    ctx = _Ctx(earlier, today_local())
    missed = [s for s in earlier if ctx.status(s) == "missed"]
    return missed[-1] if missed else None


def _move_for_run(session: TrainingSession, day: date) -> date | None:
    """Put `session` on the run's day. Returns the day it came from, None when it stays."""
    if session.date == day:
        return None
    plan = _plan_of(session)
    if not plan.start_date <= day <= plan.race_date:
        raise ValidationError("The run's date falls outside the plan of that session")
    ctx = _Ctx([session], today_local())
    _clear_skip(session, ctx, [o for o in _sessions_between(session.date, session.date) if o.id != session.id])
    moved_from = session.date
    session.date = day
    return moved_from


def _run_result(run: Run, session: TrainingSession | None, moved_from: date | None) -> dict:
    """A run as logged: the run, the day its session came from and the rule warnings there now."""
    out = run_dict(run, session)
    out["moved_from"] = moved_from.isoformat() if moved_from else None
    out["warnings"] = []
    if session is not None and moved_from is not None:
        by_date = _neighbourhood(session.date, session.date)
        out["warnings"] = warnings_for(session, session.date, by_date, _plan_of(session), {session.id})
    return out


def create_run(fields: dict, session: TrainingSession | None) -> tuple[dict, bool]:
    """Log a run. From a session: links it, moves the session to the run's date when they
    differ, ticks the habit. Without one: links the run session it counts for (see
    _session_for_run), else it is an extra run that still ticks the plan's run habit. An
    external_id seen before returns that run (idempotent import). The payload adds
    `moved_from` and the rule `warnings` of a moved session. Returns (payload, created)."""
    ext = fields.get("external_id")
    if ext:
        existing = db.session.scalar(select(Run).where(Run.external_id == ext))
        if existing is not None:
            return _run_result(existing, None, None), False
    day = fields["date"]
    if session is not None and session.kind != "run":
        raise ValidationError("'session_id' must be a run session")
    if session is None:
        session = _session_for_run(day)
    moved_from = _move_for_run(session, day) if session is not None else None
    run = Run(**fields, session_id=session.id if session is not None else None)
    db.session.add(run)
    db.session.commit()
    plan_days.invalidate()
    _tick_run(day, session)
    return _run_result(run, session, moved_from), True


def attach_run(s: TrainingSession, run: Run) -> dict:
    """Count an extra run for a session: links them and moves the session to the run's day."""
    if s.kind != "run":
        raise ValidationError("Only a run session can take a run")
    if run.session_id == s.id:
        return {"session": session_payload(s), "run": _run_result(run, s, None)}
    if run.session_id is not None:
        other = db.session.get(TrainingSession, run.session_id)
        raise Conflict("run_linked", f"This run already counts for {other.title if other else 'another session'}.")
    _check_movable(s, _Ctx([s], today_local()))
    moved_from = _move_for_run(s, run.date)
    run.session_id = s.id
    db.session.commit()
    plan_days.invalidate()
    _tick_run(run.date, s)
    return {"session": session_payload(s), "run": _run_result(run, s, moved_from)}


def runs_to_rate(today: date | None = None) -> list[dict]:
    """Imported runs of the last RATE_DAYS days without effort or knee pain: the Today card."""
    today = today or today_local()
    stmt = (
        select(Run)
        .where(Run.date >= today - timedelta(days=RATE_DAYS - 1), Run.source != "manual", Run.effort.is_(None), Run.knee_pain.is_(None))
        .order_by(Run.date.desc(), Run.started_at.desc())
    )
    rows = db.session.scalars(stmt).all()
    sessions = {s.id: s for s in db.session.scalars(select(TrainingSession).where(TrainingSession.id.in_([r.session_id for r in rows if r.session_id]))).all()} if rows else {}
    return [run_dict(r, sessions.get(r.session_id)) for r in rows]


def _overlaps(a_start: datetime, a_s: int, b_start: datetime, b_s: int) -> bool:
    return a_start < b_start + timedelta(seconds=b_s) and b_start < a_start + timedelta(seconds=a_s)


def _session_of(run: Run) -> TrainingSession | None:
    return db.session.get(TrainingSession, run.session_id) if run.session_id else None


def _import_one(item: dict, today: date) -> dict:
    ext = item["external_id"]
    existing = db.session.scalar(select(Run).where(Run.external_id == ext))
    if existing is not None:
        return {"external_id": ext, "status": "exists", "run": _run_result(existing, _session_of(existing), None)}
    started = as_utc(item["started_at"])
    day = started.astimezone(app_tz()).date()
    if day > today:
        return {"external_id": ext, "status": "skipped", "reason": "future", "run": None}
    if item["distance_m"] < MIN_IMPORT_M:
        return {"external_id": ext, "status": "skipped", "reason": "too_short", "run": None}
    near = _runs_between(day - timedelta(days=1), day + timedelta(days=1))
    manual = [
        r for r in near
        if r.date == day and r.external_id is None and r.source == "manual"
        and abs(r.distance_m - item["distance_m"]) <= MERGE_TOLERANCE * max(r.distance_m, item["distance_m"])
    ]
    if manual:
        r = min(manual, key=lambda r: abs(r.distance_m - item["distance_m"]))
        r.started_at = started
        r.distance_m = item["distance_m"]
        r.duration_s = item["duration_s"]
        if item.get("avg_hr"):
            r.avg_hr = item["avg_hr"]
        r.source = "apple_health"
        r.external_id = ext
        db.session.commit()
        return {"external_id": ext, "status": "merged", "run": _run_result(r, _session_of(r), None)}
    for r in near:
        if r.started_at is not None and _overlaps(started, item["duration_s"], as_utc(r.started_at), r.duration_s):
            return {"external_id": ext, "status": "duplicate", "run": _run_result(r, _session_of(r), None)}
    fields = {
        "date": day, "started_at": started, "distance_m": item["distance_m"], "duration_s": item["duration_s"],
        "avg_hr": item.get("avg_hr"), "source": "apple_health", "external_id": ext,
    }
    payload, _ = create_run(fields, None)
    return {"external_id": ext, "status": "created", "run": payload}


def import_runs(items: list[dict]) -> dict:
    """Runs from Apple Health, oldest first. The same workout again is `exists`; one that
    overlaps a run already there in time (Strava and a watch writing the same run) is
    `duplicate`; a manual run that day within 15% of the distance takes the Health numbers
    and keeps its effort, knee pain and note (`merged`); a future or very short one is
    `skipped`; the rest is logged like a run without a session (`created`)."""
    today = today_local()
    results = [_import_one(item, today) for item in sorted(items, key=lambda i: as_utc(i["started_at"]))]
    counts = {k: sum(1 for r in results if r["status"] == k) for k in ("created", "merged", "exists", "duplicate", "skipped")}
    return {"results": results, **counts}


def update_run(run: Run, fields: dict) -> dict:
    for key, value in fields.items():
        setattr(run, key, value)
    db.session.commit()
    session = db.session.get(TrainingSession, run.session_id) if run.session_id else None
    return run_dict(run, session)


def delete_run(run: Run) -> None:
    """Delete a run; the habit's done tick for that day goes too when no other run is left."""
    session = db.session.get(TrainingSession, run.session_id) if run.session_id else None
    day = run.date
    habit = _run_habit(day, session)
    db.session.delete(run)
    db.session.commit()
    if habit is None:
        return
    left = db.session.scalar(select(Run.id).where(Run.date == day).limit(1))
    if left is None:
        entry = trackers._entry(habit, day)
        if entry is not None and not entry.skipped:
            trackers.delete_entry(habit, day)


# ---------------------------------------------------------------- paces and overview

def riegel(time_s: float, from_m: float, to_m: float) -> float:
    return time_s * (to_m / from_m) ** RIEGEL


def paces(distance_m: int, duration_s: int) -> dict:
    """Predicted half and 10 km from one effort (Riegel 1.06), and the paces that follow:
    race pace from the half, tempo halfway between race and 10 km pace, easy 60 to 90 s
    slower than race pace. Seconds, per km for paces."""
    half = riegel(duration_s, distance_m, HALF_M)
    ten = riegel(duration_s, distance_m, 10000)
    race = half / (HALF_M / 1000)
    ten_pace = ten / 10
    return {
        "half_s": round(half),
        "ten_k_s": round(ten),
        "race_pace_s": round(race),
        "ten_k_pace_s": round(ten_pace),
        "tempo_pace_s": round((race + ten_pace) / 2),
        "easy_pace_s": [round(race + EASY_OFFSET[0]), round(race + EASY_OFFSET[1])],
    }


def prediction(plan: TrainingPlan) -> dict | None:
    """From the latest run logged on a test or the race."""
    stmt = (
        select(Run, TrainingSession)
        .join(TrainingSession, TrainingSession.id == Run.session_id)
        .where(TrainingSession.plan_id == plan.id, TrainingSession.category.in_(("test", "race")), Run.distance_m >= 1000)
        .order_by(Run.date.desc(), Run.created_at.desc())
        .limit(1)
    )
    row = db.session.execute(stmt).first()
    if row is None:
        return None
    run, session = row
    out = paces(run.distance_m, run.duration_s)
    out["from_run"] = run_dict(run, session)
    if plan.goal_time_s:
        out["vs_goal_s"] = out["half_s"] - plan.goal_time_s
    return out


def overview() -> dict:
    today = today_local()
    plan = current_plan(today)
    if plan is None:
        return {"plan": None, "today": today.isoformat()}
    sessions = _sessions_between(plan.start_date, plan.race_date)
    sessions = [s for s in sessions if s.plan_id == plan.id]
    ctx = _Ctx(sessions, today)
    runs = _runs_between(plan.start_date, plan.race_date)
    by_session = _runs_by_session(runs)
    weeks_total = (plan.race_date - plan.start_date).days // 7 + 1
    weeks = []
    for w in range(1, weeks_total + 1):
        ws = plan.start_date + timedelta(days=7 * (w - 1))
        we = ws + timedelta(days=6)
        in_week = [s for s in sessions if ws <= s.date <= we]
        long = next((s for s in sorted(in_week, key=lambda s: (s.planned_date, s.position)) if s.category in LONG_RUNS), None)
        week_runs = [r for r in runs if ws <= r.date <= we]
        counted = [s for s in in_week if s.date <= today]
        weeks.append({
            "week": w,
            "week_start": ws.isoformat(),
            "long": {
                "id": str(long.id), "title": long.title, "category": long.category, "date": long.date.isoformat(),
                "planned_m": long.target_distance_m, "done_m": sum(r.distance_m for r in by_session.get(long.id, [])) or None,
                "status": ctx.status(long),
            } if long else None,
            "km_planned": round(sum((s.target_distance_m or 0) for s in in_week if s.kind == "run") / 1000, 2),
            "km_done": round(sum(r.distance_m for r in week_runs) / 1000, 2),
            "sessions_done": sum(1 for s in in_week if ctx.status(s) == "done"),
            "sessions_total": len(in_week),
            "sessions_due": len(counted),
        })
    current_week = (today - plan.start_date).days // 7 + 1 if plan.start_date <= today <= plan.race_date else None
    next_test = next((s for s in sessions if s.category == "test" and s.date >= today and not by_session.get(s.id)), None)
    recent = list_runs(10)
    knee = [{"date": r.date.isoformat(), "knee_pain": r.knee_pain, "distance_m": r.distance_m} for r in runs if r.knee_pain is not None][-20:]
    todays = [s for s in sessions if s.date == today]
    return {
        "plan": plan_dict(plan),
        "today": today.isoformat(),
        "week": current_week,
        "weeks_total": weeks_total,
        "days_to_race": (plan.race_date - today).days,
        "days_to_start": max(0, (plan.start_date - today).days),
        "prediction": prediction(plan),
        "next_test": {"id": str(next_test.id), "title": next_test.title, "date": next_test.date.isoformat()} if next_test else None,
        "weeks": weeks,
        "today_sessions": [session_dict(s, ctx) for s in todays],
        "runs": recent,
        "knee": knee,
    }


# ---------------------------------------------------------------- the weekly report

def _long_of(sessions: list[TrainingSession]) -> TrainingSession | None:
    return next((s for s in sorted(sessions, key=lambda s: (s.planned_date, s.position)) if s.category in LONG_RUNS), None)


def _next_week(plan: TrainingPlan, start: date) -> dict | None:
    if start > plan.race_date:
        return None
    sessions = [s for s in _sessions_between(start, start + timedelta(days=6)) if s.plan_id == plan.id]
    if not sessions:
        return None
    long = _long_of(sessions)
    test = next((s for s in sessions if s.category in ("test", "race")), None)
    return {
        "week": (start - plan.start_date).days // 7 + 1,
        "week_start": start.isoformat(),
        "km_planned": round(sum((s.target_distance_m or 0) for s in sessions if s.kind == "run") / 1000, 2),
        "sessions": {kind: sum(1 for s in sessions if s.kind == kind) for kind in SESSION_KINDS},
        "long": {"title": long.title, "distance_m": long.target_distance_m, "weekday": WEEKDAYS[long.date.weekday()]} if long else None,
        "test": {"title": test.title, "date": test.date.isoformat(), "weekday": WEEKDAYS[test.date.weekday()]} if test else None,
    }


def report_week(week_start: date, today: date | None = None) -> dict | None:
    """Locked In's part of the weekly report (plan 0d step 4). Every number is Python's; the
    report shows them and Claude only writes around them. None when no plan touches the week
    and none starts right after it."""
    today = today or today_local()
    end = week_start + timedelta(days=6)
    following = end + timedelta(days=1)
    plan = plan_on(week_start) or plan_on(end)
    if plan is None:
        upcoming = plan_on(following)
        if upcoming is None or upcoming.start_date != following:
            return None
        return {
            "plan_name": upcoming.name,
            "starts": following.isoformat(),
            "race_name": upcoming.race_name,
            "race_date": upcoming.race_date.isoformat(),
            "goal_time_s": upcoming.goal_time_s,
            "weeks_total": (upcoming.race_date - upcoming.start_date).days // 7 + 1,
            "next_week": _next_week(upcoming, following),
        }
    sessions = [s for s in _sessions_between(week_start, end) if s.plan_id == plan.id]
    ctx = _Ctx(sessions, today)
    status = {s.id: ctx.status(s) for s in sessions}
    runs = _runs_between(week_start, end)
    by_id = {s.id: s for s in sessions}
    kinds = {}
    for kind in SESSION_KINDS:
        of_kind = [s for s in sessions if s.kind == kind]
        if of_kind:
            kinds[kind] = {
                "done": sum(1 for s in of_kind if status[s.id] == "done"),
                "total": len(of_kind),
                "skipped": sum(1 for s in of_kind if status[s.id] == "skipped"),
                "missed": sum(1 for s in of_kind if status[s.id] == "missed"),
            }
    long = _long_of(sessions)
    long_runs = ctx.runs.get(long.id, []) if long else []
    knee = [r.knee_pain for r in runs if r.knee_pain is not None]
    pred = prediction(plan)
    if pred is not None:
        src = pred["from_run"]
        pred = {
            "half_s": pred["half_s"], "vs_goal_s": pred.get("vs_goal_s"), "race_pace_s": pred["race_pace_s"],
            "from_title": src["session_title"], "from_date": src["date"],
        }
    next_test = None
    if pred is None:
        test = next((s for s in _sessions_between(week_start, plan.race_date) if s.plan_id == plan.id and s.category == "test"), None)
        next_test = {"title": test.title, "date": test.date.isoformat()} if test else None
    return {
        "plan_name": plan.name,
        "week": (week_start - plan.start_date).days // 7 + 1,
        "weeks_total": (plan.race_date - plan.start_date).days // 7 + 1,
        "race_name": plan.race_name,
        "race_date": plan.race_date.isoformat(),
        "days_to_race": (plan.race_date - end).days,
        "goal_time_s": plan.goal_time_s,
        "kinds": kinds,
        "km_planned": round(sum((s.target_distance_m or 0) for s in sessions if s.kind == "run") / 1000, 2),
        "km_done": round(sum(r.distance_m for r in runs) / 1000, 2),
        "long": {
            "title": long.title, "weekday": WEEKDAYS[long.date.weekday()], "planned_m": long.target_distance_m,
            "done_m": sum(r.distance_m for r in long_runs) or None, "status": status[long.id],
        } if long else None,
        "runs": [
            {
                "date": r.date.isoformat(), "weekday": WEEKDAYS[r.date.weekday()],
                "session": by_id[r.session_id].title if r.session_id in by_id else None,
                "category": by_id[r.session_id].category if r.session_id in by_id else None,
                "distance_m": r.distance_m, "duration_s": r.duration_s,
                "pace_s_per_km": round(r.duration_s / (r.distance_m / 1000)) if r.distance_m else None,
                "effort": r.effort, "knee_pain": r.knee_pain, "source": r.source,
            }
            for r in runs
        ],
        "knee_max": max(knee) if knee else None,
        "knee_limit": KNEE_LIMIT,
        "moved": [
            {"title": s.title, "from": _fmt_day(s.planned_date), "to": _fmt_day(s.date)}
            for s in sessions if s.date != s.planned_date
        ],
        "skipped": [
            {"title": s.title, "weekday": WEEKDAYS[s.date.weekday()], "note": (ctx.entry(s).note if ctx.entry(s) is not None else None)}
            for s in sessions if status[s.id] == "skipped"
        ],
        "missed": [{"title": s.title, "weekday": WEEKDAYS[s.date.weekday()]} for s in sessions if status[s.id] == "missed"],
        "prediction": pred,
        "next_test": next_test,
        "next_week": _next_week(plan, following),
    }
