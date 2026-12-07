import uuid
from datetime import date
from typing import Any, Optional

from sqlalchemy import Date, ForeignKey, Text, UniqueConstraint, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from ..extensions import db
from .base import BaseModel, JSONType


class ReviewHabitAnswer(BaseModel, db.Model):
    """Plan 0c. What Wouter said about one habit in one week's check-in.

    `flags` is what the check-in showed when he answered, so the answer stays
    readable later even if entries change. `blockers` and `helpers` hold reason
    codes from modules/reviews/checkin.py.
    """

    __tablename__ = "review_habit_answers"
    __table_args__ = (UniqueConstraint("week_start", "tracker_id", name="uq_review_habit_answers_week_tracker"),)

    week_start: Mapped[date] = mapped_column(Date, nullable=False)
    tracker_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("trackers.id", ondelete="CASCADE"), nullable=False, index=True)
    flags: Mapped[Any] = mapped_column(JSONType, nullable=False, default=list)
    blockers: Mapped[Any] = mapped_column(JSONType, nullable=False, default=list)
    helpers: Mapped[Any] = mapped_column(JSONType, nullable=False, default=list)
    note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

    def to_dict(self) -> dict:
        return {
            "tracker_id": str(self.tracker_id),
            "week_start": self.week_start.isoformat(),
            "flags": list(self.flags or []),
            "blockers": list(self.blockers or []),
            "helpers": list(self.helpers or []),
            "note": self.note,
        }
