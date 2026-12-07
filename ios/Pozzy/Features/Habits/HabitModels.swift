import Foundation

nonisolated enum HabitType: String, Codable, Sendable {
    case dailyBool = "daily_bool"
    case weeklyCount = "weekly_count"
    case numeric
    case duration
}

nonisolated enum TargetPeriod: String, Codable, Sendable {
    case day, week
}

nonisolated enum HabitSchedule: String, Codable, Sendable {
    case daily
    case weekdays
    case everyNDays = "every_n_days"
}

nonisolated enum EntryStatus: String, Codable, Sendable {
    case done, skipped
}

/// One day of a habit in the week grid. `met` and `due` are decided by the API.
nonisolated struct HabitDay: Decodable, Hashable, Sendable {
    let date: Day
    var value: Double?
    var note: String?
    var status: EntryStatus?
    var met: Bool
    var due: Bool

    var hasEntry: Bool { value != nil || status != nil }
}

/// A habit as one row of `GET /api/trackers/week`: the tracker, its seven days, and the week's
/// total, completion and streaks.
nonisolated struct Habit: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    var areaId: String?
    var type: HabitType
    var targetValue: Double?
    var targetPeriod: TargetPeriod
    var unit: String?
    var active: Bool
    var sortOrder: Int
    var schedule: HabitSchedule
    var scheduleDays: Int?
    var scheduleN: Int?
    var icon: String?
    var reminderTime: String?
    /// Asked about in the Sunday check-in (plan 0c).
    var askInReview: Bool
    var areaName: String?
    var areaColor: String?
    var days: [HabitDay]
    var weekTotal: Double
    var weekMet: Bool?
    var completion: Double?
    var streak: Int
    var bestStreak: Int
    var nextDue: Day?
}

nonisolated struct WeekGrid: Decodable, Sendable {
    let weekStart: Day
    let weekEnd: Day
    let today: Day
    var trackers: [Habit]
}

/// Entry endpoints answer with the refreshed grid row for the week of the changed day.
nonisolated struct EntryResult: Decodable, Sendable {
    let row: Habit
}

nonisolated struct EntryBody: Encodable, Sendable {
    let date: String
    let status: String
    let value: Double
    let note: String
}

nonisolated struct DayBody: Encodable, Sendable {
    let date: String
}
