"""Weekly report plumbing (plan 0c): subject, filename, Resend client, PDF render."""
import base64
from datetime import date

import httpx
import pytest

from app.integrations import email_send
from app.modules.reviews import report
from app.services import report_pdf


def test_range_label_same_month_cross_month_cross_year():
    assert report.range_label(date(2026, 12, 7)) == "7 to 13 Dec 2026"
    assert report.range_label(date(2026, 11, 30)) == "30 Nov to 6 Dec 2026"
    assert report.range_label(date(2025, 12, 29)) == "29 Dec 2025 to 4 Jan 2026"


def test_subject_has_fixed_prefix_week_and_flags():
    assert report.report_subject(date(2026, 11, 30)) == "Pozzy weekly report · Week 49 · 30 Nov to 6 Dec 2026"
    assert report.report_subject(date(2026, 11, 30), no_checkin=True).endswith("2026 (no check-in)")
    assert report.report_subject(date(2026, 11, 30), test=True).endswith("2026 (test)")
    # ISO week 1 of 2026 starts in December 2025.
    assert report.report_subject(date(2025, 12, 29)).startswith("Pozzy weekly report · Week 1 · ")


def test_filename_uses_iso_year_and_two_digit_week():
    assert report.report_filename(date(2026, 11, 30)) == "Pozzy-weekly-report-2026-W49.pdf"
    assert report.report_filename(date(2025, 12, 29)) == "Pozzy-weekly-report-2026-W01.pdf"


def _configure(app):
    app.config.update(RESEND_API_KEY="re_test", REPORT_EMAIL_FROM="Pozzy <onboarding@resend.dev>", REPORT_EMAIL_TO="owner@example.com")


def test_send_refuses_without_config(app):
    app.config.update(RESEND_API_KEY=None, REPORT_EMAIL_FROM=None, REPORT_EMAIL_TO=None)
    assert email_send.is_configured() is False
    with pytest.raises(email_send.EmailNotConfigured):
        email_send.send_to_owner("s", "t")


def test_send_posts_to_owner_with_base64_attachment(app, monkeypatch):
    _configure(app)
    seen = {}

    def fake_post(url, json, headers, timeout):
        seen.update(url=url, json=json, headers=headers)
        return httpx.Response(200, json={"id": "msg_1"})

    monkeypatch.setattr(email_send.httpx, "post", fake_post)
    message_id = email_send.send_to_owner("Subject", "Body", attachments=[("r.pdf", b"%PDF-1.7 data")])

    assert message_id == "msg_1"
    assert seen["url"] == "https://api.resend.com/emails"
    assert seen["headers"]["Authorization"] == "Bearer re_test"
    body = seen["json"]
    assert body["to"] == ["owner@example.com"]
    assert body["from"] == "Pozzy <onboarding@resend.dev>"
    assert body["subject"] == "Subject" and body["text"] == "Body" and "html" not in body
    assert body["attachments"] == [{"filename": "r.pdf", "content": base64.b64encode(b"%PDF-1.7 data").decode()}]


def test_send_raises_on_refusal_and_on_network_error(app, monkeypatch):
    _configure(app)
    monkeypatch.setattr(email_send.httpx, "post", lambda *a, **k: httpx.Response(403, text="only your own address"))
    with pytest.raises(email_send.EmailSendError, match="403"):
        email_send.send_to_owner("s", "t")

    def boom(*a, **k):
        raise httpx.ConnectError("down")

    monkeypatch.setattr(email_send.httpx, "post", boom)
    with pytest.raises(email_send.EmailSendError, match="unreachable"):
        email_send.send_to_owner("s", "t")


def test_sparkline_gaps_and_last_dot():
    svg = str(report_pdf.sparkline_svg([0.5, None, 0.2, 1.0]))
    assert svg.count("<path") == 2  # the None splits the line in two
    assert svg.count("<circle") == 1
    assert str(report_pdf.sparkline_svg([])).startswith("<svg")


def test_sample_pdf_renders(app):
    try:
        pdf = report_pdf.render_pdf("sample.html", **report.sample_context(date(2026, 11, 30)))
    except report_pdf.PdfUnavailable as exc:
        pytest.skip(f"Pango not installed here: {exc}")
    assert pdf.startswith(b"%PDF")
    assert len(pdf) > 5000
