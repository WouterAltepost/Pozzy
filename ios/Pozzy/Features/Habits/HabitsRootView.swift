import SwiftUI

/// The Habits tab: every habit's week at a glance, consistency over the last weeks, and managing
/// habits. A tap on a day checks a yes/no or count habit (Undo in the toast); value habits and
/// the long press menu open the check-in sheet. The name opens the habit's page.
struct HabitsRootView: View {
    var body: some View {
        StoreHost(HabitsStore.init) { store in
            HabitsScreen(store: store)
        }
    }
}

/// A sheet target: one habit on one day.
struct HabitCheckInTarget: Identifiable {
    let habit: Habit
    let day: Day
    var id: String { habit.id + day.iso }
}

/// The editor opens for a new habit or for an existing one.
enum HabitEditorTarget: Identifiable {
    case new
    case edit(Habit)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let habit): habit.id
        }
    }

    var habit: Habit? {
        if case .edit(let habit) = self { habit } else { nil }
    }
}

struct HabitsScreen: View {
    let store: HabitsStore

    @State private var toast: ToastMessage?
    @State private var checkIn: HabitCheckInTarget?
    @State private var editor: HabitEditorTarget?
    @State private var reordering = false
    @State private var opened: String?
    @State private var tapTrigger = 0
    @State private var consistencyKey = 0

    var body: some View {
        content
            .navigationTitle("Habits")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("New habit", systemImage: "plus") { editor = .new }
                        Button("Reorder", systemImage: "arrow.up.arrow.down") { reordering = true }
                            .disabled(store.all.count < 2)
                        Toggle("Show archived", systemImage: "archivebox", isOn: Binding(
                            get: { store.includeInactive },
                            set: { value in Task { await store.setIncludeInactive(value) } }
                        ))
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("Habit options")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editor = .new } label: { Image(systemName: "plus") }
                        .accessibilityLabel("New habit")
                }
            }
            .toast($toast)
            .task {
                if !store.hasLoaded { await store.load() }
            }
            .onAppear {
                // Check-ins made on Today land here when the tab comes back.
                if store.hasLoaded { Task { await store.load() } }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: tapTrigger)
            .onReceive(NotificationCenter.default.publisher(for: .captureCreatedRecord)) { note in
                if note.object as? CaptureKind == .tracker { Task { await store.load() } }
            }
            .navigationDestination(item: $opened) { id in
                HabitDetailView(store: store, habitID: id)
            }
            .sheet(item: $checkIn) { target in
                CheckInSheet(
                    habit: target.habit,
                    day: target.day,
                    today: store.today,
                    onSave: { status, value, note in
                        await perform { try await store.save(target.habit, on: target.day, status: status, value: value, note: note) }
                    },
                    onClear: {
                        await perform { try await store.clear(target.habit, on: target.day) }
                    }
                )
            }
            .sheet(item: $editor) { target in
                HabitEditorSheet(habit: target.habit) { body in
                    if let habit = target.habit {
                        try await store.update(habit.id, body)
                    } else {
                        try await store.create(body)
                        toast = ToastMessage(text: "\(body.name) added")
                    }
                    consistencyKey += 1
                }
            }
            .sheet(isPresented: $reordering) {
                HabitReorderSheet(habits: store.all) { ids in
                    try await store.reorder(ids)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            LoadErrorView(title: "Could not load habits", message: error) { await store.load() }
        } else {
            ProgressView()
        }
    }

    private var list: some View {
        List {
            if store.all.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label("No habits yet", systemImage: "sparkles")
                    } description: {
                        Text("Creatine, gym three times a week, sleep hours, reading on weekdays: anything you want to keep up.")
                    } actions: {
                        Button("New habit") { editor = .new }
                            .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                Section {
                    weekHeader
                    ForEach(store.all) { habit in
                        HabitWeekRow(
                            habit: habit,
                            today: store.today,
                            onOpen: { opened = habit.id },
                            onTap: { day in tap(habit, day) },
                            onCheckIn: { day in checkIn = HabitCheckInTarget(habit: habit, day: day) },
                            onSkip: { day in skip(habit, day) }
                        )
                    }
                }

                Section {
                    HabitConsistencyCard(store: store, refreshKey: consistencyKey)
                } header: {
                    Text("Consistency")
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await store.load()
            consistencyKey += 1
        }
    }

    /// Week navigation and the weekday letters above the cells.
    private var weekHeader: some View {
        let monday = store.grid?.weekStart ?? store.today.monday
        let sunday = monday.adding(days: 6)
        return VStack(spacing: 10) {
            HStack {
                Button { Task { await store.moveWeek(by: -1) } } label: {
                    Image(systemName: "chevron.left").frame(width: 32, height: 32)
                }
                .accessibilityLabel("Previous week")
                Spacer()
                VStack(spacing: 2) {
                    Text(monday == store.today.monday ? "This week" : "Week \(monday.isoWeek)")
                        .font(.headline)
                    Text("\(HabitFormat.shortDay(monday)) - \(HabitFormat.shortDay(sunday))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { Task { await store.moveWeek(by: 1) } } label: {
                    Image(systemName: "chevron.right").frame(width: 32, height: 32)
                }
                .disabled(monday == store.today.monday)
                .accessibilityLabel("Next week")
            }
            .buttonStyle(.borderless)

            HStack(spacing: HabitWeekRow.cellSpacing) {
                ForEach(0..<7, id: \.self) { index in
                    let day = monday.adding(days: index)
                    Text(HabitFormat.weekdayLetters[index])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(day == store.today ? Color.accentColor : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
        }
    }

    // MARK: - Actions

    private func tap(_ habit: Habit, _ day: Day) {
        guard day <= store.today else { return }
        if habit.isBool || habit.isCount {
            tapTrigger += 1
            Task { await perform { try await store.tick(habit, on: day) } }
        } else {
            checkIn = HabitCheckInTarget(habit: habit, day: day)
        }
    }

    private func skip(_ habit: Habit, _ day: Day) {
        tapTrigger += 1
        Task { await perform { try await store.skip(habit, on: day) } }
    }

    @discardableResult
    private func perform(_ work: () async throws -> HabitsStore.Change) async -> Bool {
        do {
            let change = try await work()
            consistencyKey += 1
            toast = ToastMessage(text: change.message, undo: {
                Task {
                    do {
                        try await store.revert(change)
                        consistencyKey += 1
                    } catch {
                        toast = ToastMessage(text: error.localizedDescription, isError: true)
                    }
                }
            })
            return true
        } catch is CancellationError {
            return false
        } catch APIError.signedOut {
            return false
        } catch {
            toast = ToastMessage(text: error.localizedDescription, isError: true)
            return false
        }
    }
}

/// One habit on the Habits tab: icon, name and streak on top, its seven days below.
struct HabitWeekRow: View {
    static let cellSize: CGFloat = 36
    static let cellSpacing: CGFloat = 6

    let habit: Habit
    let today: Day
    let onOpen: () -> Void
    let onTap: (Day) -> Void
    let onCheckIn: (Day) -> Void
    let onSkip: (Day) -> Void

    private var tint: Color { Color(hex: habit.areaColor) ?? .accentColor }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onOpen) {
                HStack(spacing: 8) {
                    HabitIcon(habit: habit, size: 26)
                    Text(habit.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(habit.active ? .primary : .secondary)
                        .lineLimit(1)
                    if !habit.active {
                        Text("Archived")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if habit.streak > 1 {
                        HStack(spacing: 2) {
                            Image(systemName: "flame.fill")
                            Text("\(habit.streak)").monospacedDigit()
                        }
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize()
                    }
                    Spacer(minLength: 0)
                    Text(habit.isWeekly ? habit.scheduleLabel : (habit.schedule == .daily ? "" : habit.scheduleLabel))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the habit's stats")

            HStack(spacing: Self.cellSpacing) {
                ForEach(habit.days, id: \.date) { cell in
                    dayCell(cell)
                }
            }
        }
        .padding(.vertical, 4)
        .opacity(habit.active ? 1 : 0.6)
    }

    private func dayCell(_ cell: HabitDay) -> some View {
        let state = habit.state(on: cell.date, today: today)
        return Button { onTap(cell.date) } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(fill(for: state))
                if cell.date == today {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                }
                cellContent(cell, state: state)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.cellSize)
        }
        .buttonStyle(.plain)
        .disabled(cell.date > today)
        .contextMenu {
            if cell.date <= today {
                Button("Check in", systemImage: "square.and.pencil") { onCheckIn(cell.date) }
                Button(cell.status == .skipped ? "Unskip" : "Skip", systemImage: "forward.end") { onSkip(cell.date) }
            }
        }
        .accessibilityLabel("\(habit.name), \(HabitFormat.shortDay(cell.date))")
        .accessibilityValue(label(for: state, cell: cell))
    }

    @ViewBuilder
    private func cellContent(_ cell: HabitDay, state: HabitDayState) -> some View {
        switch state {
        case .done:
            if habit.isBool {
                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(.white)
            } else {
                Text(HabitFormat.number(cell.value)).font(.caption2.weight(.bold)).foregroundStyle(.white).minimumScaleFactor(0.6)
            }
        case .part:
            Text(HabitFormat.number(cell.value)).font(.caption2.weight(.semibold)).foregroundStyle(tint).minimumScaleFactor(0.6)
        case .skipped:
            Image(systemName: "forward.fill").font(.caption2).foregroundStyle(.orange)
        default:
            EmptyView()
        }
    }

    private func fill(for state: HabitDayState) -> Color {
        switch state {
        case .done: tint
        case .part: tint.opacity(0.22)
        case .skipped: Color.orange.opacity(0.14)
        case .open: Color.secondary.opacity(0.14)
        case .off, .future, .none: Color.secondary.opacity(0.05)
        }
    }

    private func label(for state: HabitDayState, cell: HabitDay) -> String {
        var text: String
        switch state {
        case .done: text = "done"
        case .part: text = "partly done"
        case .skipped: text = "skipped"
        case .off: text = "not due"
        case .future: text = "future"
        case .open, .none: text = "open"
        }
        if !habit.isBool, let value = cell.value, value > 0 { text += ", \(HabitFormat.number(value)) \(habit.unitLabel)" }
        if let note = cell.note, !note.isEmpty { text += ", note: \(note)" }
        return text
    }
}

/// Drag habits into a new order; Save sends the whole order.
struct HabitReorderSheet: View {
    @State var habits: [Habit]
    let onSave: ([String]) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var error: String?

    init(habits: [Habit], onSave: @escaping ([String]) async throws -> Void) {
        _habits = State(initialValue: habits)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(habits) { habit in
                    HStack(spacing: 12) {
                        HabitIcon(habit: habit, size: 28)
                        Text(habit.name)
                    }
                }
                .onMove { from, to in habits.move(fromOffsets: from, toOffset: to) }
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) {
                        busy = true
                        Task {
                            do {
                                try await onSave(habits.map(\.id))
                                dismiss()
                            } catch {
                                self.error = error.localizedDescription
                            }
                            busy = false
                        }
                    }
                    .disabled(busy)
                }
            }
        }
    }
}
