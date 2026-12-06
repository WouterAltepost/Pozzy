import Foundation

/// The keys of `GET /api/settings` this screen edits. The API merges its defaults in, so every
/// key is normally present; each one still decodes on its own so one odd value never blocks
/// the page. Dictionary keys (area names, feature keys, calendar urls) are left as sent.
nonisolated struct SettingsValues: Decodable, Sendable, Equatable {
    var workingWindow: SettingsWorkingWindow?
    var timezone: String?
    var briefingTime: String?
    /// Minutes per week, keyed by area name.
    var hourTargets: [String: Double]
    var aiEnabled: [String: Bool]
    var aiMonthlyBudgetUsd: Double?
    var aiRules: [String]
    var aiContext: String
    var deadlineUrgentDays: Int?
    var defaultTaskMinutes: Int?
    var slotLookaheadDays: Int?
    var threeDosCount: Int?
    var planBufferMinutes: Int?
    /// Calendar url to area id: which area the hours from a calendar's events count for.
    var calendarAreas: [String: String]

    enum CodingKeys: String, CodingKey {
        case workingWindow, timezone, briefingTime, hourTargets, aiEnabled, aiMonthlyBudgetUsd, aiRules, aiContext
        case deadlineUrgentDays, defaultTaskMinutes, slotLookaheadDays, threeDosCount, planBufferMinutes, calendarAreas
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        workingWindow = try? c.decodeIfPresent(SettingsWorkingWindow.self, forKey: .workingWindow)
        timezone = try? c.decodeIfPresent(String.self, forKey: .timezone)
        briefingTime = try? c.decodeIfPresent(String.self, forKey: .briefingTime)
        hourTargets = (try? c.decodeIfPresent([String: Double?].self, forKey: .hourTargets))?.compactMapValues { $0 } ?? [:]
        aiEnabled = (try? c.decodeIfPresent([String: Bool].self, forKey: .aiEnabled)) ?? [:]
        aiMonthlyBudgetUsd = try? c.decodeIfPresent(Double.self, forKey: .aiMonthlyBudgetUsd)
        aiRules = (try? c.decodeIfPresent([String].self, forKey: .aiRules)) ?? []
        aiContext = (try? c.decodeIfPresent(String.self, forKey: .aiContext)) ?? ""
        deadlineUrgentDays = Self.int(c, .deadlineUrgentDays)
        defaultTaskMinutes = Self.int(c, .defaultTaskMinutes)
        slotLookaheadDays = Self.int(c, .slotLookaheadDays)
        threeDosCount = Self.int(c, .threeDosCount)
        planBufferMinutes = Self.int(c, .planBufferMinutes)
        calendarAreas = (try? c.decodeIfPresent([String: String?].self, forKey: .calendarAreas))?.compactMapValues { $0 } ?? [:]
    }

    /// Numbers saved by the web app can come back as 3 or 3.0.
    private static func int(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Int? {
        if let value = try? c.decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = try? c.decodeIfPresent(Double.self, forKey: key) { return Int(value.rounded()) }
        return nil
    }
}

nonisolated struct SettingsWorkingWindow: Codable, Sendable, Equatable {
    /// ISO weekdays, Monday is 1.
    var days: [Int]
    var start: String
    var end: String
}

/// Only the AI switches of `GET /api/settings/defaults`: the stored row may miss a newer switch.
nonisolated struct SettingsDefaults: Decodable, Sendable {
    let aiEnabled: [String: Bool]?
}

/// One row of `GET /api/settings/job-runs`. `ok` is null while the job runs.
nonisolated struct SettingsJobRun: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let startedAt: Date?
    let finishedAt: Date?
    let ok: Bool?
    let message: String?
}

/// The iCloud account (`GET /api/calendar/account`), null when the environment has none.
nonisolated struct SettingsCalendarAccount: Decodable, Hashable, Sendable {
    let id: String
    let name: String
    let username: String
    let calendarUrls: [String]
    let writeCalendarUrl: String?
    let knownCalendars: [SettingsCalendar]
    let enabled: Bool
    let lastSyncedAt: Date?
    let lastSyncError: String?
}

nonisolated struct SettingsCalendar: Decodable, Hashable, Sendable, Identifiable {
    let name: String
    let url: String

    var id: String { url }
}

nonisolated struct SettingsDiscoverResult: Decodable, Sendable {
    let account: SettingsCalendarAccount
}

nonisolated struct SettingsCalendarSyncResult: Decodable, Sendable {
    let ok: Bool
    let message: String
    let account: SettingsCalendarAccount?
}

/// A Gmail account from `MAIL_ACCOUNTS_JSON` (`GET /api/mail/accounts`). Passwords never leave the server.
nonisolated struct SettingsMailAccount: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let email: String
    var enabled: Bool
    let color: String?
    let lastSyncedAt: Date?
    let lastError: String?
    let lastUid: Int?
}

nonisolated struct SettingsMailTestResult: Decodable, Sendable {
    let messages: Int?
    let account: SettingsMailAccount
}

nonisolated struct SettingsMailSyncResult: Decodable, Sendable {
    nonisolated struct Account: Decodable, Sendable {
        let label: String?
        let inserted: Int?
        let error: String?
    }

    nonisolated struct Classified: Decodable, Sendable {
        let classified: Int?
    }

    let accounts: [Account]
    let classified: Classified?
}

/// `GET /api/ai/spend`: this month, today, the last seven days and the recent calls.
nonisolated struct SettingsSpend: Decodable, Sendable {
    nonisolated struct Totals: Decodable, Sendable {
        let cost: Double
        let calls: Int
        let failed: Int
        let byFeature: [Feature]
        let byModel: [Model]
    }

    nonisolated struct Feature: Decodable, Hashable, Sendable {
        let feature: String
        let calls: Int
        let failed: Int
        let cost: Double
        let inputTokens: Int?
        let outputTokens: Int?
    }

    nonisolated struct Model: Decodable, Hashable, Sendable {
        let model: String
        let calls: Int
        let cost: Double
    }

    nonisolated struct DayCost: Decodable, Hashable, Sendable {
        let date: Day
        let cost: Double
        let calls: Int
    }

    nonisolated struct Call: Decodable, Identifiable, Hashable, Sendable {
        let id: String
        let feature: String
        let model: String
        let ok: Bool
        let cost: Double
        let inputTokens: Int
        let outputTokens: Int
        let error: String?
        let createdAt: Date?
    }

    let today: Day
    let month: Totals
    let todayCost: Double
    let last7Days: [DayCost]
    let budgetUsd: Double?
    let recent: [Call]
}

// MARK: - Request bodies

nonisolated struct SettingsWorkingWindowBody: Encodable, Sendable {
    let workingWindow: SettingsWorkingWindow
    let timezone: String
    let briefingTime: String
}

nonisolated struct SettingsHourTargetsBody: Encodable, Sendable {
    let hourTargets: [String: Int]
}

nonisolated struct SettingsPlanningBody: Encodable, Sendable {
    let deadlineUrgentDays: Int
    let defaultTaskMinutes: Int
    let slotLookaheadDays: Int
    let planBufferMinutes: Int
    let threeDosCount: Int
}

nonisolated struct SettingsRulesBody: Encodable, Sendable {
    let aiRules: [String]
    let aiContext: String
}

nonisolated struct SettingsAIBody: Encodable, Sendable {
    let aiEnabled: [String: Bool]
    let aiMonthlyBudgetUsd: Double
}

nonisolated struct SettingsCalendarAreasBody: Encodable, Sendable {
    let calendarAreas: [String: String]
}

nonisolated struct SettingsCalendarAccountBody: Encodable, Sendable {
    let calendarUrls: [String]
    let writeCalendarUrl: String?
    let enabled: Bool

    // A nil write calendar is sent as null, which the API reads as "none".
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(calendarUrls, forKey: .calendarUrls)
        try c.encode(writeCalendarUrl, forKey: .writeCalendarUrl)
        try c.encode(enabled, forKey: .enabled)
    }

    enum CodingKeys: String, CodingKey { case calendarUrls, writeCalendarUrl, enabled }
}

nonisolated struct SettingsEnabledBody: Encodable, Sendable {
    let enabled: Bool
}
