from datetime import date, datetime
from typing import Any, Optional

from sqlalchemy import Boolean, Date, DateTime, SmallInteger, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from ..extensions import db
from .base import BaseModel, JSONType


class WeeklyReview(BaseModel, db.Model):
    """One row per week (Monday).

    Since 2026-12-06 (plan 0c) it holds the Sunday check-in and the emailed report.
    `reflection`, `notes`, `next_week_focus` and `finalized` belong to the v1 review
    (plan 6.11) and stay for earlier weeks.
    """

    __tablename__ = "weekly_reviews"

    week_start: Mapped[date] = mapped_column(Date, nullable=False, unique=True)
    stats_json: Mapped[Optional[Any]] = mapped_column(JSONType, nullable=True)
    reflection: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    reflection_source: Mapped[str] = mapped_column(String(20), nullable=False, default="none")
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    # Draft goals for next week: [{"title", "area", "target_value", "reason"}]
    next_week_focus: Mapped[Optional[Any]] = mapped_column(JSONType, nullable=True)
    finalized: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    finalized_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    generated_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)

    # Check-in (plan 0c). Scores are 1 to 5.
    rating: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    energy: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    sleep: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    stress: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    mood: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    tags: Mapped[Optional[Any]] = mapped_column(JSONType, nullable=True)
    week_note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    weekend_note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    # Whether last week's intent_next was kept: yes, partly, no.
    intent_kept: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    intent_next: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    other_note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    checkin_submitted_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)

    # Report (plan 0c).
    report_json: Mapped[Optional[Any]] = mapped_column(JSONType, nullable=True)
    report_source: Mapped[Optional[str]] = mapped_column(String(20), nullable=True)
    report_generated_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    report_sent_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    report_email_id: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)

    def checkin_dict(self) -> dict:
        from ..utils.dates import iso

        return {
            "rating": self.rating,
            "energy": self.energy,
            "sleep": self.sleep,
            "stress": self.stress,
            "mood": self.mood,
            "tags": list(self.tags or []),
            "week_note": self.week_note,
            "weekend_note": self.weekend_note,
            "intent_kept": self.intent_kept,
            "intent_next": self.intent_next,
            "other_note": self.other_note,
            "submitted_at": iso(self.checkin_submitted_at),
        }

    def to_dict(self) -> dict:
        from ..utils.dates import iso

        return {
            "id": str(self.id),
            "week_start": self.week_start.isoformat(),
            "stats": self.stats_json,
            "reflection": self.reflection,
            "reflection_source": self.reflection_source,
            "notes": self.notes,
            "next_week_focus": self.next_week_focus or [],
            "finalized": self.finalized,
            "finalized_at": iso(self.finalized_at),
            "generated_at": iso(self.generated_at),
            "checkin": self.checkin_dict(),
            "completion": ((self.stats_json or {}).get("overall") or {}).get("rate") if (self.stats_json or {}).get("version") == 2 else None,
            "has_report": bool(self.report_json),
            "report_headline": (self.report_json or {}).get("headline"),
            "report_source": self.report_source,
            "report_generated_at": iso(self.report_generated_at),
            "report_sent_at": iso(self.report_sent_at),
            "created_at": iso(self.created_at),
            "updated_at": iso(self.updated_at),
        }
