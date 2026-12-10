"""Project Locked In API (plan 0d)."""
from flask import Blueprint, request

from ...auth import require_auth
from ...errors import fail, ok
from ...models.training import GYM_CATEGORIES, RUN_CATEGORIES, RUN_SOURCES, SESSION_KINDS
from ...utils.dates import today_local, week_start_of
from ...utils.validation import (
    ValidationError,
    date_from_str,
    parse_date,
    parse_datetime,
    parse_enum,
    parse_int,
    parse_number,
    parse_str,
    parse_uuid,
    register_validation_handler,
    require_object,
)
from . import service

bp = Blueprint("training", __name__, url_prefix="/api/training")
register_validation_handler(bp)

CATEGORIES_BY_KIND = {"run": RUN_CATEGORIES, "gym": GYM_CATEGORIES, "physio": ("physio",)}


@bp.errorhandler(service.Conflict)
def _conflict(exc: service.Conflict):
    return fail(exc.code, exc.message, 409)


def _load_session(session_id):
    s = service.get_session(session_id)
    return s, (None if s else fail("not_found", "Session not found", 404))


def _load_run(run_id):
    r = service.get_run(run_id)
    return r, (None if r else fail("not_found", "Run not found", 404))


def _week_arg():
    raw = request.args.get("week_start")
    return week_start_of(date_from_str(raw, "week_start")) if raw else None


@bp.get("")
@require_auth
def overview():
    """Countdown, goal, prediction, the block week by week, recent runs and knee pain."""
    return ok(service.overview())


@bp.get("/week")
@require_auth
def week():
    return ok(service.week_view(_week_arg()))


@bp.get("/plans")
@require_auth
def list_plans():
    return ok([service.plan_dict(p) for p in service.list_plans()])


@bp.post("/plans")
@require_auth
def create_plan():
    body = require_object(request.get_json(silent=True))
    start = parse_date(body, "start_date", required=True)
    goal = parse_int(body, "goal_time_s", min_value=600, max_value=6 * 3600)
    habits_raw = body.get("habits")
    if not isinstance(habits_raw, dict):
        return fail("validation_error", "'habits' must map run, gym and physio to habit ids", 400)
    from ..trackers import service as trackers

    habits = {}
    for kind in ("run", "gym", "physio"):
        t = trackers.get_tracker(habits_raw.get(kind))
        if t is None:
            return fail("validation_error", f"'habits.{kind}' does not match a habit", 400)
        habits[kind] = t
    plan = service.create_plan(start_date=start, goal_time_s=goal, habits=habits, name=parse_str(body, "name", max_len=100) or "Project Locked In")
    return ok(service.plan_dict(plan), 201)


@bp.patch("/plans/<plan_id>")
@require_auth
def update_plan(plan_id):
    from ...extensions import db
    from ...models import TrainingPlan
    from ...utils.validation import to_uuid

    key = to_uuid(plan_id)
    plan = db.session.get(TrainingPlan, key) if key else None
    if plan is None:
        return fail("not_found", "Plan not found", 404)
    body = require_object(request.get_json(silent=True))
    fields = {}
    if "goal_time_s" in body:
        fields["goal_time_s"] = parse_int(body, "goal_time_s", min_value=600, max_value=6 * 3600)
    if "name" in body:
        fields["name"] = parse_str(body, "name", required=True, max_len=100)
    if "notes" in body:
        fields["notes"] = parse_str(body, "notes")
    if "work_days" in body:
        fields["work_days"] = parse_int(body, "work_days", min_value=0, max_value=127, required=True)
    if "rest_days" in body:
        fields["rest_days"] = parse_int(body, "rest_days", min_value=0, max_value=127, required=True)
    if not fields:
        return fail("validation_error", "No updatable fields in body", 400)
    return ok(service.plan_dict(service.update_plan(plan, fields)))


# ---------------------------------------------------------------- sessions

@bp.post("/sessions")
@require_auth
def create_session():
    """An extra session on a day of the running plan (an extra easy run, a second physio)."""
    body = require_object(request.get_json(silent=True))
    day = parse_date(body, "date", required=True)
    kind = parse_enum(body, "kind", SESSION_KINDS, required=True)
    category = parse_enum(body, "category", CATEGORIES_BY_KIND[kind], required=True)
    plan = service.plan_on(day)
    if plan is None:
        return fail("validation_error", "'date' is not inside a training plan", 400)
    fields = {
        "date": day, "kind": kind, "category": category,
        "title": parse_str(body, "title", required=True, max_len=100),
        "detail": parse_str(body, "detail"),
        "target_distance_m": parse_int(body, "target_distance_m", min_value=0, max_value=100000),
        "note": parse_str(body, "note"),
    }
    return ok(service.session_payload(service.create_session(plan, fields)), 201)


@bp.get("/sessions/<session_id>")
@require_auth
def get_session(session_id):
    s, err = _load_session(session_id)
    return err or ok(service.session_payload(s))


@bp.patch("/sessions/<session_id>")
@require_auth
def update_session(session_id):
    """Edit or move. A new `date` moves the session (and the habit's due day with it) and
    answers with the warnings for that day."""
    s, err = _load_session(session_id)
    if err:
        return err
    body = require_object(request.get_json(silent=True))
    fields = {}
    if "date" in body:
        fields["date"] = parse_date(body, "date", required=True)
    if "title" in body:
        fields["title"] = parse_str(body, "title", required=True, max_len=100)
    if "detail" in body:
        fields["detail"] = parse_str(body, "detail")
    if "target_distance_m" in body:
        fields["target_distance_m"] = parse_int(body, "target_distance_m", min_value=0, max_value=100000)
    if "note" in body:
        fields["note"] = parse_str(body, "note")
    if not fields:
        return fail("validation_error", "No updatable fields in body", 400)
    return ok(service.update_session(s, fields))


@bp.delete("/sessions/<session_id>")
@require_auth
def delete_session(session_id):
    s, err = _load_session(session_id)
    if err:
        return err
    service.delete_session(s)
    return ok({"deleted": session_id})


@bp.get("/sessions/<session_id>/options")
@require_auth
def session_options(session_id):
    """The move sheet: each day of the week with what is there, events and warnings."""
    s, err = _load_session(session_id)
    return err or ok(service.options(s, _week_arg()))


@bp.post("/sessions/<session_id>/swap")
@require_auth
def swap(session_id):
    s, err = _load_session(session_id)
    if err:
        return err
    body = require_object(request.get_json(silent=True))
    other = service.get_session(body.get("other_id"))
    if other is None:
        return fail("validation_error", "'other_id' does not match a session", 400)
    return ok(service.swap(s, other))


@bp.put("/sessions/<session_id>/status")
@require_auth
def set_status(session_id):
    """done, skipped or open: writes the linked habit's entry on the session's date."""
    s, err = _load_session(session_id)
    if err:
        return err
    body = require_object(request.get_json(silent=True))
    status = parse_enum(body, "status", ("done", "skipped", "open"), required=True)
    return ok(service.set_status(s, status, parse_str(body, "note")))


@bp.post("/sessions/<session_id>/attach")
@require_auth
def attach(session_id):
    """Count an extra run for this session; the session moves to the run's day."""
    s, err = _load_session(session_id)
    if err:
        return err
    body = require_object(request.get_json(silent=True))
    run = service.get_run(body.get("run_id"))
    if run is None:
        return fail("validation_error", "'run_id' does not match a run", 400)
    return ok(service.attach_run(s, run))


@bp.post("/sessions/<session_id>/hold")
@require_auth
def hold(session_id):
    """Apply the knee hint: this long run keeps the last long run's distance."""
    s, err = _load_session(session_id)
    return err or ok(service.hold_distance(s))


# ---------------------------------------------------------------- runs

def _run_fields(body: dict, partial: bool) -> dict:
    out = {}
    if "distance_m" in body or not partial:
        out["distance_m"] = parse_int(body, "distance_m", required=True, min_value=100, max_value=100000)
    if "duration_s" in body or not partial:
        out["duration_s"] = parse_int(body, "duration_s", required=True, min_value=30, max_value=24 * 3600)
    if "avg_hr" in body:
        out["avg_hr"] = parse_int(body, "avg_hr", min_value=30, max_value=250)
    if "effort" in body:
        out["effort"] = parse_int(body, "effort", min_value=1, max_value=10)
    if "knee_pain" in body:
        out["knee_pain"] = parse_int(body, "knee_pain", min_value=0, max_value=10)
    if "note" in body:
        out["note"] = parse_str(body, "note")
    if "started_at" in body:
        out["started_at"] = parse_datetime(body, "started_at")
    return out


@bp.get("/runs")
@require_auth
def list_runs():
    """Recent runs; `?to_rate=1` gives the imported runs still waiting for effort and knee pain."""
    if request.args.get("to_rate") in ("1", "true"):
        return ok(service.runs_to_rate())
    limit = request.args.get("limit", type=int) or 50
    return ok(service.list_runs(max(1, min(limit, 500))))


IMPORT_MAX = 100


def _import_item(raw) -> dict:
    item = require_object(raw)
    return {
        "external_id": parse_str(item, "external_id", required=True, max_len=100),
        "started_at": parse_datetime(item, "started_at", required=True),
        "distance_m": parse_int(item, "distance_m", required=True, min_value=0, max_value=100000),
        "duration_s": parse_int(item, "duration_s", required=True, min_value=30, max_value=24 * 3600),
        "avg_hr": parse_int(item, "avg_hr", min_value=30, max_value=250),
    }


@bp.post("/runs/import")
@require_auth
def import_runs():
    """Running workouts from Apple Health, sent by the iPhone. Per item a status: created,
    merged, exists, duplicate, skipped or invalid; one bad item never stops the rest."""
    body = require_object(request.get_json(silent=True))
    raw = body.get("runs")
    if not isinstance(raw, list):
        return fail("validation_error", "'runs' must be a list", 400)
    if len(raw) > IMPORT_MAX:
        return fail("validation_error", f"At most {IMPORT_MAX} runs per import", 400)
    items, invalid = [], []
    for entry in raw:
        try:
            items.append(_import_item(entry))
        except ValidationError as exc:
            ext = entry.get("external_id") if isinstance(entry, dict) else None
            invalid.append({"external_id": ext, "status": "invalid", "reason": str(exc), "run": None})
    out = service.import_runs(items)
    out["results"] += invalid
    out["invalid"] = len(invalid)
    return ok(out)


@bp.post("/runs")
@require_auth
def create_run():
    body = require_object(request.get_json(silent=True))
    fields = _run_fields(body, partial=False)
    fields["date"] = parse_date(body, "date") or today_local()
    if fields["date"] > today_local():
        return fail("validation_error", "A run cannot be dated in the future", 400)
    fields["source"] = parse_enum(body, "source", RUN_SOURCES, default="manual")
    fields["external_id"] = parse_str(body, "external_id", max_len=100)
    session = None
    if body.get("session_id") is not None:
        session = service.get_session(parse_uuid(body, "session_id"))
        if session is None:
            return fail("validation_error", "'session_id' does not match a session", 400)
    payload, created = service.create_run(fields, session)
    return ok(payload, 201 if created else 200)


@bp.patch("/runs/<run_id>")
@require_auth
def update_run(run_id):
    run, err = _load_run(run_id)
    if err:
        return err
    body = require_object(request.get_json(silent=True))
    if "date" in body or "session_id" in body:
        return fail("validation_error", "A run's date and session cannot change; delete it and log it again", 400)
    fields = _run_fields(body, partial=True)
    if not fields:
        return fail("validation_error", "No updatable fields in body", 400)
    return ok(service.update_run(run, fields))


@bp.delete("/runs/<run_id>")
@require_auth
def delete_run(run_id):
    run, err = _load_run(run_id)
    if err:
        return err
    service.delete_run(run)
    return ok({"deleted": run_id})
