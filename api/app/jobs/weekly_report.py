"""weekly_report: every 15 minutes, acts between Monday 08:00 and the Wednesday 20:00 cutoff (plan 0c).

Sends last week's report once: at 08:00 Monday when the check-in was submitted, right after
a later submit, or at the cutoff without the check-in. Idempotent through
weekly_reviews.report_sent_at; a failed email is retried on the next run without a second
Claude call (modules/reviews/report.py::run_due).
"""
from ..utils.dates import now_utc
from ._runner import run_job

now_fn = now_utc


def run(app) -> str:
    def work():
        from ..modules.reviews import report

        return report.run_due(now_fn())

    return run_job(app, "weekly_report", work)
