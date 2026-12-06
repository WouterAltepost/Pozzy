import Foundation

/// A habit's own fields, as `tracker.to_dict()` sends them (create, update, stats, series).
nonisolated struct HabitTracker: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    var areaId: String?
    var type: HabitType
    var targetValue: Double?
    var targetPeriod: TargetPeriod
    var unit: String?
    var active: Bool
    var schedule: HabitSchedule
    var scheduleDays: Int?
    var scheduleN: Int?
    var icon: String?
    var reminderTime: String?
}

/// `GET /api/trackers/<id>/stats`: everything the habit page shows.
nonisolated struct HabitStats: Decodable, Sendable {
    struct HeatCell: Decodable, Hashable, Sendable {
        let date: Day
        let value: Double?
        let status: EntryStatus?
        let met: Bool
        let due: Bool?
        let future: Bool
        let beforeStart: Bool
    }

    struct Month: Decodable, Hashable, Sendable {
        let month: String
        let met: Int
        let counted: Int
        let rate: Double?
    }

    struct Weekday: Decodable, Hashable, Sendable {
        let weekday: Int
        let met: Int
        let counted: Int
        let rate: Double?
    }

    struct Note: Decodable, Hashable, Sendable {
        let date: Day
        let note: String
        let value: Double?
        let status: EntryStatus?
    }

    let since: Day
    let unit: String
    let currentStreak: Int
    let bestStreak: Int
    let rate30: Double?
    let rateAll: Double?
    let metTotal: Int
    let countedTotal: Int
    let skippedTotal: Int
    let valueTotal: Double
    let valueAvg: Double?
    let nextDue: Day?
    let heatmap: [HeatCell]
    let months: [Month]
    let weekdays: [Weekday]
    let notes: [Note]

    enum CodingKeys: String, CodingKey {
        case since, unit, currentStreak, bestStreak, metTotal, countedTotal, skippedTotal
        case valueTotal, valueAvg, nextDue, heatmap, months, weekdays, notes
        // convertFromSnakeCase turns "rate_30" into "rate30"
        case rate30, rateAll
    }
}

/// `GET /api/trackers/<id>/history?all=1`: daily points and weekly sums.
nonisolated struct HabitHistory: Decodable, Sendable {
    struct Point: Decodable, Hashable, Sendable {
        let date: Day
        let value: Double
    }

    struct Week: Decodable, Hashable, Sendable {
        let weekStart: Day
        let sum: Double
        let avg: Double?
        let count: Int
    }

    let points: [Point]
    let weekly: [Week]
}

/// `GET /api/trackers/series?weeks=N`: every habit's weeks over one range.
nonisolated struct HabitSeries: Decodable, Sendable {
    struct Week: Decodable, Hashable, Sendable {
        let weekStart: Day
        let sum: Double
        let avg: Double?
        let count: Int
        let metDays: Int?
        let dueDays: Int?
        let started: Bool
    }

    struct Row: Decodable, Sendable {
        let tracker: HabitTracker
        let weekly: [Week]
    }

    let weeks: Int
    let series: [Row]
}

/// Create and edit body. Area, goal, unit and reminder are always sent (null clears them);
/// the schedule details only when that schedule is chosen.
nonisolated struct HabitBody: Encodable, Sendable {
    var name: String
    var icon: String
    var type: HabitType
    var areaId: String?
    var targetValue: Double?
    var targetPeriod: TargetPeriod
    var unit: String?
    var reminderTime: String?
    var schedule: HabitSchedule
    var scheduleDays: Int?
    var scheduleN: Int?
    var active: Bool?

    enum CodingKeys: String, CodingKey {
        case name, icon, type, areaId, targetValue, targetPeriod, unit, reminderTime, schedule, scheduleDays, scheduleN, active
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(icon, forKey: .icon)
        try c.encode(type, forKey: .type)
        try c.encode(areaId, forKey: .areaId)
        try c.encode(targetValue, forKey: .targetValue)
        try c.encode(targetPeriod, forKey: .targetPeriod)
        try c.encode(unit, forKey: .unit)
        try c.encode(reminderTime, forKey: .reminderTime)
        try c.encode(schedule, forKey: .schedule)
        try c.encodeIfPresent(scheduleDays, forKey: .scheduleDays)
        try c.encodeIfPresent(scheduleN, forKey: .scheduleN)
        try c.encodeIfPresent(active, forKey: .active)
    }
}

nonisolated struct HabitActiveBody: Encodable, Sendable {
    let active: Bool
}

nonisolated struct HabitReorderBody: Encodable, Sendable {
    let ids: [String]
}
