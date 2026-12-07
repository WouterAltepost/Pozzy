"""What happened to one habit in one week, and what is worth asking about (plan 0c).

Pure functions over a tracker and its entries, so the check-in, the report and the
history read the same flags. The rules are the habit grid's (modules/trackers/service.py):
a skipped day or a day off is never a miss, today stays "open" until it is over, days
before a habit started do not count, and a week-period habit is judged on its week total.

Flags come in two kinds. "slipped": missed due days, two or more misses in a row, a
weekend drop-off, a week target missed, a week well under the 4 week average, a streak
that ended. "went_well": a perfect week, a week well over the 4 week average, the best
week in 8, a new best streak.
"""
from datetime import date, timedelta

from ..modules.trackers import service as trackers

WEEKDAY_NAMES = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
AVG_WEEKS = 4          # the average a week is compared against
AVG_MIN_WEEKS = 2      # fewer earlier weeks than this: no average flags
BEST_WEEKS = 8         # "best week in 8 weeks"
BEST_MIN_WEEKS = 4     # needs this many earlier weeks with data
DELTA = 0.20           # 20 points over or under the average
STREAK_ENDED_DAYS = 5  # a day streak at least this long ending is worth asking about
STREAK_ENDED_WEEKS = 2
RECORD_MIN_DAYS = 7    # a new best streak only counts from this length
RECORD_MIN_WEEKS = 3
DROPOFF_WEEKDAY_RATE = 0.6

SLIPPED, WENT_WELL = "slipped", "went_well"


def _origin(tracker, by_date: dict, today: date) -> date:
    return trackers._first_day(tracker, by_date, today)


def day_states(tracker, by_date: dict, week_start: date, today: date, origin: date | None = None) -> list[dict]:
    """Seven cells, Monday first. state is done, missed, skipped, off (not due, or an empty
    day of a week habit), open (today, due, not done yet), future or before_start."""
    origin = origin or _origin(tracker, by_date, today)
    weekly = trackers.is_weekly(tracker)
    out = []
    for i in range(7):
        d = week_start + timedelta(days=i)
        e = by_date.get(d)
        if d > today:
            state = "future"
        elif trackers._day_met(tracker, e):
            state = "done"
        elif e is not None and e.skipped:
            state = "skipped"
        elif d < origin:
            state = "before_start"
        elif weekly or not trackers.is_due(tracker, d, by_date):
            state = "off"
        elif d == today:
            state = "open"
        else:
            state = "missed"
        out.append({
            "date": d.isoformat(),
            "weekday": WEEKDAY_NAMES[i],
            "state": state,
            "value": e.value if e is not None and not e.skipped else None,
            "note": e.note if e is not None else None,
        })
    return out


def week_rate(tracker, by_date: dict, week_start: date, today: date, origin: date | None = None) -> float | None:
    """Share of the week done. Day habits: done over done plus missed (open, skipped and off
    days left out). Week habits: total over target, capped at 1. None when nothing counted."""
    origin = origin or _origin(tracker, by_date, today)
    if week_start > today or week_start + timedelta(days=6) < origin:
        return None
    if trackers.is_weekly(tracker):
        total = trackers._week_sum(by_date, week_start)
        if tracker.target_value:
            return min(1.0, total / tracker.target_value)
        return 1.0 if total > 0 else 0.0
    states = [c["state"] for c in day_states(tracker, by_date, week_start, today, origin)]
    met, missed = states.count("done"), states.count("missed")
    return met / (met + missed) if met + missed else None


def _ranges(names: list[str]) -> str:
    """['Mon','Tue','Wed','Thu'] -> 'Mon to Thu'; ['Mon','Wed','Fri'] -> 'Mon, Wed and Fri'."""
    idx = [WEEKDAY_NAMES.index(n) for n in names]
    items, start = [], 0
    for k in range(1, len(idx) + 1):
        if k == len(idx) or idx[k] != idx[k - 1] + 1:
            run = idx[start:k]
            if len(run) >= 3:
                items.append(f"{WEEKDAY_NAMES[run[0]]} to {WEEKDAY_NAMES[run[-1]]}")
            else:
                items.extend(WEEKDAY_NAMES[i] for i in run)
            start = k
    if len(items) <= 1:
        return "".join(items)
    return ", ".join(items[:-1]) + " and " + items[-1]


def _fmt(value: float) -> str:
    return str(int(value)) if float(value).is_integer() else f"{value:g}"


def describe(tracker, days: list[dict]) -> str:
    """One line for the card: 'Done Mon to Thu, missed Fri to Sun'."""
    by_state: dict[str, list[str]] = {}
    for c in days:
        by_state.setdefault(c["state"], []).append(c["weekday"])
    if trackers.is_weekly(tracker):
        total = sum(c["value"] or 0 for c in days if c["state"] == "done")
        target = tracker.target_value
        head = f"{_fmt(total)} of {_fmt(target)} this week" if target else f"{_fmt(total)} this week"
        return head + (f" ({_ranges(by_state['done'])})" if by_state.get("done") else "")
    parts = []
    for state, label in (("done", "done"), ("missed", "missed"), ("skipped", "skipped"), ("open", "still open")):
        if by_state.get(state):
            parts.append(f"{_ranges(by_state[state])} {label}" if state == "open" else f"{label} {_ranges(by_state[state])}")
    if not parts:
        return "Not due this week"
    text = ", ".join(parts)
    return text[0].upper() + text[1:]


def _flag(code: str, kind: str, text: str) -> dict:
    return {"code": code, "kind": kind, "text": text}


def _pct(rate: float) -> str:
    return f"{round(rate * 100)}%"


def _streak_unit(tracker, n: int) -> str:
    unit = "week" if trackers.is_weekly(tracker) else "day"
    return f"{n} {unit}{'' if n == 1 else 's'}"


def analyse(tracker, by_date: dict, week_start: date, today: date) -> dict:
    """Everything the check-in card and the report need for one habit and one week.

    `by_date` holds the habit's entries ({date: TrackerEntry}); entries after the week are
    ignored, so a week can be looked at again later and read the same."""
    week_end = week_start + timedelta(days=6)
    upto = min(today, week_end)
    by_date = {d: e for d, e in by_date.items() if d <= week_end}
    origin = _origin(tracker, by_date, today)
    weekly = trackers.is_weekly(tracker)

    days = day_states(tracker, by_date, week_start, today, origin)
    states = [c["state"] for c in days]
    rate = week_rate(tracker, by_date, week_start, today, origin)

    earlier = [week_rate(tracker, by_date, week_start - timedelta(days=7 * k), today, origin) for k in range(1, BEST_WEEKS + 1)]
    recent = [r for r in earlier[:AVG_WEEKS] if r is not None]
    avg = sum(recent) / len(recent) if len(recent) >= AVG_MIN_WEEKS else None
    known = [r for r in earlier if r is not None]

    before = {d: e for d, e in by_date.items() if d < week_start}
    streak_before, best_before = trackers.runs(tracker, before, week_start)
    # Once the week is over, Sunday is judged like any other day: walk to the Monday after,
    # which has no entries and passes as "today".
    ref = week_end + timedelta(days=1) if today > week_end else today
    streak_after, best_after = trackers.runs(tracker, {d: e for d, e in by_date.items() if d <= upto}, ref)

    if weekly:
        total = trackers._week_sum(by_date, week_start)
        done, due = total, tracker.target_value or 1
        met_target = trackers._week_met(tracker, total)
    else:
        done = states.count("done")
        due = done + states.count("missed") + states.count("open")
        met_target = None
    week_over = today >= week_end

    flags = []
    # Slipped.
    if not weekly:
        missed = [c["weekday"] for c in days if c["state"] == "missed"]
        if missed:
            flags.append(_flag("missed_days", SLIPPED, f"Missed {len(missed)} of {due} due days ({_ranges(missed)})"))
        run, longest, run_days, longest_days = 0, 0, [], []
        for c in days:
            if c["state"] == "missed":
                run, run_days = run + 1, run_days + [c["weekday"]]
                if run > longest:
                    longest, longest_days = run, list(run_days)
            elif c["state"] in ("done", "open"):
                run, run_days = 0, []
        if longest >= 2:
            flags.append(_flag("miss_run", SLIPPED, f"{longest} misses in a row ({_ranges(longest_days)})"))
        wd = states[:5]
        we = states[5:]
        wd_met, wd_counted = wd.count("done"), wd.count("done") + wd.count("missed")
        if we.count("missed") and not we.count("done") and wd_counted >= 2 and wd_met / wd_counted >= DROPOFF_WEEKDAY_RATE:
            we_due = we.count("missed") + we.count("open")
            flags.append(_flag("weekend_dropoff", SLIPPED, f"Weekend drop-off: {wd_met} of {wd_counted} weekdays done, 0 of {we_due} weekend days"))
    elif week_over and not met_target:
        flags.append(_flag("target_missed", SLIPPED, f"Week target missed: {_fmt(done)} of {_fmt(due)}"))

    if rate is not None and avg is not None and rate <= avg - DELTA:
        flags.append(_flag("below_average", SLIPPED, f"{_pct(rate)} this week against {_pct(avg)} over the last {len(recent)} weeks"))

    if weekly:
        if week_over and not met_target and streak_before >= STREAK_ENDED_WEEKS:
            ends = "ends tonight unless you do it" if today == week_end else "ended"
            flags.append(_flag("streak_ended", SLIPPED, f"Streak of {_streak_unit(tracker, streak_before)} {ends}"))
    else:
        current, ended = streak_before, None
        for c in days:
            if c["state"] == "done":
                current += 1
            elif c["state"] == "missed":
                if current >= STREAK_ENDED_DAYS and ended is None:
                    ended = (current, c["weekday"])
                current = 0
        if ended:
            flags.append(_flag("streak_ended", SLIPPED, f"Streak of {_streak_unit(tracker, ended[0])} ended on {ended[1]}"))

    # Went well.
    if weekly:
        if met_target:
            flags.append(_flag("perfect_week", WENT_WELL, f"Week target met: {_fmt(done)} of {_fmt(due)}"))
    elif done >= 2 and not states.count("missed") and not states.count("open"):
        flags.append(_flag("perfect_week", WENT_WELL, f"Every due day done ({done} of {done})"))
    if rate is not None and avg is not None and rate >= avg + DELTA:
        flags.append(_flag("above_average", WENT_WELL, f"{_pct(rate)} this week against {_pct(avg)} over the last {len(recent)} weeks"))
    if rate is not None and rate > 0 and len(known) >= BEST_MIN_WEEKS and rate > max(known):
        flags.append(_flag("best_in_8", WENT_WELL, f"Best week in {len(known) + 1} weeks"))
    record_min = RECORD_MIN_WEEKS if weekly else RECORD_MIN_DAYS
    if best_after > best_before and best_after >= record_min:
        flags.append(_flag("streak_record", WENT_WELL, f"New best streak: {_streak_unit(tracker, best_after)}"))

    return {
        "days": days,
        "done": done,
        "due": due,
        "rate": round(rate, 3) if rate is not None else None,
        "avg_4w": round(avg, 3) if avg is not None else None,
        "streak": streak_after,
        "best_streak": best_after,
        "summary": describe(tracker, days),
        "flags": flags,
        "notes": [{"date": c["date"], "weekday": c["weekday"], "state": c["state"], "note": c["note"]} for c in days if c["note"]],
    }


def overall_rate(analyses: list[dict]) -> float | None:
    """Mean of the habits' week rates, each habit weighing the same."""
    rates = [a["rate"] for a in analyses if a["rate"] is not None]
    return round(sum(rates) / len(rates), 3) if rates else None
