import Foundation

/// Where a week's check-in stands. `closed` means the Wednesday cutoff passed and the report
/// has not gone out yet; `sent` means the report was emailed and the check-in is read-only.
nonisolated enum ReviewWeekStatus: String, Decodable, Sendable {
    case upcoming, open, submitted, closed, sent, unknown

    init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ReviewWeekStatus(rawValue: raw) ?? .unknown
    }

    /// The form can still be filled in and saved.
    var isEditable: Bool { self == .upcoming || self == .open || self == .submitted }
}

/// `GET /api/reviews`: one week of the archive. `finalized` and `hasReflection` belong to
/// weeks from the old review, which have a written reflection instead of a report.
nonisolated struct ReviewArchiveRow: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let weekStart: Day
    let weekNumber: Int
    let rangeLabel: String
    let status: ReviewWeekStatus
    let rating: Int?
    let tags: [String]
    let weekNote: String?
    let intentNext: String?
    let completion: Double?
    let submittedAt: Date?
    let hasReport: Bool
    let reportHeadline: String?
    let reportSource: String?
    let reportSentAt: Date?
    let finalized: Bool
    let hasReflection: Bool
}

/// `GET /api/reviews/checkin`: what Today shows. Either part can be null.
nonisolated struct ReviewTodayInfo: Decodable, Hashable, Sendable {
    let checkin: ReviewCheckinSummary?
    let intention: ReviewIntention?
}

/// The check-in a Today card shows right now: this week from Sunday 20:00, otherwise last
/// week until its report goes out.
nonisolated struct ReviewCheckinSummary: Decodable, Hashable, Sendable {
    let weekStart: Day
    let weekNumber: Int
    let rangeLabel: String
    let status: ReviewWeekStatus
    let opensAt: Date
    let closesAt: Date
    let submittedAt: Date?
    let started: Bool
    let habitCount: Int
}

/// The one thing planned for the running week, from last week's check-in.
nonisolated struct ReviewIntention: Decodable, Hashable, Sendable {
    let weekStart: Day
    let text: String
}

/// `GET /api/reviews/<week>/checkin`: everything the form shows for one week. Day states,
/// flags and the summary line come from the API; the app only lays them out.
nonisolated struct ReviewCheckin: Decodable, Sendable {
    struct Overview: Decodable, Hashable, Sendable {
        let completion: Double?
        let habits: Int
        let asked: Int
    }

    struct Reasons: Decodable, Hashable, Sendable {
        let blockers: [ReviewReason]
        let helpers: [ReviewReason]
    }

    let weekStart: Day
    let weekEnd: Day
    let weekNumber: Int
    let rangeLabel: String
    var status: ReviewWeekStatus
    let opensAt: Date
    let closesAt: Date
    var submittedAt: Date?
    let checkin: ReviewCheckinFields
    let lastIntent: String?
    let overview: Overview
    var habits: [ReviewCheckinHabit]
    let reasons: Reasons
    let tagSuggestions: [String]
}

/// The week's own answers as the API stores them.
nonisolated struct ReviewCheckinFields: Decodable, Hashable, Sendable {
    let rating: Int?
    let energy: Int?
    let sleep: Int?
    let stress: Int?
    let mood: Int?
    let tags: [String]
    let weekNote: String?
    let weekendNote: String?
    let intentKept: String?
    let intentNext: String?
    let otherNote: String?
    let submittedAt: Date?
}

/// A reason button: "Busy with study", "Fixed time slot".
nonisolated struct ReviewReason: Decodable, Identifiable, Hashable, Sendable {
    let code: String
    let label: String

    var id: String { code }
}

/// Something Python noticed about a habit's week: "Missed 2 of 5 due days (Fri and Sat)".
nonisolated struct ReviewFlag: Decodable, Identifiable, Hashable, Sendable {
    enum Kind: String, Decodable, Sendable {
        case slipped, wentWell = "went_well", other

        init(from decoder: any Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Kind(rawValue: raw) ?? .other
        }
    }

    let code: String
    let kind: Kind
    let text: String

    var id: String { code }
}

/// One day of a habit in the check-in card.
nonisolated struct ReviewDay: Decodable, Identifiable, Hashable, Sendable {
    enum State: String, Decodable, Sendable {
        case done, missed, skipped, off, open, future
        case beforeStart = "before_start"
        case unknown

        init(from decoder: any Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = State(rawValue: raw) ?? .unknown
        }
    }

    let date: Day
    let weekday: String
    let state: State
    let value: Double?
    let note: String?

    var id: Day { date }
}

/// A note written on a day of the week ("Fri, skipped: travel"), shown above the answer.
nonisolated struct ReviewDayNote: Decodable, Hashable, Sendable {
    let date: Day
    let weekday: String
    let state: ReviewDay.State
    let note: String
}

/// What was saved for one habit in this week's check-in.
nonisolated struct ReviewHabitAnswer: Decodable, Hashable, Sendable {
    let trackerId: String
    let weekStart: Day
    let flags: [ReviewFlag]
    let blockers: [String]
    let helpers: [String]
    let note: String?
}

/// One habit card: the week, what stood out, and the saved answer.
nonisolated struct ReviewCheckinHabit: Decodable, Identifiable, Hashable, Sendable {
    let tracker: HabitTracker
    let days: [ReviewDay]
    let done: Double
    let due: Double
    let rate: Double?
    let average: Double?
    let streak: Int
    let bestStreak: Int
    let summary: String
    let flags: [ReviewFlag]
    let notes: [ReviewDayNote]
    let answer: ReviewHabitAnswer?

    var id: String { tracker.id }

    enum CodingKeys: String, CodingKey {
        // convertFromSnakeCase capitalises the part after the underscore: "avg_4w" becomes "avg4W"
        case tracker, days, done, due, rate, average = "avg4W", streak, bestStreak, summary, flags, notes, answer
    }
}

/// `GET /api/reviews/<week>` for a week from the old review: only its text.
nonisolated struct ReviewLegacyRecord: Decodable, Sendable {
    let weekStart: Day
    let reflection: String?
    let notes: String?

    var paragraphs: [String] {
        (reflection ?? "")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - Editing

/// The form's own copy of the week's answers while it is open. Text is never nil here; an
/// empty field is sent as "" and stored as null.
nonisolated struct ReviewCheckinDraft: Hashable, Sendable {
    var rating: Int?
    var energy: Int?
    var sleep: Int?
    var stress: Int?
    var mood: Int?
    var tags: [String] = []
    var weekNote = ""
    var weekendNote = ""
    var intentKept: String?
    var intentNext = ""
    var otherNote = ""

    init() {}

    init(_ fields: ReviewCheckinFields) {
        rating = fields.rating
        energy = fields.energy
        sleep = fields.sleep
        stress = fields.stress
        mood = fields.mood
        tags = fields.tags
        weekNote = fields.weekNote ?? ""
        weekendNote = fields.weekendNote ?? ""
        intentKept = fields.intentKept
        intentNext = fields.intentNext ?? ""
        otherNote = fields.otherNote ?? ""
    }
}

/// The form's copy of one habit's answer.
nonisolated struct ReviewAnswerDraft: Hashable, Sendable {
    var blockers: [String] = []
    var helpers: [String] = []
    var note = ""

    init() {}

    init(_ answer: ReviewHabitAnswer) {
        blockers = answer.blockers
        helpers = answer.helpers
        note = answer.note ?? ""
    }

    var isEmpty: Bool { blockers.isEmpty && helpers.isEmpty && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// `PUT /api/reviews/<week>/checkin`. Every field is sent each time, nulls included, so the
/// server always holds what the form shows.
nonisolated struct ReviewCheckinBody: Encodable, Sendable {
    struct Answer: Encodable, Sendable {
        let trackerId: String
        let blockers: [String]
        let helpers: [String]
        let note: String
    }

    let draft: ReviewCheckinDraft
    let habits: [Answer]
    let submit: Bool

    enum CodingKeys: String, CodingKey {
        case rating, energy, sleep, stress, mood, tags, weekNote, weekendNote, intentKept, intentNext, otherNote, habits, submit
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(draft.rating, forKey: .rating)
        try c.encode(draft.energy, forKey: .energy)
        try c.encode(draft.sleep, forKey: .sleep)
        try c.encode(draft.stress, forKey: .stress)
        try c.encode(draft.mood, forKey: .mood)
        try c.encode(draft.tags, forKey: .tags)
        try c.encode(draft.weekNote, forKey: .weekNote)
        try c.encode(draft.weekendNote, forKey: .weekendNote)
        try c.encode(draft.intentKept, forKey: .intentKept)
        try c.encode(draft.intentNext, forKey: .intentNext)
        try c.encode(draft.otherNote, forKey: .otherNote)
        try c.encode(habits, forKey: .habits)
        try c.encode(submit, forKey: .submit)
    }
}

/// `POST /api/reviews/<week>/report` to email the stored report again, without new text.
nonisolated struct ReviewResendBody: Encodable, Sendable {
    let send = true
    let rewrite = false
}
