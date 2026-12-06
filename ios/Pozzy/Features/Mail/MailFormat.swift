import SwiftUI

/// How an email reads on the phone. Fixed English names so the strings do not depend on the
/// phone's language (the UI is English).
nonisolated enum MailFormat {
    static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// Apple Mail list dates: the time today, "Yesterday", the weekday within a week, else 2/12/26.
    static func when(_ date: Date, now: Date = .now) -> String {
        let day = Day(date)
        let diff = day.days(until: Day(now))
        if diff <= 0 { return APIDate.time(date) }
        if diff == 1 { return "Yesterday" }
        if diff < 7 { return weekdays[day.weekdayIndex] }
        return "\(day.day)/\(day.month)/\(String(format: "%02d", day.year % 100))"
    }

    /// "2 Dec 2026 at 14:30" for the detail header.
    static func full(_ date: Date) -> String {
        let day = Day(date)
        return "\(day.day) \(months[day.month - 1]) \(day.year) at \(APIDate.time(date))"
    }

    /// "SV" for Sanne de Vries, "N" for noreply@github.com (the part before the @).
    static func initials(name: String, email: String) -> String {
        let source = name.isEmpty ? String(email.split(separator: "@").first ?? "") : name
        let cleaned = String(source.map { $0.isLetter || $0.isNumber ? $0 : " " })
        let words = cleaned.split(separator: " ")
        guard let first = words.first?.first else { return "?" }
        var result = String(first)
        if words.count > 1, let last = words.last?.first { result.append(last) }
        return result.uppercased()
    }

    /// The line under the subject: the summary when it says more than the subject, else the
    /// first line of text.
    static func preview(summary: String?, subject: String, snippet: String?) -> String {
        if let summary, !summary.isEmpty, summary != subject { return summary }
        let line = (snippet ?? "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        return line ?? ""
    }

    static func categoryTitle(_ raw: String?) -> String {
        (raw ?? MailCategory.other.rawValue).capitalized
    }

    static func priorityTitle(_ raw: Int?) -> String {
        MailPriority(rawValue: raw ?? 3)?.title ?? "Normal"
    }

    static func priorityTint(_ raw: Int) -> Color {
        switch raw {
        case 1: .red
        case 2: .orange
        case 3: .blue
        default: .gray
        }
    }

    /// What Sync now says when it is done, as on the web app.
    static func syncSummary(_ result: MailSyncResult) -> String {
        let inserted = result.accounts.reduce(0) { $0 + $1.inserted }
        let failed = result.accounts.filter { $0.error != nil }.map(\.label)
        var text = "Synced: \(inserted) new, \(result.classified.classified) classified (\(result.classified.by))."
        if !failed.isEmpty { text += " Failed: \(failed.joined(separator: ", "))." }
        return text
    }
}

nonisolated extension MailMessage {
    var sender: String { fromName.isEmpty ? fromEmail : fromName }
    var subjectText: String { subject.isEmpty ? "(no subject)" : subject }
    var preview: String { MailFormat.preview(summary: summary, subject: subject, snippet: snippet) }
    var hasOverride: Bool { !overrides.isEmpty }
    var gmailLink: URL? { gmailUrl.flatMap(URL.init(string:)) }

    /// A write answers without `task_id` (and the list without `snippet`): keep what the
    /// screen already knew.
    func merged(over old: MailMessage) -> MailMessage {
        var copy = self
        if copy.snippet == nil { copy.snippet = old.snippet }
        if copy.taskId == nil { copy.taskId = old.taskId }
        return copy
    }
}

/// A small tinted capsule: priority, category, needs reply.
struct MailBadge: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.14), in: .capsule)
            .fixedSize()
    }
}
