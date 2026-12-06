import Foundation

/// One occurrence from the local mirror of iCloud (`calendar_events`). Occurrences of a
/// recurring event carry a `recurrenceId` and are read-only in Pozzy.
nonisolated struct AgendaEvent: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var location: String?
    var description: String?
    var calendarUrl: String
    var recurrenceId: String?
    var taskId: String?
    var lastSyncedAt: Date?

    var isRecurring: Bool { !(recurrenceId ?? "").isEmpty }
}

/// A task with a slot but no iCloud event yet (`tasks` with `scheduled_start` and `scheduled_end`).
nonisolated struct AgendaScheduledTask: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var description: String?
    var areaId: String?
    var status: String
    var dueDate: Day?
    var estimatedMinutes: Int?
    var scheduledStart: Date
    var scheduledEnd: Date
}

/// `GET /api/calendar/events?start&end`: events and scheduled tasks overlapping the range.
nonisolated struct AgendaRange: Decodable, Sendable {
    var start: Date
    var end: Date
    var events: [AgendaEvent]
    var tasks: [AgendaScheduledTask]
}

nonisolated struct AgendaCalendar: Decodable, Hashable, Sendable {
    let name: String
    let url: String
}

/// The iCloud account (`GET /api/calendar/account`). `nil` when no account is configured,
/// which is the normal state with integrations off.
nonisolated struct AgendaAccount: Decodable, Hashable, Sendable {
    let id: String
    var name: String
    var calendarUrls: [String]
    var writeCalendarUrl: String?
    var knownCalendars: [AgendaCalendar]
    var enabled: Bool
    var lastSyncedAt: Date?
    var lastSyncError: String?

    /// The calendars that are synced, in discovery order: the ones a new event can go to.
    var selectedCalendars: [AgendaCalendar] {
        knownCalendars.filter { calendarUrls.contains($0.url) }
    }

    func calendarName(_ url: String) -> String? {
        knownCalendars.first { $0.url == url }?.name
    }
}

/// `POST /api/calendar/sync`. `ok` is false when some calendars failed; `message` says which.
nonisolated struct AgendaSyncResult: Decodable, Sendable {
    let ok: Bool
    let message: String
    let account: AgendaAccount?
}

/// Create (every field) or update (the server keeps what is left out, so location and notes are
/// always sent, as null when empty, to make clearing them work).
nonisolated struct AgendaEventBody: Encodable, Sendable {
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var location: String?
    var description: String?
    /// Only on create: which calendar the event goes to. The server defaults to the write calendar.
    var calendarUrl: String?

    enum CodingKeys: String, CodingKey {
        case title, start, end, allDay, location, description, calendarUrl
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        try container.encode(start, forKey: .start)
        try container.encode(end, forKey: .end)
        try container.encode(allDay, forKey: .allDay)
        try container.encode(location, forKey: .location)
        try container.encode(description, forKey: .description)
        try container.encodeIfPresent(calendarUrl, forKey: .calendarUrl)
    }
}
