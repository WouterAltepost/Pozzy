"""Outbound email through Resend's HTTPS API (plan section 0c).

The only email Pozzy sends is the weekly report, and only to REPORT_EMAIL_TO,
Wouter's own address: callers cannot pass a recipient. Railway blocks SMTP
below the Pro plan, so this goes over HTTPS. The IMAP client stays read-only
(hard rule 8).
"""
import base64
import logging

import httpx
from flask import current_app

log = logging.getLogger(__name__)

RESEND_URL = "https://api.resend.com/emails"
TIMEOUT_S = 30
REQUIRED_KEYS = ("RESEND_API_KEY", "REPORT_EMAIL_FROM", "REPORT_EMAIL_TO")


class EmailNotConfigured(RuntimeError):
    """One of RESEND_API_KEY, REPORT_EMAIL_FROM, REPORT_EMAIL_TO is missing."""


class EmailSendError(RuntimeError):
    """Resend was unreachable or refused the message."""


def is_configured() -> bool:
    return all(current_app.config.get(key) for key in REQUIRED_KEYS)


def send_to_owner(subject: str, text: str, html: str | None = None, attachments: list[tuple[str, bytes]] | None = None) -> str:
    """Send one email to REPORT_EMAIL_TO. Returns Resend's message id.

    `attachments` is a list of (filename, bytes). Raises EmailNotConfigured or
    EmailSendError; never retries, the caller's job decides that.
    """
    cfg = current_app.config
    missing = [key for key in REQUIRED_KEYS if not cfg.get(key)]
    if missing:
        raise EmailNotConfigured("Missing " + ", ".join(missing))

    payload = {
        "from": cfg["REPORT_EMAIL_FROM"],
        "to": [cfg["REPORT_EMAIL_TO"]],
        "subject": subject,
        "text": text,
    }
    if html:
        payload["html"] = html
    if attachments:
        payload["attachments"] = [
            {"filename": name, "content": base64.b64encode(data).decode("ascii")} for name, data in attachments
        ]

    try:
        resp = httpx.post(
            RESEND_URL,
            json=payload,
            headers={"Authorization": f"Bearer {cfg['RESEND_API_KEY']}"},
            timeout=TIMEOUT_S,
        )
    except httpx.HTTPError as exc:
        raise EmailSendError(f"Resend unreachable: {exc}") from exc
    if resp.status_code >= 300:
        raise EmailSendError(f"Resend answered {resp.status_code}: {resp.text[:300]}")
    message_id = (resp.json() or {}).get("id") or ""
    log.info("email_send: sent %r as %s", subject, message_id)
    return message_id
