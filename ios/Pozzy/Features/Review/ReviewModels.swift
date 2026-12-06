import Foundation

/// Who wrote the reflection: Claude, the rules fallback (AI off or failed), or Wouter.
nonisolated enum ReviewSource: String, Decodable, Sendable {
    case none, claude, deterministic, edited

    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ReviewSource(rawValue: raw) ?? .none
    }

    var label: String {
        switch self {
        case .claude: "Drafted by Claude"
        case .deterministic: "Drafted from the numbers (AI off or unavailable)"
        case .edited: "Edited"
        case .none: ""
        }
    }
}

/// One draft goal for next week. Finalizing turns each into a weekly goal; `area` is an area
/// name, as the API stores it.
nonisolated struct ReviewFocusItem: Codable, Hashable, Sendable {
    var title: String
    var area: String?
    var targetValue: Double?
    var taskId: String?
    var reason: String?
}

/// `GET /api/reviews/<week>`: one week's review. `stats` is the snapshot the API computed when
/// the draft was made (or refreshed); it is decoded leniently so an older snapshot never
/// stops the screen from opening.
nonisolated struct ReviewRecord: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let weekStart: Day
    var stats: ReviewStats?
    var reflection: String?
    var reflectionSource: ReviewSource
    var notes: String?
    var nextWeekFocus: [ReviewFocusItem]
    var finalized: Bool
    var finalizedAt: Date?
    var generatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, weekStart, stats, reflection, reflectionSource, notes, nextWeekFocus, finalized, finalizedAt, generatedAt
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        weekStart = try c.decode(Day.self, forKey: .weekStart)
        stats = try? c.decodeIfPresent(ReviewStats.self, forKey: .stats)
        reflection = try c.decodeIfPresent(String.self, forKey: .reflection)
        reflectionSource = try c.decodeIfPresent(ReviewSource.self, forKey: .reflectionSource) ?? .none
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        nextWeekFocus = try c.decodeIfPresent([ReviewFocusItem].self, forKey: .nextWeekFocus) ?? []
        finalized = try c.decodeIfPresent(Bool.self, forKey: .finalized) ?? false
        finalizedAt = try c.decodeIfPresent(Date.self, forKey: .finalizedAt)
        generatedAt = try c.decodeIfPresent(Date.self, forKey: .generatedAt)
    }

    /// The reflection split into paragraphs on blank lines, as the web app shows it.
    var paragraphs: [String] {
        (reflection ?? "")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

/// `GET /api/reviews`: the past reviews, newest first (only what the week menu needs).
nonisolated struct ReviewSummary: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let weekStart: Day
    let finalized: Bool
}

nonisolated struct ReviewStats: Decodable, Hashable, Sendable {
    struct Goals: Decodable, Hashable, Sendable {
        struct Item: Decodable, Hashable, Sendable {
            let title: String
            let area: String?
            let done: Bool
            let progress: String?
        }
        let total: Int
        let done: Int
        let items: [Item]
    }

    struct Dos: Decodable, Hashable, Sendable {
        let total: Int
        let done: Int
        let rate: Double?
        let rolled: Int
        let missed: [String]
    }

    struct Tracker: Decodable, Hashable, Sendable {
        let name: String
        let area: String?
        let completion: Double?
        let streak: Int?
    }

    struct Hours: Decodable, Hashable, Sendable {
        struct Area: Decodable, Hashable, Sendable {
            let area: String?
            let hours: Double
            let targetHours: Double?
        }
        let totalHours: Double
        let areas: [Area]
    }

    struct Tasks: Decodable, Hashable, Sendable {
        let done: Int
        let created: Int?
        let open: Int?
        let overdue: Int
        let doneTitles: [String]?
    }

    struct Deadlines: Decodable, Hashable, Sendable {
        struct Upcoming: Decodable, Hashable, Sendable {
            let title: String
            let course: String?
            let due: Day
        }
        let done: [String]
        let upcoming: [Upcoming]
    }

    struct Emails: Decodable, Hashable, Sendable {
        let received: Int
        let handled: Int
        let openUrgent: Int?
    }

    let weekStart: Day
    let weekEnd: Day
    let goals: Goals
    let dos: Dos
    let trackers: [Tracker]
    let hours: Hours
    let tasks: Tasks
    let deadlines: Deadlines
    let emails: Emails?
}

/// A weekly goal the finalize call created (only what the screen shows).
nonisolated struct ReviewCreatedGoal: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let weekStart: Day
}

nonisolated struct ReviewFinalizeResult: Decodable, Sendable {
    let review: ReviewRecord
    let createdGoals: [ReviewCreatedGoal]
}

nonisolated struct ReviewNotesBody: Encodable, Sendable {
    let notes: String
}

nonisolated struct ReviewFocusBody: Encodable, Sendable {
    let nextWeekFocus: [ReviewFocusItem]
}

nonisolated struct ReviewNotesAndFocusBody: Encodable, Sendable {
    let notes: String
    let nextWeekFocus: [ReviewFocusItem]
}
