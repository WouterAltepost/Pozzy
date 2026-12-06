import Foundation

nonisolated enum StudyCourseStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case planned, active, passed, failed, dropped

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    /// The courses list hides finished courses unless asked, as `GET /api/study/courses` does.
    var isOpen: Bool { self == .active || self == .planned }
}

nonisolated enum StudyDeadlineType: String, Codable, CaseIterable, Identifiable, Sendable {
    case assignment, exam, presentation, other

    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .assignment: "doc.text"
        case .exam: "pencil.and.list.clipboard"
        case .presentation: "person.wave.2"
        case .other: "calendar"
        }
    }
}

nonisolated enum StudyApplicationStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case found, applied, interview, offer, rejected

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

/// A deadline. The API creates a task for it (`taskId`) that follows its title and due date
/// and is completed with it.
nonisolated struct StudyDeadline: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var courseId: String
    var courseName: String?
    var courseCode: String?
    var title: String
    var dueAt: Date
    var type: StudyDeadlineType
    var done: Bool
    var taskId: String?
}

/// A course. `deadlines` comes with the list (done ones included) and is absent on the answers
/// to create and update.
nonisolated struct StudyCourse: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    var code: String?
    var period: String?
    var ects: Double?
    var status: StudyCourseStatus
    var deadlines: [StudyDeadline]?
}

nonisolated struct StudyApplication: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var company: String
    var role: String?
    var status: StudyApplicationStatus
    var appliedAt: Day?
    var nextStep: String?
    var nextStepDate: Day?
    var notes: String?
    var link: String?
}

/// The task a deadline created, as `GET /api/tasks/<id>` returns it (only what the detail shows).
nonisolated struct StudyLinkedTask: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var status: String
    var dueDate: Day?
    var urgent: Bool
    var important: Bool
}

// MARK: - Request bodies

/// Create and full edit of a course. Optional fields are sent as null so an edit can clear them.
nonisolated struct StudyCourseBody: Encodable, Sendable {
    var name: String
    var code: String?
    var period: String?
    var ects: Double?
    var status: StudyCourseStatus

    enum CodingKeys: String, CodingKey { case name, code, period, ects, status }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(code, forKey: .code)
        try c.encode(period, forKey: .period)
        try c.encode(ects, forKey: .ects)
        try c.encode(status, forKey: .status)
    }
}

nonisolated struct StudyDeadlineBody: Encodable, Sendable {
    var courseId: String
    var title: String
    var dueAt: Date
    var type: StudyDeadlineType
}

nonisolated struct StudyDoneBody: Encodable, Sendable {
    let done: Bool
}

nonisolated struct StudyCourseStatusBody: Encodable, Sendable {
    let status: StudyCourseStatus
}

nonisolated struct StudyApplicationStatusBody: Encodable, Sendable {
    let status: StudyApplicationStatus
}

/// Create and full edit of an application. Optional fields are sent as null so an edit can
/// clear them.
nonisolated struct StudyApplicationBody: Encodable, Sendable {
    var company: String
    var role: String?
    var link: String?
    var status: StudyApplicationStatus
    var appliedAt: Day?
    var nextStep: String?
    var nextStepDate: Day?
    var notes: String?

    enum CodingKeys: String, CodingKey { case company, role, link, status, appliedAt, nextStep, nextStepDate, notes }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(company, forKey: .company)
        try c.encode(role, forKey: .role)
        try c.encode(link, forKey: .link)
        try c.encode(status, forKey: .status)
        try c.encode(appliedAt, forKey: .appliedAt)
        try c.encode(nextStep, forKey: .nextStep)
        try c.encode(nextStepDate, forKey: .nextStepDate)
        try c.encode(notes, forKey: .notes)
    }
}
