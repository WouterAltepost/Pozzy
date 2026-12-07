"""Weekly report: subject, attachment name and the sample send (plan section 0c).

R1 builds the real report on top of this. The sample proves the PDF and email
pipeline on Railway (scripts/report_email_smoke.py) and stays as a manual check.
"""
from datetime import date, timedelta

from ...integrations import email_send
from ...services import report_pdf

MONTHS = ("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")
WEEKDAY_LETTERS = ("M", "T", "W", "T", "F", "S", "S")


def range_label(week_start: date) -> str:
    """'7 to 13 Dec 2026', '30 Nov to 6 Dec 2026' or '29 Dec 2025 to 4 Jan 2026'."""
    end = week_start + timedelta(days=6)
    if week_start.year != end.year:
        return f"{week_start.day} {MONTHS[week_start.month - 1]} {week_start.year} to {end.day} {MONTHS[end.month - 1]} {end.year}"
    if week_start.month != end.month:
        return f"{week_start.day} {MONTHS[week_start.month - 1]} to {end.day} {MONTHS[end.month - 1]} {end.year}"
    return f"{week_start.day} to {end.day} {MONTHS[end.month - 1]} {end.year}"


def report_subject(week_start: date, no_checkin: bool = False, test: bool = False) -> str:
    """Fixed prefix so a Gmail filter on 'Pozzy weekly report' always matches."""
    subject = f"Pozzy weekly report · Week {week_start.isocalendar().week} · {range_label(week_start)}"
    if no_checkin:
        subject += " (no check-in)"
    if test:
        subject += " (test)"
    return subject


def report_filename(week_start: date) -> str:
    year, week, _ = week_start.isocalendar()
    return f"Pozzy-weekly-report-{year}-W{week:02d}.pdf"


def sample_context(week_start: date) -> dict:
    """Made-up numbers in the shape the real report will use. Nothing here is read from the database."""
    habits = [
        {"name": "Gym", "days": ["done"] * 4 + ["missed"] * 3, "done": 4, "due": 7, "streak": 0,
         "trend": [0.57, 0.71, 0.86, 0.71, None, 0.43, 0.57, 0.71, 0.86, 1.0, 0.86, 0.57]},
        {"name": "Creatine", "days": ["done"] * 7, "done": 7, "due": 7, "streak": 23,
         "trend": [0.86, 1.0, 1.0, 0.86, 1.0, 1.0, 1.0, 0.86, 1.0, 1.0, 1.0, 1.0]},
        {"name": "Read 20 minutes", "days": ["done", "done", "skipped", "done", "missed", "done", "done"], "done": 5, "due": 6, "streak": 2,
         "trend": [0.43, 0.57, 0.57, 0.71, 0.57, 0.71, 0.86, 0.71, 0.71, 0.86, 0.71, 0.83]},
        {"name": "Sauna", "days": ["off", "off", "off", "done", "off", "off", "off"], "done": 1, "due": 1, "streak": 6,
         "trend": [1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]},
    ]
    for h in habits:
        h["sparkline"] = report_pdf.sparkline_svg(h["trend"])
    return {
        "week_number": week_start.isocalendar().week,
        "range_label": range_label(week_start),
        "weekday_letters": WEEKDAY_LETTERS,
        "habits": habits,
        "completion": 0.81,
        "completion_delta": 0.06,
        "stars": 4,
        "scores": [("Energy", 3), ("Sleep", 2), ("Stress", 4), ("Mood", 4)],
        "tags": ["exams", "social week"],
    }


def send_sample(week_start: date) -> tuple[str, int]:
    """Render the sample PDF and email it to the owner. Returns (Resend id, PDF size in bytes)."""
    pdf = report_pdf.render_pdf("sample.html", **sample_context(week_start))
    text = (
        f"Test of the weekly report pipeline for week {week_start.isocalendar().week} ({range_label(week_start)}).\n\n"
        "The attached PDF is a sample with made-up numbers. If it opens and looks right, "
        "Railway can render reports and Resend can deliver them.\n\nPozzy"
    )
    message_id = email_send.send_to_owner(
        subject=report_subject(week_start, test=True),
        text=text,
        attachments=[(report_filename(week_start), pdf)],
    )
    return message_id, len(pdf)
