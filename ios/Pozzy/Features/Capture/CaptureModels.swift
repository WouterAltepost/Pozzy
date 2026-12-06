import Foundation

/// What a capture becomes on confirm. The API calls a habit a tracker.
nonisolated enum CaptureKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case task, event, goal, note, tracker

    var id: String { rawValue }

    var title: String {
        switch self {
        case .task: "Task"
        case .event: "Event"
        case .goal: "Goal"
        case .note: "Note"
        case .tracker: "Habit"
        }
    }

    var symbol: String {
        switch self {
        case .task: "checklist"
        case .event: "calendar"
        case .goal: "target"
        case .note: "note.text"
        case .tracker: "flame"
        }
    }
}

nonisolated enum CaptureStatus: String, Codable, Sendable {
    case new, processed, discarded
}

/// The proposal's fields. Which ones are set depends on the type; the API validates them with
/// the same schema on process and on confirm.
nonisolated struct CaptureFields: Decodable, Hashable, Sendable {
    var title: String?
    var description: String?
    var area: String?
    var tags: [String]?
    var urgent: Bool?
    var important: Bool?
    var dueDate: Day?
    var estimatedMinutes: Int?
    /// Event times stay strings: Claude may send them without an offset, which means Amsterdam.
    var start: String?
    var end: String?
    var targetValue: Double?
    var week: String?
    var body: String?
    var tracker: String?
    var date: Day?
    var value: Double?
    var note: String?
}

nonisolated struct CaptureProposal: Decodable, Hashable, Sendable {
    var type: CaptureKind
    var fields: CaptureFields?
    var confidence: Double?
    var reason: String?
    var source: String?
    var confirmed: Bool?

    var byClaude: Bool { source == "claude" }
}

/// A capture as `GET /api/captures` sends it: the raw text, its state and, once processed,
/// the proposal.
nonisolated struct CaptureItem: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var rawText: String
    var status: CaptureStatus
    var parsedType: CaptureKind?
    var proposal: CaptureProposal?
    var resultRef: String?
    var processedAt: Date?
    var createdAt: Date?
    var updatedAt: Date?
}

/// The record a confirm created. Tasks, goals and notes have a title, habit entries a tracker.
nonisolated struct CaptureCreated: Decodable, Hashable, Sendable {
    var id: String?
    var title: String?
    var tracker: String?
    var value: Double?
}

nonisolated struct CaptureConfirmResult: Decodable, Sendable {
    let capture: CaptureItem
    let created: CaptureCreated
}

nonisolated struct CaptureCreateBody: Encodable, Sendable {
    let text: String
}

nonisolated struct CaptureEmptyBody: Encodable, Sendable {}

nonisolated extension Notification.Name {
    /// Posted after a capture is confirmed; `object` is the `CaptureKind` that was created, so
    /// Tasks and Goals can reload when the lightning sheet created something on top of them.
    static let captureCreatedRecord = Notification.Name("pozzy.capture.createdRecord")
    /// Posted when the inbox changed (captured, confirmed, discarded, deleted); `object` is the
    /// `CaptureStore` that changed it, so another screen's store knows to reload.
    static let captureInboxChanged = Notification.Name("pozzy.capture.inboxChanged")
}
