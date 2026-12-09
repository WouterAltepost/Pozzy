"""Create the Project Locked In plan (plan 0d) against the database in DATABASE_URL.

Run it once in the live container (`railway ssh`, then `cd /app`), first to see the habits:

    python scripts/locked_in_setup.py list

then to create the plan, linking habits by name. A day habit is linked as it is; a missing
one is created with --create-missing; a week habit (e.g. Run, 3 a week) cannot follow a
plan, so pass another name and let --create-missing make a day habit for it:

    python scripts/locked_in_setup.py create --start 2026-12-14 --goal 1:50:00 \
        --run Run --gym Gym --physio Physio --create-missing --ask-in-review --dry-run

Drop --dry-run to write. Linked habits keep their own schedule before and after the plan;
inside it they are due on the plan's days.
"""
import argparse
import sys
from datetime import date

from sqlalchemy import select

from app import create_app
from app.extensions import db
from app.models import Area, Tracker
from app.modules.trackers import service as trackers
from app.modules.training import service as training
from app.modules.training import template
from app.utils.validation import ValidationError


def _goal(text: str | None) -> int | None:
    if not text:
        return None
    parts = [int(p) for p in text.split(":")]
    while len(parts) < 3:
        parts.insert(0, 0)
    h, m, s = parts
    return h * 3600 + m * 60 + s


def _list() -> None:
    for t in trackers.list_trackers():
        period = "week" if trackers.is_weekly(t) else "day"
        print(f"{t.name:24} {t.type:12} {period:5} {t.schedule or 'daily':13} {t.id}")


def _resolve(kind: str, name: str, create: bool) -> tuple[Tracker, bool]:
    matches = [t for t in trackers.list_trackers() if t.name.strip().lower() == name.strip().lower()]
    if len(matches) > 1:
        sys.exit(f"More than one active habit is called '{name}'; rename one first.")
    if matches:
        t = matches[0]
        if trackers.is_weekly(t):
            sys.exit(f"'{t.name}' is a week habit and cannot follow a plan. Pass another --{kind} name with --create-missing.")
        return t, False
    if not create:
        sys.exit(f"No active habit called '{name}'. Add --create-missing to create it.")
    health = db.session.scalar(select(Area).where(Area.name == "Health"))
    t = Tracker(name=name, type="daily_bool", target_period="day", target_value=1, icon=template.HABITS[kind]["icon"],
                schedule="weekdays", schedule_days=template.HABITS[kind]["days"],
                area_id=health.id if health else None, sort_order=max((x.sort_order for x in trackers.list_trackers(True)), default=0) + 1)
    db.session.add(t)
    db.session.flush()
    return t, True


def _create(args) -> None:
    start = date.fromisoformat(args.start)
    linked = {}
    for kind in ("run", "gym", "physio"):
        t, made = _resolve(kind, getattr(args, kind), args.create_missing)
        linked[kind] = t
        print(f"{kind:7} -> {t.name} ({'new' if made else 'existing'}, {t.id})")
        if args.ask_in_review:
            t.ask_in_review = True
    if args.dry_run:
        db.session.rollback()
        print("Dry run: nothing written.")
        return
    try:
        # New habits and the plan land in one commit, so a refused plan leaves nothing behind.
        plan = training.create_plan(start_date=start, goal_time_s=_goal(args.goal), habits=linked)
    except (training.Conflict, ValidationError) as exc:
        db.session.rollback()
        sys.exit(f"Not created: {exc.message}")
    d = training.plan_dict(plan)
    print(f"Created '{d['name']}': {d['start_date']} to {d['race_date']}, {d['weeks']} weeks, goal {args.goal or 'none'}.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list")
    c = sub.add_parser("create")
    c.add_argument("--start", required=True, help="Monday of week 1, YYYY-MM-DD")
    c.add_argument("--goal", help="goal time, H:MM:SS")
    c.add_argument("--run", default="Run")
    c.add_argument("--gym", default="Gym")
    c.add_argument("--physio", default="Physio")
    c.add_argument("--create-missing", action="store_true")
    c.add_argument("--ask-in-review", action="store_true", help="give the three habits a card in the Sunday check-in")
    c.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    app = create_app()
    with app.app_context():
        _list() if args.cmd == "list" else _create(args)


if __name__ == "__main__":
    main()
