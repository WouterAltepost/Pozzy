import SwiftUI

/// A do as a Reminders row: the circle ticks it, the title is edited in place (Return or
/// leaving the field saves), a badge when it rolled over from an earlier day.
struct GoalsDoRow: View {
    let item: GoalsDailyDo
    let onToggle: () -> Void
    let onRename: (String) -> Void

    @State private var title = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(item.done ? Color.accentColor : Color.secondary.opacity(0.6))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.done ? "Mark \(item.title) not done" : "Mark \(item.title) done")

            TextField("Do", text: $title, axis: .vertical)
                .lineLimit(1...3)
                .foregroundStyle(item.done ? .secondary : .primary)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(commit)
                .onChange(of: title) { _, new in
                    // A vertical field takes Return as a newline; treat it as Done instead.
                    if new.contains("\n") {
                        title = new.replacingOccurrences(of: "\n", with: "")
                        focused = false
                    }
                }
                .accessibilityLabel("Do title")
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }

            if item.taskId != nil {
                Image(systemName: "checklist")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Linked to a task")
            }
            if let rolled = GoalsFormat.rolled(item) {
                Text(rolled)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(item.warning ? Color.orange : Color.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background((item.warning ? Color.orange : Color.secondary).opacity(0.15), in: .capsule)
                    .fixedSize()
                    .accessibilityLabel(item.warning ? "Rolled over \(item.rollCount) times" : "Rolled over")
            }
        }
        .onAppear { title = item.title }
        .onChange(of: item.title) { _, new in
            if !focused { title = new }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused { commit() }
        }
    }

    private func commit() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            title = item.title
            return
        }
        if trimmed != item.title { onRename(trimmed) }
    }
}

/// The last row of a day: type a do and press Return; the field stays for the next one.
struct GoalsAddDoRow: View {
    let day: Day
    let dayName: String
    let count: Int
    let onAdd: (String) async -> Bool

    @State private var title = ""
    @State private var busy = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            TextField(count >= 3 ? "Add another (three is the aim)" : "New do", text: $title)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(add)
                .disabled(busy)
                .accessibilityLabel("Add a do for \(dayName)")
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
    }

    private func add() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        busy = true
        Task {
            let ok = await onAdd(trimmed)
            busy = false
            if ok {
                title = ""
                focused = true
            }
        }
    }
}

/// A weekly goal: the circle ticks it, the body opens the editor, and a goal with a target has
/// a bar and a minus and plus to step it.
struct GoalsGoalRow: View {
    let goal: GoalsWeeklyGoal
    let onToggle: () -> Void
    let onOpen: () -> Void
    let onStep: (Double) -> Void

    @Environment(AreasStore.self) private var areas

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: goal.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(goal.done ? Color.accentColor : Color.secondary.opacity(0.6))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(goal.done ? "Mark \(goal.title) not done" : "Mark \(goal.title) done")

            VStack(alignment: .leading, spacing: 6) {
                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.title)
                            .foregroundStyle(goal.done ? .secondary : .primary)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let meta = metaLine {
                            meta
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the goal")

                if goal.hasTarget, let target = goal.targetValue {
                    HStack(spacing: 10) {
                        ProgressView(value: min(1, goal.progress ?? 0))
                            .tint(goal.done ? .green : (areas.area(goal.areaId) != nil ? areas.color(goal.areaId) : .accentColor))
                        Text("\(GoalsFormat.number(goal.currentValue)) / \(GoalsFormat.number(target))")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .fixedSize()
                        Button { onStep(-1) } label: {
                            Image(systemName: "minus.circle")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                        .disabled(goal.currentValue <= 0)
                        .accessibilityLabel("Remove one from \(goal.title)")
                        Button { onStep(1) } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Add one to \(goal.title)")
                    }
                }
            }
            .padding(.top, 3)
        }
        .padding(.vertical, 2)
    }

    private var metaLine: Text? {
        var parts: [Text] = []
        if let area = areas.area(goal.areaId) {
            let dot = Text(Image(systemName: "circle.fill")).font(.system(size: 8)).baselineOffset(1).foregroundStyle(areas.color(area.id))
            parts.append(Text("\(dot) \(area.name)"))
        }
        if let notes = goal.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
            parts.append(Text(notes.replacingOccurrences(of: "\n", with: " ")))
        }
        guard !parts.isEmpty else { return nil }
        return parts.enumerated().reduce(Text("")) { line, item in
            let separator = item.offset == 0 ? Text("") : Text("  ·  ")
            return Text("\(line)\(separator)\(item.element)")
        }
    }
}
