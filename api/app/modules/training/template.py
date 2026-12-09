"""The Project Locked In block as data (plan 0d): the week and the 13 week run table.

Week: Mon Push + Physio, Tue Pull, Wed run (quality), Thu Full body, Fri rest, Sat Physio
(from week 4 with the run to the gym first), Sun long run. Never a run and a lift on one day,
no lifting on work days. The generator in service.py turns this into dated session rows once;
after that the rows are the plan and moving one never regenerates anything.
"""

WEEKS = 13
SAT_RUN_FROM_WEEK = 4
WORK_DAYS = 0b0010100  # Wed, Fri
REST_DAYS = 0b0010000  # Fri
# A habit made for the plan gets the template's weekdays as its own schedule, which applies
# before the plan starts and after race day (Monday bit 0).
HABITS = {
    "run": {"name": "Run", "icon": "run", "days": 0b1000100},       # Wed, Sun
    "gym": {"name": "Gym", "icon": "barbell", "days": 0b0001011},   # Mon, Tue, Thu
    "physio": {"name": "Physio", "icon": "stretch", "days": 0b0100001},  # Mon, Sat
}


def _run(category: str, title: str, detail: str, km: float) -> dict:
    return {"kind": "run", "category": category, "title": title, "detail": detail, "target_distance_m": round(km * 1000)}


def _easy(detail, km):
    return _run("easy", "Easy run", detail, km)


def _strides(detail, km):
    return _run("easy", "Easy run + strides", detail, km)


def _quality(title, detail, km):
    return _run("quality", title, detail, km)


def _to_gym(detail, km):
    return _run("gym_run", "Run to the gym", detail, km)


def _long(km, detail=None):
    return _run("long", "Long run", detail or f"{km:g} km easy, conversational.", km)


GYM_THERE_WALK = "2.3 km easy to the gym, physio there, walk back."
GYM_THERE_JOG = "2.3 km easy to the gym, physio there, jog back easy (walk if the knee talks)."
GYM_LONG_WAY = "About 3.7 km easy the long way to the gym, physio there, jog back."

# week: (Wednesday, Saturday, Sunday). Saturday is None until the run to the gym starts.
RUNS = {
    1: (_easy("4 km easy. Walk breaks are fine; keep it conversational.", 4),
        None,
        _long(5, "5 km easy, walk breaks are fine.")),
    2: (_strides("5 km easy, then 4 x 20 s strides: quick and relaxed, walk back between.", 5),
        None,
        _long(6)),
    3: (_strides("5 km easy, then 6 x 20 s strides.", 5),
        None,
        _long(7)),
    4: (_easy("4 km easy. Test week: keep it light.", 4),
        _to_gym(GYM_THERE_WALK, 2.3),
        _run("test", "5 km test", "1.5 km easy warm-up, 5 km hard but even, 1 km easy cool-down. Log only the 5 km part: its time sets your paces.", 5)),
    5: (_quality("Tempo", "1.5 km easy, 3 x 1 km at tempo (comfortably hard) with 2 min jog, 1 km easy.", 6),
        _to_gym(GYM_THERE_WALK, 2.3),
        _long(8)),
    6: (_quality("Tempo", "1.5 km easy, 2 x 2 km at tempo with 2 min jog, 1.5 km easy.", 7),
        _to_gym(GYM_THERE_JOG, 4.6),
        _long(9)),
    7: (_quality("Intervals", "1.5 km easy, 5 x 800 m at 10 km effort with 90 s jog, 1 km easy.", 7),
        _to_gym(GYM_THERE_JOG, 4.6),
        _long(11)),
    8: (_strides("5 km easy, then 4 x 20 s strides. Test week.", 5),
        _to_gym(GYM_THERE_WALK + " Test week.", 2.3),
        _run("test", "10 km test", "1 km easy warm-up, 10 km at an even, hard effort, 1 km easy cool-down. Log only the 10 km part: it updates your paces and the prediction.", 10)),
    9: (_quality("Race pace", "1.5 km easy, 3 x 2 km at race pace with 2 min jog, 1 km easy.", 8),
        _to_gym(GYM_LONG_WAY, 6),
        _long(13)),
    10: (_quality("Race pace", "2 km easy, 5 km at race pace, 2 km easy.", 9),
         _to_gym(GYM_LONG_WAY, 6),
         _long(15)),
    11: (_quality("Race pace", "1.5 km easy, 6 km at race pace, 1.5 km easy.", 9),
         _to_gym(GYM_LONG_WAY, 6),
         _long(17, "17 km easy, the last 2 km at race pace. The longest run of the block.")),
    12: (_quality("Race pace", "2 km easy, 4 x 1 km at race pace with 1 min jog, 2 km easy.", 8),
         _to_gym(GYM_THERE_JOG, 4.6),
         _long(12, "12 km easy. The taper starts: less running, same habits.")),
    13: (_easy("5 km easy with 4 x 1 min at race pace. Race week: nothing hard.", 5),
         _to_gym("2.3 km easy to the gym, light physio, walk back. Race tomorrow.", 2.3),
         _run("race", "Half marathon", "Race day. Start at goal pace, not faster; speed up after 15 km if you feel good.", 21.0975)),
}

GYM = {
    "push": {"kind": "gym", "category": "push", "title": "Push", "detail": "Chest, shoulders, triceps."},
    "pull": {"kind": "gym", "category": "pull", "title": "Pull", "detail": "Back, biceps."},
    "full": {"kind": "gym", "category": "full", "title": "Full body", "detail": "Legs plus upper body. Legs here, so Sunday's run gets three days."},
}


def _physio(detail: str) -> dict:
    return {"kind": "physio", "category": "physio", "title": "Physio", "detail": detail}


def week_sessions(week: int) -> dict[int, list[dict]]:
    """Weekday (Monday 0) to the sessions of that day, in order, for week 1 to 13."""
    wed, sat, sun = RUNS[week]
    full = dict(GYM["full"])
    if week == WEEKS:
        full["detail"] = "Light: upper body and easy legs only, no heavy squats. Race on Sunday."
    saturday = [_physio("Knee exercises.")] if sat is None else [sat, _physio("Knee exercises at the gym, after the run.")]
    return {
        0: [GYM["push"], _physio("Knee exercises, after Push.")],
        1: [GYM["pull"]],
        2: [wed],
        3: [full],
        4: [],
        5: saturday,
        6: [sun],
    }
