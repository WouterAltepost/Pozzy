import SwiftUI

/// The week's headline numbers as tiles, two to a row; an odd last tile spans the row.
struct ReviewTiles: View {
    let stats: ReviewStats

    private struct Tile: Identifiable {
        let id: String
        let value: String
        let label: String
    }

    private var tiles: [Tile] {
        var list = [
            Tile(id: "goals", value: "\(stats.goals.done)/\(stats.goals.total)", label: "weekly goals"),
            Tile(id: "dos", value: ReviewFormat.percent(stats.dos.rate), label: "do's done, \(stats.dos.rolled) rolled"),
            Tile(id: "tasks", value: "\(stats.tasks.done)", label: "tasks done, \(stats.tasks.overdue) overdue"),
            Tile(id: "hours", value: "\(ReviewFormat.number(stats.hours.totalHours))h", label: "logged"),
        ]
        if let emails = stats.emails {
            list.append(Tile(id: "emails", value: "\(emails.handled)/\(emails.received)", label: "emails handled"))
        }
        return list
    }

    var body: some View {
        let rows = stride(from: 0, to: tiles.count, by: 2).map { Array(tiles[$0..<min($0 + 2, tiles.count)]) }
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(rows, id: \.first?.id) { row in
                GridRow {
                    ForEach(row) { tile in
                        cell(tile)
                            .gridCellColumns(row.count == 1 ? 2 : 1)
                    }
                }
            }
        }
    }

    private func cell(_ tile: Tile) -> some View {
        VStack(spacing: 2) {
            Text(tile.value)
                .font(.title2.weight(.bold))
                .monospacedDigit()
            Text(tile.label)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

/// One goal of next week's focus: the title, its area and target, and why it was suggested.
struct ReviewFocusRow: View {
    let item: ReviewFocusItem

    @Environment(AreasStore.self) private var areas

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(item.title)
                .foregroundStyle(.primary)
            if !meta.isEmpty || areaName != nil {
                HStack(spacing: 8) {
                    if let areaName {
                        AreaLabel(name: areaName, color: areaColor)
                    }
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if let reason = item.reason, !reason.isEmpty {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var areaName: String? {
        guard let area = item.area, !area.isEmpty else { return nil }
        return area
    }

    private var areaColor: Color {
        let match = areas.areas.first { $0.name.caseInsensitiveCompare(item.area ?? "") == .orderedSame }
        return Color(hex: match?.color) ?? .secondary
    }

    private var meta: String {
        guard let target = item.targetValue else { return "" }
        return "target \(ReviewFormat.number(target))"
    }
}

/// Which focus goal the sheet edits; `index` is nil for a new one.
struct ReviewFocusEdit: Identifiable {
    let id = UUID()
    let index: Int?
    let item: ReviewFocusItem
}

/// Edit or add one goal of next week's focus: title, area and an optional target.
struct ReviewFocusSheet: View {
    let edit: ReviewFocusEdit
    let onSave: (ReviewFocusItem) async throws -> Void

    @Environment(AreasStore.self) private var areas
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var area = ""
    @State private var target: Double?
    @State private var busy = false
    @State private var error: String?
    @State private var filled = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Goal", text: $title)
                        .focused($titleFocused)
                    Picker("Area", selection: $area) {
                        Text("No area").tag("")
                        ForEach(areaNames, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    LabeledContent("Target") {
                        TextField("Optional", value: $target, format: .number)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.decimalPad)
                    }
                } footer: {
                    if let reason = edit.item.reason, !reason.isEmpty {
                        Text(reason)
                    }
                }
                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(edit.index == nil ? "New goal" : "Edit goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                }
            }
            .disabled(busy)
        }
        .presentationDetents([.medium, .large])
        .onAppear(perform: fill)
    }

    /// The four areas, plus the item's own area when it is not one of them.
    private var areaNames: [String] {
        var names = areas.areas.map(\.name)
        if let own = edit.item.area, !own.isEmpty, !names.contains(own) { names.append(own) }
        return names
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        title = edit.item.title
        area = edit.item.area ?? ""
        target = edit.item.targetValue
        if edit.index == nil { titleFocused = true }
    }

    private func save() {
        var item = edit.item
        item.title = title.trimmingCharacters(in: .whitespaces)
        item.area = area.isEmpty ? nil : area
        item.targetValue = target
        busy = true
        error = nil
        Task {
            do {
                try await onSave(item)
                busy = false
                dismiss()
            } catch {
                busy = false
                self.error = error.localizedDescription
            }
        }
    }
}

/// Everything else in the week's snapshot: hours per area, habits, missed do's, next week's
/// deadlines, finished tasks and mail.
struct ReviewNumbersView: View {
    let stats: ReviewStats

    var body: some View {
        List {
            Section("Hours") {
                if stats.hours.areas.isEmpty { none }
                ForEach(stats.hours.areas, id: \.self) { area in
                    LabeledContent(area.area ?? "No area", value: ReviewFormat.hours(area))
                        .monospacedDigit()
                }
            }

            Section("Habits") {
                if stats.trackers.isEmpty { none }
                ForEach(stats.trackers, id: \.self) { tracker in
                    LabeledContent(tracker.name) {
                        HStack(spacing: 6) {
                            Text(ReviewFormat.percent(tracker.completion))
                                .foregroundStyle(.primary)
                            if let streak = tracker.streak, streak > 0 {
                                Label("\(streak)", systemImage: "flame.fill")
                                    .labelStyle(.titleAndIcon)
                                    .font(.footnote)
                                    .foregroundStyle(.orange)
                                    .accessibilityLabel("streak \(streak)")
                            }
                        }
                        .monospacedDigit()
                    }
                }
            }

            Section("Missed do's") {
                if stats.dos.missed.isEmpty { none }
                ForEach(Array(stats.dos.missed.enumerated()), id: \.offset) { _, title in
                    Text(title)
                }
            }

            if !stats.deadlines.upcoming.isEmpty {
                Section("Deadlines next week") {
                    ForEach(stats.deadlines.upcoming, id: \.self) { deadline in
                        LabeledContent {
                            Text(ReviewFormat.day(deadline.due))
                                .monospacedDigit()
                        } label: {
                            Text(deadline.title)
                            if let course = deadline.course {
                                Text(course)
                            }
                        }
                    }
                }
            }

            if !stats.deadlines.done.isEmpty {
                Section("Deadlines done") {
                    ForEach(Array(stats.deadlines.done.enumerated()), id: \.offset) { _, title in
                        Text(title)
                    }
                }
            }

            if let titles = stats.tasks.doneTitles, !titles.isEmpty {
                Section("Tasks done") {
                    ForEach(Array(titles.enumerated()), id: \.offset) { _, title in
                        Text(title)
                    }
                }
            }

            if let emails = stats.emails {
                Section("Mail") {
                    LabeledContent("Received", value: "\(emails.received)")
                    LabeledContent("Handled", value: "\(emails.handled)")
                    if let urgent = emails.openUrgent {
                        LabeledContent("Urgent and open", value: "\(urgent)")
                    }
                }
                .monospacedDigit()
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Numbers")
        .navigationSubtitle(ReviewFormat.weekRange(stats.weekStart))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var none: some View {
        Text("None").foregroundStyle(.secondary)
    }
}
