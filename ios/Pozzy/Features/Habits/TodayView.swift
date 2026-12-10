import SwiftUI

/// Home: today's habits. The weekly check-in card while one is open, a ring for the day with the
/// week's one thing from last week's check-in, the week to step back and fill in, the habits due
/// on the chosen day, the week targets, and the habits that are not due (collapsed). One tap
/// checks a habit off with Undo in the toast; the body of a row opens the check-in sheet. Runs
/// imported from Apple Health ask for effort and knee pain in a Rate your run card.
struct TodayView: View {
    @Environment(HabitsStore.self) private var store
    @Environment(ReviewTodayStore.self) private var reviewToday
    @Environment(TrainingHealthStore.self) private var health
    @Environment(\.scenePhase) private var scenePhase
    @State private var weeklyCheckin: ReviewWeekTarget?

    @State private var sheetHabit: Habit?
    @State private var rating: TrainingRun?
    @State private var creating = false
    @State private var capturing = false
    @State private var toast: ToastMessage?
    @State private var showNotDue = false
    @State private var successTrigger = 0
    @State private var tapTrigger = 0

    private var day: Day { store.selectedDay }
    private var isToday: Bool { day == store.today }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(isToday ? "Today" : HabitFormat.shortDay(day))
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { capturing = true } label: { Image(systemName: "bolt") }
                            .accessibilityLabel("Capture")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { creating = true } label: { Image(systemName: "plus") }
                            .accessibilityLabel("New habit")
                    }
                }
                .toast($toast)
                .trainingHealthToasts($toast)
        }
        .task {
            if !store.hasLoaded { await store.load() }
            await reviewToday.load()
        }
        // Its own task, so a slow or failing call never holds up the habits.
        .task { await health.loadToRate() }
        // An import ticked the Run habit, or a rating changed the runs to rate.
        .onChange(of: health.changes) { Task { await store.load() } }
        .sheet(item: $rating) { run in
            TrainingRateSheet(run: run) { updated in
                toast = ToastMessage(text: "Run rated" + (TrainingFormat.runFeel(updated).map { ": \($0)" } ?? ""))
            }
        }
        .onAppear {
            // Changes made on the Habits tab land here when Today comes back, and a run deleted
            // on Locked In leaves the Rate your run card.
            if store.hasLoaded {
                Task {
                    await store.load()
                    await health.loadToRate()
                }
            }
        }
        .sheet(item: $weeklyCheckin, onDismiss: {
            Task {
                await reviewToday.load()
                await store.load()
            }
        }) { target in
            ReviewCheckinSheet(week: target.week) { message in
                toast = ToastMessage(text: message)
            }
        }
        .sheet(isPresented: $capturing) {
            CaptureComposerSheet()
        }
        .onReceive(NotificationCenter.default.publisher(for: .captureCreatedRecord)) { note in
            // A capture confirmed as a habit check-in changes today's list.
            if note.object as? CaptureKind == .tracker { Task { await store.load() } }
        }
        .sheet(isPresented: $creating) {
            HabitEditorSheet(habit: nil) { body in
                try await store.create(body)
                toast = ToastMessage(text: "\(body.name) added")
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await store.refreshOnForeground()
                    await reviewToday.load()
                    await health.loadToRate()
                }
            }
        }
        .sensoryFeedback(.success, trigger: successTrigger)
        .sensoryFeedback(.impact(weight: .light), trigger: tapTrigger)
        .sheet(item: $sheetHabit) { habit in
            let day = self.day
            CheckInSheet(
                habit: habit,
                day: day,
                today: store.today,
                onSave: { status, value, note in
                    await perform { try await store.save(habit, on: day, status: status, value: value, note: note) }
                },
                onClear: {
                    await perform { try await store.clear(habit, on: day) }
                },
                onRunLogged: { run in
                    successTrigger += 1
                    toast = .long(TrainingFormat.loggedMessage(run), isError: !run.ruleWarnings.isEmpty)
                    Task { await store.load() }
                }
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.hasLoaded {
            list
        } else if let error = store.errorMessage {
            ContentUnavailableView {
                Label("Could not load habits", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await store.load() } }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ProgressView()
        }
    }

    private var list: some View {
        let summary = TodaySummary(habits: store.active, day: day)
        return List {
            if let card = reviewToday.info?.checkin {
                Section {
                    ReviewTodayCard(summary: card) { weeklyCheckin = ReviewWeekTarget(week: card.weekStart) }
                }
            }

            Section {
                header(summary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 8, trailing: 4))
            }
            .listSectionSpacing(.compact)


            if let grid = store.grid, !store.active.isEmpty {
                Section {
                    WeekStrip(weekStart: grid.weekStart, habits: store.active, selected: day, today: store.today) { picked in
                        Task { await store.select(picked) }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                }
            }

            if isToday && !health.toRate.isEmpty {
                Section {
                    ForEach(health.toRate) { run in
                        Button { rating = run } label: {
                            TrainingRateRow(run: run)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("rate-run-\(run.id)")
                    }
                } header: {
                    Text(health.toRate.count == 1 ? "Rate your run" : "Rate your runs")
                } footer: {
                    Text("Effort and knee pain, which Apple Health does not have. Knee pain keeps the knee hints right.")
                }
            }

            if store.active.isEmpty {
                Section {
                    ContentUnavailableView(
                        "No habits yet",
                        systemImage: "sparkles",
                        description: Text("Tap + to add the first thing you want to do every day, a few times a week, or on set days.")
                    )
                }
            }

            if !summary.due.isEmpty {
                Section {
                    ForEach(summary.due) { habit in row(habit) }
                }
            }

            if !summary.weekly.isEmpty {
                Section {
                    ForEach(summary.weekly) { habit in
                        VStack(spacing: 6) {
                            row(habit)
                            if let target = habit.targetValue, target > 0 {
                                ProgressView(value: min(1, habit.weekTotal / target))
                                    .tint(habit.weekMet == true ? .green : (Color(hex: habit.areaColor) ?? .accentColor))
                                    .padding(.leading, 52)
                                    .padding(.bottom, 4)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("This week")
                        Spacer()
                        Text("\(summary.weekly.filter { $0.weekMet == true }.count) of \(summary.weekly.count) met")
                    }
                }
            }

            if !summary.notDue.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showNotDue) {
                        ForEach(summary.notDue) { habit in row(habit) }
                    } label: {
                        Text("Not due \(isToday ? "today" : "that day") · \(summary.notDue.count)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await health.importRuns()
            await store.load()
            await reviewToday.load()
            await health.loadToRate()
        }
    }

    private func header(_ summary: TodaySummary) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(eyebrow.uppercased())
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .id(eyebrow) // a new text, not an animated change: the change clipped the first letter
                HStack(spacing: 6) {
                    if summary.allDone { Image(systemName: "sparkles") }
                    Text(summaryText(summary))
                }
                .font(.title3.weight(.semibold))
                .foregroundStyle(summary.allDone ? Color.green : Color.primary)
                // The one thing planned in last week's check-in, as one line of the header so
                // the habits stay on screen.
                if isToday, let intention = reviewToday.info?.intention {
                    Label {
                        Text(intention.text)
                    } icon: {
                        Image(systemName: "scope").foregroundStyle(AppModule.review.color)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .accessibilityLabel("Your one thing this week: \(intention.text)")
                }
                if !isToday {
                    Button("Back to today") { Task { await store.select(store.today) } }
                        .font(.subheadline)
                        .buttonStyle(.borderless)
                }
            }
            Spacer(minLength: 0)
            if summary.counted > 0 {
                ProgressRing(done: summary.done, total: summary.counted, size: 64)
            }
        }
    }

    private var eyebrow: String {
        guard isToday else { return "Catching up" }
        return "\(day.date.formatted(.dateTime.weekday(.wide))) · Week \(day.isoWeek)"
    }

    private func summaryText(_ summary: TodaySummary) -> String {
        if summary.counted == 0 {
            return store.active.contains { !$0.isWeekly } ? "Nothing due. A free day." : "Nothing due"
        }
        if summary.allDone { return isToday ? "All done for today." : "Everything done that day." }
        return "\(summary.counted - summary.done) to go"
    }

    private func row(_ habit: Habit) -> some View {
        let cell = habit.cell(on: day)
        let done = habit.isWeekly ? habit.weekMet == true : cell?.met == true
        let skipped = cell?.status == .skipped
        return HabitRow(habit: habit, day: day, today: store.today, onAct: { act(habit) }, onOpen: { sheetHabit = habit })
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button { act(habit) } label: {
                    if habit.isBool {
                        Label(done ? "Undo" : "Done", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                    } else if habit.isCount {
                        Label("+1", systemImage: "plus")
                    } else {
                        Label("Log", systemImage: "square.and.pencil")
                    }
                }
                .tint(done && habit.isBool ? .gray : .green)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button { skip(habit) } label: {
                    Label(skipped ? "Unskip" : "Skip", systemImage: "forward.end")
                }
                .tint(.orange)
                Button { sheetHabit = habit } label: {
                    Label("Note", systemImage: "note.text")
                }
                .tint(.gray)
            }
            .contextMenu {
                Button { act(habit) } label: {
                    if habit.isBool {
                        Label(done ? "Mark not done" : "Mark done", systemImage: done ? "circle" : "checkmark.circle")
                    } else if habit.isCount {
                        Label("Add one", systemImage: "plus")
                    } else {
                        Label("Log value", systemImage: "square.and.pencil")
                    }
                }
                Button { skip(habit) } label: {
                    Label(skipped ? "Unskip" : "Skip this day", systemImage: "forward.end")
                }
                Button { sheetHabit = habit } label: {
                    Label("Check in with note", systemImage: "note.text")
                }
            }
    }

    // MARK: - Actions

    /// One tap: a check toggles, a count adds one, a value habit opens the sheet for its number.
    private func act(_ habit: Habit) {
        if habit.isBool || habit.isCount {
            tapTrigger += 1
            let day = self.day
            Task { await perform { try await store.tick(habit, on: day) } }
        } else {
            sheetHabit = habit
        }
    }

    private func skip(_ habit: Habit) {
        tapTrigger += 1
        let day = self.day
        Task { await perform { try await store.skip(habit, on: day) } }
    }

    @discardableResult
    private func perform(_ work: () async throws -> HabitsStore.Change) async -> Bool {
        let wasAllDone = TodaySummary(habits: store.active, day: day).allDone
        do {
            let change = try await work()
            if !wasAllDone && TodaySummary(habits: store.active, day: change.day).allDone { successTrigger += 1 }
            toast = ToastMessage(text: change.message, undo: { Task { await undo(change) } })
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

    private func undo(_ change: HabitsStore.Change) async {
        do {
            try await store.revert(change)
        } catch {
            toast = ToastMessage(text: error.localizedDescription, isError: true)
        }
    }
}
