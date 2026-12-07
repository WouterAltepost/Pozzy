import Charts
import SwiftUI

/// One habit's page: check in today, streaks and rates, the last 12 months as a heatmap, the
/// Why section from the weekly check-ins, completion per month and per weekday, the history
/// chart, notes, and archive or delete.
struct HabitDetailView: View {
    let store: HabitsStore
    let habitID: String

    @Environment(\.dismiss) private var dismiss
    @State private var stats: HabitStats?
    @State private var history: HabitHistory?
    /// The Why section; a failure only leaves it out.
    @State private var reasons: HabitReasons?
    @State private var error: String?
    @State private var editing = false
    @State private var checkingIn = false
    @State private var confirmDelete = false
    @State private var allNotes = false
    @State private var toast: ToastMessage?

    private var habit: Habit? { store.habit(id: habitID) }
    private var tint: Color { Color(hex: habit?.areaColor) ?? .accentColor }
    private var unitWord: String { stats?.unit ?? "day" }

    var body: some View {
        Group {
            if let habit {
                list(habit)
            } else {
                ContentUnavailableView("Habit not found", systemImage: "questionmark.circle")
            }
        }
        .navigationTitle(habit?.name ?? "Habit")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = true }
                    .disabled(habit == nil)
            }
        }
        .toast($toast)
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $editing) {
            HabitEditorSheet(habit: habit) { body in
                try await store.update(habitID, body)
                await load()
            }
        }
        .sheet(isPresented: $checkingIn) {
            if let habit {
                CheckInSheet(
                    habit: habit,
                    day: store.today,
                    today: store.today,
                    onSave: { status, value, note in
                        await write { try await store.save(habit, on: store.today, status: status, value: value, note: note) }
                    },
                    onClear: {
                        await write { try await store.clear(habit, on: store.today) }
                    }
                )
            }
        }
        .confirmationDialog("Delete \(habit?.name ?? "habit")?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { remove() }
        } message: {
            Text("Every check-in it has will be gone. Archive keeps the history instead.")
        }
    }

    private func list(_ habit: Habit) -> some View {
        List {
            Section {
                header(habit)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 8, trailing: 4))
            }

            if let stats {
                Section {
                    tiles(habit, stats)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                Section {
                    HabitHeatmap(cells: stats.heatmap, tint: tint, dayTarget: habit.targetPeriod == .day ? habit.targetValue : nil)
                    HStack(spacing: 12) {
                        legend(tint, "done")
                        legend(Color.secondary.opacity(0.25), "missed")
                        legend(Color.orange.opacity(0.5), "skipped")
                        legend(Color.secondary.opacity(0.07), "not due")
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                } header: {
                    HStack {
                        Text("Last 12 months")
                        Spacer()
                        Text("\(stats.metTotal) \(unitWord == "week" ? "weeks met" : "days done")")
                    }
                }

                if let reasons {
                    HabitWhySection(reasons: reasons, tint: tint)
                }

                Section {
                    monthChart(stats)
                } header: {
                    HStack { Text("Per month"); Spacer(); Text("% of due \(unitWord)s done") }
                }

                if !stats.weekdays.isEmpty {
                    Section {
                        weekdayChart(stats)
                    } header: {
                        HStack { Text("Per weekday"); Spacer(); Text("since the start") }
                    } footer: {
                        if let insight = weekdayInsight(stats) { Text(insight) }
                    }
                }

                if let history, let chart = historyChart(habit, history) {
                    Section {
                        chart
                    } header: {
                        Text(historyTitle(habit, history))
                    }
                }

                notesSection(habit, stats)
            } else if let error {
                Section {
                    Text(error).foregroundStyle(.red)
                    Button("Try again") { Task { await load() } }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }

            Section {
                Button(habit.active ? "Archive habit" : "Restore habit") { toggleActive(habit) }
                Button("Delete habit", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("Archived habits leave Today but keep their history.")
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Parts

    private func header(_ habit: Habit) -> some View {
        let todayCell = habit.cell(on: store.today)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                HabitIcon(habit: habit, size: 52, done: todayCell?.met == true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(habit.areaName ?? "No area") · \(habit.scheduleLabel)\(habit.active ? "" : " · archived")")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(subline(habit))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if habit.active, todayCell != nil {
                Button {
                    checkingIn = true
                } label: {
                    Label(todayCell?.met == true ? "Today: done" : (todayCell?.status == .skipped ? "Today: skipped" : "Check in today"),
                          systemImage: todayCell?.met == true ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(tint)
            }
        }
    }

    private func subline(_ habit: Habit) -> String {
        var parts: [String] = []
        if !habit.isBool, !habit.isWeekly, let target = habit.targetValue {
            parts.append("\(HabitFormat.number(target)) \(habit.unitLabel) per \(habit.targetPeriod.rawValue)".replacingOccurrences(of: "  ", with: " "))
        }
        if let next = stats?.nextDue, next != store.today {
            parts.append("Next " + HabitFormat.nextDue(next, from: store.today).lowercased())
        }
        if let since = stats?.since { parts.append("Since \(HabitFormat.shortDay(since))") }
        if let reminder = habit.reminderTime { parts.append("Reminder \(reminder)") }
        return parts.joined(separator: " · ")
    }

    private func tiles(_ habit: Habit, _ stats: HabitStats) -> some View {
        let showAverage = !habit.isBool && !habit.isCount && stats.valueAvg != nil
        return Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                tile("Current streak", "\(stats.currentStreak)", plural(stats.currentStreak), symbol: "flame.fill", color: .orange)
                tile("Best streak", "\(stats.bestStreak)", plural(stats.bestStreak), symbol: "trophy.fill", color: .yellow)
            }
            GridRow {
                tile("Last 30 days", percent(stats.rate30), "of the \(unitWord)s it was due")
                if showAverage {
                    tile("Average", HabitFormat.number(stats.valueAvg), "\(habit.unitLabel.isEmpty ? "per check-in" : habit.unitLabel), \(HabitFormat.number(stats.valueTotal)) total")
                } else {
                    tile("All time", percent(stats.rateAll), "\(stats.metTotal) of \(stats.countedTotal) \(unitWord)s\(stats.skippedTotal > 0 ? ", \(stats.skippedTotal) skipped" : "")")
                }
            }
        }
    }

    private func tile(_ title: String, _ value: String, _ caption: String, symbol: String? = nil, color: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).foregroundStyle(color) }
                Text(value).monospacedDigit()
            }
            .font(.system(.title, design: .rounded).weight(.bold))
            Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(text)
        }
    }

    private func monthChart(_ stats: HabitStats) -> some View {
        Chart(stats.months, id: \.month) { month in
            BarMark(x: .value("Month", month.month), y: .value("Done", (month.rate ?? 0) * 100))
                .foregroundStyle(month.rate == nil ? Color.secondary.opacity(0.2) : tint)
                .cornerRadius(3)
        }
        .chartYScale(domain: 0...100)
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel { Text(shortMonth(value.as(String.self))) }
            }
        }
        .chartYAxis {
            AxisMarks(values: [0, 50, 100]) { value in
                AxisGridLine()
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%") }
            }
        }
        .frame(height: 150)
        .padding(.vertical, 6)
    }

    private func weekdayChart(_ stats: HabitStats) -> some View {
        Chart(stats.weekdays, id: \.weekday) { day in
            BarMark(x: .value("Day", HabitFormat.weekdays[day.weekday]), y: .value("Done", (day.rate ?? 0) * 100))
                .foregroundStyle(day.rate == nil ? Color.secondary.opacity(0.2) : tint)
                .cornerRadius(3)
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(values: [0, 50, 100]) { value in
                AxisGridLine()
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%") }
            }
        }
        .frame(height: 140)
        .padding(.vertical, 6)
    }

    private func weekdayInsight(_ stats: HabitStats) -> String? {
        let rated = stats.weekdays.filter { $0.rate != nil && $0.counted >= 2 }
        guard rated.count >= 2,
              let best = rated.max(by: { ($0.rate ?? 0) < ($1.rate ?? 0) }),
              let worst = rated.min(by: { ($0.rate ?? 0) < ($1.rate ?? 0) }),
              best.rate != worst.rate else { return nil }
        return "Strongest on \(HabitFormat.weekdays[best.weekday]), weakest on \(HabitFormat.weekdays[worst.weekday])."
    }

    /// Weekly habits and yes/no habits plot a total per week; value habits plot the daily
    /// values, or a weekly average once there are too many days to read.
    private func historyChart(_ habit: Habit, _ history: HabitHistory) -> AnyView? {
        let weeks = Array(history.weekly.suffix(26))
        let useWeeks = habit.isWeekly || habit.isBool || history.points.count > 60
        if useWeeks {
            guard weeks.count > 1 else { return nil }
            let target = habit.isWeekly ? habit.targetValue : nil
            let chart = Chart {
                ForEach(weeks, id: \.weekStart) { week in
                    let y = habit.isWeekly || habit.isBool ? (habit.isBool ? Double(week.count) : week.sum) : (week.avg ?? 0)
                    BarMark(x: .value("Week", week.weekStart.date, unit: .weekOfYear), y: .value("Value", y))
                        .foregroundStyle(tint)
                        .cornerRadius(2)
                }
                if let target {
                    RuleMark(y: .value("Goal", target))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(.secondary)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            }
            .frame(height: 160)
            .padding(.vertical, 6)
            return AnyView(chart)
        }
        guard history.points.count > 1 else { return nil }
        let target = habit.targetPeriod == .day ? habit.targetValue : nil
        let chart = Chart {
            ForEach(history.points, id: \.date) { point in
                LineMark(x: .value("Day", point.date.date, unit: .day), y: .value("Value", point.value))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(tint)
                PointMark(x: .value("Day", point.date.date, unit: .day), y: .value("Value", point.value))
                    .symbolSize(18)
                    .foregroundStyle(tint)
            }
            if let target {
                RuleMark(y: .value("Goal", target))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 160)
        .padding(.vertical, 6)
        return AnyView(chart)
    }

    private func historyTitle(_ habit: Habit, _ history: HabitHistory) -> String {
        if habit.isBool { return "Days done per week" }
        if habit.isWeekly { return "Total per week" }
        let unit = habit.unitLabel.isEmpty ? "" : ", \(habit.unitLabel)"
        return history.points.count > 60 ? "Weekly average\(unit)" : "History\(unit)"
    }

    @ViewBuilder
    private func notesSection(_ habit: Habit, _ stats: HabitStats) -> some View {
        Section {
            if stats.notes.isEmpty {
                Text("No notes yet. Add one when you check in: how it went, why you skipped.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(allNotes ? stats.notes : Array(stats.notes.prefix(6)), id: \.date) { note in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(noteMeta(habit, note))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(note.note)
                    }
                    .padding(.vertical, 2)
                }
                if stats.notes.count > 6 {
                    Button(allNotes ? "Show fewer" : "Show all \(stats.notes.count)") {
                        withAnimation { allNotes.toggle() }
                    }
                }
            }
        } header: {
            HStack { Text("Notes"); Spacer(); Text("\(stats.notes.count)") }
        }
    }

    private func noteMeta(_ habit: Habit, _ note: HabitStats.Note) -> String {
        var text = HabitFormat.shortDay(note.date)
        if note.status == .skipped {
            text += " · skipped"
        } else if !habit.isBool, let value = note.value, value > 0 {
            text += " · \(HabitFormat.number(value)) \(habit.unitLabel)"
        }
        return text
    }

    private func plural(_ n: Int) -> String { n == 1 ? unitWord : "\(unitWord)s" }

    private func percent(_ rate: Double?) -> String {
        rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "-"
    }

    private func shortMonth(_ value: String?) -> String {
        guard let value, let day = Day(value + "-01") else { return "" }
        return String(day.date.formatted(.dateTime.month(.narrow)))
    }

    // MARK: - Actions

    private func load() async {
        do {
            async let s = store.stats(habitID)
            async let h = store.history(habitID)
            let (loadedStats, loadedHistory) = try await (s, h)
            stats = loadedStats
            history = loadedHistory
            error = nil
            reasons = try? await store.reasons(habitID)
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func write(_ work: () async throws -> HabitsStore.Change) async -> Bool {
        do {
            let change = try await work()
            toast = ToastMessage(text: change.message, undo: {
                Task {
                    try? await store.revert(change)
                    await load()
                }
            })
            await load()
            return true
        } catch {
            toast = ToastMessage(text: error.localizedDescription, isError: true)
            return false
        }
    }

    private func toggleActive(_ habit: Habit) {
        Task {
            do {
                try await store.setActive(habit.id, !habit.active)
                toast = ToastMessage(text: habit.active ? "\(habit.name) archived" : "\(habit.name) restored")
                if habit.active && !store.includeInactive { dismiss() }
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }

    private func remove() {
        Task {
            do {
                try await store.delete(habitID)
                dismiss()
            } catch {
                toast = ToastMessage(text: error.localizedDescription, isError: true)
            }
        }
    }
}

/// The last 53 weeks, a column per week and a row per weekday, scrolled to this week.
struct HabitHeatmap: View {
    let cells: [HabitStats.HeatCell]
    let tint: Color
    let dayTarget: Double?

    private let size: CGFloat = 11
    private let gap: CGFloat = 3

    var body: some View {
        let columns = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: gap) {
                ForEach(Array(columns.enumerated()), id: \.offset) { _, week in
                    VStack(spacing: gap) {
                        ForEach(week, id: \.date) { cell in
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(color(cell))
                                .frame(width: size, height: size)
                        }
                    }
                }
            }
            .padding(.vertical, 6)
        }
        .defaultScrollAnchor(.trailing)
        .accessibilityElement()
        .accessibilityLabel("Heatmap of the last 12 months")
        .accessibilityValue("\(cells.filter(\.met).count) days done")
    }

    private func color(_ cell: HabitStats.HeatCell) -> Color {
        if cell.future || cell.beforeStart { return .clear }
        if cell.status == .skipped { return Color.orange.opacity(0.5) }
        if cell.met { return tint }
        if let value = cell.value, value > 0 {
            let share = dayTarget.map { min(1, value / $0) } ?? 0.5
            return tint.opacity(0.25 + 0.5 * share)
        }
        if cell.due == true { return Color.secondary.opacity(0.25) }
        return Color.secondary.opacity(0.07)
    }
}
