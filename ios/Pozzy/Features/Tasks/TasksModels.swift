import Foundation

nonisolated enum TaskItemStatus: String, Codable, Sendable, CaseIterable, Identifiable {
    case inbox, todo, scheduled, done, dropped

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .todo: "To do"
        case .scheduled: "Scheduled"
        case .done: "Done"
        case .dropped: "Dropped"
        }
    }

    var isClosed: Bool { self == .done || self == .dropped }
}

/// The Eisenhower quadrant. The API derives it from urgent and important; `/move` sets both.
nonisolated enum TaskQuadrant: String, Codable, Sendable, CaseIterable, Identifiable {
    case doFirst = "do"
    case schedule
    case delegate
    case eliminate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .doFirst: "Do first"
        case .schedule: "Schedule"
        case .delegate: "Delegate"
        case .eliminate: "Eliminate"
        }
    }

    var hint: String {
        switch self {
        case .doFirst: "Urgent and important"
        case .schedule: "Important, not urgent"
        case .delegate: "Urgent, not important"
        case .eliminate: "Neither urgent nor important"
        }
    }

    var symbol: String {
        switch self {
        case .doFirst: "flame"
        case .schedule: "calendar"
        case .delegate: "person.2"
        case .eliminate: "trash"
        }
    }

    var urgent: Bool { self == .doFirst || self == .delegate }
    var important: Bool { self == .doFirst || self == .schedule }

    init(urgent: Bool, important: Bool) {
        switch (urgent, important) {
        case (true, true): self = .doFirst
        case (false, true): self = .schedule
        case (true, false): self = .delegate
        case (false, false): self = .eliminate
        }
    }
}

/// A task as `GET /api/tasks` sends it.
nonisolated struct TaskItem: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var description: String?
    var areaId: String?
    var tags: [String]
    var urgent: Bool
    var important: Bool
    var quadrant: TaskQuadrant
    var status: TaskItemStatus
    var dueDate: Day?
    var estimatedMinutes: Int?
    var scheduledStart: Date?
    var scheduledEnd: Date?
    var calendarUid: String?
    var completedAt: Date?
    var source: String
    var sourceRef: String?
    var createdAt: Date?
    var updatedAt: Date?

    var isDone: Bool { status == .done }
    var isClosed: Bool { status.isClosed }
    var isScheduled: Bool { scheduledStart != nil }
}

/// One free slot from `POST /api/tasks/<id>/suggest-slot`. Slots are computed by the API; the
/// app only shows them and sends the chosen start and end back.
nonisolated struct TasksSlot: Decodable, Hashable, Sendable, Identifiable {
    let start: Date
    let end: Date
    let dayLabel: String
    let reasonHints: [String]
    let reason: String?

    var id: Date { start }
}

nonisolated struct TasksSlotSuggestion: Decodable, Sendable {
    let taskId: String
    let durationMinutes: Int
    let candidatesConsidered: Int
    let rankedBy: String
    let slots: [TasksSlot]

    var rankedByClaude: Bool { rankedBy == "claude" }
}

/// Create and edit send every field, so clearing a due date or an area sends an explicit null.
nonisolated struct TasksBody: Encodable, Sendable {
    var title: String
    var description: String?
    var areaId: String?
    var tags: [String]
    var urgent: Bool
    var important: Bool
    var status: TaskItemStatus
    var dueDate: Day?
    var estimatedMinutes: Int?

    enum CodingKeys: String, CodingKey {
        case title, description, areaId, tags, urgent, important, status, dueDate, estimatedMinutes
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        try container.encode(description, forKey: .description)
        try container.encode(areaId, forKey: .areaId)
        try container.encode(tags, forKey: .tags)
        try container.encode(urgent, forKey: .urgent)
        try container.encode(important, forKey: .important)
        try container.encode(status.rawValue, forKey: .status)
        try container.encode(dueDate?.iso, forKey: .dueDate)
        try container.encode(estimatedMinutes, forKey: .estimatedMinutes)
    }
}

nonisolated struct TasksStatusBody: Encodable, Sendable {
    let status: String
}

nonisolated struct TasksCompleteBody: Encodable, Sendable {
    let actualMinutes: Int?

    enum CodingKeys: String, CodingKey { case actualMinutes }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(actualMinutes, forKey: .actualMinutes)
    }
}

nonisolated struct TasksMoveBody: Encodable, Sendable {
    let quadrant: String
}

nonisolated struct TasksSuggestBody: Encodable, Sendable {
    let durationMinutes: Int?

    enum CodingKeys: String, CodingKey { case durationMinutes }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(durationMinutes, forKey: .durationMinutes)
    }
}

nonisolated struct TasksScheduleBody: Encodable, Sendable {
    let start: Date
    let end: Date?
}

nonisolated struct TasksEmptyBody: Encodable, Sendable {}
