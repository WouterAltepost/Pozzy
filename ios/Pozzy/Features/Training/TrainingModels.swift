import Foundation

/// What a session is. An unknown value from a newer API reads as `.other` instead of failing
/// the whole page.
nonisolated enum TrainingKind: String, Decodable, Hashable, Sendable {
    case run, gym, physio, other

    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TrainingKind(rawValue: raw) ?? .other
    }
}

/// Where a session stands, decided by the API from the linked habit's entry and the date.
nonisolated enum TrainingStatus: String, Decodable, Hashable, Sendable {
    case done, skipped, missed, today, planned, unknown

    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TrainingStatus(rawValue: raw) ?? .unknown
    }
}

/// The block: race, goal and the weekday masks (Monday bit 0) for work and rest days.
nonisolated struct TrainingPlan: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    var startDate: Day
    var raceDate: Day
    var raceName: String?
    var raceDistanceM: Int
    var goalTimeS: Int?
    var goalPaceS: Int?
    var workDays: Int
    var restDays: Int
    var weeks: Int
    var notes: String?
}

/// A note from Wouter's rules when a session sits on a day (moving or swapping). Informs only.
nonisolated struct TrainingWarning: Decodable, Hashable, Sendable {
    let code: String
    let message: String
}

/// The knee rule's suggestion on a run still to come: `knee_hold` carries the distance to hold.
nonisolated struct TrainingHint: Decodable, Hashable, Sendable {
    let code: String
    let message: String
    var distanceM: Int?

    var isHold: Bool { code == "knee_hold" }
}

nonisolated struct TrainingRun: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var date: Day
    var startedAt: Date?
    var distanceM: Int
    var durationS: Int
    var paceSPerKm: Int?
    var avgHr: Int?
    var effort: Int?
    var kneePain: Int?
    var note: String?
    var source: String
    var externalId: String?
    var sessionId: String?
    var sessionTitle: String?
    /// Only on a run just logged, imported or attached: the day its session moved from (to the
    /// run's day), and Wouter's rule warnings for that day.
    var movedFrom: Day?
    var warnings: [TrainingWarning]?

    /// Imported from Apple Health (Strava or a watch writes there).
    var isFromHealth: Bool { source == "apple_health" }
    var ruleWarnings: [TrainingWarning] { warnings ?? [] }
}

/// One planned thing on a day: a run, a lift or physio, with its status and logged runs.
nonisolated struct TrainingSession: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var planId: String
    var trackerId: String?
    var date: Day
    /// The template's day, so a moved session can say where it came from.
    var plannedDate: Day
    var moved: Bool
    var week: Int
    var kind: TrainingKind
    var category: String
    var title: String
    var detail: String?
    var targetDistanceM: Int?
    var position: Int
    var note: String?
    var status: TrainingStatus
    /// The habit entry's note on that day (a skip's reason).
    var entryNote: String?
    var runs: [TrainingRun]
    var hints: [TrainingHint]
}

/// A calendar event from the synced iCloud mirror, shown small on its day.
nonisolated struct TrainingEvent: Decodable, Hashable, Sendable {
    var title: String?
    var start: Date
    var end: Date
    var allDay: Bool
    var location: String?
}

nonisolated struct TrainingDay: Decodable, Identifiable, Hashable, Sendable {
    let date: Day
    var weekday: String
    var today: Bool
    var workDay: Bool
    var restDay: Bool
    var sessions: [TrainingSession]
    /// Runs on this day that belong to no session of the week.
    var extraRuns: [TrainingRun]
    var events: [TrainingEvent]

    var id: Day { date }
}

/// `GET /api/training/week`: seven days with sessions, events and the week's totals.
nonisolated struct TrainingWeek: Decodable, Hashable, Sendable {
    var plan: TrainingPlan?
    var week: Int?
    var weekStart: Day
    var weekEnd: Day
    var today: Day
    var days: [TrainingDay]
    var kmPlanned: Double
    var kmDone: Double
    var sessionsDone: Int
    var sessionsTotal: Int
}

/// The long run of one week, for the chart across the block.
nonisolated struct TrainingLongRun: Decodable, Hashable, Sendable {
    let id: String
    var title: String
    var category: String
    var date: Day
    var plannedM: Int?
    var doneM: Int?
    var status: TrainingStatus
}

nonisolated struct TrainingWeekSummary: Decodable, Identifiable, Hashable, Sendable {
    let week: Int
    var weekStart: Day
    var long: TrainingLongRun?
    var kmPlanned: Double
    var kmDone: Double
    var sessionsDone: Int
    var sessionsTotal: Int
    var sessionsDue: Int

    var id: Int { week }
}

/// Riegel from the latest test run: the predicted half and 10 km and the paces that follow,
/// all in seconds (paces per km).
nonisolated struct TrainingPrediction: Decodable, Hashable, Sendable {
    var halfS: Int
    var tenKS: Int
    var racePaceS: Int
    var tenKPaceS: Int
    var tempoPaceS: Int
    var easyPaceS: [Int]
    var fromRun: TrainingRun
    var vsGoalS: Int?
}

nonisolated struct TrainingNextTest: Decodable, Hashable, Sendable {
    let id: String
    var title: String
    var date: Day
}

nonisolated struct TrainingKneePoint: Decodable, Hashable, Sendable {
    var date: Day
    var kneePain: Int
    var distanceM: Int
}

/// `GET /api/training`. With no plan the API sends only `plan: null` and `today`, so every
/// other field has a default.
nonisolated struct TrainingOverview: Decodable, Hashable, Sendable {
    var plan: TrainingPlan?
    var today: Day
    var week: Int?
    var weeksTotal: Int
    var daysToRace: Int
    var daysToStart: Int
    var prediction: TrainingPrediction?
    var nextTest: TrainingNextTest?
    var weeks: [TrainingWeekSummary]
    var todaySessions: [TrainingSession]
    var runs: [TrainingRun]
    var knee: [TrainingKneePoint]

    private enum CodingKeys: String, CodingKey {
        case plan, today, week, weeksTotal, daysToRace, daysToStart, prediction, nextTest, weeks, todaySessions, runs, knee
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plan = try c.decodeIfPresent(TrainingPlan.self, forKey: .plan)
        today = try c.decode(Day.self, forKey: .today)
        week = try c.decodeIfPresent(Int.self, forKey: .week)
        weeksTotal = try c.decodeIfPresent(Int.self, forKey: .weeksTotal) ?? 0
        daysToRace = try c.decodeIfPresent(Int.self, forKey: .daysToRace) ?? 0
        daysToStart = try c.decodeIfPresent(Int.self, forKey: .daysToStart) ?? 0
        prediction = try c.decodeIfPresent(TrainingPrediction.self, forKey: .prediction)
        nextTest = try c.decodeIfPresent(TrainingNextTest.self, forKey: .nextTest)
        weeks = try c.decodeIfPresent([TrainingWeekSummary].self, forKey: .weeks) ?? []
        todaySessions = try c.decodeIfPresent([TrainingSession].self, forKey: .todaySessions) ?? []
        runs = try c.decodeIfPresent([TrainingRun].self, forKey: .runs) ?? []
        knee = try c.decodeIfPresent([TrainingKneePoint].self, forKey: .knee) ?? []
    }
}

// MARK: - Moving

/// Another session in the move sheet, small: what it is and where it stands.
nonisolated struct TrainingBrief: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var kind: TrainingKind
    var category: String
    var title: String
    var date: Day
    var status: TrainingStatus?
}

nonisolated struct TrainingSwapOption: Decodable, Hashable, Sendable {
    var session: TrainingBrief
    var allowed: Bool
    /// Both sides: this session on that day and the other one on this session's day.
    var warnings: [TrainingWarning]
}

nonisolated struct TrainingOptionDay: Decodable, Identifiable, Hashable, Sendable {
    let date: Day
    var weekday: String
    var current: Bool
    var inPlan: Bool
    var past: Bool
    var workDay: Bool
    var restDay: Bool
    var sessions: [TrainingBrief]
    var events: [TrainingEvent]
    var warnings: [TrainingWarning]
    var fits: Bool
    var swaps: [TrainingSwapOption]

    var id: Day { date }
}

/// `GET /api/training/sessions/<id>/options`: the move sheet for one session and one week.
nonisolated struct TrainingOptions: Decodable, Hashable, Sendable {
    var session: TrainingSession
    var weekStart: Day
    var days: [TrainingOptionDay]
}

/// `PATCH /api/training/sessions/<id>`: the session and the warnings for its new day.
nonisolated struct TrainingMoveResult: Decodable, Sendable {
    var session: TrainingSession
    var warnings: [TrainingWarning]
}

nonisolated struct TrainingSwapResult: Decodable, Sendable {
    var sessions: [TrainingSession]
}

// MARK: - Bodies

nonisolated struct TrainingStatusBody: Encodable, Sendable {
    let status: String
    var note: String?
}

nonisolated struct TrainingMoveBody: Encodable, Sendable {
    let date: String
}

nonisolated struct TrainingSwapBody: Encodable, Sendable {
    let otherId: String
}

nonisolated struct TrainingRunBody: Encodable, Sendable {
    let date: String
    let distanceM: Int
    let durationS: Int
    var effort: Int?
    var kneePain: Int?
    var note: String?
    var sessionId: String?
}

/// The session a run is logged against, as both the Locked In page and a habit's day cell can
/// describe it.
nonisolated struct TrainingRunTarget: Identifiable, Hashable, Sendable {
    let sessionID: String
    let title: String
    let date: Day
    var targetDistanceM: Int?

    var id: String { sessionID }
}
