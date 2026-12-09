"""Project Locked In (plan 0d): a training plan, its sessions and the runs logged against them.

Done and skipped are not stored here: a session reads its status from its habit's entry on
its date (tracker_entries), so Today, streaks, the check-in and the report have one truth.
"""
import uuid
from datetime import date, datetime
from typing import Optional

from sqlalchemy import Date, DateTime, ForeignKey, Integer, SmallInteger, String, Text, UniqueConstraint, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from ..extensions import db
from .base import BaseModel, JSONType

SESSION_KINDS = ("run", "gym", "physio")
# Run categories: easy, quality, long, test, race, and gym_run (the short run to the gym on
# Saturday, exempt from the back to back rule). Gym: push, pull, full. Physio: physio.
RUN_CATEGORIES = ("easy", "quality", "long", "test", "race", "gym_run")
GYM_CATEGORIES = ("push", "pull", "full")
SESSION_CATEGORIES = RUN_CATEGORIES + GYM_CATEGORIES + ("physio",)
RUN_SOURCES = ("manual", "apple_health")


class TrainingPlan(BaseModel, db.Model):
    __tablename__ = "training_plans"

    name: Mapped[str] = mapped_column(String(100), nullable=False)
    start_date: Mapped[date] = mapped_column(Date, nullable=False)
    race_date: Mapped[date] = mapped_column(Date, nullable=False)
    race_name: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    race_distance_m: Mapped[int] = mapped_column(Integer, nullable=False, default=21098)
    goal_time_s: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    # Weekday bitmasks, Monday bit 0.
    work_days: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    rest_days: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    # {"run": tracker id, "gym": ..., "physio": ...}: the habit each kind of session ticks.
    habits: Mapped[dict] = mapped_column(JSONType, nullable=False, default=dict)
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)


class TrainingSession(BaseModel, db.Model):
    __tablename__ = "training_sessions"

    plan_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("training_plans.id", ondelete="CASCADE"), nullable=False, index=True)
    tracker_id: Mapped[Optional[uuid.UUID]] = mapped_column(Uuid, ForeignKey("trackers.id", ondelete="SET NULL"), nullable=True, index=True)
    date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    # The date the template gave it; differs from `date` once moved.
    planned_date: Mapped[date] = mapped_column(Date, nullable=False)
    week: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    kind: Mapped[str] = mapped_column(String(10), nullable=False)
    category: Mapped[str] = mapped_column(String(10), nullable=False)
    title: Mapped[str] = mapped_column(String(100), nullable=False)
    detail: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    target_distance_m: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    position: Mapped[int] = mapped_column(SmallInteger, nullable=False, default=0)
    note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)


class Run(BaseModel, db.Model):
    __tablename__ = "runs"
    __table_args__ = (UniqueConstraint("external_id", name="uq_runs_external_id"),)

    date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    started_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    distance_m: Mapped[int] = mapped_column(Integer, nullable=False)
    duration_s: Mapped[int] = mapped_column(Integer, nullable=False)
    avg_hr: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    effort: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    knee_pain: Mapped[Optional[int]] = mapped_column(SmallInteger, nullable=True)
    note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    source: Mapped[str] = mapped_column(String(20), nullable=False, default="manual", server_default="manual")
    external_id: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    session_id: Mapped[Optional[uuid.UUID]] = mapped_column(Uuid, ForeignKey("training_sessions.id", ondelete="SET NULL"), nullable=True, index=True)
