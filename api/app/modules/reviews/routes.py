from flask import Blueprint, Response, request

from ...auth import require_auth
from ...errors import fail, ok
from ...utils.dates import today_local, week_start_of
from ...integrations import email_send
from ...services import report_pdf
from ...utils.validation import date_from_str, parse_bool, register_validation_handler, require_object
from . import checkin, history, report, service

bp = Blueprint("reviews", __name__, url_prefix="/api/reviews")
register_validation_handler(bp)


def _week(raw: str):
    if raw in ("current", "this"):
        return week_start_of(today_local())
    return week_start_of(date_from_str(raw, "week"))


@bp.get("")
@require_auth
def list_reviews():
    """The archive: one row per week, newest first (plan 0c, History)."""
    limit = request.args.get("limit", type=int) or 104
    return ok(history.archive(limit=max(1, min(limit, 520))))


@bp.get("/checkin")
@require_auth
def active_checkin():
    """What Today shows (plan 0c): the check-in card for right now or null, and the one
    thing planned for the running week or null."""
    week = checkin.active_week()
    return ok({"checkin": checkin.summary(week) if week else None, "intention": history.intention()})


@bp.get("/<week>/checkin")
@require_auth
def get_checkin(week):
    return ok(checkin.payload(_week(week)))


@bp.put("/<week>/checkin")
@require_auth
def save_checkin(week):
    """Save a draft (any subset of fields) or submit with `submit: true`. 409 once the report is sent."""
    body = require_object(request.get_json(silent=True))
    try:
        return ok(checkin.save(_week(week), body))
    except checkin.CheckinLocked as exc:
        return fail("checkin_locked", str(exc), 409)


@bp.get("/<week>/report.pdf")
@require_auth
def report_file(week):
    """The week's report as a PDF, rendered from the stored numbers and text."""
    row = service.get_review(_week(week))
    if row is None or not row.report_json:
        return fail("not_found", "No report for that week yet", 404)
    try:
        pdf = report.render(row)
    except report_pdf.PdfUnavailable as exc:
        return fail("pdf_unavailable", str(exc), 503)
    filename = report.report_filename(row.week_start)
    return Response(pdf, mimetype="application/pdf", headers={"Content-Disposition": f'inline; filename="{filename}"'})


@bp.post("/<week>/report")
@require_auth
def regenerate_report(week):
    """Write the report again now (Claude, or the plain version). `send: true` also emails it,
    which marks it sent and locks the check-in. `rewrite: false` with `send: true` emails the
    stored report again without writing a new one."""
    body = require_object(request.get_json(silent=True) or {})
    send = parse_bool(body, "send", default=False)
    rewrite = parse_bool(body, "rewrite", default=True)
    row = service.get_review(_week(week))
    if rewrite or row is None or not row.report_json:
        row = report.generate(_week(week))
    if send:
        try:
            report.deliver(row)
        except (email_send.EmailNotConfigured, email_send.EmailSendError, report_pdf.PdfUnavailable) as exc:
            return fail("send_failed", str(exc), 502)
    return ok(row.to_dict())


@bp.get("/<week>")
@require_auth
def get_review(week):
    row = service.get_review(_week(week))
    return ok(row.to_dict() if row else None)


@bp.post("/<week>/generate")
@require_auth
def generate(week):
    """Compute stats and draft the reflection and next week's focus. Overwrites an unfinalized draft."""
    return ok(service.generate_review(_week(week), force=True).to_dict())


@bp.post("/<week>/refresh-stats")
@require_auth
def refresh_stats(week):
    row = service.get_review(_week(week))
    if row is None:
        return fail("not_found", "No review for that week yet", 404)
    return ok(service.refresh_stats(row).to_dict())


@bp.patch("/<week>")
@require_auth
def update(week):
    row = service.get_review(_week(week))
    if row is None:
        return fail("not_found", "No review for that week yet", 404)
    body = require_object(request.get_json(silent=True))
    fields = {k: body[k] for k in ("notes", "reflection", "next_week_focus") if k in body}
    if not fields:
        return fail("validation_error", "Nothing to update", 400)
    return ok(service.update_review(row, fields).to_dict())


@bp.post("/<week>/finalize")
@require_auth
def finalize(week):
    row = service.get_review(_week(week))
    if row is None:
        return fail("not_found", "No review for that week yet", 404)
    row, created = service.finalize_review(row)
    return ok({"review": row.to_dict(), "created_goals": created})
