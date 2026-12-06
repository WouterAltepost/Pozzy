import Foundation

/// The classifier's categories (`EMAIL_CATEGORIES` in the API). Emails keep the category as a
/// string so a category added on the server still decodes.
nonisolated enum MailCategory: String, CaseIterable, Identifiable, Sendable {
    case client, school, finance, personal, newsletter, notification, other

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// Priority 1 to 4. The API sends the effective priority (override, else classifier, else 3).
nonisolated enum MailPriority: Int, CaseIterable, Identifiable, Sendable {
    case urgent = 1, important, normal, low

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .urgent: "Urgent"
        case .important: "Important"
        case .normal: "Normal"
        case .low: "Low"
        }
    }

    var badge: String { "P\(rawValue)" }
}

/// The account as embedded in every email.
nonisolated struct MailAccountRef: Decodable, Hashable, Sendable {
    let id: String
    let label: String
    let email: String
    let color: String?
}

/// A row of `GET /api/mail/accounts`. Managing accounts belongs to Settings; Mail only needs
/// them for the account filter and the empty state.
nonisolated struct MailInboxAccount: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let email: String
    let color: String?
    let enabled: Bool
    let sortOrder: Int
    let lastSyncedAt: Date?
    let lastError: String?
}

/// Either the classifier's raw answer or the manual overrides: each field may be missing.
nonisolated struct MailClassification: Decodable, Hashable, Sendable {
    let priority: Int?
    let category: String?
    let areaId: String?

    var isEmpty: Bool { priority == nil && category == nil && areaId == nil }
}

/// One email as the API sends it. `priority`, `category` and `areaId` are already the effective
/// values; `raw` and `overrides` say where they came from. The list endpoint leaves out
/// `snippet` and `task_id`; the detail endpoint sends both.
nonisolated struct MailMessage: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let accountId: String
    let account: MailAccountRef?
    let messageId: String?
    let fromName: String
    let fromEmail: String
    let toAddrs: [String]
    let subject: String
    let date: Date
    let hasAttachments: Bool
    var priority: Int
    var category: String
    var areaId: String?
    var needsReply: Bool
    var summary: String?
    var classifier: String?
    var raw: MailClassification
    var overrides: MailClassification
    var handled: Bool
    var gmailUrl: String?
    var snippet: String?
    var taskId: String?
}

nonisolated struct MailCounts: Decodable, Hashable, Sendable {
    let unhandled: Int
    let needsReply: Int
    let unclassified: Int
}

/// `POST /api/mail/sync`: per account what came in or what failed, then the classification.
nonisolated struct MailSyncResult: Decodable, Sendable {
    nonisolated struct Account: Decodable, Sendable {
        let accountId: String
        let label: String
        let fetched: Int
        let inserted: Int
        let error: String?
    }

    nonisolated struct Classified: Decodable, Sendable {
        let classified: Int
        let by: String
    }

    let accounts: [Account]
    let classified: Classified
    let counts: MailCounts
}

/// `POST /api/mail/emails/<id>/task`: the task, and whether it is new or already existed.
nonisolated struct MailTaskResult: Decodable, Sendable {
    nonisolated struct CreatedTask: Decodable, Sendable {
        let id: String
        let title: String
        let dueDate: Day?
    }

    let task: CreatedTask
    let created: Bool
}

// MARK: - Request bodies

/// `PATCH /api/mail/emails/<id>`: one change at a time. An override sent as null goes back to
/// the classifier's value, so a cleared override must be encoded as an explicit null.
nonisolated struct MailEmailPatchBody: Encodable, Sendable {
    private var handled: Bool?
    private var priorityOverride: Int??
    private var categoryOverride: String??
    private var areaOverrideId: String??

    private enum CodingKeys: String, CodingKey {
        case handled, priorityOverride, categoryOverride, areaOverrideId
    }

    static func handled(_ value: Bool) -> MailEmailPatchBody {
        var body = MailEmailPatchBody()
        body.handled = value
        return body
    }

    static func priority(_ value: Int?) -> MailEmailPatchBody {
        var body = MailEmailPatchBody()
        body.priorityOverride = .some(value)
        return body
    }

    static func category(_ value: String?) -> MailEmailPatchBody {
        var body = MailEmailPatchBody()
        body.categoryOverride = .some(value)
        return body
    }

    static func area(_ value: String?) -> MailEmailPatchBody {
        var body = MailEmailPatchBody()
        body.areaOverrideId = .some(value)
        return body
    }

    static var clearOverrides: MailEmailPatchBody {
        var body = MailEmailPatchBody()
        body.priorityOverride = .some(nil)
        body.categoryOverride = .some(nil)
        body.areaOverrideId = .some(nil)
        return body
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(handled, forKey: .handled)
        if let priorityOverride {
            if let value = priorityOverride { try container.encode(value, forKey: .priorityOverride) } else { try container.encodeNil(forKey: .priorityOverride) }
        }
        if let categoryOverride {
            if let value = categoryOverride { try container.encode(value, forKey: .categoryOverride) } else { try container.encodeNil(forKey: .categoryOverride) }
        }
        if let areaOverrideId {
            if let value = areaOverrideId { try container.encode(value, forKey: .areaOverrideId) } else { try container.encodeNil(forKey: .areaOverrideId) }
        }
    }
}

/// Task from email. Without a due date the body is `{}` and the API fills in the rest.
nonisolated struct MailTaskBody: Encodable, Sendable {
    let dueDate: String?
}

// MARK: - Filters

/// The segmented control above the list: the API's `handled` filter.
nonisolated enum MailMode: String, CaseIterable, Identifiable, Sendable {
    case inbox = "0"
    case handled = "1"
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .handled: "Handled"
        case .all: "All"
        }
    }

    func includes(handled: Bool) -> Bool {
        switch self {
        case .inbox: !handled
        case .handled: handled
        case .all: true
        }
    }
}

nonisolated enum MailReplyFilter: String, CaseIterable, Identifiable, Sendable {
    case any = ""
    case needsReply = "1"
    case noReply = "0"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .any: "Any"
        case .needsReply: "Needs reply"
        case .noReply: "No reply needed"
        }
    }
}

/// Every filter the web app offers. The mode and the search live on the screen; the rest in the
/// filter sheet, counted on the filter button.
nonisolated struct MailFilters: Equatable, Sendable {
    var mode: MailMode = .inbox
    var accountId: String?
    var category: String?
    var areaId: String?
    var priority: Int?
    var reply: MailReplyFilter = .any
    var search = ""

    var activeCount: Int {
        [accountId != nil, category != nil, areaId != nil, priority != nil, reply != .any].filter { $0 }.count
    }

    mutating func resetSheet() {
        accountId = nil
        category = nil
        areaId = nil
        priority = nil
        reply = .any
    }

    /// The query string for `GET /api/mail/emails`.
    var query: [String: String] {
        var query = ["handled": mode.rawValue]
        if let accountId { query["account_id"] = accountId }
        if let category { query["category"] = category }
        if let areaId { query["area_id"] = areaId }
        if let priority { query["priority"] = String(priority) }
        if reply != .any { query["needs_reply"] = reply.rawValue }
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { query["q"] = text }
        return query
    }
}
