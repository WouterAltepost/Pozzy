import Foundation

// The Overview's own small models: only the fields its widgets show, so the screen does not
// depend on other modules' types. Each one decodes one widget endpoint.

/// One of today's three do's (`GET /api/dos?date=`).
nonisolated struct OverviewDo: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var done: Bool
    var rollCount: Int
    var warning: Bool
}

/// A calendar event from the local mirror (`GET /api/calendar/events`).
nonisolated struct OverviewEvent: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let location: String?
    let taskId: String?
}

/// A task with a planned slot, as the events endpoint sends it next to the events.
nonisolated struct OverviewScheduledTask: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let scheduledStart: Date?
    let scheduledEnd: Date?
}

nonisolated struct OverviewAgenda: Decodable, Sendable {
    let events: [OverviewEvent]
    let tasks: [OverviewScheduledTask]
}

/// A task due today or overdue (`GET /api/tasks?due=today_or_overdue`).
nonisolated struct OverviewTask: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let areaId: String?
    let dueDate: Day?
    let status: String
}

/// The briefing of the day (`GET /api/ai/briefing`), with the replies Wouter wrote to it.
nonisolated struct OverviewBriefing: Decodable, Hashable, Sendable {
    let id: String
    let date: Day
    let text: String
    let source: String
    let generatedAt: Date?
    let notes: [OverviewBriefingNote]
}

nonisolated struct OverviewBriefingNote: Decodable, Hashable, Sendable {
    let text: String
    let reply: String
    let actions: [OverviewBriefingAction]
}

/// A change Claude proposed in answer to a note. Nothing happens until it is applied.
nonisolated struct OverviewBriefingAction: Decodable, Identifiable, Hashable, Sendable {
    let index: Int
    let type: String
    let label: String
    let reason: String?
    let applied: Bool

    var id: Int { index }
}

nonisolated struct OverviewApplyResult: Decodable, Sendable {
    nonisolated struct Item: Decodable, Sendable {
        let index: Int
        let ok: Bool
        let message: String
    }

    let briefing: OverviewBriefing
    let results: [Item]
}

/// One habit of `GET /api/trackers/week`, reduced to what the Habits row shows.
nonisolated struct OverviewHabit: Decodable, Identifiable, Hashable, Sendable {
    nonisolated struct Cell: Decodable, Hashable, Sendable {
        let date: Day
        let value: Double?
        let status: String?
        let met: Bool
        let due: Bool
    }

    let id: String
    let name: String
    let type: String
    let targetValue: Double?
    let areaColor: String?
    let streak: Int
    let weekTotal: Double
    let weekMet: Bool?
    let days: [Cell]
}

nonisolated struct OverviewHabitWeek: Decodable, Sendable {
    let today: Day
    var trackers: [OverviewHabit]
}

/// Entry endpoints answer with the refreshed week row of the habit.
nonisolated struct OverviewHabitEntry: Decodable, Sendable {
    let row: OverviewHabit
}

/// Minutes per area this week against the targets (`GET /api/hours/week`).
nonisolated struct OverviewHours: Decodable, Sendable {
    nonisolated struct Row: Decodable, Hashable, Sendable {
        let areaId: String?
        let area: String
        let color: String?
        let minutes: Int
        let targetMinutes: Int?
    }

    let areas: [Row]
    let totalMinutes: Int
}

/// Agenda entries waiting to be confirmed as hours (`GET /api/hours/suggestions`).
nonisolated struct OverviewHourSuggestions: Decodable, Sendable {
    nonisolated struct Item: Decodable, Sendable {
        let ref: String
        let minutes: Int
    }

    let items: [Item]
    let totalMinutes: Int
}

/// An unhandled email from the top of the inbox (`GET /api/mail/top`).
nonisolated struct OverviewEmail: Decodable, Identifiable, Hashable, Sendable {
    nonisolated struct Account: Decodable, Hashable, Sendable {
        let label: String?
        let email: String?
        let color: String?
    }

    let id: String
    let account: Account?
    let fromName: String?
    let fromEmail: String?
    let subject: String
    let priority: Int
    let needsReply: Bool
    let gmailUrl: String?
}

nonisolated struct OverviewGoal: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let areaId: String?
    let targetValue: Double?
    let currentValue: Double?
    let done: Bool
}

nonisolated struct OverviewGoals: Decodable, Sendable {
    let weekStart: Day
    var goals: [OverviewGoal]
}

/// Study deadlines and application steps in the next two weeks (`GET /api/study/upcoming`).
nonisolated struct OverviewUpcoming: Decodable, Sendable {
    nonisolated struct Deadline: Decodable, Identifiable, Hashable, Sendable {
        let id: String
        let courseName: String?
        let courseCode: String?
        let title: String
        let dueAt: Date
        let type: String?
    }

    nonisolated struct Step: Decodable, Identifiable, Hashable, Sendable {
        let id: String
        let company: String
        let status: String
        let nextStep: String?
        let nextStepDate: Day?
    }

    let today: Day
    let deadlines: [Deadline]
    let applicationSteps: [Step]
}

/// What AI cost this month and today (`GET /api/ai/spend`).
nonisolated struct OverviewSpend: Decodable, Sendable {
    nonisolated struct Month: Decodable, Sendable {
        let cost: Double
        let calls: Int
        let failed: Int
        let byFeature: [Feature]
    }

    nonisolated struct Feature: Decodable, Hashable, Sendable {
        let feature: String
        let calls: Int
        let failed: Int
        let cost: Double
    }

    nonisolated struct DayCost: Decodable, Hashable, Sendable {
        let date: Day
        let cost: Double
        let calls: Int
    }

    let month: Month
    let todayCost: Double
    let last7Days: [DayCost]
    let budgetUsd: Double?
}

/// Only `mail_top_count`: `GET /api/mail/top` needs it passed as `limit` (see OverviewStore).
nonisolated struct OverviewMailSettings: Decodable, Sendable {
    let mailTopCount: Int?
}

// MARK: - Request bodies

nonisolated struct OverviewDoBody: Encodable, Sendable {
    let date: String
    let title: String
}

nonisolated struct OverviewDoneBody: Encodable, Sendable {
    let done: Bool
}

nonisolated struct OverviewHandledBody: Encodable, Sendable {
    let handled: Bool
}

nonisolated struct OverviewDeltaBody: Encodable, Sendable {
    let delta: Double
}

nonisolated struct OverviewDateBody: Encodable, Sendable {
    let date: String
}

nonisolated struct OverviewNoteBody: Encodable, Sendable {
    let text: String
}

nonisolated struct OverviewApplyBody: Encodable, Sendable {
    let actions: [Int]
}
