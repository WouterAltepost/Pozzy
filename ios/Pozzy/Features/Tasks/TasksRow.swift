import SwiftUI

/// One task, as a Reminders row: the circle completes it, the body opens the editor. One line
/// of meta under the title: due date in its tone, the flags, area, estimate, schedule, tags.
struct TasksRow: View {
    let task: TaskItem
    let today: Day
    /// The matrix already says urgent and important; the list shows them as words.
    var showFlags = true
    let onToggle: () -> Void
    let onOpen: () -> Void

    @Environment(AreasStore.self) private var areas

    private var done: Bool { task.isDone }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(done ? Color.accentColor : Color.secondary.opacity(0.6))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Mark \(task.title) not done" : "Complete \(task.title)")

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title)
                        .font(.body)
                        .foregroundStyle(done ? .secondary : .primary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    meta
                }
                .padding(.top, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the task")
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var meta: some View {
        let parts = metaParts
        if !parts.isEmpty {
            parts.enumerated().reduce(Text("")) { line, item in
                let (index, part) = item
                let separator = index == 0 ? Text("") : Text("  ·  ").foregroundStyle(.tertiary)
                return Text("\(line)\(separator)\(part)")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
        }
    }

    private var metaParts: [Text] {
        var parts: [Text] = []
        if let due = task.dueDate {
            parts.append(Text(TasksFormat.dueLabel(due, today: today)).foregroundStyle(color(TasksFormat.dueTone(task.isClosed ? nil : due, today: today))))
        }
        if showFlags && task.urgent { parts.append(Text("Urgent").foregroundStyle(.red)) }
        if showFlags && task.important { parts.append(Text("Important").foregroundStyle(.orange)) }
        if let area = areas.area(task.areaId) {
            let dot = Text(Image(systemName: "circle.fill")).font(.system(size: 8)).baselineOffset(1).foregroundStyle(areas.color(area.id))
            parts.append(Text("\(dot) \(area.name)"))
        }
        if let minutes = task.estimatedMinutes { parts.append(Text(TasksFormat.minutes(minutes))) }
        if let start = task.scheduledStart, !task.isClosed {
            parts.append(Text("\(Image(systemName: "calendar")) \(TasksFormat.scheduled(start, task.scheduledEnd, today: today))").foregroundStyle(.green))
        } else if task.status == .scheduled {
            parts.append(Text("Scheduled").foregroundStyle(.green))
        }
        if task.status == .inbox { parts.append(Text("Inbox").foregroundStyle(Color.accentColor)) }
        if task.status == .dropped { parts.append(Text("Dropped")) }
        for tag in task.tags { parts.append(Text("#\(tag)")) }
        return parts
    }

    private func color(_ tone: TasksTone) -> Color {
        switch tone {
        case .danger: .red
        case .warn: .orange
        case .ok: .green
        case .info: .accentColor
        case .neutral: .secondary
        }
    }
}
