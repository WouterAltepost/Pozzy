import Foundation

/// One logged stretch of time (`hours_logs`).
nonisolated struct HoursLog: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var date: Day
    var areaId: String?
    var tags: [String]
    var minutes: Int
    var note: String?
    var taskId: String?
    var sourceRef: String?
    var createdAt: Date?
}

/// One line of the week summary: minutes against the target from Settings (`hour_targets`,
/// minutes per week by area name). The last line is "Unassigned" with no area id.
nonisolated struct HoursAreaTotal: Decodable, Hashable, Sendable {
    let areaId: String?
    let area: String
    let color: String
    let minutes: Int
    let targetMinutes: Int?
}

/// `GET /api/hours/week`.
nonisolated struct HoursWeekSummary: Decodable, Sendable {
    let weekStart: Day
    let weekEnd: Day
    let areas: [HoursAreaTotal]
    let totalMinutes: Int
    /// Minutes per ISO day; days without logs are missing.
    let perDay: [String: Int]
}

/// A past agenda event or a completed task with no hours logged yet (`GET /api/hours/suggestions`).
nonisolated struct HoursSuggestion: Decodable, Identifiable, Hashable, Sendable {
    let ref: String
    let kind: String
    let date: Day
    let start: Date?
    let end: Date?
    let minutes: Int
    let title: String
    let location: String?
    let areaId: String?
    let areaName: String?
    let taskId: String?

    var id: String { ref }
}

nonisolated struct HoursSuggestionArea: Decodable, Hashable, Sendable {
    let area: String
    let minutes: Int
}

nonisolated struct HoursSuggestions: Decodable, Sendable {
    let from: Day
    let to: Day
    var items: [HoursSuggestion]
    var totalMinutes: Int
    var perArea: [HoursSuggestionArea]
}

nonisolated struct HoursAcceptResult: Decodable, Sendable {
    let created: [HoursLog]
}

/// Create (`POST /api/hours`) or change (`PATCH /api/hours/<id>`) a log. Area and note are always
/// sent, as null when empty, so an edit can clear them. No date means today on the server.
nonisolated struct HoursLogBody: Encodable, Sendable {
    var date: Day?
    var minutes: Int
    var areaId: String?
    var tags: [String]
    var note: String?

    enum CodingKeys: String, CodingKey {
        case date, minutes, areaId, tags, note
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(date, forKey: .date)
        try container.encode(minutes, forKey: .minutes)
        try container.encode(areaId, forKey: .areaId)
        try container.encode(tags, forKey: .tags)
        try container.encode(note, forKey: .note)
    }
}

/// One accepted suggestion: the ref keeps the server from offering or logging it twice.
nonisolated struct HoursAcceptItem: Encodable, Sendable {
    var ref: String
    var date: Day
    var minutes: Int
    var areaId: String?
    var tags: [String] = []
    var note: String?
}

nonisolated struct HoursAcceptBody: Encodable, Sendable {
    var items: [HoursAcceptItem]
}

nonisolated struct HoursDismissBody: Encodable, Sendable {
    var refs: [String]
}

/// The running timer, kept on the device (as the web app keeps it in the browser) so it survives
/// the app being closed. Area, note and tags are kept while it is idle too, as the next start's
/// draft.
nonisolated struct HoursTimerState: Codable, Equatable, Sendable {
    var startedAt: Date?
    var areaId: String?
    var note: String = ""
    var tags: String = ""

    var isRunning: Bool { startedAt != nil }

    /// Whole minutes for the log: at least one, rounded like the web app.
    func minutes(at now: Date = .now) -> Int {
        guard let startedAt else { return 0 }
        return max(1, Int((now.timeIntervalSince(startedAt) / 60).rounded()))
    }

    static let storageKey = "pozzy.hours.timer"

    static func load(from defaults: UserDefaults = .standard) -> HoursTimerState {
        guard let data = defaults.data(forKey: storageKey),
              let state = try? JSONDecoder().decode(HoursTimerState.self, from: data) else { return HoursTimerState() }
        return state
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.storageKey) }
    }
}
