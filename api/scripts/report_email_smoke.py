"""Render a weekly report PDF and optionally email it (plan section 0c, R1).

Sample (made-up numbers, no database, no Claude):
    cd api && .venv/bin/python scripts/report_email_smoke.py --out /path/to/sample.pdf
    cd api && .venv/bin/python scripts/report_email_smoke.py --send

Live (last week's real numbers and check-in, one real Claude call, nothing stored, so the
week's check-in stays open and the Monday job is unaffected):
    cd api && .venv/bin/python scripts/report_email_smoke.py --live --out /path/to/report.pdf

Inside the deployed Railway image (Pango, Resend and the model all real):
    railway ssh --service api python scripts/report_email_smoke.py --live --send

Emails carry "(test)" in the subject. The scheduler is never started, even where
RUN_SCHEDULER=1 is set. Locally WeasyPrint needs `brew install pango`.
"""
import argparse
import sys
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import create_app  # noqa: E402
from app.integrations import email_send  # noqa: E402
from app.models import WeeklyReview  # noqa: E402
from app.modules.reviews import report  # noqa: E402
from app.services import report_pdf  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", help="write the PDF to this path")
    parser.add_argument("--send", action="store_true", help="email the PDF to REPORT_EMAIL_TO")
    parser.add_argument("--live", action="store_true", help="last week's real report instead of the sample (calls Claude)")
    args = parser.parse_args()
    if not args.out and not args.send:
        parser.error("give --out, --send or both")

    app = create_app({"RUN_SCHEDULER": "0"})
    with app.app_context():
        today = datetime.now(ZoneInfo(app.config["TZ"])).date()
        week_start = today - timedelta(days=today.weekday()) - timedelta(days=7)
        print(f"week {week_start.isocalendar().week}: {report.range_label(week_start)}")
        try:
            if args.live:
                data, text, source = report.preview(week_start)
                row = WeeklyReview(week_start=week_start, stats_json=data, report_json=text, report_source=source)
                print(f"text: {source}; headline: {text['headline']}")
                pdf = report.render(row)
            else:
                row = None
                pdf = report_pdf.render_pdf("sample.html", **report.sample_context(week_start))
        except report_pdf.PdfUnavailable as exc:
            print(f"PDF: FAILED, {exc}")
            return 1
        print(f"PDF: ok, {len(pdf)} bytes")
        if args.out:
            Path(args.out).write_bytes(pdf)
            print(f"written to {args.out}")
        if args.send:
            if not email_send.is_configured():
                print("email: FAILED, RESEND_API_KEY, REPORT_EMAIL_FROM or REPORT_EMAIL_TO is missing")
                return 1
            try:
                if row is not None:
                    message_id = email_send.send_to_owner(
                        subject=report.report_subject(week_start, no_checkin=not data["checkin_done"], test=True),
                        text=report.email_body(row),
                        attachments=[(report.report_filename(week_start), pdf)],
                    )
                else:
                    message_id, _ = report.send_sample(week_start)
            except email_send.EmailSendError as exc:
                print(f"email: FAILED, {exc}")
                return 1
            print(f"email: sent, Resend id {message_id}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
