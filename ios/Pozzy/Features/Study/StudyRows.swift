import SwiftUI

/// A deadline: the Reminders circle marks it done, the body opens the detail. The due day and
/// time on the right turn orange three days out and red when overdue.
struct StudyDeadlineRow: View {
    let deadline: StudyDeadline
    let today: Day
    var showsCourse = true
    let onToggle: () -> Void

    private var urgency: StudyUrgency { StudyFormat.urgency(deadline.dueDay, today: today, done: deadline.done) }

    var body: some View {
        NavigationLink(value: StudyRoute.deadline(deadline.id)) {
            HStack(spacing: 12) {
                Button(action: onToggle) {
                    Image(systemName: deadline.done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(deadline.done ? Color.accentColor : Color.secondary.opacity(0.6))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 30, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(deadline.done ? "Mark \(deadline.title) not done" : "Mark \(deadline.title) done")

                VStack(alignment: .leading, spacing: 2) {
                    Text(deadline.title)
                        .foregroundStyle(deadline.done ? .secondary : .primary)
                        .lineLimit(2)
                    metaLine
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(dayLabel).font(.subheadline)
                    Text(APIDate.time(deadline.dueAt)).font(.footnote)
                }
                .monospacedDigit()
                .foregroundStyle(urgency.color)
                .fixedSize()
            }
        }
    }

    private var meta: String {
        showsCourse ? "\(deadline.courseLabel) · \(deadline.type.label)" : deadline.type.label
    }

    /// The course and type, then a small checklist when the API made a task for it. One Text,
    /// so a long course name wraps instead of being cut next to a wide due date.
    private var metaLine: Text {
        guard deadline.taskId != nil else { return Text(meta) }
        return Text("\(meta) \(Image(systemName: "checklist"))")
    }

    private var dayLabel: String {
        let diff = today.days(until: deadline.dueDay)
        return abs(diff) <= 1 ? StudyFormat.relative(deadline.dueDay, today: today) : StudyFormat.day(deadline.dueDay, today: today)
    }
}

struct StudyCourseRow: View {
    let course: StudyCourse

    var body: some View {
        NavigationLink(value: StudyRoute.course(course.id)) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(course.name)
                        .foregroundStyle(course.status.isOpen ? .primary : .secondary)
                        .lineLimit(2)
                    Text(StudyFormat.courseMeta(course))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Text(course.status.label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
    }
}

struct StudyApplicationRow: View {
    let row: StudyApplication
    let today: Day

    var body: some View {
        NavigationLink(value: StudyRoute.application(row.id)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.company).lineLimit(1)
                if let role = row.role, !role.isEmpty {
                    Text(role)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let step = nextStep {
                    Label(step, systemImage: "arrow.turn.down.right")
                        .font(.footnote)
                        .foregroundStyle(StudyFormat.stepIsSoon(row.nextStepDate, today: today) ? Color.orange : Color.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var nextStep: String? {
        let text = row.nextStep?.isEmpty == false ? row.nextStep : nil
        let date = row.nextStepDate.map { StudyFormat.day($0, today: today) }
        switch (text, date) {
        case let (text?, date?): return "\(text), \(date)"
        case let (text?, nil): return text
        case let (nil, date?): return "Next step \(date)"
        default: return nil
        }
    }
}
