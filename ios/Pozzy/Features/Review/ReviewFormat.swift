import SwiftUI

/// Labels for the weekly check-in and the archive. Formatting only: every number comes from
/// the API.
nonisolated enum ReviewFormat {
    /// Same name as the email attachment: "Pozzy-weekly-report-2026-W49.pdf".
    static func reportFilename(_ week: Day) -> String {
        let year = Calendar.pozzy.component(.yearForWeekOfYear, from: week.date)
        return String(format: "Pozzy-weekly-report-%04d-W%02d.pdf", year, week.isoWeek)
    }

    static func percent(_ rate: Double?) -> String? {
        rate.map { "\(Int(($0 * 100).rounded()))%" }
    }

    /// "★★★☆☆" for the archive and the habit page.
    static func stars(_ rating: Int?) -> String? {
        guard let rating, (1...5).contains(rating) else { return nil }
        return String(repeating: "★", count: rating) + String(repeating: "☆", count: 5 - rating)
    }

    /// Monday 08:00 after the week, when a submitted check-in's report goes out.
    static func reportTime(for week: Day) -> Date {
        let monday = week.adding(days: 7)
        return Calendar.pozzy.date(from: DateComponents(year: monday.year, month: monday.month, day: monday.day, hour: 8)) ?? monday.date
    }

    /// What happens to the report once the check-in is submitted.
    static func reportPromise(for week: Day, now: Date = .now) -> String {
        reportTime(for: week) > now
            ? "Your report arrives Monday at 08:00."
            : "Your report goes out within 15 minutes."
    }

    static func statusLabel(_ row: ReviewArchiveRow) -> String? {
        switch row.status {
        case .upcoming: "Opens Sunday 20:00"
        case .open: "Check-in open"
        case .submitted: row.hasReport ? nil : "Report Monday 08:00"
        case .closed: row.hasReport || row.hasReflection ? nil : "No check-in"
        case .sent, .unknown: nil
        }
    }

    static let intentChoices: [(code: String, label: String)] = [("yes", "Yes"), ("partly", "Partly"), ("no", "No")]

    static func scoreEnds(_ field: String) -> (low: String, high: String) {
        switch field {
        case "Sleep": ("Poor", "Great")
        case "Stress": ("Calm", "Stressed")
        case "Mood": ("Low", "Great")
        default: ("Low", "High")
        }
    }
}

extension ReviewDay.State {
    /// Colour of a day cell: the habit grid's reading (done solid, missed grey, skipped orange).
    func fill(_ tint: Color) -> Color {
        switch self {
        case .done: tint
        case .missed: Color.secondary.opacity(0.28)
        case .skipped: Color.orange.opacity(0.55)
        case .open: Color.clear
        case .off, .beforeStart, .future, .unknown: Color.secondary.opacity(0.08)
        }
    }

    var label: String {
        switch self {
        case .done: "done"
        case .missed: "missed"
        case .skipped: "skipped"
        case .open: "still open"
        case .off: "not due"
        case .future: "still to come"
        case .beforeStart: "before the habit started"
        case .unknown: ""
        }
    }
}

extension ReviewFlag.Kind {
    var symbol: String {
        switch self {
        case .slipped: "arrow.down.right"
        case .wentWell: "arrow.up.right"
        case .other: "circle"
        }
    }

    var color: Color {
        switch self {
        case .slipped: .orange
        case .wentWell: .green
        case .other: .secondary
        }
    }
}
