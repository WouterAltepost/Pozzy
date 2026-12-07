"""Render the sample weekly report PDF and optionally email it (plan section 0c, R1).

Locally (needs `brew install pango`):
    cd api && .venv/bin/python scripts/report_email_smoke.py --out /path/to/sample.pdf
    cd api && .venv/bin/python scripts/report_email_smoke.py --send

Inside the deployed Railway image, to prove Pango is there and Resend delivers:
    railway ssh --service api python scripts/report_email_smoke.py --send

Uses the week that ended last Sunday. Never touches the database and never
starts the scheduler, even where RUN_SCHEDULER=1 is set.
"""
import argparse
import sys
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import create_app  # noqa: E402
from app.integrations import email_send  # noqa: E402
from app.modules.reviews import report  # noqa: E402
from app.services import report_pdf  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", help="write the PDF to this path")
    parser.add_argument("--send", action="store_true", help="email the PDF to REPORT_EMAIL_TO")
    args = parser.parse_args()
    if not args.out and not args.send:
        parser.error("give --out, --send or both")

    app = create_app({"RUN_SCHEDULER": "0"})
    with app.app_context():
        today = datetime.now(ZoneInfo(app.config["TZ"])).date()
        week_start = today - timedelta(days=today.weekday()) - timedelta(days=7)
        print(f"week {week_start.isocalendar().week}: {report.range_label(week_start)}")
        print(f"subject: {report.report_subject(week_start, test=True)}")
        try:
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
                message_id, _ = report.send_sample(week_start)
            except email_send.EmailSendError as exc:
                print(f"email: FAILED, {exc}")
                return 1
            print(f"email: sent, Resend id {message_id}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
