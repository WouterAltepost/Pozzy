import Foundation

/// A weekly goal from `GET /api/goals`. `progress` and auto-done come from the API.
nonisolated struct GoalsWeeklyGoal: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var weekStart: Day
    var title: String
    var areaId: String?
    var targetValue: Double?
    var currentValue: Double
    var progress: Double?
    var done: Bool
    var notes: String?

    var hasTarget: Bool { (targetValue ?? 0) > 0 }
}

nonisolated struct GoalsWeek: Decodable, Sendable {
    let weekStart: Day
    var goals: [GoalsWeeklyGoal]
}

/// One of the day's three do's. Rollover (`rolled_from_date`, `roll_count`, `warning`) is
/// decided by the API's nightly job.
nonisolated struct GoalsDailyDo: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var date: Day
    var taskId: String?
    var title: String
    var done: Bool
    var rolledFromDate: Day?
    var rollCount: Int
    var warning: Bool
    var position: Int
}

nonisolated struct GoalsDoSuggestion: Decodable, Identifiable, Hashable, Sendable {
    var title: String
    var taskId: String?
    var reason: String?

    var id: String { (taskId ?? "") + "|" + title }
}

/// `POST /api/dos/suggest`: deterministic picks, or Claude's when AI is on.
nonisolated struct GoalsDoSuggestions: Decodable, Sendable {
    let date: Day
    let source: String
    var suggestions: [GoalsDoSuggestion]

    var byClaude: Bool { source == "claude" }
}

nonisolated struct GoalsRollover: Decodable, Sendable {
    let message: String
}

// MARK: - Bodies

nonisolated struct GoalsDoCreateBody: Encodable, Sendable {
    let date: String
    let title: String
    var taskId: String?
    var done: Bool?
    var position: Int?

    enum CodingKeys: String, CodingKey { case date, title, taskId, done, position }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(date, forKey: .date)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(taskId, forKey: .taskId)
        try c.encodeIfPresent(done, forKey: .done)
        try c.encodeIfPresent(position, forKey: .position)
    }
}

nonisolated struct GoalsDoTitleBody: Encodable, Sendable {
    let title: String
}

nonisolated struct GoalsDoneBody: Encodable, Sendable {
    let done: Bool
}

nonisolated struct GoalsSuggestBody: Encodable, Sendable {
    let date: String
}

nonisolated struct GoalsProgressBody: Encodable, Sendable {
    let delta: Double
}

nonisolated struct GoalsEmptyBody: Encodable, Sendable {}

/// Create and edit of a weekly goal. Area, target and notes go as explicit nulls when empty so
/// an edit can clear them. `done` and `currentValue` only go when the form changed them: an
/// explicit `done` stops the API from ticking a goal off when its target is reached.
nonisolated struct GoalsGoalBody: Encodable, Sendable {
    var title: String
    var areaId: String?
    var targetValue: Double?
    var notes: String?
    var weekStart: Day?
    var currentValue: Double?
    var done: Bool?

    enum CodingKeys: String, CodingKey { case title, areaId, targetValue, notes, weekStart, currentValue, done }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(title, forKey: .title)
        try c.encode(areaId, forKey: .areaId)
        try c.encode(targetValue, forKey: .targetValue)
        try c.encode(notes, forKey: .notes)
        try c.encodeIfPresent(weekStart?.iso, forKey: .weekStart)
        try c.encodeIfPresent(currentValue, forKey: .currentValue)
        try c.encodeIfPresent(done, forKey: .done)
    }
}
