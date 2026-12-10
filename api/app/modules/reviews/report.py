"""Weekly report (plan section 0c): numbers, text, PDF, email, and when to send.

Python computes every number once (`build_data`, stored in weekly_reviews.stats_json).
Claude writes the prose around them (`claude_client.write_weekly_report`, stored in
report_json); without AI `fallback_text` writes a plain version in the same shape. The PDF
renders from those two stored blobs, so a sent report can be rendered again at any time.
`deliver` emails it (unless the setting is off) and sets report_sent_at, which locks the
check-in. `run_due` is the `weekly_report` job: Monday 08:00 for a submitted check-in,
right after a later submit, or at the Wednesday 20:00 cutoff without one.
"""
import logging
from datetime import date, datetime, time, timedelta

from sqlalchemy import select

from ...extensions import db
from ...integrations import claude_client, email_send
from ...models import ReviewHabitAnswer, Tracker, WeeklyReview
from ...services import report_pdf, week_patterns
from ...settings_defaults import get_setting
from ...utils import dates
from ..trackers import service as trackers
from ..training import service as training

log = logging.getLogger(__name__)

MONTHS = ("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")
WEEKDAY_LETTERS = ("M", "T", "W", "T", "F", "S", "S")
WEEKDAY_NAMES = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
TREND_WEEKS = 12      # sparklines and the overall trend
CONTEXT_WEEKS = 8     # earlier check-ins Claude reads for patterns
SEND_TIME = time(8, 0)  # Monday, local
TEXT_FIELDS = ("summary", "what_worked", "what_got_in_the_way", "patterns", "body_and_mind", "training", "tasks_and_goals", "next_week")
KEPT_LABELS = {"yes": "kept", "partly": "partly kept", "no": "not kept"}
GRID_FLAGS = ("missed_days", "miss_run")  # what the Monday to Sunday dots already say


# --- names and labels -------------------------------------------------------------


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


def _pct(rate: float | None) -> int | None:
    return None if rate is None else round(rate * 100)


def _fmt(value) -> str:
    return str(int(value)) if float(value).is_integer() else f"{value:g}"


def _mean(values: list[float]) -> float | None:
    return round(sum(values) / len(values), 3) if values else None


def _clock(seconds: int | float | None) -> str:
    """1:52:30, or 31:05 under an hour."""
    if seconds is None:
        return ""
    s = int(round(seconds))
    h, rest = divmod(s, 3600)
    m, sec = divmod(rest, 60)
    return f"{h}:{m:02d}:{sec:02d}" if h else f"{m}:{sec:02d}"


def _km_label(m: int | float | None) -> str:
    """Metres as km with one decimal, a whole number without it: 4.1, 5, 21.1."""
    v = round((m or 0) / 1000, 1)
    return f"{v:.0f}" if v.is_integer() else f"{v:.1f}"


def _day_label(iso_day: str) -> str:
    d = date.fromisoformat(iso_day)
    return f"{WEEKDAY_NAMES[d.weekday()]} {d.day} {MONTHS[d.month - 1]}"


def _training_data(week_start: date, today: date) -> dict | None:
    """Locked In's numbers for the week; a failure there never stops the report."""
    try:
        return training.report_week(week_start, today)
    except Exception:
        log.exception("report: training.report_week raised")
        return None


def _schedule_label(t: Tracker) -> str:
    if trackers.is_weekly(t):
        if t.target_value:
            if t.unit and t.type != "weekly_count":
                return f"{_fmt(t.target_value)} {t.unit} a week"
            return "once a week" if t.target_value == 1 else f"{_fmt(t.target_value)} times a week"
        return "any day of the week"
    if t.schedule == "weekdays" and t.schedule_days:
        return ", ".join(WEEKDAY_NAMES[i] for i in range(7) if (t.schedule_days >> i) & 1)
    if t.schedule == "every_n_days" and t.schedule_n:
        return f"every {t.schedule_n} days"
    return "every day"


def _reason_labels() -> tuple[dict, dict]:
    from .checkin import BLOCKERS, HELPERS

    return dict(BLOCKERS), dict(HELPERS)


def _answer_dict(answer: ReviewHabitAnswer | None, blockers: dict, helpers: dict) -> dict | None:
    if answer is None:
        return None
    return {
        "blockers": [blockers.get(c, c) for c in answer.blockers or []],
        "helpers": [helpers.get(c, c) for c in answer.helpers or []],
        "note": answer.note,
    }


def _has_checkin_content(row: WeeklyReview | None, answers: list) -> bool:
    if row is None:
        return False
    if row.checkin_submitted_at is not None:
        return True
    fields = (row.rating, row.energy, row.sleep, row.stress, row.mood, row.week_note, row.weekend_note, row.intent_next, row.other_note, row.intent_kept)
    return any(v not in (None, "") for v in fields) or bool(row.tags) or any(a.blockers or a.helpers or a.note for a in answers)


# --- the numbers ------------------------------------------------------------------


def _tasks_and_goals(week_start: date) -> dict | None:
    """A short look at tasks and weekly goals, from the v1 review snapshot. None if it fails."""
    from ...services import review_stats

    try:
        snap = review_stats.compute(week_start)
    except Exception:
        log.exception("report: tasks and goals snapshot failed")
        db.session.rollback()
        return None
    tasks, goals = snap["tasks"], snap["goals"]
    return {
        "tasks_done": tasks["done"],
        "tasks_done_titles": tasks["done_titles"][:8],
        "tasks_overdue": tasks["overdue"],
        "tasks_open": tasks["open"],
        "goals_total": goals["total"],
        "goals_done": goals["done"],
        "goals": goals["items"][:8],
    }


def build_data(week_start: date, now: datetime | None = None) -> dict:
    """Every number the report shows, for one week. Stored as weekly_reviews.stats_json."""
    from .checkin import get_review

    now = now or dates.now_utc()
    today = dates.today_local(now)
    week_end = week_start + timedelta(days=6)
    blockers, helpers = _reason_labels()

    active = trackers.list_trackers()
    history = trackers.entries_between([t.id for t in active], date(1970, 1, 1), week_end) if active else {}
    row = get_review(week_start)
    answers = {a.tracker_id: a for a in db.session.scalars(select(ReviewHabitAnswer).where(ReviewHabitAnswer.week_start == week_start)).all()}

    habits = []
    rates_by_week: list[list[float]] = [[] for _ in range(TREND_WEEKS)]  # index 0 is the oldest week
    for t in active:
        by_date = history.get(t.id, {})
        a = week_patterns.analyse(t, by_date, week_start, today)
        trend = []
        for i in range(TREND_WEEKS):
            ws = week_start - timedelta(days=7 * (TREND_WEEKS - 1 - i))
            r = week_patterns.week_rate(t, by_date, ws, today)
            trend.append(round(r, 3) if r is not None else None)
            if r is not None:
                rates_by_week[i].append(r)
        habits.append({
            "id": str(t.id),
            "name": t.name,
            "icon": t.icon,
            "asked": bool(t.ask_in_review),
            "weekly": trackers.is_weekly(t),
            "schedule": _schedule_label(t),
            **{key: a[key] for key in ("days", "done", "due", "rate", "avg_4w", "streak", "best_streak", "summary", "flags", "notes")},
            "trend": trend,
            "answer": _answer_dict(answers.get(t.id), blockers, helpers),
        })

    overall_trend = [_mean(rates) for rates in rates_by_week]
    earlier4 = [r for r in overall_trend[-5:-1] if r is not None]

    previous = get_review(week_start - timedelta(days=7))
    earlier_weeks = _earlier_weeks(week_start, overall_trend, blockers, helpers)
    checkin = row.checkin_dict() if row else WeeklyReview(week_start=week_start).checkin_dict()
    return {
        "version": 2,
        "week_start": week_start.isoformat(),
        "week_end": week_end.isoformat(),
        "week_number": week_start.isocalendar().week,
        "range_label": range_label(week_start),
        "built_at": now.isoformat(),
        "checkin_done": _has_checkin_content(row, list(answers.values())),
        "checkin": checkin,
        "last_intent": previous.intent_next if previous else None,
        "overall": {
            "rate": overall_trend[-1],
            "last_week": overall_trend[-2],
            "avg_4w": _mean(earlier4) if len(earlier4) >= week_patterns.AVG_MIN_WEEKS else None,
            "trend": overall_trend,
        },
        "habits": habits,
        "work": _tasks_and_goals(week_start),
        "training": _training_data(week_start, today),
        "earlier_weeks": earlier_weeks,
    }


def _earlier_weeks(week_start: date, overall_trend: list, blockers: dict, helpers: dict) -> list[dict]:
    """Up to 8 earlier weeks that have a check-in, newest first, for Claude's patterns paragraph."""
    starts = [week_start - timedelta(days=7 * k) for k in range(1, CONTEXT_WEEKS + 1)]
    rows = {r.week_start: r for r in db.session.scalars(select(WeeklyReview).where(WeeklyReview.week_start.in_(starts))).all()}
    answers: dict = {}
    for a in db.session.scalars(select(ReviewHabitAnswer).where(ReviewHabitAnswer.week_start.in_(starts))).all():
        answers.setdefault(a.week_start, []).append(a)
    names = {t.id: t.name for t in trackers.list_trackers(include_inactive=True)}
    out = []
    for k, ws in enumerate(starts, start=1):
        row = rows.get(ws)
        week_answers = answers.get(ws, [])
        if not _has_checkin_content(row, week_answers):
            continue
        idx = TREND_WEEKS - 1 - k
        out.append({
            "week_number": ws.isocalendar().week,
            "dates": range_label(ws),
            "completion_pct": _pct(overall_trend[idx]) if idx >= 0 else None,
            "stars": row.rating,
            "energy": row.energy,
            "sleep": row.sleep,
            "stress": row.stress,
            "mood": row.mood,
            "tags": list(row.tags or []),
            "week_line": row.week_note,
            "weekend_line": row.weekend_note,
            "intention_for_next_week": row.intent_next,
            "habit_answers": [
                {"habit": names.get(a.tracker_id, "a deleted habit"), **_answer_dict(a, blockers, helpers)}
                for a in week_answers
                if a.blockers or a.helpers or a.note
            ],
        })
    return out


def prompt_payload(data: dict) -> dict:
    """What Claude reads: the stored numbers, trimmed, percentages as whole numbers."""
    c = data["checkin"]
    o = data["overall"]
    checkin = {
        "stars": c.get("rating"),
        "energy": c.get("energy"),
        "sleep": c.get("sleep"),
        "stress": c.get("stress"),
        "mood": c.get("mood"),
        "tags": c.get("tags") or [],
        "week_line": c.get("week_note"),
        "weekend_line": c.get("weekend_note"),
        "anything_else": c.get("other_note"),
        "last_weeks_intention": data.get("last_intent"),
        "last_weeks_intention_kept": c.get("intent_kept"),
        "intention_for_next_week": c.get("intent_next"),
    }
    habits = []
    for h in data["habits"]:
        habits.append({
            "id": h["id"],
            "name": h["name"],
            "asked": h["asked"],
            "schedule": h["schedule"],
            "days": ", ".join(f"{d['weekday']} {d['state'].replace('_', ' ')}" for d in h["days"]),
            "summary": h["summary"],
            "done": h["done"],
            "due": h["due"],
            "completion_pct": _pct(h["rate"]),
            "avg_4w_pct": _pct(h["avg_4w"]),
            "streak": h["streak"],
            "best_streak": h["best_streak"],
            "flags": [("Went well: " if f["kind"] == "went_well" else "Slipped: ") + f["text"] for f in h["flags"]],
            "you_said": h["answer"],
            "day_notes": [{"day": n["weekday"], "note": n["note"]} for n in h["notes"]],
        })
    return {
        "week": {"number": data["week_number"], "dates": data["range_label"], "checkin_done": data["checkin_done"]},
        "overall": {
            "completion_pct": _pct(o["rate"]),
            "last_week_pct": _pct(o["last_week"]),
            "avg_4w_pct": _pct(o["avg_4w"]),
            "trend_12_weeks_pct": [_pct(r) for r in o["trend"]],
        },
        "checkin": {k: v for k, v in checkin.items() if v not in (None, "", [])},
        "habits": habits,
        "tasks_and_goals": data.get("work"),
        "training": training_prompt(data.get("training")),
        "earlier_weeks": data.get("earlier_weeks", []),
    }


KIND_NAMES = {"run": "runs", "gym": "gym sessions", "physio": "physio sessions"}


def _vs_goal(diff: int | None) -> str | None:
    if diff is None:
        return None
    if abs(diff) < 5:
        return "on the goal"
    return f"{_clock(abs(diff))} {'slower' if diff > 0 else 'faster'} than the goal"


def training_prompt(t: dict | None) -> dict | None:
    """Locked In for Claude: the same numbers as the PDF block, as readable strings."""
    if not t:
        return None
    nxt = t.get("next_week")
    next_week = None
    if nxt:
        next_week = {
            "week": nxt["week"],
            "km_planned": nxt["km_planned"],
            "long_run": f"{nxt['long']['title']}, {_km_label(nxt['long']['distance_m'])} km on {nxt['long']['weekday']}" if nxt.get("long") else None,
            "test_or_race": f"{nxt['test']['title']} on {nxt['test']['weekday']}" if nxt.get("test") else None,
        }
    if t.get("starts"):
        return {
            "plan": t["plan_name"],
            "starts": _day_label(t["starts"]),
            "race": f"{t.get('race_name') or 'Race'} on {_day_label(t['race_date'])}",
            "goal": _clock(t.get("goal_time_s")) or None,
            "first_week": next_week,
        }
    pred = t.get("prediction")
    return {
        "plan": t["plan_name"],
        "plan_week": f"{t['week']} of {t['weeks_total']}",
        "days_to_race_from_sunday": t["days_to_race"],
        "goal": _clock(t.get("goal_time_s")) or None,
        "sessions": {KIND_NAMES.get(k, k): f"{v['done']} of {v['total']} done" + (f", {v['skipped']} skipped" if v["skipped"] else "") + (f", {v['missed']} missed" if v["missed"] else "") for k, v in t["kinds"].items()},
        "km": {"planned": t["km_planned"], "run": t["km_done"]},
        "long_run": {
            "title": t["long"]["title"], "day": t["long"]["weekday"], "planned_km": _km_label(t["long"]["planned_m"]),
            "run_km": _km_label(t["long"]["done_m"]) if t["long"]["done_m"] else None, "status": t["long"]["status"],
        } if t.get("long") else None,
        "runs": [
            {
                "day": r["weekday"], "counted_for": r["session"] or "extra run", "km": _km_label(r["distance_m"]),
                "time": _clock(r["duration_s"]), "pace_per_km": _clock(r["pace_s_per_km"]),
                "effort_1_to_10": r["effort"], "knee_pain_0_to_10": r["knee_pain"],
            }
            for r in t["runs"]
        ],
        "highest_knee_pain": t.get("knee_max"),
        "knee_rule": f"knee pain at most 3 of 10 during a run and no worse the next morning, else walk and hold the distance the next week; Pozzy flags {t['knee_limit']} or more",
        "moved": [f"{m['title']} from {m['from']} to {m['to']}" for m in t.get("moved", [])],
        "skipped": [f"{x['title']} on {x['weekday']}" + (f" (\"{x['note']}\")" if x.get("note") else "") for x in t.get("skipped", [])],
        "missed": [f"{x['title']} on {x['weekday']}" for x in t.get("missed", [])],
        "prediction": {
            "half_marathon": _clock(pred["half_s"]), "against_goal": _vs_goal(pred.get("vs_goal_s")),
            "from": f"{pred['from_title']} on {_day_label(pred['from_date'])}",
        } if pred else None,
        "next_test": f"{t['next_test']['title']} on {_day_label(t['next_test']['date'])}" if t.get("next_test") else None,
        "next_week": next_week,
    }


# --- the text without AI ------------------------------------------------------------


def fallback_text(data: dict) -> dict:
    """The report's text without Claude: the numbers and his own words, in the same shape."""
    o, c = data["overall"], data["checkin"]
    pct, last, avg = _pct(o["rate"]), _pct(o["last_week"]), _pct(o["avg_4w"])

    if pct is None:
        headline = "A quiet week: no habit was due"
    elif last is None:
        headline = f"{pct}% of your habits done this week"
    else:
        diff = pct - last
        change = "level with" if diff == 0 else (f"up {diff} points on" if diff > 0 else f"down {-diff} points on")
        headline = f"{pct}% of your habits done, {change} last week"

    first = [f"Week {data['week_number']}, {data['range_label']}."]
    if pct is not None:
        first.append(f"You did {pct}% of what was due" + (f", against {last}% last week" if last is not None else "") + (f" and {avg}% over the four weeks before" if avg is not None else "") + ".")
    paragraphs = [" ".join(first)]
    if data["checkin_done"]:
        # His week and weekend lines sit right under the summary in the PDF, so they are not repeated here.
        tags = c.get("tags") or []
        tag_text = " and ".join([", ".join(tags[:-1]), tags[-1]] if len(tags) > 1 else tags)
        if c.get("rating") and tags:
            paragraphs.append(f"You gave the week {c['rating']} of 5 stars and tagged it {tag_text}.")
        elif c.get("rating"):
            paragraphs.append(f"You gave the week {c['rating']} of 5 stars.")
        elif tags:
            paragraphs.append(f"You tagged the week {tag_text}.")
    else:
        paragraphs.append("There was no check-in this week, so this report has the numbers only.")

    # The PDF already shows each habit's flags as chips and his answers word for word, and the
    # Next week box quotes both intentions, so the plain text only adds what is not on the page.
    worked, in_way = [], []
    for h in data["habits"]:
        a = h["answer"] or {}
        if a.get("helpers"):
            worked.append(f"{h['name']}: " + ", ".join(a["helpers"]).lower())
        if a.get("blockers"):
            in_way.append(f"{h['name']}: " + ", ".join(a["blockers"]).lower())

    work = data.get("work") or {}
    work_parts = []
    if work.get("tasks_done") or work.get("tasks_overdue"):
        work_parts.append(f"{work.get('tasks_done', 0)} tasks done, {work.get('tasks_overdue', 0)} overdue.")
    if work.get("goals_total"):
        work_parts.append(f"{work['goals_done']} of {work['goals_total']} weekly goals done.")

    return {
        "headline": headline,
        "summary": "\n\n".join(paragraphs),
        "habits": [],
        "what_worked": "; ".join(worked) + "." if worked else "",
        "what_got_in_the_way": "; ".join(in_way) + "." if in_way else "",
        "patterns": "",
        "body_and_mind": "",
        "training": "",
        "tasks_and_goals": " ".join(work_parts),
        "next_week": "",
    }


# --- generate, render, deliver -------------------------------------------------------


def generate(week_start: date, now: datetime | None = None) -> WeeklyReview:
    """Compute the numbers, ask Claude for the text (plain fallback without AI) and store both."""
    from .checkin import get_review

    now = now or dates.now_utc()
    data = build_data(week_start, now)
    text = None
    try:
        text = claude_client.write_weekly_report(prompt_payload(data))
    except Exception:
        log.exception("report: write_weekly_report raised")
    row = get_review(week_start)
    if row is None:
        row = WeeklyReview(week_start=week_start)
        db.session.add(row)
    row.stats_json = data
    row.report_json = text or fallback_text(data)
    row.report_source = "claude" if text else "deterministic"
    row.report_generated_at = now
    db.session.commit()
    return row


def _paragraphs(text: str | None) -> list[str]:
    return [p.strip() for p in (text or "").split("\n\n") if p.strip()]


def pdf_context(row: WeeklyReview) -> dict:
    data, text = row.stats_json or {}, row.report_json or {}
    habit_text = {h["habit_id"]: h["text"] for h in text.get("habits", [])}
    habits = []
    for h in data.get("habits", []):
        habits.append({
            **h,
            "rate_pct": _pct(h["rate"]),
            "done_label": f"{_fmt(h['done'])}/{_fmt(h['due'])}",
            "sparkline": report_pdf.sparkline_svg(h["trend"], width=110, height=18),
            "text": _paragraphs(habit_text.get(h["id"])),
            "dot_days": [d["state"] if d["state"] in ("done", "missed", "skipped", "open") else "off" for d in h["days"]],
            # Misses are visible in the grid; a habit without a paragraph only gets a line for the rest.
            "notable_flags": [f for f in h["flags"] if f["code"] not in GRID_FLAGS],
        })
    o = data.get("overall", {})
    pct, last, avg = _pct(o.get("rate")), _pct(o.get("last_week")), _pct(o.get("avg_4w"))
    c = data.get("checkin", {})
    return {
        "week_number": data.get("week_number"),
        "range_label": data.get("range_label"),
        "checkin_done": data.get("checkin_done"),
        "checkin": c,
        "scores": [(label, c.get(key)) for label, key in (("Energy", "energy"), ("Sleep", "sleep"), ("Stress", "stress"), ("Mood", "mood"))],
        "last_intent": data.get("last_intent"),
        "kept_label": KEPT_LABELS.get(c.get("intent_kept") or ""),
        "overall": {
            "pct": pct,
            "delta": None if pct is None or last is None else pct - last,
            "last": last,
            "avg": avg,
            "sparkline": report_pdf.sparkline_svg(o.get("trend", []), width=150, height=34),
        },
        "habits": habits,
        "work": data.get("work"),
        "training": training_view(data.get("training")),
        "headline": text.get("headline", ""),
        "text": {key: _paragraphs(text.get(key)) for key in TEXT_FIELDS},
        "written_by": "Written by Claude from your check-in and the numbers." if row.report_source == "claude" else "Written without AI: the numbers and your own words.",
        "weekday_letters": WEEKDAY_LETTERS,
        "subject": report_subject(row.week_start),
    }


def training_view(t: dict | None) -> dict | None:
    """Locked In for the PDF block: labels ready to print."""
    if not t:
        return None
    nxt = t.get("next_week")
    next_line = None
    if nxt:
        parts = [f"{_km_label(nxt['km_planned'] * 1000)} km"]
        if nxt.get("long"):
            parts.append(f"{nxt['long']['title'].lower()} {_km_label(nxt['long']['distance_m'])} km on {nxt['long']['weekday']}")
        if nxt.get("test"):
            parts.append(f"{nxt['test']['title'].lower()} on {nxt['test']['weekday']}")
        next_line = ", ".join(parts) + "."
    if t.get("starts"):
        goal = _clock(t.get("goal_time_s"))
        return {
            "upcoming": True,
            "title": f"{t['plan_name']} starts {_day_label(t['starts'])}",
            "race_line": f"{t.get('race_name') or 'Race'} on {_day_label(t['race_date'])}, {t['weeks_total']} weeks" + (f", goal {goal}" if goal else "") + ".",
            "next_line": f"Week {nxt['week']}: {next_line}" if next_line else None,
        }
    kinds = t["kinds"]
    tiles = [("Sessions", f"{sum(v['done'] for v in kinds.values())}/{sum(v['total'] for v in kinds.values())}",
              " · ".join(f"{label} {kinds[k]['done']}/{kinds[k]['total']}" for k, label in (("run", "Runs"), ("gym", "Gym"), ("physio", "Physio")) if k in kinds))]
    tiles.append(("Km run", f"{_km_label(t['km_done'] * 1000)}", f"of {_km_label(t['km_planned'] * 1000)} planned"))
    if t.get("long"):
        lr = t["long"]
        done = f"{_km_label(lr['done_m'])}" if lr["done_m"] else ("skipped" if lr["status"] == "skipped" else "not run")
        tiles.append((lr["title"], done, f"of {_km_label(lr['planned_m'])} km on {lr['weekday']}"))
    knee = t.get("knee_max")
    tiles.append(("Knee", f"{knee}/10" if knee is not None else "n/a", "highest this week" if knee is not None else "no knee pain logged"))
    pred = t.get("prediction")
    if pred:
        vs = _vs_goal(pred.get("vs_goal_s"))
        pred_line = f"Predicted half marathon {_clock(pred['half_s'])} from the {pred['from_title'].lower()} on {_day_label(pred['from_date'])}" + (f", {vs}" if vs else "") + "."
    elif t.get("next_test"):
        pred_line = f"The {t['next_test']['title'].lower()} on {_day_label(t['next_test']['date'])} sets the prediction and the paces."
    else:
        pred_line = None
    notes = []
    if t.get("moved"):
        notes.append("Moved: " + "; ".join(f"{m['title']} {m['from']} to {m['to']}" for m in t["moved"]) + ".")
    if t.get("skipped"):
        notes.append("Skipped: " + "; ".join(f"{x['title']} on {x['weekday']}" + (f" (“{x['note']}”)" if x.get("note") else "") for x in t["skipped"]) + ".")
    if t.get("missed"):
        notes.append("Missed: " + "; ".join(f"{x['title']} on {x['weekday']}" for x in t["missed"]) + ".")
    return {
        "upcoming": False,
        "title": f"{t['plan_name']} · week {t['week']} of {t['weeks_total']}",
        "sub": f"{t.get('race_name') or 'Race day'} on {_day_label(t['race_date'])}, {t['days_to_race']} days after this week." if t["days_to_race"] > 0 else None,
        "knee_high": knee is not None and knee >= t["knee_limit"],
        "tiles": tiles,
        "runs": [
            {
                "day": r["weekday"], "session": r["session"] or "Extra run", "km": _km_label(r["distance_m"]),
                "time": _clock(r["duration_s"]), "pace": _clock(r["pace_s_per_km"]),
                "effort": r["effort"], "knee": r["knee_pain"], "knee_high": r["knee_pain"] is not None and r["knee_pain"] >= t["knee_limit"],
            }
            for r in t["runs"]
        ],
        "pred_line": pred_line,
        "notes": notes,
        "next_line": f"Week {nxt['week']} next: {next_line}" if next_line else None,
    }


def render(row: WeeklyReview) -> bytes:
    return report_pdf.render_pdf("weekly_report.html", **pdf_context(row))


def email_body(row: WeeklyReview) -> str:
    data, text = row.stats_json or {}, row.report_json or {}
    o = data.get("overall", {})
    lines = [text.get("headline", ""), ""]
    lines += [p for para in _paragraphs(text.get("summary")) for p in (para, "")]
    pct = _pct(o.get("rate"))
    if pct is not None:
        extra = [f"last week {_pct(o['last_week'])}%" if o.get("last_week") is not None else "", f"4 week average {_pct(o['avg_4w'])}%" if o.get("avg_4w") is not None else ""]
        extra = [e for e in extra if e]
        lines.append(f"Completion: {pct}%" + (f" ({', '.join(extra)})" if extra else ""))
    stars = (data.get("checkin") or {}).get("rating")
    if stars:
        lines.append(f"Your rating: {stars} of 5")
    t = data.get("training")
    if t and t.get("starts"):
        lines.append(f"{t['plan_name']} starts {_day_label(t['starts'])}.")
    elif t:
        done = sum(v["done"] for v in t["kinds"].values())
        total = sum(v["total"] for v in t["kinds"].values())
        lines.append(f"{t['plan_name']} week {t['week']} of {t['weeks_total']}: {_km_label(t['km_done'] * 1000)} of {_km_label(t['km_planned'] * 1000)} km run, {done} of {total} sessions done.")
    lines += ["", "The full report is attached as a PDF.", "", "Pozzy"]
    return "\n".join(lines).strip() + "\n"


def deliver(row: WeeklyReview, now: datetime | None = None) -> str:
    """Email the report (unless the setting is off) and mark it sent, which locks the check-in.
    Raises when rendering or sending fails, so the job tries again on its next run."""
    now = now or dates.now_utc()
    if get_setting("weekly_report_email") is False:
        row.report_sent_at = now
        row.report_email_id = None
        db.session.commit()
        return "kept, email is off"
    pdf = render(row)
    no_checkin = not (row.stats_json or {}).get("checkin_done")
    message_id = email_send.send_to_owner(
        subject=report_subject(row.week_start, no_checkin=no_checkin),
        text=email_body(row),
        attachments=[(report_filename(row.week_start), pdf)],
    )
    row.report_sent_at = now
    row.report_email_id = message_id or None
    db.session.commit()
    return "emailed"


# --- when (the weekly_report job) ------------------------------------------------------


def pending_week(now: datetime) -> date | None:
    """Last week, when its report should go out now: from Monday 08:00 once the check-in is
    submitted, or at the Wednesday 20:00 cutoff without it. None when nothing is due."""
    from .checkin import closes_at, get_review

    tz = dates.app_tz()
    this_week = dates.week_start_of(now.astimezone(tz).date())
    week = this_week - timedelta(days=7)
    if now < datetime.combine(this_week, SEND_TIME, tzinfo=tz):
        return None
    row = get_review(week)
    if row is not None and row.report_sent_at is not None:
        return None
    if row is not None and row.checkin_submitted_at is not None:
        return week
    return week if now >= closes_at(week) else None


def run_due(now: datetime | None = None) -> str:
    """Generate and deliver last week's report when it is due. Idempotent: report_sent_at.

    A report generated in this send window, after the last submit, is reused, so a failed
    email is retried without a second Claude call."""
    from .checkin import get_review

    now = now or dates.now_utc()
    week = pending_week(now)
    if week is None:
        return "nothing due"
    window_start = datetime.combine(week + timedelta(days=7), SEND_TIME, tzinfo=dates.app_tz())
    row = get_review(week)
    generated = dates.as_utc(row.report_generated_at) if row is not None else None
    submitted = dates.as_utc(row.checkin_submitted_at) if row is not None else None
    if generated is None or generated < window_start or (submitted is not None and generated < submitted):
        row = generate(week, now)
    outcome = deliver(row, now)
    tail = "" if row.stats_json.get("checkin_done") else ", no check-in"
    return f"week {row.week_start.isocalendar().week}: report {outcome} ({row.report_source}{tail})"


# --- sample (scripts/report_email_smoke.py) -------------------------------------------


def sample_context(week_start: date) -> dict:
    """Made-up numbers for the pipeline check. Nothing here is read from the database."""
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


def preview(week_start: date, now: datetime | None = None) -> tuple[dict, dict, str]:
    """Build the data and text for a week without storing anything (scripts/report_email_smoke.py --live)."""
    data = build_data(week_start, now)
    text = claude_client.write_weekly_report(prompt_payload(data))
    return data, text or fallback_text(data), "claude" if text else "deterministic"

